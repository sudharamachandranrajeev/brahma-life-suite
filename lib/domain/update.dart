import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'json.dart';

/// A failure updating, worded for the user.
class UpdateException implements Exception, UserFacingError {
  UpdateException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}

/// The list, not /releases/latest: that one skips pre-releases, and every
/// v0.* release is published as one.
final releasesUrl = Uri.parse(
  'https://api.github.com/repos/sudharamachandranrajeev/udyoga-career-manager/releases?per_page=20',
);
const releasesPage = 'https://github.com/sudharamachandranrajeev/udyoga-career-manager/releases';

/// The file each release publishes its checksums in (release.yml).
const checksumsName = 'SHA256SUMS.txt';

/// Android's installer is handed the APK through this (MainActivity.kt).
const _channel = MethodChannel('dev.brahma.udyoga/update');

typedef Asset = ({String name, Uri url, int size});

/// A published release.
class Release {
  const Release({required this.version, required this.notes, required this.assets});

  factory Release.fromJson(Json j) => Release(
    version: str(j['tag_name']).replaceFirst(RegExp(r'^[vV]'), ''),
    notes: str(j['body']).trim(),
    assets: {
      for (final a in objs(j['assets']))
        str(a['name']): (
          name: str(a['name']),
          url: Uri.parse(str(a['browser_download_url'])),
          size: intOf(a['size']) ?? 0,
        ),
    },
  );

  final String version;
  final String notes;
  final Map<String, Asset> assets;

  /// The file that installs on [os], when the release has one. Android
  /// releases are split per ABI: `-android.apk` is the 64-bit ARM build
  /// (most phones, and the name older Udyoga versions look for), and the
  /// other ABIs carry their name, e.g. `-android-armeabi-v7a.apk`. Releases
  /// before the split had one universal `-android.apk`, so that is the
  /// fallback for every ABI.
  Asset? installerFor(String os, {String abi = 'arm64-v8a'}) {
    final suffixes = switch (os) {
      'android' => [if (abi != 'arm64-v8a') '-android-$abi.apk', '-android.apk'],
      'windows' => ['-windows-x64-setup.exe'],
      'linux' => ['-linux-x64.tar.gz'],
      _ => const <String>[],
    };
    for (final suffix in suffixes) {
      if (assets.values.where((a) => a.name.endsWith(suffix)).firstOrNull case final a?) return a;
    }
    return null;
  }
}

/// This device's Android ABI, as Flutter's split APKs name it.
String androidAbi() => switch (Abi.current()) {
  Abi.androidArm => 'armeabi-v7a',
  Abi.androidX64 => 'x86_64',
  _ => 'arm64-v8a',
};

/// This build's full version, test suffix included ("0.12.0-beta.1"). The
/// release workflow passes it in, because the platforms' own version fields
/// take numbers only (a test build reports "0.12.0" there). Empty in local
/// builds, which use the platform's version.
const builtVersion = String.fromEnvironment('UDYOGA_VERSION');

/// "v0.10.2-beta.1" → [0, 10, 2]: the numbers before any '-' or '+'; a part
/// that is not a number counts as 0. The test suffix is [versionSuffix].
List<int> versionParts(String version) => [
  for (final p in _bare(version).split('-').first.split('.')) int.tryParse(p) ?? 0,
];

/// "0.12.0-beta.2" → "beta.2"; '' for a stable version.
String versionSuffix(String version) {
  final v = _bare(version);
  final dash = v.indexOf('-');
  return dash < 0 ? '' : v.substring(dash + 1);
}

/// Without the leading v and any "+build" part.
String _bare(String version) => version.trim().replaceFirst(RegExp(r'^[vV]'), '').split('+').first;

/// Whether [version] is a test build: its tag has a suffix, as in
/// v0.12.0-beta.1. Stable versions are plain numbers.
bool isTestBuild(String version) => versionSuffix(version).isNotEmpty;

