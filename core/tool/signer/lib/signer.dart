/// Signs a release's SHA256SUMS.txt for the apps' in-app updaters.
///
/// A standalone package that depends on `cryptography` only, so release CI
/// compiles it (`dart compile exe`) before the signing secret exists in any
/// step, and no other package's code ever runs next to the secret.
///
/// Signing adds two lines to the top of SHA256SUMS.txt, `# app: <id>` and
/// `# version: <version>` (sha256sum -c skips `#` lines, even with
/// --strict), then writes SHA256SUMS.txt.sig: base64 of the 64-byte Ed25519
/// signature (RFC 8032) over the exact bytes of the whole file, and a
/// newline. brahma_core's updater checks both the signature and the lines
/// (core/lib/src/app/update_signing.dart).
library;

import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

/// The environment variable the private seed is read from. It is never
/// taken as an argument, where it would land in shell history and logs.
const signingKeyVariable = 'UPDATE_SIGNING_KEY';

const usage =
    '''
Signs a release's SHA256SUMS.txt for the in-app updater (Ed25519).

  signer --sign SHA256SUMS.txt --app <id> --version <version>
      Adds "# app: <id>" and "# version: <version>" to the top of the file
      and writes SHA256SUMS.txt.sig. The base64 32-byte private seed is read
      from the $signingKeyVariable environment variable.
  signer --verify SHA256SUMS.txt --app <id> --version <version> --keys-from lib/app/update_keys.dart
  signer --verify SHA256SUMS.txt --app <id> --version <version> --key <base64 public key>
      Checks SHA256SUMS.txt.sig against the app's public keys and the two
      signed lines against <id> and <version>.
  signer --generate <private seed file>
      Makes a new key pair: prints the public key and writes the private
      seed to the file, which must not exist and must not be inside a git
      working tree.
''';

/// [text] as base64 holding exactly [length] bytes, otherwise null.
List<int>? decodeFixedBase64(String text, int length) {
  try {
    final bytes = base64.decode(text.trim());
    return bytes.length == length ? bytes : null;
  } on FormatException {
    return null;
  }
}

/// The lines signing adds to the top of SHA256SUMS.txt.
///
/// brahma_core's lib/src/app/update_signing.dart has its own copy of this and
/// of [readSignedHeader] (this package depends on cryptography alone); change
/// both together. The group 'signer and updater agree on the signed lines'
/// in core/test/update_signer_test.dart fails when they drift.
String signedHeader(String app, String version) => '# app: $app\n# version: $version\n';

/// The `# app:` and `# version:` values of [sums], each null unless it
/// appears exactly once.
({String? app, String? version}) readSignedHeader(String sums) {
  final found = <String, List<String>>{};
  for (final line in const LineSplitter().convert(sums)) {
    if (RegExp(r'^# (app|version): (\S+)$').firstMatch(line) case final m?) {
      (found[m[1]!] ??= []).add(m[2]!);
    }
  }
  String? one(String k) => found[k]?.length == 1 ? found[k]!.single : null;
  return (app: one('app'), version: one('version'));
}

/// The SHA256SUMS.txt.sig text for [bytes], signed with the 32-byte seed.
Future<String> signBytes(List<int> bytes, List<int> seed) async {
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  return '${base64.encode((await Ed25519().sign(bytes, keyPair: pair)).bytes)}\n';
}

/// Whether [signature] (SHA256SUMS.txt.sig's text) verifies [bytes] against
/// [key] (base64 raw 32-byte public key).
Future<bool> signedBy(List<int> bytes, String signature, String key) async {
  final sig = decodeFixedBase64(signature, 64), public = decodeFixedBase64(key, 32);
  if (sig == null || public == null) return false;
  try {
    return await Ed25519().verify(
      bytes,
      signature: Signature(sig, publicKey: SimplePublicKey(public, type: KeyPairType.ed25519)),
    );
  } on Object {
    return false;
  }
}

/// The keys in an app's lib/app/update_keys.dart. Strict: the file must hold
/// exactly one `const updateKeys = <String>[...];` whose list has only
/// single-quoted literals (base64 characters, `-` and `_`), commas and
/// white space. Anything else, a comment inside the list included, throws a
/// [FormatException], so the release fails rather than guess.
List<String> keysFromDart(String source) {
  final starts = RegExp(r'\bconst updateKeys = <String>\[').allMatches(source).toList();
  if (starts.length != 1) {
    throw const FormatException('the keys file needs exactly one `const updateKeys = <String>[...];`');
  }
  final rest = source.substring(starts.single.end);
  final end = rest.indexOf('];');
  if (end < 0) throw const FormatException('the updateKeys list does not end with `];`');
  final parts = rest.substring(0, end).split(',');
  // A trailing comma leaves an empty last part.
  if (parts.length > 1 && parts.last.trim().isEmpty) parts.removeLast();
  if (parts.length == 1 && parts.single.trim().isEmpty) return const [];
  return [
    for (final p in parts)
      if (RegExp(r"^\s*'([A-Za-z0-9+/=_-]+)'\s*$").firstMatch(p) case final m?)
        m[1]!
      else
        throw FormatException('not a single-quoted key in updateKeys: ${p.trim()}'),
  ];
}

/// Whether [path] is inside a git working tree (a `.git` in its folder or
/// any parent folder).
bool insideGitWorkTree(String path) {
  for (Directory? dir = File(path).absolute.parent; dir != null; dir = _parentOf(dir)) {
    final git = '${dir.path}${Platform.pathSeparator}.git';
    if (FileSystemEntity.typeSync(git) != FileSystemEntityType.notFound) return true;
  }
  return false;
}

Directory? _parentOf(Directory dir) => dir.parent.path == dir.path ? null : dir.parent;

