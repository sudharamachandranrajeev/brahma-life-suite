/// The release signing tool behind `dart run brahma_core:sign_checksums`
/// (bin/sign_checksums.dart). Pure Dart, so CI runs it without Flutter's
/// engine. See [signTool] for its modes.
library;

import 'dart:io';

import 'update_signing.dart';

/// The environment variable the private seed is read from. It is never
/// taken as an argument, where it would land in shell history and logs.
const signingKeyVariable = 'UPDATE_SIGNING_KEY';

const _usage =
    '''
Signs a release's SHA256SUMS.txt for the in-app updater (Ed25519).

  sign_checksums --sign SHA256SUMS.txt
      Writes SHA256SUMS.txt.sig. The base64 private seed is read from the
      $signingKeyVariable environment variable.
  sign_checksums --verify SHA256SUMS.txt --keys-from lib/app/update_keys.dart
  sign_checksums --verify SHA256SUMS.txt --key <base64 public key>
      Checks SHA256SUMS.txt.sig against the app's public keys (the
      updateKeys list in that Dart file) or the given key.
  sign_checksums --generate <private seed file>
      Makes a new key pair: prints the public key and writes the private
      seed to the file, which must not exist yet.
''';

/// Runs the tool with [args] and [env]; returns the exit code. Output goes to
/// [out], problems to [err]. The private seed is never written to either.
Future<int> signTool(List<String> args, Map<String, String> env, StringSink out, StringSink err) async {
  String? value(String flag) {
    final i = args.indexOf(flag);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  try {
    if (value('--sign') case final path?) return await _sign(path, env, out, err);
    if (value('--verify') case final path?) {
      final keys = [
        if (value('--keys-from') case final file?) ...keysFromDart(File(file).readAsStringSync()),
        for (var i = 0; i < args.length - 1; i++)
          if (args[i] == '--key') args[i + 1],
      ];
      return await _verify(path, keys, out, err);
    }
    if (value('--generate') case final path?) return await _generate(path, out, err);
  } on FileSystemException catch (e) {
    err.writeln('sign_checksums: ${e.message}: ${e.path}');
    return 1;
  } on FormatException catch (e) {
    err.writeln('sign_checksums: ${e.message}');
    return 1;
  }
  err.write(_usage);
  return 64;
}

Future<int> _sign(String path, Map<String, String> env, StringSink out, StringSink err) async {
  final secret = env[signingKeyVariable]?.trim() ?? '';
  if (secret.isEmpty) {
    err.writeln('sign_checksums: $signingKeyVariable is empty. Add the private seed as that secret.');
    return 1;
  }
  // Not echoed: a malformed value may still be most of the real key.
  final seed = decodeFixedBase64(secret, 32);
  if (seed == null) {
    err.writeln('sign_checksums: $signingKeyVariable is not a base64 32-byte Ed25519 seed.');
    return 1;
  }
  final sums = File(path).readAsBytesSync();
  final sig = File('$path.sig');
  await sig.writeAsString(await signChecksums(sums, seed), flush: true);
  out.writeln('Signed $path (${sums.length} bytes) into ${sig.path}');
  out.writeln('Public key: ${await publicKeyOf(seed)}');
  return 0;
}

Future<int> _verify(String path, List<String> keys, StringSink out, StringSink err) async {
  if (keys.isEmpty) {
    err.writeln('sign_checksums: no public key given (--keys-from or --key).');
    return 1;
  }
  final bad = [
    for (final k in keys)
      if (decodeFixedBase64(k, 32) == null) k,
  ];
  if (bad.isNotEmpty) {
    err.writeln('sign_checksums: not an Ed25519 public key (still the placeholder?): ${bad.join(', ')}');
    return 1;
  }
  final sums = File(path).readAsBytesSync();
  final sig = File('$path.sig');
  if (!sig.existsSync()) {
    err.writeln('sign_checksums: ${sig.path} is missing.');
    return 1;
  }
  for (final key in keys) {
    if (await checksumsSignedBy(sums, sig.readAsStringSync(), [key])) {
      out.writeln('OK: ${sig.path} is a valid signature of $path by $key');
      return 0;
    }
  }
  err.writeln('sign_checksums: ${sig.path} does not verify against ${keys.join(', ')}');
  return 1;
}

Future<int> _generate(String path, StringSink out, StringSink err) async {
  final file = File(path);
  if (file.existsSync()) {
    err.writeln('sign_checksums: $path exists; not overwriting a key.');
    return 1;
  }
  final pair = await newUpdateKeyPair();
  // Created empty and closed to its owner before the seed goes in.
  file.createSync(recursive: true, exclusive: true);
  if (!Platform.isWindows) {
    final r = Process.runSync('chmod', ['600', path]);
    if (r.exitCode != 0) {
      file.deleteSync();
      err.writeln('sign_checksums: could not make $path private: ${'${r.stderr}'.trim()}');
      return 1;
    }
  }
  file.writeAsStringSync('${pair.seed}\n', flush: true);
  out.writeln(pair.publicKey);
  err.writeln(
    'Private seed written to $path. Store its content as the $signingKeyVariable secret, '
    'keep the file offline, and put the public key above in lib/app/update_keys.dart.',
  );
  return 0;
}

/// The string literals in the `updateKeys = [...]` list of a Dart source
/// file (an app's lib/app/update_keys.dart), comments ignored. Throws a
/// [FormatException] when the file has no such list.
List<String> keysFromDart(String source) {
  final code = _withoutComments(source);
  final list = RegExp(r'updateKeys\s*=\s*(?:<String>\s*)?\[([^\]]*)\]').firstMatch(code);
  if (list == null) throw const FormatException('no `updateKeys = [...]` list in the keys file');
  return [for (final m in RegExp(r'''(['"])([^'"\n]*)\1''').allMatches(list[1]!)) m[2]!];
}

/// [source] with `//` and `/* */` comments removed; string literals kept
/// whole, so a key holding "//" (base64 can) is not cut.
String _withoutComments(String source) {
  final b = StringBuffer();
  String? quote;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (quote != null) {
      b.write(c);
      if (c == quote) quote = null;
    } else if (c == "'" || c == '"') {
      quote = c;
      b.write(c);
    } else if (source.startsWith('//', i)) {
      final end = source.indexOf('\n', i);
      if (end < 0) break;
      i = end - 1;
    } else if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      if (end < 0) break;
      i = end + 1;
    } else {
      b.write(c);
    }
  }
  return b.toString();
}

/// For bin/sign_checksums.dart.
Future<Never> runSignTool(List<String> args) async {
  final code = await signTool(args, Platform.environment, stdout, stderr);
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
