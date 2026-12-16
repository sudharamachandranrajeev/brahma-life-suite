/// Which Brahma app is running.
///
/// The apps share one sync account and one encrypted vault (same server,
/// same password, same data key), so an account made in one app works in
/// all of them. Each app keeps its own keychain entries, database file and
/// link scheme.
class AppIdentity {
  const AppIdentity({
    required this.id,
    required this.name,
    required this.androidPackage,
    this.releases,
    this.updateKeys = const [],
  });

  /// Lower-case id: keychain prefix, database file name and link scheme.
  final String id;

  /// Display name, e.g. "Artha".
  final String name;

  /// Android application id; the links method channel lives under it.
  final String androidPackage;

  /// The GitHub repository ("owner/name") whose releases ship this app, so
  /// Sentinel can say when a newer one is out; null for no update check.
  final String? releases;

  /// Base64 raw Ed25519 public keys the publisher signs each release's
  /// SHA256SUMS.txt with (see `update_signing.dart`). With any key here the
  /// in-app updater installs nothing whose checksums are not signed by one
  /// of them for this app ([id]) and the release's version; a list, so a new
  /// key can ship before the old one retires. Each app has its own key.
  /// Empty: checksums are trusted unsigned, as before.
  final List<String> updateKeys;

  String get linkScheme => id;
  String get linkChannel => '$androidPackage/links';

  /// The method channel the Android app hands an update's APK to the
  /// system installer on (see [AppUpdater]).
  String get updateChannel => '$androidPackage/update';
}

/// Whether [scheme] can be a Brahma app's link scheme. Setup and pairing
/// links are about the shared account, so each app accepts every app's
/// links. Apps join the suite over time, so this is a rule (a plain
/// lower-case id that is not a web scheme) rather than a list that every
/// installed app would need rebuilding to extend.
bool isBrahmaScheme(String scheme) =>
    RegExp(r'^[a-z][a-z0-9]*$').hasMatch(scheme) && !_otherSchemes.contains(scheme);

const _otherSchemes = {'http', 'https', 'file', 'mailto', 'tel', 'sms', 'data', 'content', 'intent'};
