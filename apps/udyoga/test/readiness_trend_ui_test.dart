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
          ],
          source: 'manual',
          today: _daysAgo(0),
        );
        await book.setPref(PrefKeys.readinessHistory, {
          _daysAgo(40): {'teamwork': 100},
          _daysAgo(10): {for (final c in competencyNames.keys) c: 0},
        });
      },
    );
    await app.run(home: const CoachPage());

    // One draft: teamwork 25%, overall 25 / 12 rounded = 2.
    expect(find.textContaining('Overall 2% ready, up 2 since'), findsOneWidget);
    expect(find.text('+25'), findsOneWidget);
    expect(find.text('0'), findsNWidgets(competencyNames.length - 1));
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
