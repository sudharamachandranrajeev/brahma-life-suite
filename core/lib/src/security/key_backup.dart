import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../db/synced_database.dart';
import '../sync/account_service.dart';
import 'crypto.dart';
import 'key_vault.dart';

/// A copy of the database key beside the database, sealed with the sync
/// data key. If the keychain loses the key, signing in to the sync account
/// (password, or recovery key) opens the copy and puts the key back: losing
/// the keychain entry no longer means losing the data on this device.
///
/// The copy is only as open as the synced data itself: whoever has the data
/// key can already read everything the database holds.
class DatabaseKeyBackup {
  DatabaseKeyBackup(this.vault, {Future<File> Function()? file})
    : _file = file ?? (() => backupFileFor(vault));

  final KeyVault vault;
  final Future<File> Function() _file;

  static const _purpose = 'database key backup';

  static Future<File> backupFileFor(KeyVault vault) async =>
      File('${(await databaseFile(vault.app.id)).path}.keybackup');

  /// Seals the current database key with [dataKey]; [server] is kept in
  /// clear to fill in the recovery form. Does nothing when the copy on disk
  /// already matches.
  Future<void> save(List<int> dataKey, String server) async {
    final key = await vault.databaseKey(create: false);
    final file = await _file();
    final current = await _read(file);
    if (current != null && current.server == server) {
      try {
        if (await _open(current.sealed, dataKey) == key) return;
      } on CryptoException {
        // Sealed with another data key: seal it again below.
      }
    }
    final record = jsonEncode({
      'version': 1,
      'server': server,
      'key': await VaultCrypto.wrapKey(utf8.encode(key), SecretKey(dataKey), _purpose),
    });
    // Beside the old copy, then renamed over it: a crash leaves one whole copy.
    final part = File('${file.path}.part');
    await part.writeAsString(record, flush: true);
    await part.rename(file.path);
  }

  /// Whether this device has a copy to recover from.
  Future<bool> exists() async => (await _file()).exists();

  /// The sync server the copy was made with, to fill in the recovery form.
  Future<String?> server() async => (await _read(await _file()))?.server;

  /// Signs in to the sync account, opens the copy and puts the database key
  /// back in the keychain, with the sync keys, so this device syncs again.
  /// Nothing is written unless the copy opens.
  Future<void> recover({
    required String server,
    required String email,
    required String password,
    String recoveryKey = '',
  }) async {
    final record = await _read(await _file());
    if (record == null) throw CryptoException('This device has no backup of the database key');
    final account = await AccountService.recoverAccount(
      server: server,
      email: email,
      password: password,
      recoveryKey: recoveryKey,
    );
    final String key;
    try {
      key = await _open(record.sealed, account.dataKey);
    } on CryptoException {
      throw CryptoException(
        'That account did not make this backup: sign in with the account this device synced with',
      );
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) throw CryptoException('The key backup is damaged');
    await vault.restoreDatabaseKey(key);
    await vault.setDataKey(account.dataKey);
    await vault.setSession(account.session);
  }

  Future<String> _open(String sealed, List<int> dataKey) async =>
      utf8.decode(await VaultCrypto.unwrapKey(sealed, SecretKey(dataKey), _purpose));

  static Future<({String server, String sealed})?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, Object?>;
      return (server: j['server']! as String, sealed: j['key']! as String);
    } on Object {
      throw CryptoException('The key backup is damaged');
    }
  }
}
