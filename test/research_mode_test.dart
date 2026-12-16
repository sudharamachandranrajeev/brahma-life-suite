import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/ocr.dart';
import 'package:udyoga/domain/research_mode.dart';

import 'support.dart';

void main() {
  test('off by default: nothing is stored until the person turns it on', () async {
    final store = await Store.open(memoryDatabase());
    addTearDown(store.db.close);
    expect(await store.db.localSetting(researchModeKey), isNull);
  });

  test('the setting stays on this device: it is never queued to sync', () async {
    final store = await Store.open(memoryDatabase());
    addTearDown(store.db.close);
    await store.db.setLocalSetting(researchModeKey, 'on');
    expect(await store.db.localSetting(researchModeKey), 'on');
    expect((await store.db.customSelect('SELECT COUNT(*) AS n FROM outbox').getSingle()).read<int>('n'), 0);
    expect(store.db.syncedTables, isNot(contains('local_settings')));
  });

  test("what a page's script sends is capped and its address checked", () {
    final raw = jsonEncode({
      'url': 'javascript:alert(1)',
      'title': 'T' * 5000,
      'lines': [for (var i = 0; i < 5000; i++) 'x' * 5000],
      'alts': [for (var i = 0; i < 500; i++) 'a' * 50],
    });
    final s = ScreenText.decode(raw)!;
    expect(s.url, '');
    expect(s.title.length, lessThanOrEqualTo(500));
    expect(s.lines.length, lessThanOrEqualTo(ScreenText.maxLines));
    expect([...s.lines, ...s.alts].join().length, lessThanOrEqualTo(ScreenText.maxChars));
    expect(s.alts.length, lessThanOrEqualTo(ScreenText.maxAlts));
    expect(decodeScroll('{"url":"file:///C:/x","y":5}')?.url, '');
    expect(
      decodeScroll('{"url":"https://www.linkedin.com/feed/","y":5}')?.url,
      'https://www.linkedin.com/feed/',
    );
  });

  test('only on LinkedIn and Facebook, and only when on', () {
    for (final url in [
      'https://www.linkedin.com/feed/',
      'https://uk.linkedin.com/in/sample',
      'https://www.facebook.com/groups/1',
      'https://m.facebook.com/',
    ]) {
      expect(researchActiveOn(url, on: true), isTrue, reason: url);
      expect(researchActiveOn(url, on: false), isFalse, reason: url);
    }
    for (final url in [
      'https://notlinkedin.com/',
      'https://linkedin.com.example.com/',
      'https://www.example.com/linkedin.com',
      'https://jobs.example.com/',
    ]) {
      expect(researchActiveOn(url, on: true), isFalse, reason: url);
    }
  });

  test('a screen is captured once the page stops at a new place', () {
    final w = ScrollWatcher();
    const u = 'https://www.linkedin.com/feed/';
    expect(w.settled(u, 0), isFalse); // first look
    expect(w.settled(u, 0), isTrue); // still there: capture
    expect(w.settled(u, 0), isFalse); // already captured
    expect(w.settled(u, 100), isFalse); // moving
    expect(w.settled(u, 100), isFalse); // too small a move
    expect(w.settled(u, 600), isFalse); // moving
    expect(w.settled(u, 600), isTrue); // new screen
  });

  test('captures keep only new lines, skip near-empty screens and stop at the cap', () {
    final c = ResearchCapturer(cap: 2, minNew: 20);
    const a = ScreenText(
      url: 'u',
      title: 't',
      lines: ['Sample Trust is hiring a Ward Clerk in Exampletown', 'Apply by Friday'],
      alts: ['Team photo'],
    );
    expect(c.offer(a), contains('Picture: Team photo'));
    expect(c.offer(a), isNull);
    const b = ScreenText(
      url: 'u',
      title: 't',
      lines: ['Apply by Friday', 'Another post about rota planning tips'],
    );
    expect(c.offer(b), 'Another post about rota planning tips');
    expect(c.full, isTrue);
    expect(
      c.offer(const ScreenText(url: 'u', title: 't', lines: ['A brand new line of text, long enough'])),
      isNull,
    );
    expect(c.kept, 2);
  });

  test('the employer is named only when it is clear', () {
    const s = ScreenText(url: 'u', title: 'Sample Trust | LinkedIn', lines: ['Posts']);
    expect(guessEmployer(s, ['Sample Trust', 'Other']), 'Sample Trust');
    expect(guessEmployer(const ScreenText(url: 'u', title: 'Feed', lines: ['Hello']), ['Sample Trust']), '');
    expect(ScreenText.decode('{"url":"u","title":" T ","lines":["a"],"alts":["b"]}')?.title, 'T');
    expect(decodeScroll('{"url":"https://www.example.com/","y":12.7}')?.y, 12);
  });

  test('the warning says what is at risk and whose account it is', () {
    expect(researchModeWarning, contains('user agreement'));
    expect(researchModeWarning, contains('your'));
  });

  group('text in pictures', () {
    const screen = ScreenText(
      url: 'https://www.linkedin.com/feed/',
      title: 'Feed',
      lines: ['Sample Trust is hiring', 'Apply by Friday'],
      alts: ['Team photo'],
    );

    test('the script counts large pictures in view, capped', () {
      expect(visibleTextScript, contains('pics'));
      expect(ScreenText.decode(jsonEncode({'url': 'https://x.example/', 'pics': 3}))!.pics, 3);
      expect(ScreenText.decode(jsonEncode({'url': 'https://x.example/', 'pics': 1e9}))!.pics, 100);
      expect(ScreenText.decode(jsonEncode({'url': 'https://x.example/', 'pics': 'x'}))!.pics, 0);
      expect(ScreenText.decode(jsonEncode({'url': 'https://x.example/'}))!.pics, 0);
    });

    test('only new lines with real words are kept from what the text reader read', () {
      const ocr =
          'SAMPLE TRUST is hiring\n|| ~~ ||\nWe are hiring 12 Ward Clerks\n\nwe are  hiring 12 ward clerks\n'
          'ab\nOpen day on 3 March';
      expect(pictureLines(ocr, screen), ['We are hiring 12 Ward Clerks', 'Open day on 3 March']);
      expect(
        pictureLines(
          List.filled(100, 'Line of text').indexed.map((e) => '${e.$2} ${e.$1}').join('\n'),
          screen,
          most: 5,
        ),
        hasLength(5),
      );
    });

    test('a picture of one colour is blank: the device could not draw the page', () {
      expect(looksBlank(Uint8List(400)), isTrue);
      expect(looksBlank(Uint8List.fromList(List.filled(400, 255))), isTrue);
      final mixed = Uint8List(400)..[201] = 9;
      expect(looksBlank(mixed), isFalse);
      expect(looksBlank(Uint8List(0)), isTrue);
    });

    test('a capture keeps the picture text as text, once', () {
      final c = ResearchCapturer(minNew: 10);
      final first = c.offer(screen, pictures: ['Open day on 3 March']);
      expect(first, contains('Text in a picture: Open day on 3 March'));
      expect(c.offer(screen, pictures: ['Open day on 3 March']), isNull);
    });

    test(
      'picture text is read only when every guard allows, and nothing that fails stops research',
      () async {
        final png = Uint8List.fromList([1, 2]);
        final reader = _Ocr('We are hiring 12 Ward Clerks');
        var captured = 0;
        Future<List<String>> read(ScreenText s, {bool on = true, OcrEngine? engine, bool drawn = true}) =>
            readPictureText(
              s,
              on: () async => on,
              engine: () async => engine,
              capture: () async {
                captured++;
                return drawn ? png : null;
              },
            );
        const withPics = ScreenText(
          url: 'https://www.linkedin.com/feed/',
          title: 'Feed',
          lines: ['Hi'],
          pics: 1,
        );
        expect(await read(screen, engine: reader), isEmpty, reason: 'no large pictures');
        expect(captured, 0);
        expect(await read(withPics, on: false, engine: reader), isEmpty, reason: 'turned off');
        expect(await read(withPics), isEmpty, reason: 'no text reader, or ML Kit not agreed to');
        expect(captured, 0, reason: 'nothing is captured without a reader');
        expect(await read(withPics, engine: reader, drawn: false), isEmpty, reason: 'blank or not drawn');
        expect(await read(withPics, engine: _Ocr(null)), isEmpty, reason: 'the reader failed');
        expect(await read(withPics, engine: reader), ['We are hiring 12 Ward Clerks']);
        expect(reader.read1, same(png));
      },
    );

    test('reading pictures is on unless turned off, and stays on this device', () async {
      final store = await Store.open(memoryDatabase());
      addTearDown(store.db.close);
      expect(await store.db.localSetting(researchOcrKey), isNull);
      await store.db.setLocalSetting(researchOcrKey, 'off');
      expect((await store.db.customSelect('SELECT COUNT(*) AS n FROM outbox').getSingle()).read<int>('n'), 0);
    });
  });
}

/// A text reader that gives [text], or fails when it is null.
class _Ocr implements OcrEngine {
  _Ocr(this.text);
  final String? text;
  Uint8List? read1;
  @override
  String get name => 'test';
  @override
  Future<String> read(Uint8List image) async {
    read1 = image;
    return text ?? (throw OcrException('could not read'));
  }
}