/// Orders versions: number by number, then a test build before the release
/// it leads to (0.12.0-beta.1 < 0.12.0-beta.2 < 0.12.0), and test builds of
/// one version by their parts, numbers as numbers.
int compareVersions(String a, String b) {
  final x = versionParts(a), y = versionParts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
    if (p != q) return p.compareTo(q);
  }
  final s = versionSuffix(a), t = versionSuffix(b);
  if (s.isEmpty || t.isEmpty) return s.isEmpty == t.isEmpty ? 0 : (s.isEmpty ? 1 : -1);
  final sp = s.split('.'), tp = t.split('.');
  for (var i = 0; i < sp.length && i < tp.length; i++) {
    final m = int.tryParse(sp[i]), n = int.tryParse(tp[i]);
    final c = m != null && n != null
        ? m.compareTo(n)
        : m != null
        ? -1
        : n != null
        ? 1
        : sp[i].compareTo(tp[i]);
    if (c != 0) return c;
  }
  return sp.length.compareTo(tp.length);
}

/// Whether [candidate] is newer than [current] (see [compareVersions]).
bool isNewer(String candidate, String current) => compareVersions(candidate, current) > 0;

/// Which releases this device takes: stable ones only (the default), or
/// test builds too.
enum UpdateChannel {
  stable,
  test;

  static UpdateChannel of(String? name) => name == test.name ? test : stable;
}

/// "0.12.0-beta.1, test build" or "0.11.0, stable".
String versionLabel(String version) => '$version, ${isTestBuild(version) ? 'test build' : 'stable'}';

/// The newest release in GitHub's list that [channel] takes: the stable
/// channel skips test builds (tags with a suffix), the test channel takes
/// the newest of all. Drafts never count. GitHub's own pre-release mark is
/// not used: every v0.* release carries it.
Release? newestRelease(Object? list, {UpdateChannel channel = UpdateChannel.test}) {
  Release? best;
  for (final j in list is List ? list : const []) {
    if (obj(j)['draft'] == true) continue;
    final r = Release.fromJson(obj(j));
    if (r.version.isEmpty || (channel == UpdateChannel.stable && isTestBuild(r.version))) continue;
    if (best == null || isNewer(r.version, best.version)) best = r;
  }
  return best;
}

/// SHA256SUMS.txt as file name → checksum (`sum  name` or `sum *name` lines).
Map<String, String> parseChecksums(String text) => {
  for (final line in const LineSplitter().convert(text))
    if (RegExp(r'^([0-9a-fA-F]{64})\s+\*?(\S.*)$').firstMatch(line.trim()) case final m?)
      m[2]!: m[1]!.toLowerCase(),
};

/// Finds, downloads, checks and installs a newer Udyoga from the GitHub
/// releases the release workflow publishes. Nothing is installed unless it
/// matches the release's SHA256SUMS.txt.
class Updater {
  Updater(this._http, {required this.current, required this.os, required this.dir, String? abi})
    : abi = abi ?? androidAbi();

  final http.Client _http;

  /// This build's version.
  final String current;

  /// android, windows or linux.
  final String os;

  /// Where downloads go.
  final Directory dir;

  /// The Android ABI whose APK to fetch (see [Release.installerFor]).
  final String abi;

  static const _agent = {'user-agent': 'Udyoga'};

  /// The newest release [channel] takes when it is newer than this build and
  /// has a file for this device, otherwise null.
  Future<Release?> check({UpdateChannel channel = UpdateChannel.stable}) async {
    final r = newestRelease(await _releases(), channel: channel);
    return r != null && isNewer(r.version, current) && r.installerFor(os, abi: abi) != null ? r : null;
  }

  /// The newest stable release with a file for this device, even when it is
  /// older than this build: the way back from a test build. Null when
  /// there is none.
  Future<Release?> newestStable() async {
    final r = newestRelease(await _releases(), channel: UpdateChannel.stable);
    return r != null && r.installerFor(os, abi: abi) != null ? r : null;
  }

