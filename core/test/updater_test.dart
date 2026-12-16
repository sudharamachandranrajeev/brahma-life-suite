import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _repo = 'example/app';
const _app = AppIdentity(id: 'example', name: 'Example', releases: _repo, androidPackage: 'dev.example.app');

String _dl(String name) => 'https://github.com/$_repo/releases/download/v0.2.0/$name';

Map<String, Object?> _release(String tag, {Map<String, String> assets = const {}, bool draft = false}) => {
  'tag_name': tag,
  'html_url': 'https://github.com/$_repo/releases/tag/$tag',
  'body': 'Notes for $tag',
  'draft': draft,
  'assets': [
    for (final MapEntry(:key, :value) in assets.entries)
      {'name': key, 'browser_download_url': value, 'size': 3},
  ],
};

void main() {
  test('the newest release wins; drafts and links elsewhere are dropped', () {
    final r = newestReleaseIn([
      _release('v0.1.0'),
      _release('v0.3.0', draft: true),
      _release(
        'v0.2.0',
        assets: {
          'Example-0.2.0-linux-x64.tar.gz': _dl('Example-0.2.0-linux-x64.tar.gz'),
          'Example-0.2.0-android.apk': 'https://evil.example/Example-0.2.0-android.apk',
        },
      ),
    ], _repo)!;
    expect(r.version, '0.2.0');
    expect(r.installerFor('linux')?.name, 'Example-0.2.0-linux-x64.tar.gz');
    expect(r.installerFor('android'), isNull);
    expect(newestReleaseIn('not a list', _repo), isNull);
  });

  test('checksum files are read in both styles', () {
    final a = 'a' * 64, b = 'B' * 64;
    expect(parseChecksums('$a  one.apk\n$b *two.exe\nnot a line\n'), {'one.apk': a, 'two.exe': 'b' * 64});
  });

  group('download and install', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('brahma-update'));
    tearDown(() => dir.delete(recursive: true));

    /// An updater for a release holding [file]. [sums] replaces the served
    /// SHA256SUMS.txt; [sig] is served as SHA256SUMS.txt.sig (none: the
    /// release has no such file); [keys] are the app's update keys.
    AppUpdater updater(
      List<int> file, {
      String? sum,
      String? sums,
      String? sig,
      List<String> keys = const [],
      List<List<String>>? ran,
    }) {
      const name = 'Example-0.2.0-linux-x64.tar.gz';
      final client = MockClient((req) async {
        final url = '${req.url}';
        if (url.startsWith('https://api.github.com/')) {
          return http.Response(
            jsonEncode([
              _release(
                'v0.2.0',
                assets: {
                  name: _dl(name),
                  'SHA256SUMS.txt': _dl('SHA256SUMS.txt'),
                  if (sig != null) 'SHA256SUMS.txt.sig': _dl('SHA256SUMS.txt.sig'),
                },
              ),
            ]),
            200,
          );
        }
        if (url == _dl('SHA256SUMS.txt')) {
          return http.Response(sums ?? '${sum ?? sha256.convert(file)}  $name\n', 200);
        }
        if (url == _dl('SHA256SUMS.txt.sig') && sig != null) return http.Response(sig, 200);
        if (url == _dl(name)) return http.Response.bytes(file, 200);
        return http.Response('', 404);
      });
      return AppUpdater(
        client,
        app: AppIdentity(
          id: _app.id,
          name: _app.name,
          releases: _app.releases,
          androidPackage: _app.androidPackage,
          updateKeys: keys,
        ),
        current: '0.1.0',
        dir: Directory('${dir.path}/updates'),
        os: 'linux',
        run: (exe, args) {
          ran?.add([exe, ...args]);
          return Process.run(exe, args);
        },
      );
    }

    test('a newer release downloads, is checked and installs with install.sh', () async {
      // A release archive as the Linux build makes it: one folder holding install.sh.
      final src = Directory('${dir.path}/src/Example-0.2.0')..createSync(recursive: true);
      final marker = '${dir.path}/installed';
      File('${src.path}/install.sh')
        ..writeAsStringSync('#!/bin/sh\necho ok > "$marker"\n')
        ..setLastModifiedSync(DateTime(2026));
      await Process.run('chmod', ['+x', '${src.path}/install.sh']);
      final tar = '${dir.path}/a.tar.gz';
      expect((await Process.run('tar', ['czf', tar, '-C', '${dir.path}/src', 'Example-0.2.0'])).exitCode, 0);
      final bytes = File(tar).readAsBytesSync();

      final ran = <List<String>>[];
      final u = updater(bytes, ran: ran);
      final release = (await u.check())!;
      final progress = <double>[];
      final file = await u.download(release, onProgress: progress.add);
      expect(file.readAsBytesSync(), bytes);
      expect(progress.last, 1);
      expect(await u.install(file), isTrue);
      expect(File(marker).readAsStringSync().trim(), 'ok');
      expect(ran.last.single, endsWith('/install.sh'));
      expect(file.existsSync(), isFalse);
    });

    test('a download that does not match its checksum is thrown away', () async {
      final u = updater([1, 2, 3], sum: '0' * 64);
      final release = (await u.check())!;
      await expectLater(
        u.download(release),
        throwsA(isA<UpdateException>().having((e) => e.message, 'message', contains('checksum'))),
      );
      expect(Directory('${dir.path}/updates').listSync(), isEmpty);
    });

    group('signed checksums', () {
      const name = 'Example-0.2.0-linux-x64.tar.gz';
      final file = [1, 2, 3, 4];
      final sums = '${sha256.convert(file)}  $name\n';
      late ({String seed, String publicKey}) a, b;
      setUpAll(() async {
        // Test keys, made here and thrown away; no real key is in the repo.
        a = await newUpdateKeyPair();
        b = await newUpdateKeyPair();
      });
      Future<String> signedBy(({String seed, String publicKey}) k, [String? text]) =>
          signChecksums(utf8.encode(text ?? sums), base64.decode(k.seed));
      final refused = throwsA(
        isA<UpdateException>().having(
          (e) => e.message,
          'message',
          'This update is not signed by Example\'s publisher, so it was not installed.',
        ),
      );

      Future<void> downloads(AppUpdater u) async {
        final f = await u.download((await u.check())!);
        expect(f.readAsBytesSync(), file);
      }

      Future<void> isRefused(AppUpdater u) async {
        await expectLater(u.download((await u.check())!), refused);
        // Refused before the installer is fetched: nothing is left behind.
        final updates = Directory('${dir.path}/updates');
        expect(updates.existsSync() ? updates.listSync() : const [], isEmpty);
      }

      test('a valid signature passes', () async {
        await downloads(updater(file, sig: await signedBy(a), keys: [a.publicKey]));
      });

      test('tampered checksums fail', () async {
        final other = '${'0' * 64}  $name\n';
        await isRefused(updater(file, sums: other, sig: await signedBy(a), keys: [a.publicKey]));
        // Even a change that keeps the checksum: one extra line.
        await isRefused(
          updater(file, sums: '$sums${'1' * 64}  extra\n', sig: await signedBy(a), keys: [a.publicKey]),
        );
      });

      test('a signature by another key fails', () async {
        await isRefused(updater(file, sig: await signedBy(b), keys: [a.publicKey]));
      });

      test('a missing or unreadable signature fails when the app has keys', () async {
        await isRefused(updater(file, keys: [a.publicKey]));
        await isRefused(updater(file, sig: 'not base64 at all', keys: [a.publicKey]));
        await isRefused(updater(file, sig: '', keys: [a.publicKey]));
      });

      test('either of two keys is accepted', () async {
        final keys = [a.publicKey, b.publicKey];
        await downloads(updater(file, sig: await signedBy(a), keys: keys));
        await downloads(updater(file, sig: await signedBy(b), keys: keys));
      });

      test('a placeholder key accepts nothing', () async {
        await isRefused(updater(file, sig: await signedBy(a), keys: ['PLACEHOLDER-set-before-release']));
      });

      test('with no keys, checksums are trusted unsigned as before', () async {
        await downloads(updater(file));
        await downloads(updater(file, sig: 'ignored'));
      });

      test('the signature covers the exact bytes', () async {
        final sig = await signedBy(a);
        expect(await checksumsSignedBy(utf8.encode(sums), sig, [a.publicKey]), isTrue);
        expect(
          await checksumsSignedBy(utf8.encode(sums.replaceAll('\n', '\r\n')), sig, [a.publicKey]),
          isFalse,
        );
        expect(await checksumsSignedBy(utf8.encode(sums), sig, const []), isFalse);
        expect(base64.decode(sig.trim()), hasLength(64));
        expect(sig, endsWith('\n'));
      });
    });

    test('no update when this build is the newest', () async {
      final u = AppUpdater(
        MockClient((_) async => http.Response(jsonEncode([_release('v0.1.0')]), 200)),
        app: _app,
        current: '0.1.0',
        dir: dir,
        os: 'linux',
      );
      expect(await u.check(), isNull);
    });
  });
}
