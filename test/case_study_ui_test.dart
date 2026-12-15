import 'package:brahma_core/brahma_core.dart' show today;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/case_study.dart';
import 'package:udyoga/domain/search_plans.dart';
import 'package:udyoga/ui/case_study_page.dart';
import 'package:udyoga/ui/today_page.dart';

import 'app_harness.dart';

void main() {
  testWidgets('Case study: start, steps from the records, pause stops the checks', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run(home: const CaseStudyPage());

    expect(find.text('Not started'), findsWidgets);
    expect(find.text(casePlanLimits), findsOneWidget, reason: 'says what the plan cannot express');
    await app.tap(find.byKey(const ValueKey('case.start')));

    expect(find.text('Running'), findsOneWidget);
    expect(find.byKey(const ValueKey('case.do.find')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('case.step.plan'))).data,
      'Plan saved. Add peak train and bus times to its commute table.',
    );
    expect(tester.widget<Text>(find.byKey(const ValueKey('case.step.find'))).data, '0 of 5 jobs saved');
    expect(
      tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('case.checkNow'))).onPressed,
      isNotNull,
    );

    // A finished step is logged once and asks how it went.
    await tester.runAsync(() async {
      final plan = (await app.book.searchPlans()).singleWhere((p) => p.id == casePlanId);
      await app.book.savePlan(plan.copyWith(commute: const [CommuteStop('Exampletown', 35)]));
    });
    await app.tap(find.byKey(const ValueKey('case.pause')));
    await app.tap(find.byKey(const ValueKey('case.resume')));
    expect(find.byKey(const ValueKey('activity.feedback')), findsOneWidget);
    final done = await tester.runAsync(() => app.book.activity(kind: ActivityKind.other));
    expect(done!.single.title, 'Case study: Set up the search plan done');

    await app.tap(find.byKey(const ValueKey('case.pause')));
    expect(find.text('Paused'), findsOneWidget);
    expect(find.textContaining('Paused: the case\'s search plan'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('case.checkNow'))).onPressed, isNull);
    final plan = await tester.runAsync(
      () async => (await app.book.searchPlans()).singleWhere((p) => p.id == casePlanId),
    );
    expect(plan!.paused, isTrue);
    await app.close();
  });

  testWidgets('Today: the case study week card shows while the case runs', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (book) async {
        await book.startCase(today: today());
        await book.addStep(ActivityKind.updateCheck, 'Morning check');
      },
    );
    await app.run(home: const TodayPage());
    expect(find.text('Case study this week'), findsOneWidget);
    expect(find.text('1 step done'), findsOneWidget);
    expect(find.byKey(const ValueKey('case.next')), findsOneWidget);
    await app.close();
  });
}