  /// GitHub's list of releases, decoded.
  Future<Object?> _releases() async {
    final http.Response response;
    try {
      response = await _http
          .get(releasesUrl, headers: {..._agent, 'accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw UpdateException('GitHub did not answer in time.');
    } on SocketException {
      throw UpdateException('No connection to GitHub. Check the internet connection.');
    } on http.ClientException catch (e) {
      throw UpdateException('No connection to GitHub: ${e.message}');
    }
    if (response.statusCode != 200) {
      throw UpdateException('GitHub answered with error ${response.statusCode}.');
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// Downloads this device's file of [release] and checks it against the
  /// published checksum. [onProgress] hears 0 to 1.
  Future<File> download(Release release, {void Function(double done)? onProgress}) async {
    final asset = release.installerFor(os, abi: abi);
    final sums = release.assets[checksumsName];
    if (asset == null) throw UpdateException('Udyoga ${release.version} has no file for this device.');
    if (sums == null) {
      throw UpdateException(
        'Udyoga ${release.version} publishes no checksums, so it is not installed from here.',
      );
    }
    final expected = parseChecksums(utf8.decode(await _get(sums.url)))[asset.name];
    if (expected == null) throw UpdateException('${asset.name} is missing from the release checksums.');

    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}${asset.name}');
    final part = File('${file.path}.part');
    final response = await _send(asset.url);
    final total = response.contentLength ?? asset.size;
    final sink = part.openWrite();
    var got = 0;
    try {
      await for (final bytes in response.stream.timeout(const Duration(seconds: 60))) {
        sink.add(bytes);
        got += bytes.length;
        if (total > 0) onProgress?.call((got / total).clamp(0, 1));
      }
      await sink.close();
    } on Object catch (e) {
      await sink.close().catchError((_) {});
      await part.delete().catchError((_) => part);
      if (e is TimeoutException || e is SocketException || e is http.ClientException) {
        throw UpdateException('The download stopped. Try again.');
      }
      rethrow;
    }
    // Hashed as it is read, so a large file is never held in memory.
    final actual = (await sha256.bind(part.openRead()).first).toString();
    if (actual != expected) {
      await part.delete();
      throw UpdateException('The download did not match its checksum, so it was not installed.');
    }
    return part.rename(file.path);
  }

  /// Installs a checked [file]. Android opens its installer, Windows runs the
  /// setup (which closes this copy), and Linux runs the tarball's install.sh
  /// (which swaps the new version in for the next start). Returns what to
  /// tell the user.
  Future<String> install(File file) async {
    switch (os) {
      case 'android':
        await _channel.invokeMethod<bool>('installApk', {'path': file.path});
        return 'Confirm the update in Android\'s installer.';
      case 'windows':
        // The setup wizard closes this copy and offers to start the new one.
        await Process.start(file.path, ['/CURRENTUSER', '/NORESTART'], mode: ProcessStartMode.detached);
        exit(0);
      case 'linux':
        final into = Directory('${dir.path}/unpacked');
        if (await into.exists()) await into.delete(recursive: true);
        await into.create(recursive: true);
        await _run('tar', ['xzf', file.path, '-C', into.path]);
        final unpacked = into.listSync().whereType<Directory>().firstOrNull;
        if (unpacked == null) throw UpdateException('The download held no Udyoga folder.');
        await _run('${unpacked.path}/install.sh', const []);
        await into.delete(recursive: true);
        return 'Installed. Restart Udyoga to use the new version.';
    }
    throw UpdateException('Udyoga cannot update itself on $os.');
  }

  /// Starts the installed Linux copy and closes this one.
  static Future<Never> restartLinux() async {
    final home = Platform.environment['HOME'] ?? '';
    await Process.start('$home/.local/lib/udyoga/udyoga', const [], mode: ProcessStartMode.detached);
    exit(0);
  }

  Future<void> _run(String exe, List<String> args) async {
    final r = await Process.run(exe, args);
    if (r.exitCode != 0) {
      throw UpdateException('Installing failed: ${'${r.stderr}'.trim().split('\n').last}');
    }
  }

  Future<List<int>> _get(Uri url) async {
    final r = await _send(url);
    return r.stream.toBytes().timeout(const Duration(seconds: 30));
  }

  Future<http.StreamedResponse> _send(Uri url) async {
    try {
      final r = await _http
          .send(http.Request('GET', url)..headers.addAll(_agent))
          .timeout(const Duration(seconds: 30));
      if (r.statusCode != 200) {
        r.stream.listen(null).cancel().ignore();
        throw UpdateException('The download answered with error ${r.statusCode}.');
      }
      return r;
    } on TimeoutException {
      throw UpdateException('The download did not start in time.');
    } on SocketException {
      throw UpdateException('No connection to GitHub. Check the internet connection.');
    } on http.ClientException catch (e) {
      throw UpdateException('No connection to GitHub: ${e.message}');
    }
  }
}
