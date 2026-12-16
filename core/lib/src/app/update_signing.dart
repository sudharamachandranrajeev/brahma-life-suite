/// Signed update checksums. Each release of an app publishes SHA256SUMS.txt
/// and, next to it, [checksumsSignatureName]: the raw 64-byte Ed25519
/// signature over the exact bytes of SHA256SUMS.txt, base64-encoded (one
/// line). SHA256SUMS.txt starts with two signed lines, `# app: <id>` and
/// `# version: <version>` (sha256sum -c skips `#` lines), so a signed file
/// from one release or app cannot be replayed under another.
///
/// The app's updater trusts the checksums only when the signature verifies
/// against one of the public keys built into the app
/// (`AppIdentity.updateKeys`) and the signed lines name this app and the
/// release being installed (see [signedReleaseProblem]). The release
/// workflow signs with core/tool/signer, a standalone package.
///
/// Pure Dart (no Flutter).
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// The file a release signs its SHA256SUMS.txt in.
const checksumsSignatureName = 'SHA256SUMS.txt.sig';

/// What the updater says when a release's checksums are not signed by any
/// of the app's update keys (or the signature is missing or unreadable).
String unsignedUpdateMessage(String appName) =>
    'This update is not signed by $appName\'s publisher, so it was not installed.';

/// What the updater says when the signed checksums are for another app or
/// version than the release offered, or the file's name does not match it.
String mismatchedUpdateMessage(String appName, String version) =>
    'This update\'s signed details do not match $appName $version, so it was not installed.';

/// [text] as base64 holding exactly [length] bytes, otherwise null.
List<int>? decodeFixedBase64(String text, int length) {
  try {
    final bytes = base64.decode(text.trim());
    return bytes.length == length ? bytes : null;
  } on FormatException {
    return null;
  }
}

/// Whether [signature] (the text of SHA256SUMS.txt.sig) is a valid Ed25519
/// signature over exactly [checksums] by any of [keys] (base64 raw 32-byte
/// public keys). Keys that are not readable, such as a placeholder, never
/// match. An empty [keys] never matches either: callers decide what an app
/// without keys does.
Future<bool> checksumsSignedBy(List<int> checksums, String signature, List<String> keys) async {
  final sig = decodeFixedBase64(signature, 64);
  if (sig == null) return false;
  for (final key in keys) {
    final public = decodeFixedBase64(key, 32);
    if (public == null) continue;
    try {
      final ok = await Ed25519().verify(
        checksums,
        signature: Signature(sig, publicKey: SimplePublicKey(public, type: KeyPairType.ed25519)),
      );
      if (ok) return true;
    } on Object {
      // A key the library cannot use is a key that does not match.
    }
  }
  return false;
}

/// The lines the signer adds to the top of SHA256SUMS.txt.
///
/// The release signer (tool/signer/lib/signer.dart) has its own copy of this
/// and of [readSignedChecksumsHeader]; change both together. The group
/// 'signer and updater agree on the signed lines' in
/// test/update_signer_test.dart fails when they drift.
String signedChecksumsHeader(String appId, String version) => '# app: $appId\n# version: $version\n';

/// The `# app:` and `# version:` values of SHA256SUMS.txt's text, each null
/// unless its line appears exactly once.
({String? app, String? version}) readSignedChecksumsHeader(String sums) {
  final found = <String, List<String>>{};
  for (final line in const LineSplitter().convert(sums)) {
    if (RegExp(r'^# (app|version): (\S+)$').firstMatch(line) case final m?) {
      (found[m[1]!] ??= []).add(m[2]!);
    }
  }
  String? one(String k) => found[k]?.length == 1 ? found[k]!.single : null;
  return (app: one('app'), version: one('version'));
}

/// Why the update must be refused, or null when it may go ahead: [sums] (the
/// exact bytes of SHA256SUMS.txt) must carry a valid [signature] by one of
/// [keys], its signed lines must name [appId] and [version] (the release
/// offered), and the installer's [assetName] must hold `-<version>-`.
/// Callers skip this for an app without keys.
Future<String?> signedReleaseProblem({
  required List<int> sums,
  required String? signature,
  required List<String> keys,
  required String appId,
  required String appName,
  required String version,
  required String assetName,
}) async {
  if (signature == null || !await checksumsSignedBy(sums, signature, keys)) {
    return unsignedUpdateMessage(appName);
  }
  final signed = readSignedChecksumsHeader(utf8.decode(sums, allowMalformed: true));
  if (signed.app != appId || signed.version != version || !assetName.contains('-$version-')) {
    return mismatchedUpdateMessage(appName, version);
  }
  return null;
}

/// The SHA256SUMS.txt.sig text for [checksums], signed with the 32-byte
/// Ed25519 private [seed]: base64 of the 64-byte signature and a newline.
/// For tests; releases are signed by core/tool/signer.
Future<String> signChecksums(List<int> checksums, List<int> seed) async {
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  final sig = await Ed25519().sign(checksums, keyPair: pair);
  return '${base64.encode(sig.bytes)}\n';
}

/// A new random key pair as (base64 private seed, base64 public key). For
/// tests; real keys come from core/tool/signer's --generate.
Future<({String seed, String publicKey})> newUpdateKeyPair() async {
  final pair = await Ed25519().newKeyPair();
  return (
    seed: base64.encode(await pair.extractPrivateKeyBytes()),
    publicKey: base64.encode((await pair.extractPublicKey()).bytes),
  );
}
