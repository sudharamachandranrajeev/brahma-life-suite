import 'package:brahma_core/brahma_core.dart' show addDays, today;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/sections.dart';
import 'package:udyoga/ui/sections_ui.dart';
import 'package:udyoga/ui/today_page.dart';

import 'app_harness.dart';

const _page = '''
Sample Trust careers

Pre-employment checks
Proof of identity (passport or driving licence)
Right to work share code
DBS application
Two references

Our team will be in touch once all checks are complete and will confirm your start date with you by e-mail.
''';

/// A button that proposes a section from [text], as the in-app browser does.
class _Propose extends ConsumerWidget {
  const _Propose(this.text);
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => proposeSectionFrom(context, ref, text: text, url: 'https://jobs.example.com/offer'),
        child: const Text('Propose'),
      ),
    ),
  );
}

void main() {
  testWidgets('Section editor: tick, fill and add items; steps log the title only', (tester) async {
    final app = AppHarness(tester)..desktop();
    late String id;
    await app.open(
      seed: (book) async => id = await book.createSection(
        const SectionDraft(
          title: 'Pre-employment checks',
          items: [
            ItemDraft('Right to work share code'),
            ItemDraft(
              'References',
              kind: SectionItemKind.checklist,
              checklist: [ChecklistEntry('First reference'), ChecklistEntry('Second reference')],
            ),
          ],
        ),
      ),
    );
    await app.run(home: SectionPage(id));

    expect(find.text('0 of 2 done'), findsOneWidget);
    // Each kind says what it is for.
    expect(find.text(SectionItemKind.text.whatFor), findsOneWidget);

    await app.tapText('First reference');
    expect(find.byKey(const ValueKey('activity.feedback')), findsOneWidget, reason: 'the skippable prompt');
    await app.tapText('Second reference');
    expect(find.text('1 of 2 done'), findsOneWidget);

    await app.tapText('Write a note');
    await app.enter('Note', 'W12-345-678');
    await app.tapText('Save');
    expect(find.text('W12-345-678'), findsOneWidget);

    await app.tap(find.byKey(const ValueKey('section.addItem')));
    await app.enter('Title', 'Uniform size');
    await app.tapText('Save');
    expect(find.text('Uniform size'), findsOneWidget);
    expect(find.text('1 of 3 done'), findsOneWidget);

    final steps = await tester.runAsync(() => app.book.activity(kind: ActivityKind.sectionStep));
    expect(steps!.map((s) => s.title).toSet(), {'References', 'Right to work share code'});
    for (final s in steps) {
      expect('${s.title} ${s.detail}', isNot(contains('W12')));
    }
    await app.close();
  });

  testWidgets('Udyoga proposes, you confirm: the draft is edited, then saved', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run(home: const _Propose(_page));

    await app.tapText('Propose');
    expect(find.text('Check the proposed section'), findsOneWidget);
    expect(find.textContaining('Udyoga found 4 items'), findsOneWidget);
    expect(await tester.runAsync(() => app.book.sections()), isEmpty, reason: 'nothing kept until saved');

    await app.tap(find.byKey(const ValueKey('draft.remove.2')));
    expect(find.text('DBS application'), findsNothing);
    await app.tap(find.byKey(const ValueKey('draft.save')));

    final sections = (await tester.runAsync(() => app.book.sections()))!;
    expect(sections.single.title, 'Pre-employment checks');
    expect(sections.single.origin, 'page');
    expect(sections.single.sourceUrl, 'https://jobs.example.com/offer');
    final items = (await tester.runAsync(() => app.book.sectionItems(sections.single.id)))!;
    expect(items.map((i) => i.title), [
      'Proof of identity (passport or driving licence)',
      'Right to work share code',
      'Two references',
    ]);
    expect(find.text('0 of 3 done'), findsOneWidget, reason: 'the saved section opens');
    await app.close();
  });

  testWidgets('No task list on the page: says so and offers a blank section', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run(home: const _Propose('About Sample Trust\nWe run hospitals in Exampletown.'));
    await app.tapText('Propose');
    expect(find.text('No task list found'), findsOneWidget);
    await app.tapText('Cancel');
    await app.close();
  });

  testWidgets('Start from a built-in template', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run(home: const SectionsPage());
    expect(find.text('No sections yet'), findsOneWidget);
    await app.tapText('Add a section');
    await app.tapText('From a template');
    await app.tap(find.byKey(const ValueKey('template.builtin.assessment-centre')));
    expect(find.text('Assessment centre tasks'), findsWidgets);
    expect(find.text('0 of 6 done'), findsOneWidget);
    await app.close();
  });

  testWidgets('Today: section items due show, and "See all 7" lists exactly 7', (tester) async {
    final app = AppHarness(tester)..desktop();
    final now = today();
    await app.open(
      seed: (book) => book.createSection(
        SectionDraft(
          title: 'Documents to send',
          items: [
            for (var i = 0; i < 7; i++) ItemDraft('Document $i', due: addDays(now, i % 3 - 1)),
            ItemDraft('Next month', due: addDays(now, 30)),
            ItemDraft('Sent', due: now, done: true),
          ],
        ),
      ),
    );
    await app.run(home: const TodayPage());

    expect(find.byType(SectionDueTile), findsNWidgets(5));
    await app.tapText('See all 7');
    expect(find.text('Section items due (7)'), findsOneWidget);
    final top = find.byType(Scaffold).last;
    expect(
      find.descendant(of: top, matching: find.byType(SectionDueTile), skipOffstage: false),
      findsNWidgets(7),
    );
    await app.close();
  });
}
