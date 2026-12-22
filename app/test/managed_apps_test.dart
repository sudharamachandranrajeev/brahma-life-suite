import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:brahma/app/app_prefs.dart';
import 'package:brahma/app/apps.dart';
import 'package:brahma/app/linked_releases.dart';
import 'package:brahma/app/managed_apps.dart';
import 'package:brahma/app/mantri.dart';
import 'package:brahma/app/providers.dart';
import 'package:brahma/app/session.dart';
import 'package:brahma/ui/manage_apps_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' show Ed25519;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _StubSync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

class _StubAppPrefs extends AppPrefsNotifier {
  @override
  Future<AppPrefs> build() async => const AppPrefs();
}

class _StubManagedApps extends ManagedAppsNotifier {
  _StubManagedApps(this.initial);
  final ManagedAppsState initial;

  @override
  ManagedAppsState build() => initial;
}

class _FakeSuiteSession implements SuiteSession {
  @override
  List<SuiteApp> get apps => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<int> _makeZip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final e in files.entries) {
    archive.addFile(ArchiveFile(e.key, e.value.length, e.value));
  }
  return ZipEncoder().encode(archive);
}

void main() {
  test('suiteAppVersions matches every built-in apps/*/pubspec.yaml version', () {
    for (final entry in suiteAppVersions.entries) {
      final pubspec = File('../apps/${entry.key}/pubspec.yaml');
      expect(pubspec.existsSync(), isTrue, reason: 'Missing ${pubspec.path}');
      final m = RegExp(r'^version:\s*([^\s+]+)', multiLine: true).firstMatch(pubspec.readAsStringSync());
      expect(m, isNotNull, reason: 'No version line in ${pubspec.path}');
      expect(entry.value, m![1], reason: 'Version mismatch for ${entry.key}');
    }
  });

  test('isNewerReleaseVersion compares semver and pre-releases accurately', () {
    expect(isNewerReleaseVersion('v0.12.0', '0.11.0'), isTrue);
    expect(isNewerReleaseVersion('0.1.0', '0.1.0-alpha.6'), isTrue);
    expect(isNewerReleaseVersion('0.1.0-alpha.6', '0.1.0'), isFalse);
    expect(isNewerReleaseVersion('0.11.0', 'v0.11.0'), isFalse);
    expect(isNewerReleaseVersion('0.10.0', '0.11.0'), isFalse);
  });

  test('pickCompanionAsset prefers portable zip on Windows, AppImage on Linux, non-TV APK on Android', () {
    final assets = [
      (
        name: 'Paattu-1.1.0-android-tv.apk',
        url: Uri.parse('https://github.com/o/paattu/releases/download/v1.1.0/Paattu-1.1.0-android-tv.apk'),
        size: 100,
      ),
      (
        name: 'Paattu-1.1.0-android.apk',
        url: Uri.parse('https://github.com/o/paattu/releases/download/v1.1.0/Paattu-1.1.0-android.apk'),
        size: 100,
      ),
      (
        name: 'Paattu-1.1.0-linux-x64.tar.gz',
        url: Uri.parse('https://github.com/o/paattu/releases/download/v1.1.0/Paattu-1.1.0-linux-x64.tar.gz'),
        size: 100,
      ),
      (
        name: 'Paattu-1.1.0-linux-x86_64.AppImage',
        url: Uri.parse(
          'https://github.com/o/paattu/releases/download/v1.1.0/Paattu-1.1.0-linux-x86_64.AppImage',
        ),
        size: 100,
      ),
      (
        name: 'Paattu-1.1.0-windows-x64-setup.exe',
        url: Uri.parse(
          'https://github.com/o/paattu/releases/download/v1.1.0/Paattu-1.1.0-windows-x64-setup.exe',
        ),
        size: 100,
      ),
      (
        name: 'Paattu-1.1.0-windows-x64-portable.zip',
        url: Uri.parse(
          'https://github.com/o/paattu/releases/download/v1.1.0/Paattu-1.1.0-windows-x64-portable.zip',
        ),
        size: 100,
      ),
      (
        name: 'SHA256SUMS.txt',
        url: Uri.parse('https://github.com/o/paattu/releases/download/v1.1.0/SHA256SUMS.txt'),
        size: 100,
      ),
    ];

    final win = pickCompanionAsset(assets, 'windows');
    expect(win?.name, 'Paattu-1.1.0-windows-x64-portable.zip');
    expect(win?.kind, CompanionAssetKind.portableZip);

    final linux = pickCompanionAsset(assets, 'linux');
    expect(linux?.name, 'Paattu-1.1.0-linux-x86_64.AppImage');
    expect(linux?.kind, CompanionAssetKind.appImage);

    final android = pickCompanionAsset(assets, 'android');
    expect(android?.name, 'Paattu-1.1.0-android.apk');
    expect(android?.kind, CompanionAssetKind.androidApk);

    // macOS archives must not be picked on Windows or Linux.
    final macOnly = [
      (
        name: 'App-1.0.0-macos-arm64.zip',
        url: Uri.parse('https://github.com/o/a/releases/download/v1.0.0/App-1.0.0-macos-arm64.zip'),
        size: 100,
      ),
      (
        name: 'App-1.0.0-darwin.tar.gz',
        url: Uri.parse('https://github.com/o/a/releases/download/v1.0.0/App-1.0.0-darwin.tar.gz'),
        size: 100,
      ),
    ];
    expect(pickCompanionAsset(macOnly, 'windows'), isNull);
    expect(pickCompanionAsset(macOnly, 'linux'), isNull);

    expect(findChecksumsAssetUrl(assets)?.path, endsWith('/SHA256SUMS.txt'));
  });

  test(
    'isAllowedReleaseAssetUrl and isAllowedDownloadRedirectHost reject traversal, ports, and untrusted hosts',
    () {
      expect(
        isAllowedReleaseAssetUrl(
          Uri.parse('https://github.com/o/app/releases/download/v1.0.0/app.zip'),
          'o/app',
        ),
        isTrue,
      );
      expect(
        isAllowedReleaseAssetUrl(
          Uri.parse('https://github.com/o/app/releases/../../evil/repo/releases/download/v1/a.zip'),
          'o/app',
        ),
        isFalse,
      );
      expect(
        isAllowedReleaseAssetUrl(
          Uri.parse('https://github.com:8443/o/app/releases/download/v1.0.0/app.zip'),
          'o/app',
        ),
        isFalse,
      );
      expect(
        isAllowedReleaseAssetUrl(
          Uri.parse('https://user@github.com/o/app/releases/download/v1.0.0/app.zip'),
          'o/app',
        ),
        isFalse,
      );
      expect(
        isAllowedDownloadRedirectHost(Uri.parse('https://objects.githubusercontent.com/file.zip')),
        isTrue,
      );
      expect(
        isAllowedDownloadRedirectHost(Uri.parse('http://objects.githubusercontent.com/file.zip')),
        isFalse,
      );
      expect(isAllowedDownloadRedirectHost(Uri.parse('https://evil.example.com/file.zip')), isFalse);
    },
  );

  test('sanitizeArchiveEntryPath rejects Zip Slip, absolute paths, drives, and reserved names', () {
    expect(sanitizeArchiveEntryPath('vastra/vastra.exe'), 'vastra/vastra.exe');
    expect(sanitizeArchiveEntryPath('../evil.exe'), isNull);
    expect(sanitizeArchiveEntryPath('a/../../evil.exe'), isNull);
    expect(sanitizeArchiveEntryPath('/etc/passwd'), isNull);
    expect(sanitizeArchiveEntryPath(r'C:\Windows\evil.exe'), isNull);
    expect(sanitizeArchiveEntryPath('CON.txt'), isNull);
    expect(sanitizeArchiveEntryPath('dir/nul.exe'), isNull);
  });

  group('install, verify, update, and uninstall lifecycle', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('brahma_managed_apps_');
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test(
      'installOrUpdateCompanionApp verifies SHA-256, extracts safely, updates, and rejects bad checksum',
      () async {
        final app = linkedApps.firstWhere((a) => a.id == 'vastra');
        final zipV1 = _makeZip({
          'vastra/vastra.exe': [1, 2, 3, 4],
          'vastra/unins000.exe': [9, 9],
        });
        final zipV2 = _makeZip({
          'vastra/vastra.exe': [5, 6, 7, 8],
        });
        final sumV1 = sha256.convert(zipV1).toString();
        final sumV2 = sha256.convert(zipV2).toString();

        final urlV1 = Uri.parse(
          'https://github.com/${app.repo}/releases/download/v0.10.0/Vastra-0.10.0-windows-x64-portable.zip',
        );
        final sumsUrlV1 = Uri.parse(
          'https://github.com/${app.repo}/releases/download/v0.10.0/SHA256SUMS.txt',
        );
        final urlV2 = Uri.parse(
          'https://github.com/${app.repo}/releases/download/v0.11.0/Vastra-0.11.0-windows-x64-portable.zip',
        );
        final sumsUrlV2 = Uri.parse(
          'https://github.com/${app.repo}/releases/download/v0.11.0/SHA256SUMS.txt',
        );

        final client = MockClient((req) async {
          if (req.url == urlV1) return http.Response.bytes(zipV1, 200);
          if (req.url == sumsUrlV1) {
            return http.Response('$sumV1  Vastra-0.10.0-windows-x64-portable.zip\n', 200);
          }
          if (req.url == urlV2) return http.Response.bytes(zipV2, 200);
          if (req.url == sumsUrlV2) {
            return http.Response('$sumV2  Vastra-0.11.0-windows-x64-portable.zip\n', 200);
          }
          return http.Response('not found', 404);
        });

        final r1 = await installOrUpdateCompanionApp(
          app: app,
          release: LinkedReleaseInfo(
            repo: app.repo!,
            tag: 'v0.10.0',
            version: '0.10.0',
            asset: LinkedReleaseAsset(
              name: 'Vastra-0.10.0-windows-x64-portable.zip',
              url: urlV1,
              size: zipV1.length,
              kind: CompanionAssetKind.portableZip,
            ),
            checksumsUrl: sumsUrlV1,
          ),
          dataDir: tempDir,
          client: client,
          os: 'windows',
        );
        expect(r1.version, '0.10.0');
        expect(r1.executableRelativePath, 'vastra/vastra.exe');

        // Launch verifies executable path safely.
        String? launchedPath;
        await launchManagedApp(r1, tempDir, startProcess: (exe, _) async => launchedPath = exe);
        expect(launchedPath, endsWith('vastra.exe'));

        // Update to v0.11.0 replaces files atomically.
        final r2 = await installOrUpdateCompanionApp(
          app: app,
          release: LinkedReleaseInfo(
            repo: app.repo!,
            tag: 'v0.11.0',
            version: '0.11.0',
            asset: LinkedReleaseAsset(
              name: 'Vastra-0.11.0-windows-x64-portable.zip',
              url: urlV2,
              size: zipV2.length,
              kind: CompanionAssetKind.portableZip,
            ),
            checksumsUrl: sumsUrlV2,
          ),
          dataDir: tempDir,
          client: client,
          os: 'windows',
        );
        expect(r2.version, '0.11.0');
        final reg = await loadManagedAppsRegistry(tempDir);
        expect(reg['vastra']?.version, '0.11.0');

        // Tampered checksum is rejected without breaking existing v0.11.0 install.
        final badClient = MockClient((req) async {
          if (req.url == urlV2) return http.Response.bytes(zipV2, 200);
          if (req.url == sumsUrlV2) {
            return http.Response('${'0' * 64}  Vastra-0.11.0-windows-x64-portable.zip\n', 200);
          }
          return http.Response('not found', 404);
        });
        await expectLater(
          installOrUpdateCompanionApp(
            app: app,
            release: LinkedReleaseInfo(
              repo: app.repo!,
              tag: 'v0.12.0',
              version: '0.12.0',
              asset: LinkedReleaseAsset(
                name: 'Vastra-0.11.0-windows-x64-portable.zip',
                url: urlV2,
                size: zipV2.length,
                kind: CompanionAssetKind.portableZip,
              ),
              checksumsUrl: sumsUrlV2,
            ),
            dataDir: tempDir,
            client: badClient,
            os: 'windows',
          ),
          throwsA(isA<ManagedAppException>()),
        );
        expect((await loadManagedAppsRegistry(tempDir))['vastra']?.version, '0.11.0');

        // Missing checksums fails closed by default (unless allowUnverified: true).
        await expectLater(
          installOrUpdateCompanionApp(
            app: app,
            release: LinkedReleaseInfo(
              repo: app.repo!,
              tag: 'v0.12.0',
              version: '0.12.0',
              asset: LinkedReleaseAsset(
                name: 'Vastra-0.11.0-windows-x64-portable.zip',
                url: urlV2,
                size: zipV2.length,
                kind: CompanionAssetKind.portableZip,
              ),
            ),
            dataDir: tempDir,
            client: client,
            os: 'windows',
          ),
          throwsA(isA<ManagedAppException>()),
        );

        // Mismatched repo is rejected.
        await expectLater(
          installOrUpdateCompanionApp(
            app: app,
            release: LinkedReleaseInfo(
              repo: 'other/repo',
              tag: 'v0.12.0',
              version: '0.12.0',
              asset: LinkedReleaseAsset(
                name: 'Vastra-0.11.0-windows-x64-portable.zip',
                url: Uri.parse('https://github.com/other/repo/releases/download/v0.12.0/a.zip'),
                size: 10,
                kind: CompanionAssetKind.portableZip,
              ),
              checksumsUrl: Uri.parse(
                'https://github.com/other/repo/releases/download/v0.12.0/SHA256SUMS.txt',
              ),
            ),
            dataDir: tempDir,
            client: client,
            os: 'windows',
          ),
          throwsA(isA<ManagedAppException>()),
        );

        // Uninstall removes app folder and registry entry; keeps data when deleteData is false.
        final dataFolder = Directory(
          '${tempDir.path}${Platform.pathSeparator}managed_apps_data${Platform.pathSeparator}vastra',
        );
        await dataFolder.create(recursive: true);
        await uninstallManagedApp(appId: 'vastra', dataDir: tempDir, deleteData: false);
        expect((await loadManagedAppsRegistry(tempDir)).containsKey('vastra'), isFalse);
        expect(await dataFolder.exists(), isTrue);

        await uninstallManagedApp(appId: 'vastra', dataDir: tempDir, deleteData: true);
        expect(await dataFolder.exists(), isFalse);
      },
    );

    test('uninstallSuiteModuleData deletes only allowlisted module DBs and refuses brahma core DB', () async {
      final arthaDb = File('${tempDir.path}${Platform.pathSeparator}artha.sqlite')..writeAsBytesSync([1]);
      final arthaWal = File('${tempDir.path}${Platform.pathSeparator}artha.sqlite-wal')
        ..writeAsBytesSync([2]);
      final brahmaDb = File('${tempDir.path}${Platform.pathSeparator}brahma.sqlite')..writeAsBytesSync([3]);

      final deleted = await uninstallSuiteModuleData(moduleId: 'artha', dataDir: tempDir);
      expect(deleted, 2);
      expect(arthaDb.existsSync(), isFalse);
      expect(arthaWal.existsSync(), isFalse);
      expect(brahmaDb.existsSync(), isTrue);

      await expectLater(
        uninstallSuiteModuleData(moduleId: 'brahma', dataDir: tempDir),
        throwsA(isA<ManagedAppException>()),
      );
      expect(brahmaDb.existsSync(), isTrue);

      // Pending purge queue runs cleanly before SuiteSession.open on next restart,
      // and cancelPendingModulePurge removes a re-enabled module before restart.
      final vidyaDb = File('${tempDir.path}${Platform.pathSeparator}vidya.sqlite')..writeAsBytesSync([4]);
      final vaniDb = File('${tempDir.path}${Platform.pathSeparator}vani.sqlite')..writeAsBytesSync([5]);
      await scheduleSuiteModuleDataPurge(moduleId: 'vidya', dataDir: tempDir);
      await scheduleSuiteModuleDataPurge(moduleId: 'vani', dataDir: tempDir);
      await cancelPendingModulePurge(moduleId: 'vani', dataDir: tempDir);
      final purged = await applyPendingModulePurges(tempDir);
      expect(purged, 1);
      expect(vidyaDb.existsSync(), isFalse);
      expect(vaniDb.existsSync(), isTrue);
      expect(brahmaDb.existsSync(), isTrue);
    });

    test('installOrUpdateCompanionApp verifies Ed25519 SHA256SUMS.txt.sig before downloading binary', () async {
      final seed = List<int>.generate(32, (i) => i + 7);
      final pair = await Ed25519().newKeyPairFromSeed(seed);
      final pubB64 = base64Encode((await pair.extractPublicKey()).bytes);

      final signedApp = LinkedApp(
        id: 'vastra',
        name: 'Vastra',
        tagline: 'Fashion and personal care',
        icon: Icons.checkroom_outlined,
        color: const Color(0xFFB0507A),
        page: Uri.parse('https://github.com/o/vastra/releases'),
        repo: 'o/vastra',
        updateKeys: [pubB64],
      );

      final zip = _makeZip({
        'vastra/vastra.exe': [1, 2, 3, 4],
      });
      const assetName = 'Vastra-0.11.0-windows-x64-portable.zip';
      final assetUrl = Uri.parse('https://github.com/o/vastra/releases/download/v0.11.0/$assetName');
      final sumsUrl = Uri.parse('https://github.com/o/vastra/releases/download/v0.11.0/SHA256SUMS.txt');
      final sigUrl = Uri.parse('https://github.com/o/vastra/releases/download/v0.11.0/SHA256SUMS.txt.sig');

      expect(findChecksumsSignatureAssetUrl([(name: 'SHA256SUMS.txt.sig', url: sigUrl, size: 90)]), sigUrl);

      final sum = sha256.convert(zip).toString();
      final goodSums = utf8.encode('${signedChecksumsHeader('vastra', '0.11.0')}$sum  $assetName\n');
      final goodSig = await signChecksums(goodSums, seed);

      // 1. Valid Ed25519 signature -> succeeds with signatureVerified == true.
      var assetDownloads = 0;
      final goodClient = MockClient((req) async {
        if (req.url == sumsUrl) return http.Response.bytes(goodSums, 200);
        if (req.url == sigUrl) return http.Response(goodSig, 200);
        if (req.url == assetUrl) {
          assetDownloads++;
          return http.Response.bytes(zip, 200);
        }
        return http.Response('not found', 404);
      });
      final installed = await installOrUpdateCompanionApp(
        app: signedApp,
        release: LinkedReleaseInfo(
          repo: 'o/vastra',
          tag: 'v0.11.0',
          version: '0.11.0',
          asset: LinkedReleaseAsset(
            name: assetName,
            url: assetUrl,
            size: zip.length,
            kind: CompanionAssetKind.portableZip,
          ),
          checksumsUrl: sumsUrl,
          checksumsSignatureUrl: sigUrl,
        ),
        dataDir: tempDir,
        client: goodClient,
        os: 'windows',
      );
      expect(installed.signatureVerified, isTrue);
      expect(assetDownloads, 1);
      expect((await loadManagedAppsRegistry(tempDir))['vastra']?.signatureVerified, isTrue);

      // 2. Missing .sig -> fails closed BEFORE downloading binary.
      assetDownloads = 0;
      await expectLater(
        installOrUpdateCompanionApp(
          app: signedApp,
          release: LinkedReleaseInfo(
            repo: 'o/vastra',
            tag: 'v0.11.0',
            version: '0.11.0',
            asset: LinkedReleaseAsset(
              name: assetName,
              url: assetUrl,
              size: zip.length,
              kind: CompanionAssetKind.portableZip,
            ),
            checksumsUrl: sumsUrl,
          ),
          dataDir: tempDir,
          client: goodClient,
          os: 'windows',
          allowUnverified: true,
        ),
        throwsA(isA<ManagedAppException>()),
      );
      expect(assetDownloads, 0);

      // 2b. Missing checksumsUrl with allowUnverified: true still fails closed when updateKeys is non-empty.
      await expectLater(
        installOrUpdateCompanionApp(
          app: signedApp,
          release: LinkedReleaseInfo(
            repo: 'o/vastra',
            tag: 'v0.11.0',
            version: '0.11.0',
            asset: LinkedReleaseAsset(
              name: assetName,
              url: assetUrl,
              size: zip.length,
              kind: CompanionAssetKind.portableZip,
            ),
          ),
          dataDir: tempDir,
          client: goodClient,
          os: 'windows',
          allowUnverified: true,
        ),
        throwsA(isA<ManagedAppException>()),
      );
      expect(assetDownloads, 0);

      // 3. Forged .sig -> fails closed BEFORE downloading binary.
      final forgedClient = MockClient((req) async {
        if (req.url == sumsUrl) return http.Response.bytes(goodSums, 200);
        if (req.url == sigUrl) return http.Response('${base64Encode(List.filled(64, 0))}\n', 200);
        if (req.url == assetUrl) {
          assetDownloads++;
          return http.Response.bytes(zip, 200);
        }
        return http.Response('not found', 404);
      });
      await expectLater(
        installOrUpdateCompanionApp(
          app: signedApp,
          release: LinkedReleaseInfo(
            repo: 'o/vastra',
            tag: 'v0.11.0',
            version: '0.11.0',
            asset: LinkedReleaseAsset(
              name: assetName,
              url: assetUrl,
              size: zip.length,
              kind: CompanionAssetKind.portableZip,
            ),
            checksumsUrl: sumsUrl,
            checksumsSignatureUrl: sigUrl,
          ),
          dataDir: tempDir,
          client: forgedClient,
          os: 'windows',
        ),
        throwsA(isA<ManagedAppException>()),
      );
      expect(assetDownloads, 0);
    });
  });

  testWidgets('ManageAppsPage shows versions, Get/Update/Open/Uninstall buttons, and Uninstall dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final vastra = linkedApps.firstWhere((a) => a.id == 'vastra');
    final arogya = linkedApps.firstWhere((a) => a.id == 'arogya');
    final paattu = linkedApps.firstWhere((a) => a.id == 'paattu');

    final releases = <String, LinkedReleaseInfo>{
      vastra.repo!: LinkedReleaseInfo(
        repo: vastra.repo!,
        tag: 'v0.11.0',
        version: '0.11.0',
        asset: LinkedReleaseAsset(
          name: 'Vastra-0.11.0-windows-x64-portable.zip',
          url: Uri.parse(
            'https://github.com/${vastra.repo}/releases/download/v0.11.0/Vastra-0.11.0-windows-x64-portable.zip',
          ),
          size: 1000,
          kind: CompanionAssetKind.portableZip,
        ),
      ),
      arogya.repo!: LinkedReleaseInfo(
        repo: arogya.repo!,
        tag: 'v0.5.0',
        version: '0.5.0',
        asset: LinkedReleaseAsset(
          name: 'arogya-v0.5.0.zip',
          url: Uri.parse('https://github.com/${arogya.repo}/releases/download/v0.5.0/arogya-v0.5.0.zip'),
          size: 1000,
          kind: CompanionAssetKind.portableZip,
        ),
      ),
      paattu.repo!: LinkedReleaseInfo(
        repo: paattu.repo!,
        tag: 'v1.1.0',
        version: '1.1.0',
        asset: LinkedReleaseAsset(
          name: 'Paattu-1.1.0-windows-x64-portable.zip',
          url: Uri.parse(
            'https://github.com/${paattu.repo}/releases/download/v1.1.0/Paattu-1.1.0-windows-x64-portable.zip',
          ),
          size: 1000,
          kind: CompanionAssetKind.portableZip,
        ),
      ),
    };

    final managedState = ManagedAppsState(
      loaded: true,
      installed: {
        // Vastra installed with older version -> shows Update + Open + Uninstall
        'vastra': InstalledAppRecord(
          id: 'vastra',
          name: 'Vastra',
          repo: vastra.repo!,
          version: '0.10.0',
          installMode: ManagedInstallMode.managedFolder,
          installedAtUtc: '2026-12-15T00:00:00Z',
          executableRelativePath: 'vastra.exe',
        ),
        // Arogya installed & up to date -> shows Open + Uninstall
        'arogya': InstalledAppRecord(
          id: 'arogya',
          name: 'Arogya',
          repo: arogya.repo!,
          version: '0.5.0',
          installMode: ManagedInstallMode.managedFolder,
          installedAtUtc: '2026-12-15T00:00:00Z',
          executableRelativePath: 'arogya.exe',
        ),
        // Paattu not installed -> shows Get
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncProvider.overrideWith(_StubSync.new),
          appPrefsProvider.overrideWith(_StubAppPrefs.new),
          suiteProvider.overrideWithValue(_FakeSuiteSession()),
          linkedReleaseDetailsProvider.overrideWith((_) async => releases),
          managedAppsProvider.overrideWith(() => _StubManagedApps(managedState)),
          mantriProvider.overrideWithValue(null),
        ],
        child: const MaterialApp(home: ManageAppsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Check for updates'), findsOneWidget);
    expect(find.text('Update all (1)'), findsOneWidget);
    expect(find.text('v0.10.0 → v0.11.0'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    expect(find.text('Open'), findsNWidgets(2));
    expect(find.text('Get'), findsOneWidget);
    expect(find.text('Uninstall'), findsNWidgets(2));

    // Tapping Uninstall shows confirmation dialog with delete-data checkbox unchecked by default.
    await tester.tap(find.text('Uninstall').first);
    await tester.pumpAndSettle();
    expect(find.text('Uninstall Vastra?'), findsOneWidget);
    final checkbox = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(checkbox.value, isFalse);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
