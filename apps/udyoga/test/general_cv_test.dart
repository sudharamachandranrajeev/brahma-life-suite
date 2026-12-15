// The general CV (sponsorship plan S7): the career narrative, transferable
// skills first, the right-to-work line, and PDF and Word export. Every
// person and place is made up.
import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show Store;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/resume.dart';
import 'package:udyoga/ui/profile_page.dart';

import 'app_harness.dart';
import 'support.dart';

const _narrative =
    'Six years on a busy ward taught me to keep people safe under pressure; I now want to '
    'bring that to digital services.';

void main() {
  group('narrative', () {
    test('it is kept apart from the profile, so saving the profile keeps it', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      addTearDown(book.db.close);
      await book.saveProfile(sampleProfile);
      // A profile from before the narrative: none.
      expect((await book.profile()).narrative, '');
      await book.saveNarrative('  $_narrative ');
      // An older version saves the profile without knowing the narrative.
      await book.saveProfile(sampleProfile.copyWith(headline: 'Staff nurse'));
      final p = await book.profile();
      expect(p.narrative, _narrative);
      expect(p.toJson().containsKey('narrative'), isFalse);
      expect(p.forPrompt()['careerNarrative'], _narrative);
      expect(sampleProfile.forPrompt().containsKey('careerNarrative'), isFalse);
    });
  });

  group('general CV', () {
    final p = sampleProfile.copyWith(
      narrative: _narrative,
      skills: ['EPR systems', 'Clear communication with families', 'Patient safety', 'Time management'],
    );

    test('it opens with the narrative and puts skills that carry across first', () {
      final doc = ResumeDoc.general(p);
      expect(doc.summary, _narrative);
      expect(doc.skills, [
        'Clear communication with families',
        'Time management',
        'EPR systems',
        'Patient safety',
      ]);
      expect(doc.sections.where((s) => s.heading == 'Right to work'), isEmpty);
      // Without a narrative the personal statement opens it.
      expect(ResumeDoc.general(sampleProfile).summary, sampleProfile.summary);
    });

    test('the right-to-work line is the person\'s choice, and nothing else about them is added', () {
      final doc = ResumeDoc.general(p, rightToWork: rightToWorkOnRequest);
      expect(doc.toText(), contains('RIGHT TO WORK\n• Right to work details available on request.'));
      final text = doc.toText().toLowerCase();
      for (final word in ['date of birth', 'photo', 'nationality', 'visa', 'passport']) {
        expect(text.contains(word), isFalse, reason: word);
      }
      expect(
        ResumeDoc.general(p, rightToWork: '  ').sections.map((s) => s.heading),
        isNot(contains('Right to work')),
      );
    });

    test('Word export carries the narrative', () {
      final docx = ResumeDoc.general(p, rightToWork: rightToWorkOnRequest).toDocx();
      final text = docxText(docx);
      expect(text, contains('Six years on a busy ward'));
      expect(text, contains(rightToWorkOnRequest));
    });

    test('PDF export is real text, wrapped, escaped and paged', () {
      final many = p.copyWith(
        experience: [
          for (var i = 0; i < 12; i++)
            Experience(
              title: 'Role $i (bank)',
              organisation: 'Example Care',
              start: '2015',
              highlights: ['Kept accurate records for every shift – audited monthly', 'Trained new starters'],
            ),
        ],
      );
      final bytes = ResumeDoc.general(many).toPdf();
      final pdf = latin1.decode(bytes);
      expect(pdf, startsWith('%PDF-1.4'));
      expect(pdf.trimRight(), endsWith('%%EOF'));
      expect(pdf, contains('/BaseFont /Helvetica-Bold'));
      expect(pdf, contains('(Alex Example) Tj'));
      // Parentheses escaped; the en dash and bullet in Windows-1252.
      expect(pdf, contains(r'(Role 0 \(bank\), Example Care) Tj'));
      expect(pdf, contains('shift \x96 audited'));
      expect(pdf, contains('(\x95) Tj'));
      // The narrative is longer than a line, so it wraps.
      expect(pdf, contains('(Six years on a busy ward'));
      expect(pdf, isNot(contains(_narrative)));
      expect(RegExp(r'/Count (\d+)').firstMatch(pdf)!.group(1), '2');
      // The cross-reference table points at each object.
      final xref = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(pdf)!.group(1)!);
      expect(pdf.substring(xref), startsWith('xref'));
      for (final m in RegExp(r'(\d{10}) 00000 n').allMatches(pdf)) {
        expect(pdf.substring(int.parse(m.group(1)!)), matches(RegExp(r'^\d+ 0 obj')));
      }
    });

    test('skills that carry across keep their own order', () {
      expect(transferableFirst(['B', 'Leadership', 'A', 'Problem solving']), [
        'Leadership',
        'Problem solving',
        'B',
        'A',
      ]);
    });
  });

  testWidgets('the Profile page makes a general CV with the line picked', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await b.saveProfile(sampleProfile);
        await b.saveNarrative(_narrative);
      },
    );
    await app.run(home: const ProfilePage());
    expect(find.textContaining('Career narrative (opens your general CV)'), findsOneWidget);
    await app.tap(find.byKey(const Key('profile-general-cv')));
    await app.tap(find.text('Leave it out').last);
    await app.tap(find.text('Details available on request').last);
    await app.tapText('Make CV');
    expect(find.byKey(const Key('cv-pdf')), findsOneWidget);
    expect(find.textContaining(rightToWorkOnRequest), findsOneWidget);
    expect(find.textContaining('Six years on a busy ward'), findsOneWidget);
    final saved = (await app.session.db.select(app.session.db.careerResumes).get()).single;
    expect(saved.name, 'General CV');
    await app.close();
  });
}
