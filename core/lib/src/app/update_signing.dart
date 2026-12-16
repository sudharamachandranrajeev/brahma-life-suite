/// Signed update checksums. Each release of an app publishes SHA256SUMS.txt
/// and, next to it, [checksumsSignatureName]: the raw 64-byte Ed25519
/// signature over the exact bytes of SHA256SUMS.txt, base64-encoded (one
/// line). The app's updater trusts the checksums only when the signature
/// verifies against one of the public keys built into the app
/// (`AppIdentity.updateKeys`), so a file swapped on the release page cannot
/// be installed.
///
/// Pure Dart (no Flutter), so `bin/sign_checksums.dart` can use it in CI.
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// The file a release signs its SHA256SUMS.txt in.
const checksumsSignatureName = 'SHA256SUMS.txt.sig';

/// What the updater says when a release's checksums are not signed by any
/// of the app's update keys (or the signature is missing or unreadable).
String unsignedUpdateMessage(String appName) =>
    'This update is not signed by $appName\'s publisher, so it was not installed.';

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

/// The SHA256SUMS.txt.sig text for [checksums], signed with the 32-byte
/// Ed25519 private [seed]: base64 of the 64-byte signature and a newline.
Future<String> signChecksums(List<int> checksums, List<int> seed) async {
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  final sig = await Ed25519().sign(checksums, keyPair: pair);
  return '${base64.encode(sig.bytes)}\n';
}

/// The base64 public key that belongs to the 32-byte private [seed].
Future<String> publicKeyOf(List<int> seed) async {
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  return base64.encode((await pair.extractPublicKey()).bytes);
}

/// A new random key pair as (base64 private seed, base64 public key).
Future<({String seed, String publicKey})> newUpdateKeyPair() async {
  final pair = await Ed25519().newKeyPair();
  return (
    seed: base64.encode(await pair.extractPrivateKeyBytes()),
    publicKey: base64.encode((await pair.extractPublicKey()).bytes),
  );
}
