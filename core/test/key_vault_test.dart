import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _app = AppIdentity(id: 'udyoga', name: 'Udyoga', androidPackage: 'dev.brahma.udyoga');

// Values that broke the Linux keyring entry, or could: JSON (the sync
// session), backslashes, line breaks and non-English text.
final _awkward = [
  jsonEncode({'server': 'https://sync.example', 'email': 'me@example.com', 'secret': r'a"b\c'}),
  r'C:\Users\me\Documents',
  'line one\nline two\ttab',
  'ഉദ്യോഗം 🎯 é',
  '',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DeviceSecretStore', () {
    setUp(DeviceSecretStore.resetForTest);

    test('what reaches the keychain has no quote or backslash, even inside the plugin JSON', () {
      for (final v in _awkward) {
        final stored = DeviceSecretStore.encode(v);
        expect(stored, matches(RegExp(r'^b64:[A-Za-z0-9+/=]*$')));
        expect(DeviceSecretStore.decode(stored), v);
      }
      // flutter_secure_storage on Linux keeps one JSON text of all values;
      // GNOME Keyring's plain-text file cannot read a backslash back.
      final blob = jsonEncode({
        for (final (i, v) in _awkward.indexed) 'udyoga.k$i': DeviceSecretStore.encode(v),
      });
      expect(blob, isNot(contains(r'\')));
    });

    test('values are encoded on write and decoded on read', () async {
      final raw = <String, String>{};
      FlutterSecureStorage.setMockInitialValues(raw);
      const store = DeviceSecretStore();
      await store.write('udyoga.sync.session', _awkward.first);
      expect(await const FlutterSecureStorage().read(key: 'udyoga.sync.session'), startsWith('b64:'));
      expect(await store.read('udyoga.sync.session'), _awkward.first);
      await store.delete('udyoga.sync.session');
      expect(await store.read('udyoga.sync.session'), isNull);
    });

    test('values written before encoding are read as they were and re-encoded on first use', () async {
      final key = 'ab' * 32;
      FlutterSecureStorage.setMockInitialValues({
        'udyoga.db.key': key,
        'udyoga.sync.session': _awkward.first,
      });
      const store = DeviceSecretStore();
      expect(await store.read('udyoga.db.key'), key);
      final all = await const FlutterSecureStorage().readAll();
      expect(all.values, everyElement(startsWith('b64:')));
      expect(await store.read('udyoga.sync.session'), _awkward.first);
    });
  });

  group('KeyVault', () {
    test('a missing key for an existing database is a DatabaseKeyMissing, and none is made', () async {
      final store = MemorySecretStore();
      final vault = KeyVault(store, _app);
      await expectLater(
        vault.databaseKey(create: false),
        throwsA(isA<DatabaseKeyMissing>().having((e) => e.vault, 'vault', vault)),
      );
      expect(store.values, isEmpty);
    });

    test('a restored key is kept, but never over one that is there', () async {
      final vault = KeyVault(MemorySecretStore(), _app);
      final key = 'cd' * 32;
      await vault.restoreDatabaseKey(key);
      expect(await vault.databaseKey(create: false), key);
      await expectLater(vault.restoreDatabaseKey('ef' * 32), throwsA(isA<CryptoException>()));
      expect(await vault.databaseKey(create: false), key);
    });
  });

  group('DatabaseKeyBackup', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('brahma-key-backup-'));
    tearDown(() => dir.delete(recursive: true));

    test('the copy holds no key in clear, keeps the server, and is resealed only when it changes', () async {
      final vault = KeyVault(MemorySecretStore(), _app);
      final key = await vault.databaseKey();
      final file = File('${dir.path}/udyoga.sqlite.keybackup');
      final backup = DatabaseKeyBackup(vault, file: () async => file);
      expect(await backup.exists(), isFalse);

      final dek = VaultCrypto.newDataKey();
      await backup.save(dek, 'https://sync.example');
      final first = await file.readAsString();
      expect(first, isNot(contains(key)));
      expect(await backup.server(), 'https://sync.example');

      await backup.save(dek, 'https://sync.example');
      expect(await file.readAsString(), first, reason: 'unchanged copy is left alone');

      await backup.save(VaultCrypto.newDataKey(), 'https://sync.example');
      expect(await file.readAsString(), isNot(first), reason: 'a new data key reseals it');
      await backup.save(dek, 'https://moved.example');
      expect(await backup.server(), 'https://moved.example');
      expect(File('${file.path}.part').existsSync(), isFalse);
    });

    test('a damaged copy says so', () async {
      final file = File('${dir.path}/x.keybackup')..writeAsStringSync('not json');
      final backup = DatabaseKeyBackup(KeyVault(MemorySecretStore(), _app), file: () async => file);
      await expectLater(backup.server(), throwsA(isA<CryptoException>()));
    });
  });
}
