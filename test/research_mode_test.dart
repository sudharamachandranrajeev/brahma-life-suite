import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/research_mode.dart';

import 'support.dart';

void main() {
  test('off by default: nothing is stored until the person turns it on', () async {
    final store = await Store.open(memoryDatabase());
    addTearDown(store.db.close);
    expect(await store.db.localSetting(researchModeKey), isNull);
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
    expect(decodeScroll('{"url":"u","y":12.7}')?.y, 12);
  });

  test('the warning says what is at risk and whose account it is', () {
    expect(researchModeWarning, contains('user agreement'));
    expect(researchModeWarning, contains('your'));
  });
}
