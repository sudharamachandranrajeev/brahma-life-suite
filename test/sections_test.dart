import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/sections.dart';

import 'support.dart';

/// A made-up offer page as a browser reads it: no bullets, a heading, short
/// lines, then a paragraph.
const offerPage = '''
Sample Trust careers | Your offer

Congratulations on your conditional offer for the Ward Clerk post at Exampletown General.

Pre-employment checks
We need the following from you:
Proof of identity (passport or driving licence)
Right to work share code
DBS application
Two references
Occupational health questionnaire by 12 January 2027

Our recruitment team will be in touch once all checks are complete. If you have any questions about the process, reply to this e-mail and we will get back to you within five working days.
''';

const nextStepsMail = '''
Dear Alex,

Thank you for attending the interview. Next steps:

1. Upload a copy of your degree certificate
2. Book your assessment centre slot before 20/01/2027
3. Choose your preferred shift: days / nights / weekends
- Bring: passport, proof of address and bank details

Kind regards,
Sample Trust
''';

const tickBoxes = '''
Your onboarding
[x] Contract signed
[ ] Uniform size sent
☐ Induction booked
''';

const noTasks = '''
About Sample Trust
We run three hospitals in Exampletown. Our staff are our strength.
Contact us at info@example.com.
''';

void main() {
  late CareerBook book;
  setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
  tearDown(() => book.db.close());

  group('proposing a section from a page', () {
    test('finds the list under a known heading even without bullets', () {
      final d = proposeSection(
        offerPage,
        pageTitle: 'Sample Trust careers | Your offer',
        today: '2026-12-15',
      )!;
      expect(d.title, 'Pre-employment checks');
      expect(d.origin, 'page');
      expect(d.items.map((i) => i.title), [
        'Proof of identity (passport or driving licence)',
        'Right to work share code',
        'DBS application',
        'Two references',
        'Occupational health questionnaire by 12 January 2027',
      ]);
      expect(d.items.first.kind, SectionItemKind.file);
      final oh = d.items.last;
      expect(oh.due, '2027-01-12');
      expect(oh.kind, SectionItemKind.date);
    });

    test('reads numbered and bulleted lines, kinds and UK dates', () {
      final d = proposeSection(nextStepsMail, today: '2026-12-15')!;
      expect(d.title, 'Next steps');
      expect(d.items, hasLength(4));
      expect(d.items[0].kind, SectionItemKind.file);
      expect(d.items[1].due, '2027-01-20');
      expect(d.items[1].kind, SectionItemKind.date);
      expect(d.items[2].kind, SectionItemKind.choice);
      expect(d.items[2].options, ['days', 'nights', 'weekends']);
      expect(d.items[3].kind, SectionItemKind.checklist);
      expect(d.items[3].checklist.map((e) => e.title), ['passport', 'proof of address', 'bank details']);
    });

    test('takes tick-box lines and keeps which are ticked', () {
      final d = proposeSection(tickBoxes, pageTitle: 'Onboarding - Sample Trust', today: '2026-12-15')!;
      expect(d.title, 'Onboarding');
      expect(d.items.map((i) => (i.title, i.done)), [
        ('Contract signed', true),
        ('Uniform size sent', false),
        ('Induction booked', false),
      ]);
    });

    test('proposes nothing for a page without a task list', () {
      expect(proposeSection(noTasks, today: '2026-12-15'), isNull);
      expect(proposeSection('', today: '2026-12-15'), isNull);
    });

    test('a date with no year is this year, or next when it has passed', () {
      expect(findDate('by 3 Jan', today: '2026-12-15'), '2027-01-03');
      expect(findDate('on 20th December', today: '2026-12-15'), '2026-12-20');
      expect(findDate('31/02/2027', today: '2026-12-15'), isNull);
      expect(findDate('no date here', today: '2026-12-15'), isNull);
    });
  });

  group('sections on the records', () {
    test('create, read, edit, delete, synced', () async {
      final id = await book.createSection(
        const SectionDraft(
          title: 'Documents to send',
          items: [
            ItemDraft('Payslip', kind: SectionItemKind.file),
            ItemDraft('Start date', kind: SectionItemKind.date, due: '2026-12-16'),
          ],
        ),
        applicationId: 'app-1',
      );
      expect((await book.sections(applicationId: 'app-1')).single.title, 'Documents to send');
      expect(await book.sections(applicationId: 'app-2'), isEmpty);
      final items = await book.sectionItems(id);
      expect(items.map((i) => (i.position, i.title, i.kind)), [
        (0, 'Payslip', 'file'),
        (1, 'Start date', 'date'),
      ]);
      final added = await book.addSectionItem(
        id,
        const ItemDraft('Format', kind: SectionItemKind.choice, options: ['In person', 'Online']),
      );
      expect((await book.sectionItem(added))!.position, 2);
      await book.editSectionItem(added, const ItemDraft('Interview format', kind: SectionItemKind.choice));
      expect((await book.sectionItem(added))!.title, 'Interview format');
      await book.renameSection(id, 'Paperwork');
      expect((await book.section(id))!.title, 'Paperwork');
      await book.deleteSectionItem(added);
      expect(await book.sectionItems(id), hasLength(2));

      final queued = await book.db.select(book.db.outbox).get();
      expect(queued.map((o) => o.entity).toSet(), containsAll(['career_sections', 'career_section_items']));

      await book.deleteSection(id);
      expect(await book.sections(), isEmpty);
      expect(await book.allSectionItems(), isEmpty);
    });

    test('filling or ticking logs a section step with the title only, never the value', () async {
      final id = await book.createSection(
        const SectionDraft(
          title: 'Pre-employment checks',
          items: [
            ItemDraft('Right to work share code'),
            ItemDraft(
              'References',
              kind: SectionItemKind.checklist,
              checklist: [ChecklistEntry('First'), ChecklistEntry('Second')],
            ),
          ],
        ),
        applicationId: 'app-1',
      );
      final [code, refs] = await book.sectionItems(id);
      final step = await book.fillSectionItem(code.id, 'W12-345-678', now: DateTime(2026, 12, 15, 10));
      expect(step, isNotNull);
      expect(await book.fillSectionItem(code.id, 'W12-345-678'), isNull, reason: 'nothing changed');
      expect((await book.sectionItem(code.id))!.value, 'W12-345-678');
      await book.tickChecklist(refs.id, 0, true);
      await book.tickChecklist(refs.id, 1, true);
      expect((await book.sectionItem(refs.id))!.done, isTrue, reason: 'every step ticked');
      await book.setSectionItemDone(code.id, true);

      final steps = await book.activity(kind: ActivityKind.sectionStep);
      expect(steps, hasLength(4));
      for (final s in steps) {
        expect(s.applicationId, 'app-1');
        expect('${s.title} ${s.detail}', isNot(contains('W12')));
        expect(s.detail, contains('Section: Pre-employment checks'));
      }
      expect(steps.map((s) => s.title).toSet(), {'Right to work share code', 'References'});
    });

    test('a file item keeps the name and fingerprint, not the file', () async {
      final id = await book.createSection(
        const SectionDraft(
          title: 'Docs',
          items: [ItemDraft('Passport', kind: SectionItemKind.file)],
        ),
      );
      final item = (await book.sectionItems(id)).single;
      await book.fillSectionItem(
        item.id,
        const SectionFile(name: 'passport.pdf', hash: 'abc123', size: 10).encode(),
      );
      final f = SectionFile.of((await book.sectionItem(item.id))!.value)!;
      expect((f.name, f.hash, f.size), ('passport.pdf', 'abc123', 10));
      final step = (await book.activity(kind: ActivityKind.sectionStep)).single;
      expect('${step.title} ${step.detail}', isNot(contains('passport.pdf')));
    });

    test('templates: two built in, save your own, start from either', () async {
      final builtIn = await book.sectionTemplates();
      expect(builtIn.map((t) => t.name), ['Pre-employment checks', 'Assessment centre tasks']);
      final pre = builtInTemplates.first.items.map((i) => i.title.toLowerCase()).join(' ');
      for (final word in [
        'identity',
        'share code',
        'dbs',
        'references',
        'occupational health',
        'qualifications',
      ]) {
        expect(pre, contains(word));
      }

      final started = await book.startFromTemplate('builtin.pre-employment', applicationId: 'app-1');
      expect((await book.section(started))!.origin, 'template');
      final items = await book.sectionItems(started);
      expect(items, hasLength(builtInTemplates.first.items.length));
      await book.fillSectionItem(items[1].id, 'W12-345-678');
      await book.tickChecklist(items[2].id, 0, true);

      final template = await book.saveAsTemplate(started, 'My checks');
      expect((await book.sectionTemplates()).map((t) => t.name), contains('My checks'));
      expect(await book.sections(), hasLength(1), reason: 'a template is not a section in use');
      final copy = await book.startFromTemplate(template);
      final copied = await book.sectionItems(copy);
      expect(copied.map((i) => i.title), items.map((i) => i.title));
      expect(copied.map((i) => i.value).where((v) => v.isNotEmpty), isEmpty, reason: 'values are not kept');
      expect(ChecklistEntry.listOf(copied[2].checklist).any((e) => e.done), isFalse);
      expect((await book.section(copy))!.applicationId, isNull);
    });

    test('AI items stay suggested until kept', () async {
      final drafted = aiItems({
        'items': [
          {'title': 'Send DBS form', 'kind': 'file', 'help': 'For the check.', 'due': '2027-01-05'},
          {'title': '', 'kind': 'text'},
          {
            'title': 'Shift',
            'kind': 'choice',
            'options': ['Days', 'Nights'],
            'due': 'soon',
          },
        ],
      });
      expect(drafted.map((d) => (d.title, d.kind, d.due, d.suggested)), [
        ('Send DBS form', SectionItemKind.file, '2027-01-05', true),
        ('Shift', SectionItemKind.choice, null, true),
      ]);
      final id = await book.createSection(SectionDraft(title: 'From AI', items: drafted, origin: 'ai'));
      final first = (await book.sectionItems(id)).first;
      expect(first.suggested, isTrue);
      await book.confirmSectionItem(first.id);
      expect((await book.sectionItem(first.id))!.suggested, isFalse);
    });

    test('items due within two days, of sections in use, soonest first', () async {
      final a = await book.createSection(
        const SectionDraft(
          title: 'A',
          items: [
            ItemDraft('Later', due: '2026-12-30'),
            ItemDraft('Tomorrow', due: '2026-12-16'),
            ItemDraft('Overdue', due: '2026-12-10'),
            ItemDraft('Done already', due: '2026-12-15', done: true),
            ItemDraft('No date'),
          ],
        ),
      );
      final t = await book.createSection(
        const SectionDraft(
          title: 'T',
          items: [ItemDraft('Template item', due: '2026-12-15')],
        ),
        templateName: 'T',
      );
      expect(t, isNot(a));
      final due = sectionItemsDue(
        await book.sections(),
        await book.allSectionItems(),
        addDays('2026-12-15', 2),
      );
      expect(due.map((d) => d.item.title), ['Overdue', 'Tomorrow']);
    });
  });
}
