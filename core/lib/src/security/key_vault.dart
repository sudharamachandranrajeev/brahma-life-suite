import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../identity.dart';
import 'crypto.dart';

/// Where secrets live: the OS keychain on devices, memory in tests.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android Keystore, Windows Credential Manager (DPAPI), libsecret on Linux.
///
/// Every value is stored base64-encoded behind [encodedTag]. On Linux the
/// plugin keeps all of an app's values in one JSON text, and a password-less
/// GNOME keyring saves that text raw but reads it back unescaping `\`: a
/// value holding a quote or a backslash (any JSON, such as the sync session)
/// made the whole entry, database key included, unreadable after the next
/// keyring restart. Encoded values contain neither.
class DeviceSecretStore implements SecretStore {
  const DeviceSecretStore();
  static const _storage = FlutterSecureStorage();

  /// Marks an encoded value; a value without it was written before encoding.
  static const encodedTag = 'b64:';

  /// What is handed to the platform keychain for [value].
  static String encode(String value) => '$encodedTag${base64.encode(utf8.encode(value))}';

  /// The value behind [stored]; one written before encoding is returned as is.
  static String decode(String stored) => stored.startsWith(encodedTag)
      ? utf8.decode(base64.decode(stored.substring(encodedTag.length)))
      : stored;

  /// Re-encodes values written before encoding, once per process, before
  /// the first use: the keyring still holds them in memory, so this saves a
  /// session the file could no longer give back after a restart.
  static Future<void>? _upgraded;
  static Future<void> _ready() => _upgraded ??= _upgrade().catchError((Object e) {
    _upgraded = null; // A locked keyring: try again on the next use.
    throw e;
  });

  static Future<void> _upgrade() async {
    for (final MapEntry(:key, :value) in (await _storage.readAll()).entries) {
      if (!value.startsWith(encodedTag)) await _storage.write(key: key, value: encode(value));
    }
  }

  @override
  Future<String?> read(String key) async {
    await _ready();
    final stored = await _storage.read(key: key);
    return stored == null ? null : decode(stored);
  }

  @override
  Future<void> write(String key, String value) async {
    await _ready();
    await _storage.write(key: key, value: encode(value));
  }

  @override
  Future<void> delete(String key) async {
    await _ready();
    await _storage.delete(key: key);
  }

  /// Forgets that the upgrade ran, so a test can start from a new keychain.
  @visibleForTesting
  static void resetForTest() => _upgraded = null;
}

class MemorySecretStore implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// The device's keys: the local database key and, once signed in, the sync
/// data key. Neither is ever written anywhere but the [SecretStore].
class KeyVault {
  KeyVault(this.store, this.app);
  final SecretStore store;
  final AppIdentity app;

  String get _dbKey => '${app.id}.db.key';
  String get _dataKey => '${app.id}.sync.dek';
  String get _session => '${app.id}.sync.session';
  String get _lock => '${app.id}.lock';

  /// The database encryption key for this device, created on first use. With
  /// [create] false (a database already exists) a missing key is an error:
  /// a fresh key could never open the old file, and storing one would stop
  /// the old key working if the keychain comes back.
  Future<String> databaseKey({bool create = true}) async {
    final existing = await store.read(_dbKey);
    if (existing != null) return existing;
    if (!create) throw DatabaseKeyMissing(this);
    final key = VaultCrypto.randomBytes(32).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await store.write(_dbKey, key);
    if (await store.read(_dbKey) != key) {
      throw CryptoException('The system keychain did not keep the database key');
    }
    return key;
  }

  /// Valid format for a 256-bit database encryption key (64 hex characters).
  static final validDatabaseKeyRe = RegExp(r'^[0-9a-fA-F]{64}$');

  /// Reads the stored database key without creating one if missing.
  Future<String?> readDatabaseKey() => store.read(_dbKey);

  /// Puts [key] back as the database key after the keychain lost it (see
  /// DatabaseKeyBackup). Refuses when a key is there: that one opens the
  /// database, and replacing it could lock the data out.
  Future<void> restoreDatabaseKey(String key) async {
    if (!validDatabaseKeyRe.hasMatch(key)) throw CryptoException('Database key format is not valid');
    if (await store.read(_dbKey) != null) throw CryptoException('${app.name} already has its database key');
    final normalized = key.toLowerCase();
    await store.write(_dbKey, normalized);
    if (await store.read(_dbKey) != normalized) {
      try {
        await store.delete(_dbKey);
      } on Object {
        // Preserve the primary CryptoException.
      }
      throw CryptoException('The system keychain did not keep the database key');
    }
  }

  /// Replaces the stored database key during an explicit encrypted backup restore
  /// and returns the previous key (if any) so the caller can roll back on error.
  Future<String?> replaceDatabaseKey(String key) async {
    if (!validDatabaseKeyRe.hasMatch(key)) throw CryptoException('Database key format is not valid');
    final previous = await store.read(_dbKey);
    final normalized = key.toLowerCase();
    if (previous == normalized) return previous;
    await store.write(_dbKey, normalized);
    if (await store.read(_dbKey) != normalized) {
      try {
        if (previous != null) {
          await store.write(_dbKey, previous);
        } else {
          await store.delete(_dbKey);
        }
      } on Object {
        // Preserve the primary CryptoException.
      }
      throw CryptoException('The system keychain did not keep the restored database key');
    }
    return previous;
  }

  Future<List<int>?> dataKey() async {
    final v = await store.read(_dataKey);
    return v == null ? null : base64.decode(v);
  }

  Future<void> setDataKey(List<int> key) => store.write(_dataKey, base64.encode(key));

  /// Server URL, user id and auth token of the signed-in sync account.
  Future<Map<String, Object?>?> session() async {
    final v = await store.read(_session);
    return v == null ? null : jsonDecode(v) as Map<String, Object?>;
  }

  Future<void> setSession(Map<String, Object?> s) => store.write(_session, jsonEncode(s));

  /// The app lock's PIN hash, unlock choices and failed tries; null when the
  /// app lock is off. In the keychain, so wiping the app's database does not
  /// turn the lock off.
  Future<Map<String, Object?>?> appLock() async {
    final v = await store.read(_lock);
    return v == null ? null : jsonDecode(v) as Map<String, Object?>;
  }

  Future<void> setAppLock(Map<String, Object?>? lock) =>
      lock == null ? store.delete(_lock) : store.write(_lock, jsonEncode(lock));

  /// Ask AI's key for one service (`HelpAi.name`); null when none is kept.
  Future<String?> aiKey(String service) => store.read('${app.id}.ai.$service');

  /// Keeps [key], or removes it when empty.
  Future<void> setAiKey(String service, String key) =>
      key.isEmpty ? store.delete('${app.id}.ai.$service') : store.write('${app.id}.ai.$service', key);

  Future<void> signOut() async {
    await store.delete(_dataKey);
    await store.delete(_session);
  }
}

/// The database exists but the keychain has no key for it. A fresh key could
/// never open the old file, so nothing is created; DatabaseKeyBackup can put
/// the key back from the sync account.
class DatabaseKeyMissing extends CryptoException {
  DatabaseKeyMissing(this.vault)
    : super(
        'The database key is missing from the system keychain. Unlock or restore the keychain, '
        'then start ${vault.app.name} again.',
      );

  final KeyVault vault;
}
