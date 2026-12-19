import 'package:brahma_core/brahma_core.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemDb extends GeneratedDatabase with SyncedDatabase {
  _MemDb(this._schema) : super(NativeDatabase.memory());

  final int _schema;

  @override
  int get schemaVersion => _schema;

  @override
  List<String> get syncedTables => const ['prefs'];

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => [_PrefsTable(this)];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement(
        'CREATE TABLE prefs (id TEXT PRIMARY KEY, hlc TEXT NOT NULL DEFAULT "", deleted INTEGER NOT NULL DEFAULT 0, value TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE outbox (entity TEXT NOT NULL, row_id TEXT NOT NULL, seq INTEGER, PRIMARY KEY (entity, row_id))',
      );
      await customStatement('CREATE TABLE sync_cursors (device_id TEXT PRIMARY KEY, seq INTEGER NOT NULL)');
      await customStatement('CREATE TABLE local_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    },
  );
}

class _PrefsTable implements TableInfo<Table, dynamic> {
  _PrefsTable(this.attachedDatabase);

  @override
  final GeneratedDatabase attachedDatabase;

  @override
  String get actualTableName => 'prefs';

  @override
  String get entityName => 'prefs';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  List<GeneratedColumn> get $columns => [
    GeneratedColumn<String>('id', actualTableName, false, type: DriftSqlType.string),
    GeneratedColumn<String>('hlc', actualTableName, false, type: DriftSqlType.string),
    GeneratedColumn<bool>('deleted', actualTableName, false, type: DriftSqlType.bool),
    GeneratedColumn<String>('value', actualTableName, false, type: DriftSqlType.string),
  ];
}

class _MemRemote implements SyncRemote {
  final Map<String, List<RemoteChange>> byDevice = {};

  @override
  Future<List<String>> devices() async => byDevice.keys.toList();

  @override
  Future<String?> fetch(String device, int seq) async =>
      byDevice[device]?.where((c) => c.seq == seq).firstOrNull?.payload;

  @override
  Future<int> lastSeq(String device) async => byDevice[device]?.length ?? 0;

  @override
  Future<List<RemoteChange>> pull(String device, int afterSeq, {int limit = 50}) async =>
      (byDevice[device] ?? const []).where((c) => c.seq > afterSeq).take(limit).toList();

  @override
  Future<bool> push(String device, int seq, String payload) async {
    final list = byDevice.putIfAbsent(device, () => []);
    if (list.any((c) => c.seq == seq)) return false;
    list.add(RemoteChange(seq, payload));
    return true;
  }
}

Future<void> _seedEnvelope(
  _MemRemote remote,
  List<int> key,
  String owner,
  String device,
  int seq,
  Map<String, Object?> envelope,
) async {
  final aad = '${VaultCrypto.version}|$owner|$device|$seq';
  final sealed = await VaultCrypto.seal(envelope, key, aad);
  await remote.push(device, seq, sealed);
}

void main() {
  const owner = 'owner-1';
  const other = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  final key = List<int>.generate(32, (i) => i + 1);

  Map<String, Object?> prefRow(String id, String value) => {
    't': 'prefs',
    'r': {'id': id, 'hlc': '001763290000001-000001-$other', 'deleted': 0, 'value': value},
  };

  test('same-app envelope with higher minSchema pauses pull and push cleanly', () async {
    final db = _MemDb(5);
    final store = await Store.open(db);
    final remote = _MemRemote();
    addTearDown(db.close);

    // Queue a local row so run() would push if pull() did not abort.
    await db.customStatement(
      "INSERT INTO prefs (id, hlc, deleted, value) VALUES ('local', '001763290000000-000001-${store.deviceId}', 0, 'v')",
    );
    await db.customStatement("INSERT INTO outbox (entity, row_id, seq) VALUES ('prefs', 'local', NULL)");

    await _seedEnvelope(remote, key, owner, other, 1, {
      'v': 1,
      'app': 'vidya',
      'schema': 8,
      'minSchema': 7,
      'rows': [prefRow('remote', 'new')],
    });

    final engine = SyncEngine(store, remote, key, owner, appId: 'vidya');
    await expectLater(
      engine.run(),
      throwsA(
        isA<SyncSchemaTooOldException>()
            .having((e) => e.requiredSchema, 'requiredSchema', 7)
            .having((e) => e.localSchema, 'localSchema', 5),
      ),
    );
    expect(await remote.lastSeq(store.deviceId), 0, reason: 'must not push when too old');
    expect(
      await db.customSelect('SELECT * FROM prefs WHERE id = ?', variables: [Variable('remote')]).get(),
      isEmpty,
    );
    expect(
      await db
          .customSelect('SELECT seq FROM sync_cursors WHERE device_id = ?', variables: [Variable(other)])
          .get(),
      isEmpty,
    );
  });

  test('same-app envelope with acceptable minSchema, other-app higher minSchema, and legacy envelopes all apply', () async {
    final db = _MemDb(7);
    final store = await Store.open(db);
    final remote = _MemRemote();
    addTearDown(db.close);

    await _seedEnvelope(remote, key, owner, other, 1, {
      'v': 1,
      'app': 'vidya',
      'schema': 8,
      'minSchema': 7,
      'rows': [prefRow('r1', 'ok-same')],
    });
    await _seedEnvelope(remote, key, owner, other, 2, {
      'v': 1,
      'app': 'udyoga',
      'schema': 27,
      'minSchema': 25,
      'rows': [prefRow('r2', 'ok-other')],
    });
    await _seedEnvelope(remote, key, owner, other, 3, {
      'v': 1,
      'rows': [prefRow('r3', 'ok-legacy')],
    });

    final engine = SyncEngine(store, remote, key, owner, appId: 'vidya', minSchema: 6);
    final res = await engine.pull();
    expect(res, 3);
    final vals = {
      for (final row in await db.customSelect('SELECT id, value FROM prefs').get())
        row.read<String>('id'): row.read<String>('value'),
    };
    expect(vals, {'r1': 'ok-same', 'r2': 'ok-other', 'r3': 'ok-legacy'});

    // Outgoing push tags app, schema, and minSchema.
    await db.customStatement(
      "INSERT INTO prefs (id, hlc, deleted, value) VALUES ('mine', '001763290000002-000001-${store.deviceId}', 0, 'hi')",
    );
    await db.customStatement("INSERT INTO outbox (entity, row_id, seq) VALUES ('prefs', 'mine', NULL)");
    expect(await engine.push(), 1);
    final pushed = (await remote.fetch(store.deviceId, 1))!;
    final opened =
        await VaultCrypto.open(pushed, key, '${VaultCrypto.version}|$owner|${store.deviceId}|1') as Map;
    expect(opened['app'], 'vidya');
    expect(opened['schema'], 7);
    expect(opened['minSchema'], 6);
  });
}
