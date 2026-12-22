import 'dart:convert';
import 'dart:io';

import 'package:brahma/app/mantri.dart';
import 'package:brahma/ui/mantri_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late Mantri mantri;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('mantri');
    mantri = Mantri(folder: '${dir.path}/Mantri', menuLink: '${dir.path}/Mantri Dictation.lnk');
  });
  tearDown(() => dir.deleteSync(recursive: true));
  void write(List<int> bytes) => mantri.wordsFile
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  Matcher says(String text) =>
      throwsA(isA<MantriException>().having((e) => e.message, 'message', contains(text)));

  test('the first word makes the file with its instructions', () async {
    expect(await mantri.words(), isEmpty);
    await mantri.add('  Kozhikode ');
    expect(await mantri.words(), ['Kozhikode']);
    expect(mantri.wordsFile.readAsStringSync(), allOf(startsWith('# Mantri'), endsWith('\nKozhikode\n')));
  });

  test('what the user wrote stays as it is, also without a line end', () async {
    const mine = '# my notes\r\ncozy code = Kozhikode\n= Thrissur\nTeh  \nbroken =';
    write(utf8.encode(mine));
    expect(await mantri.words(), ['Teh', 'Thrissur', 'Kozhikode']);
    await mantri.add('\u0d15\u0d47\u0d30\u0d33\u0d02');
    expect(mantri.wordsFile.readAsStringSync(), '$mine\n\u0d15\u0d47\u0d30\u0d33\u0d02\n');
    expect((await mantri.words()).first, '\u0d15\u0d47\u0d30\u0d33\u0d02');
    await expectLater(mantri.add('Kozhikode'), says('already knows'));
    // Mantri would go on using the line that is there.
    await expectLater(mantri.add('TEH'), says('already has "Teh"'));
    await expectLater(mantri.add('Cozy  Code'), says('already has "cozy code = Kozhikode"'));
    // It skips a line with nothing after the "=".
    write(utf8.encode('Beypore =\n'));
    await mantri.add('Beypore');
    expect(await mantri.words(), ['Beypore']);
  });

  test("an old Notepad's file is added to in its own encoding", () async {
    List<int> wide(String s) => [
      for (final c in s.codeUnits) ...[c & 255, c >> 8],
    ];
    final mine = [0xff, 0xfe, ...wide('Kozhikode\r\n')];
    write(mine);
    await mantri.add('Thrissur');
    expect(mantri.wordsFile.readAsBytesSync(), [...mine, ...wide('Thrissur\n')]);
    expect(await mantri.words(), ['Thrissur', 'Kozhikode']);
  });

  test('refuses what would mean something else in the file, and secrets', () async {
    for (final (word, why) in [
      ('', 'Type a word'),
      ('the = Kozhikode', '"="'),
      ('# note', '"#"'),
      ('x' * 61, 'at most 60'),
      ('My password is swordfish', 'password'),
      ('a\u0000b', 'letters'),
    ]) {
      await expectLater(mantri.add(word), says(why), reason: word);
    }
    expect(mantri.wordsFile.existsSync(), isFalse);
    // A line break cannot smuggle in a second line.
    await mantri.add('New\nDelhi');
    expect(await mantri.words(), ['New Delhi']);
  });

  Future<void> show(WidgetTester tester, Mantri? found) => tester
      .runAsync(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [mantriProvider.overrideWithValue(found)],
            child: const MaterialApp(
              home: Scaffold(body: SingleChildScrollView(child: MantriCard())),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      })
      .then((_) => tester.pump());

  testWidgets('the card: nowhere, not installed, installed and taught', (tester) async {
    await show(tester, null);
    expect(find.byType(Text), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await show(tester, mantri);
    expect(find.textContaining('not installed on this PC'), findsOneWidget);
    File(mantri.menuLink).writeAsStringSync('');
    write(utf8.encode([for (var i = 0; i < 14; i++) 'Name$i\n'].join()));
    await tester.pumpWidget(const SizedBox());

    await show(tester, mantri);
    expect(find.text('Words it knows (14)'), findsOneWidget);
    expect(find.textContaining('Name13, Name12'), findsOneWidget);
    expect(find.textContaining('and 2 more'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Thrissur');
    await tester.runAsync(() => tester.tap(find.byTooltip('Teach this word')));
    for (var i = 0; i < 500 && find.text('Words it knows (15)').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('Words it knows (15)'), findsOneWidget);
    expect(mantri.wordsFile.readAsStringSync(), endsWith('Name13\nThrissur\n'));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });
}
