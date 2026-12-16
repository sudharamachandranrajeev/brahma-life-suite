// The release signer (tool/signer, a standalone package that release CI
// compiles), tested here so core's CI runs it, and against core's own
// verifier, so what the signer writes is what the updater accepts.
import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

// The signer is its own package (so release CI builds it with cryptography
// alone); its source is tested here, against core's verifier.
// ignore: avoid_relative_lib_imports
import '../tool/signer/lib/signer.dart' as signer_tool;

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('brahma-sign'));
  tearDown(() => dir.delete(recursive: true));

  Future<({int code, String out, String err})> run(
    List<String> args, [
    Map<String, String> env = const {},
  ]) async {
    final out = StringBuffer(), err = StringBuffer();
    final code = await signer_tool.signer(args, env, out, err);
    return (code: code, out: '$out', err: '$err');
  }

  String path(String name) => '${dir.path}${Platform.pathSeparator}$name';
  const apk = 'App-1.2.0-android.apk';
  final lines = '${sha256.convert([1, 2, 3])}  $apk\n';
  const key = signer_tool.signingKeyVariable;

  test('generate, sign, verify; the updater accepts what the signer writes', () async {
    final gen = await run(['--generate', path('seed.txt')]);
    expect(gen.code, 0, reason: gen.err);
    final publicKey = gen.out.trim();
    expect(decodeFixedBase64(publicKey, 32), isNotNull);
    final seed = File(path('seed.txt')).readAsStringSync().trim();
    expect(decodeFixedBase64(seed, 32), isNotNull);
    expect('${gen.out}${gen.err}', isNot(contains(seed)));

    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync(lines);
    final args = ['--app', 'app', '--version', '1.2.0'];
    final signed = await run(['--sign', sums.path, ...args], {key: seed});
    expect(signed.code, 0, reason: signed.err);
    expect('${signed.out}${signed.err}', isNot(contains(seed)));
    expect(signed.out, contains(publicKey));
    // The signed lines go first; sha256sum's own lines are kept as they were.
    expect(sums.readAsStringSync(), '# app: app\n# version: 1.2.0\n$lines');
    expect(parseChecksums(sums.readAsStringSync()), {
      apk: sha256.convert([1, 2, 3]).toString(),
    });
    final sig = File('${sums.path}.sig').readAsStringSync();
    expect(base64.decode(sig.trim()), hasLength(64));

    expect(
      await signedReleaseProblem(
        sums: sums.readAsBytesSync(),
        signature: sig,
        keys: [publicKey],
        appId: 'app',
        appName: 'App',
        version: '1.2.0',
        assetName: apk,
      ),
      isNull,
    );

    final keys = File(path('update_keys.dart'))
      ..writeAsStringSync('''
/// The real key is added by the maintainer before release.
const updateKeys = <String>['$publicKey'];
''');
    expect((await run(['--verify', sums.path, ...args, '--keys-from', keys.path])).code, 0);
    expect((await run(['--verify', sums.path, ...args, '--key', publicKey])).code, 0);

    // Signed for another version or app: refused, like the updater does.
    final other = await run([
      '--verify',
      sums.path,
      '--app',
      'app',
      '--version',
      '1.1.0',
      '--key',
      publicKey,
    ]);
    expect(other.code, 1);
    expect(other.err, contains('signed for app app 1.2.0, not app 1.1.0'));
    expect(
      (await run(['--verify', sums.path, '--app', 'other', '--version', '1.2.0', '--key', publicKey])).code,
      1,
    );

    // A file that is signed already is not signed again.
    final again = await run(['--sign', sums.path, ...args], {key: seed});
    expect(again.code, 1);
    expect(again.err, contains('already has signed lines'));

    sums.writeAsStringSync(sums.readAsStringSync().replaceAll('\n', '\r\n'));
    final tampered = await run(['--verify', sums.path, ...args, '--key', publicKey]);
    expect(tampered.code, 1);
    expect(tampered.err, contains('does not verify'));
  });

  test('a wrong key, a placeholder or a missing signature fails verify', () async {
    final a = await newUpdateKeyPair(), b = await newUpdateKeyPair();
    final args = ['--app', 'app', '--version', '1.2.0'];
    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync(lines);
    expect((await run(['--verify', sums.path, ...args, '--key', a.publicKey])).err, contains('missing'));
    expect((await run(['--sign', sums.path, ...args], {key: a.seed})).code, 0);
    expect((await run(['--verify', sums.path, ...args, '--key', b.publicKey])).code, 1);
    // Two keys: the one that signed passes.
    expect((await run(['--verify', sums.path, ...args, '--key', b.publicKey, '--key', a.publicKey])).code, 0);
    final placeholder = File(path('keys.dart'))
      ..writeAsStringSync("const updateKeys = <String>['PLACEHOLDER-set-before-release'];\n");
    final r = await run(['--verify', sums.path, ...args, '--keys-from', placeholder.path]);
    expect(r.code, 1);
    expect(r.err, contains('placeholder'));
  });

  test('sign and verify need a plain app id and a version', () async {
    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync(lines);
    final seed = (await newUpdateKeyPair()).seed;
    for (final bad in [
      ['--app', 'App', '--version', '1.2.0'],
      ['--app', 'app\n# app: x', '--version', '1.2.0'],
      ['--app', 'app', '--version', '1.2.0 extra'],
      ['--version', '1.2.0'],
      ['--app', 'app'],
    ]) {
      expect((await run(['--sign', sums.path, ...bad], {key: seed})).code, 64, reason: '$bad');
    }
    expect(File('${sums.path}.sig').existsSync(), isFalse);
  });

  test('signing refuses an empty or malformed secret and never prints it', () async {
    final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync(lines);
    final args = ['--sign', sums.path, '--app', 'app', '--version', '1.2.0'];
    final empty = await run(args, {key: '  '});
    expect(empty.code, 1);
    expect(empty.err, contains('$key is empty'));
    expect((await run(args)).code, 1);
    // Valid base64 but 33 bytes, not a 32-byte seed; built here so no
    // key-like literal sits in the repository.
    final secret = base64.encode(List.filled(33, 7));
    final bad = await run(args, {key: secret});
    expect(bad.code, 1);
    expect('${bad.out}${bad.err}', isNot(contains(secret)));
    final notBase64 = await run(args, {key: 'not*base64*secret'});
    expect('${notBase64.out}${notBase64.err}', isNot(contains('not*base64*secret')));
    expect(File('${sums.path}.sig').existsSync(), isFalse);
    expect(sums.readAsStringSync(), lines);
  });

  test('generate never overwrites a key file, nor writes inside a git working tree', () async {
    final seed = File(path('seed.txt'))..writeAsStringSync('keep me\n');
    expect((await run(['--generate', seed.path])).code, 1);
    expect(seed.readAsStringSync(), 'keep me\n');

    final repo = Directory(path('repo'))..createSync();
    Directory('${repo.path}/.git').createSync();
    final inside = '${repo.path}${Platform.pathSeparator}keys${Platform.pathSeparator}seed.txt';
    final r = await run(['--generate', inside]);
    expect(r.code, 1);
    expect(r.err, contains('inside a git working tree'));
    expect(File(inside).existsSync(), isFalse);
    // A worktree's .git is a file; that counts too.
    final worktree = Directory(path('wt'))..createSync();
    File('${worktree.path}/.git').writeAsStringSync('gitdir: elsewhere\n');
    expect((await run(['--generate', '${worktree.path}/seed.txt'])).code, 1);
  });

  test('no mode prints the usage', () async {
    final r = await run(const []);
    expect(r.code, 64);
    expect(r.err, contains('--generate'));
  });

  // The signer (tool/signer/lib/signer.dart) and core (update_signing.dart)
  // each write and read the signed `# app:` / `# version:` lines, because the
  // signer is built with cryptography alone. This group keeps the two from
  // drifting: both must write the same bytes and agree on every input below.
  group('signer and updater agree on the signed lines', () {
    test('both write the same lines, and the signer writes them before signing', () async {
      for (final (app, version) in [('app', '1.2.0'), ('vidya', '0.4.0-beta.1'), ('udyoga', '10.0.0+3')]) {
        expect(signer_tool.signedHeader(app, version), signedChecksumsHeader(app, version));
      }
      final seed = (await newUpdateKeyPair()).seed;
      final sums = File(path('SHA256SUMS.txt'))..writeAsStringSync(lines);
      expect((await run(['--sign', sums.path, '--app', 'app', '--version', '1.2.0'], {key: seed})).code, 0);
      expect(sums.readAsStringSync(), '${signedChecksumsHeader('app', '1.2.0')}$lines');
    });

    test('every variant is accepted or refused by both alike', () async {
      final pair = await newUpdateKeyPair();
      final header = signedChecksumsHeader('app', '1.2.0');
      final samples = <String, (String, bool)>{
        'as the signer writes it': ('$header$lines', true),
        'CRLF line endings': ('$header$lines'.replaceAll('\n', '\r\n'), true),
        'signed lines after the checksums': ('$lines$header', true),
        'no signed lines': (lines, false),
        'no version line': ('# app: app\n$lines', false),
        'no app line': ('# version: 1.2.0\n$lines', false),
        'version twice': ('$header# version: 1.2.0\n$lines', false),
        'app twice, once other': ('$header# app: other\n$lines', false),
        'another version': ('${signedChecksumsHeader('app', '1.1.0')}$lines', false),
        'a longer version': ('${signedChecksumsHeader('app', '1.2.00')}$lines', false),
        'another app': ('${signedChecksumsHeader('other', '1.2.0')}$lines', false),
        'trailing space': ('# app: app \n# version: 1.2.0 \n$lines', false),
        'extra word': ('# app: app\n# version: 1.2.0 extra\n$lines', false),
        'no space after #': ('#app: app\n#version: 1.2.0\n$lines', false),
        'indented': (' # app: app\n # version: 1.2.0\n$lines', false),
        'a tab, not a space': ('# app:\tapp\n# version:\t1.2.0\n$lines', false),
        'capitalised': ('# App: app\n# Version: 1.2.0\n$lines', false),
        'empty value': ('# app: \n# version: \n$lines', false),
      };
      for (final MapEntry(key: name, value: (text, ok)) in samples.entries) {
        final bytes = utf8.encode(text);
        final sig = await signChecksums(bytes, base64.decode(pair.seed));
        expect(signer_tool.readSignedHeader(text), readSignedChecksumsHeader(text), reason: name);
        final problem = await signedReleaseProblem(
          sums: bytes,
          signature: sig,
          keys: [pair.publicKey],
          appId: 'app',
          appName: 'App',
          version: '1.2.0',
          assetName: apk,
        );
        expect(problem == null, ok, reason: 'core: $name');
        final file = File(path('SHA256SUMS.txt'))..writeAsBytesSync(bytes);
        File('${file.path}.sig').writeAsStringSync(sig);
        final verify = await run([
          '--verify',
          file.path,
          '--app',
          'app',
          '--version',
          '1.2.0',
          '--key',
          pair.publicKey,
        ]);
        expect(verify.code == 0, ok, reason: 'signer: $name ${verify.err}');
      }
    });
  });

  group('keys file', () {
    test('the exact form is read: one or more single-quoted keys', () {
      expect(signer_tool.keysFromDart("const updateKeys = <String>['k1//still+the/key='];"), [
        'k1//still+the/key=',
      ]);
      expect(
        signer_tool.keysFromDart('''
/// Doc comments above are fine.
const updateKeys = <String>[
  'k1',
  'k2',
];
'''),
        ['k1', 'k2'],
      );
      expect(signer_tool.keysFromDart('const updateKeys = <String>[];'), isEmpty);
    });

    test('anything else fails', () {
      for (final source in [
        'const updateKeys = <String>["k1"];',
        "const updateKeys = ['k1'];",
        "final updateKeys = <String>['k1'];",
        "const myupdateKeys = <String>['k1'];",
        "const updateKeys = <String>['k1', // old\n];",
        "const updateKeys = <String>['k1' /* x */];",
        "const updateKeys = <String>['k1', other];",
        "const updateKeys = <String>['k1'",
        "// const updateKeys = <String>['old'];\nconst updateKeys = <String>['k1'];",
        "const updateKeys = <String>['k 1'];",
        'const other = 1;',
      ]) {
        expect(() => signer_tool.keysFromDart(source), throwsFormatException, reason: source);
      }
    });
  });
}
