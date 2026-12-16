import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/companion.dart';
import 'package:udyoga/domain/companion_book.dart';
import 'package:udyoga/ui/coach_page.dart';

import 'app_harness.dart';

String _daysAgo(int n) => DateTime.now().subtract(Duration(days: n)).toIso8601String().substring(0, 10);

void main() {
  testWidgets('the Coach page shows how readiness changed since a snapshot', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (book) async {
        await book.addStories(
          [
            const StoryDraft(
              title: 'Weekend rota',
              action: 'Filled every shift.',
              competencies: ['teamwork'],
            ),
            const StoryDraft(
              title: 'Old test story',
              action: 'Did everything.',
              competencies: ['values', 'service', 'pressure'],
            ),
          ],
          source: 'manual',
          today: _daysAgo(0),
        );
        final rota = (await book.stories()).firstWhere((s) => s.title == 'Weekend rota');
        await book.saveStory(rota.copyWith(confirmed: true));
        await book.setPref(PrefKeys.readinessHistory, {
          _daysAgo(40): {'teamwork': 100},
          _daysAgo(10): {for (final c in competencyNames.keys) c: 0},
        });
      },
    );
    await app.run(home: const CoachPage());

    // One confirmed story: teamwork 50%, overall 50 / 12 rounded = 4. The
    // unchecked draft counts for nothing, and the page says so.
    expect(find.textContaining('Overall 4% ready, up 4 since'), findsOneWidget);
    expect(find.text('+50'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(competencyNames.length - 1));
    expect(find.text('1 draft story is not counted until you check it in Your stories.'), findsOneWidget);
    await app.close();
  });

  testWidgets('with no snapshot yet, the Coach page says when the trend starts', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open();
    await app.run(home: const CoachPage());
    expect(find.text('Overall 0% ready. Your trend shows here from tomorrow.'), findsOneWidget);
    expect(find.text('+25'), findsNothing);
    await app.close();
  });
}
