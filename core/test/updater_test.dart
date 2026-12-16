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

    /// An updater for a release holding [file] as [name]. [sums] replaces
    /// the served SHA256SUMS.txt; [sig] is served as SHA256SUMS.txt.sig
    /// (none: the release has no such file); [keys] are the app's update
    /// keys. Every URL fetched is added to [requested].
    AppUpdater updater(
      List<int> file, {
      String? sum,
      String? sums,
      String? sig,
      String name = 'Example-0.2.0-linux-x64.tar.gz',
      List<String> keys = const [],
      List<String>? requested,
      List<List<String>>? ran,
    }) {
      final client = MockClient((req) async {
        final url = '${req.url}';
        requested?.add(url);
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
      final lines = '${sha256.convert(file)}  $name\n';
      // As the release signer writes it: the signed lines, then sha256sum's.
      final sums = '${signedChecksumsHeader('example', '0.2.0')}$lines';
      late ({String seed, String publicKey}) a, b;
      setUpAll(() async {
        // Test keys, made here and thrown away; no real key is in the repo.
        a = await newUpdateKeyPair();
        b = await newUpdateKeyPair();
      });
      Future<String> signedBy(({String seed, String publicKey}) k, [String? text]) =>
          signChecksums(utf8.encode(text ?? sums), base64.decode(k.seed));
      Matcher refusedWith(String message) =>
          throwsA(isA<UpdateException>().having((e) => e.message, 'message', message));
      final unsigned = refusedWith(
        'This update is not signed by Example\'s publisher, so it was not installed.',
      );
      final mismatched = refusedWith(
        'This update\'s signed details do not match Example 0.2.0, so it was not installed.',
      );

      Future<void> downloads(AppUpdater u) async {
        final f = await u.download((await u.check())!);
        expect(f.readAsBytesSync(), file);
      }

      /// [u] refuses with [why] before the installer is fetched, and leaves
      /// nothing behind.
      Future<void> refuses(AppUpdater u, Matcher why, List<String> requested) async {
        await expectLater(u.download((await u.check())!), why);
        expect(requested.where((url) => url.endsWith('.tar.gz')), isEmpty);
        final updates = Directory('${dir.path}/updates');
        expect(updates.existsSync() ? updates.listSync() : const [], isEmpty);
      }

      Future<void> isRefused({
        String? served,
        String? sig,
        List<String>? keys,
        String name = name,
        Matcher? why,
      }) async {
        final requested = <String>[];
        final u = updater(
          file,
          sums: served ?? sums,
          sig: sig,
          name: name,
          keys: keys ?? [a.publicKey],
          requested: requested,
        );
        await refuses(u, why ?? unsigned, requested);
      }

      test('a valid signature passes', () async {
        await downloads(updater(file, sums: sums, sig: await signedBy(a), keys: [a.publicKey]));
      });

      test('tampered checksums fail', () async {
        final sig = await signedBy(a);
        await isRefused(served: sums.replaceAll(lines, '${'0' * 64}  $name\n'), sig: sig);
        // Even a change that keeps the installer's checksum: one extra line.
        await isRefused(served: '$sums${'1' * 64}  extra\n', sig: sig);
        // Or the same text with other line endings.
        await isRefused(served: sums.replaceAll('\n', '\r\n'), sig: sig);
      });

      test('a signature by another key fails', () async {
        await isRefused(sig: await signedBy(b));
      });

      test('a missing or unreadable signature fails when the app has keys', () async {
        await isRefused();
        await isRefused(sig: 'not base64 at all');
        await isRefused(sig: '');
      });

      test('either of two keys is accepted', () async {
        final keys = [a.publicKey, b.publicKey];
        await downloads(updater(file, sums: sums, sig: await signedBy(a), keys: keys));
        await downloads(updater(file, sums: sums, sig: await signedBy(b), keys: keys));
      });

      test('a placeholder key accepts nothing', () async {
        await isRefused(sig: await signedBy(a), keys: ['PLACEHOLDER-set-before-release']);
      });

      test('checksums signed for another version or app are refused (replay, downgrade)', () async {
        // An older release's genuine signed checksums, offered as 0.2.0.
        final old = '${signedChecksumsHeader('example', '0.1.0')}$lines';
        await isRefused(served: old, sig: await signedBy(a, old), why: mismatched);
        // Another app's, signed with the same key.
        final other = '${signedChecksumsHeader('other', '0.2.0')}$lines';
        await isRefused(served: other, sig: await signedBy(a, other), why: mismatched);
        // No signed lines, or one of them twice.
        await isRefused(served: lines, sig: await signedBy(a, lines), why: mismatched);
        final twice = '${signedChecksumsHeader('example', '0.2.0')}# version: 0.3.0\n$lines';
        await isRefused(served: twice, sig: await signedBy(a, twice), why: mismatched);
      });

      test('an installer whose name lacks -<version>- is refused', () async {
        const odd = 'Example-linux-x64.tar.gz';
        final text = '${signedChecksumsHeader('example', '0.2.0')}${sha256.convert(file)}  $odd\n';
        await isRefused(served: text, sig: await signedBy(a, text), name: odd, why: mismatched);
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

      test('the signed lines read back only when each is there once', () {
        expect(readSignedChecksumsHeader(sums), (app: 'example', version: '0.2.0'));
        expect(readSignedChecksumsHeader(sums.replaceAll('\n', '\r\n')), (app: 'example', version: '0.2.0'));
        expect(readSignedChecksumsHeader('$sums# app: other\n').app, isNull);
        expect(readSignedChecksumsHeader(lines), (app: null, version: null));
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
