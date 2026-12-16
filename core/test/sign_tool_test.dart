import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:brahma_core/src/app/sign_tool.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('brahma-sign'));
  tearDown(() => dir.delete(recursive: true));

  Future<({int code, String out, String err})> run(
    List<String> args, [
    Map<String, String> env = const {},
  ]) async {
    final out = StringBuffer(), err = StringBuffer();
    final code = await signTool(args, env, out, err);
    return (code: code, out: '$out', err: '$err');
  }

  String path(String name) => '${dir.path}${Platform.pathSeparator}$name';

  test('generate, sign with the seed from the environment, verify', () async {
    final gen = await run(['--generate', path('seed.txt')]);
    expect(gen.code, 0, reason: gen.err);
    final publicKey = gen.out.trim();
    expect(decodeFixedBase64(publicKey, 32), isNotNull);
    final seed = File(path('seed.txt')).readAsStringSync().trim();
    expect(decodeFixedBase64(seed, 32), isNotNull);
    expect(gen.out, isNot(contains(seed)));
    expect(gen.err, isNot(contains(seed)));
    expect(await publicKeyOf(base64.decode(seed)), publicKey);

    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync('${'a' * 64}  App-1.0.0-android.apk\n');
    final signed = await run(['--sign', sums.path], {signingKeyVariable: seed});
    expect(signed.code, 0, reason: signed.err);
    expect(signed.out, isNot(contains(seed)));
    expect(signed.out, contains(publicKey));
    final sig = File('${sums.path}.sig').readAsStringSync();
    expect(base64.decode(sig.trim()), hasLength(64));
    expect(await checksumsSignedBy(sums.readAsBytesSync(), sig, [publicKey]), isTrue);

    final keys = File(path('update_keys.dart'))
      ..writeAsStringSync('''
/// The real key is added by the maintainer before release.
// const updateKeys = <String>['commented out'];
const updateKeys = <String>[
  /* retired: 'old' */
  '$publicKey', // the current key's "name"
];
''');
    expect((await run(['--verify', sums.path, '--keys-from', keys.path])).code, 0);
    expect((await run(['--verify', sums.path, '--key', publicKey])).code, 0);

    sums.writeAsStringSync('${'b' * 64}  App-1.0.0-android.apk\n');
    final tampered = await run(['--verify', sums.path, '--keys-from', keys.path]);
    expect(tampered.code, 1);
    expect(tampered.err, contains('does not verify'));
  });

  test('a wrong key, a placeholder or a missing signature fails verify', () async {
    final a = await newUpdateKeyPair(), b = await newUpdateKeyPair();
    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync('${'c' * 64}  x\n');
    expect((await run(['--verify', sums.path, '--key', a.publicKey])).err, contains('missing'));
    expect((await run(['--sign', sums.path], {signingKeyVariable: a.seed})).code, 0);
    expect((await run(['--verify', sums.path, '--key', b.publicKey])).code, 1);
    // Two keys: either one that signed passes.
    expect((await run(['--verify', sums.path, '--key', b.publicKey, '--key', a.publicKey])).code, 0);
    final placeholder = File(path('keys.dart'))
      ..writeAsStringSync("const updateKeys = <String>['PLACEHOLDER-set-before-release'];\n");
    final r = await run(['--verify', sums.path, '--keys-from', placeholder.path]);
    expect(r.code, 1);
    expect(r.err, contains('placeholder'));
    final none = File(path('none.dart'))..writeAsStringSync('const other = 1;\n');
    expect((await run(['--verify', sums.path, '--keys-from', none.path])).code, 1);
  });

  test('signing refuses an empty or malformed secret and never prints it', () async {
    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync('${'d' * 64}  x\n');
    final empty = await run(['--sign', sums.path], {signingKeyVariable: '  '});
    expect(empty.code, 1);
    expect(empty.err, contains('$signingKeyVariable is empty'));
    expect((await run(['--sign', sums.path])).code, 1);
    // Valid base64 but 33 bytes, not a 32-byte seed; built here so no
    // key-like literal sits in the repository.
    final secret = base64.encode(List.filled(33, 7));
    final bad = await run(['--sign', sums.path], {signingKeyVariable: secret});
    expect(bad.code, 1);
    expect('${bad.out}${bad.err}', isNot(contains(secret)));
    final notBase64 = await run(['--sign', sums.path], {signingKeyVariable: 'not*base64*secret'});
    expect('${notBase64.out}${notBase64.err}', isNot(contains('not*base64*secret')));
    expect(File('${sums.path}.sig').existsSync(), isFalse);
  });

  test('generate never overwrites a key file', () async {
    final seed = File(path('seed.txt'))..writeAsStringSync('keep me\n');
    expect((await run(['--generate', seed.path])).code, 1);
    expect(seed.readAsStringSync(), 'keep me\n');
  });

  test('no mode prints the usage', () async {
    final r = await run(const []);
    expect(r.code, 64);
    expect(r.err, contains('--generate'));
  });

  test('keys are read from the list only, comments ignored', () {
    expect(
      keysFromDart('''
// const updateKeys = ['a'];
const updateKeys = <String>[
  'k1//still+the/key=', /* 'no' */
  "k2", // 'no'
];
const other = ['x'];
'''),
      ['k1//still+the/key=', 'k2'],
    );
    expect(() => keysFromDart('const keys = [];'), throwsFormatException);
  });
}