/// Runs the signer with [args] and [env]; returns the exit code. Output goes
/// to [out], problems to [err]. The private seed is never written to either.
Future<int> signer(List<String> args, Map<String, String> env, StringSink out, StringSink err) async {
  String? value(String flag) {
    final i = args.indexOf(flag);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  try {
    if (value('--generate') case final path?) return await _generate(path, out, err);
    final sign = value('--sign'), verify = value('--verify');
    final app = value('--app'), version = value('--version');
    if ((sign ?? verify) != null) {
      if (app == null || !RegExp(r'^[a-z][a-z0-9]*$').hasMatch(app)) {
        err.writeln('signer: --app needs the app id (lower-case letters and digits).');
        return 64;
      }
      if (version == null || !RegExp(r'^[0-9][0-9A-Za-z.+-]*$').hasMatch(version)) {
        err.writeln('signer: --version needs the release version, e.g. 1.2.0 or 1.2.0-beta.1.');
        return 64;
      }
    }
    if (sign != null) return await _sign(sign, app!, version!, env, out, err);
    if (verify != null) {
      final keys = [
        if (value('--keys-from') case final file?) ...keysFromDart(File(file).readAsStringSync()),
        for (var i = 0; i < args.length - 1; i++)
          if (args[i] == '--key') args[i + 1],
      ];
      return await _verify(verify, app!, version!, keys, out, err);
    }
  } on FileSystemException catch (e) {
    err.writeln('signer: ${e.message}: ${e.path}');
    return 1;
  } on FormatException catch (e) {
    err.writeln('signer: ${e.message}');
    return 1;
  }
  err.write(usage);
  return 64;
}

Future<int> _sign(
  String path,
  String app,
  String version,
  Map<String, String> env,
  StringSink out,
  StringSink err,
) async {
  final secret = env[signingKeyVariable]?.trim() ?? '';
  if (secret.isEmpty) {
    err.writeln('signer: $signingKeyVariable is empty. Add the private seed as that secret.');
    return 1;
  }
  // Not echoed: a malformed value may still be most of the real key.
  final seed = decodeFixedBase64(secret, 32);
  if (seed == null) {
    err.writeln('signer: $signingKeyVariable is not a base64 32-byte Ed25519 seed.');
    return 1;
  }
  final file = File(path);
  final sums = file.readAsStringSync();
  if (RegExp(r'^# (app|version):', multiLine: true).hasMatch(sums)) {
    err.writeln('signer: $path already has signed lines; make it afresh.');
    return 1;
  }
  final signed = utf8.encode('${signedHeader(app, version)}$sums');
  file.writeAsBytesSync(signed, flush: true);
  final sig = File('$path.sig');
  sig.writeAsStringSync(await signBytes(signed, seed), flush: true);
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  out.writeln('Signed $path for $app $version into ${sig.path}');
  out.writeln('Public key: ${base64.encode((await pair.extractPublicKey()).bytes)}');
  return 0;
}

Future<int> _verify(
  String path,
  String app,
  String version,
  List<String> keys,
  StringSink out,
  StringSink err,
) async {
  if (keys.isEmpty) {
    err.writeln('signer: no public key given (--keys-from or --key).');
    return 1;
  }
  final bad = [
    for (final k in keys)
      if (decodeFixedBase64(k, 32) == null) k,
  ];
  if (bad.isNotEmpty) {
    err.writeln('signer: not an Ed25519 public key (still the placeholder?): ${bad.join(', ')}');
    return 1;
  }
  final sig = File('$path.sig');
  if (!sig.existsSync()) {
    err.writeln('signer: ${sig.path} is missing.');
    return 1;
  }
  final bytes = File(path).readAsBytesSync();
  final signature = sig.readAsStringSync();
  String? by;
  for (final key in keys) {
    if (await signedBy(bytes, signature, key)) {
      by = key;
      break;
    }
  }
  if (by == null) {
    err.writeln('signer: ${sig.path} does not verify against ${keys.join(', ')}');
    return 1;
  }
  final header = readSignedHeader(utf8.decode(bytes, allowMalformed: true));
  if (header.app != app || header.version != version) {
    err.writeln(
      'signer: $path is signed for app ${header.app ?? '?'} ${header.version ?? '?'}, '
      'not $app $version.',
    );
    return 1;
  }
  out.writeln('OK: $path is signed for $app $version by $by');
  return 0;
}

Future<int> _generate(String path, StringSink out, StringSink err) async {
  final file = File(path);
  if (file.existsSync()) {
    err.writeln('signer: $path exists; not overwriting a key.');
    return 1;
  }
  if (insideGitWorkTree(path)) {
    err.writeln('signer: $path is inside a git working tree; keep the private seed outside any repository.');
    return 1;
  }
  final pair = await Ed25519().newKeyPair();
  final seed = base64.encode(await pair.extractPrivateKeyBytes());
  final public = base64.encode((await pair.extractPublicKey()).bytes);
  // Created empty and closed to its owner before the seed goes in.
  file.createSync(recursive: true, exclusive: true);
  if (!Platform.isWindows) {
    final r = Process.runSync('chmod', ['600', path]);
    if (r.exitCode != 0) {
      file.deleteSync();
      err.writeln('signer: could not make $path private: ${'${r.stderr}'.trim()}');
      return 1;
    }
  }
  file.writeAsStringSync('$seed\n', flush: true);
  out.writeln(public);
  err.writeln(
    'Private seed written to $path. Store its content as this app\'s $signingKeyVariable '
    'repository secret, keep the file offline, and put the public key above in the '
    'app\'s lib/app/update_keys.dart. Each app gets its own key pair.',
  );
  return 0;
}
