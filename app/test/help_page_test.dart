import 'package:brahma/app/session.dart';
import 'package:brahma/ui/help_page.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Sync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

void main() {
  test('filterHelpArticles filters by keyword and category', () {
    expect(filterHelpArticles(brahmaHelpArticles).length, brahmaHelpArticles.length);

    final storage = filterHelpArticles(brahmaHelpArticles, query: 'symlinks');
    expect(storage, hasLength(1));
    expect(storage.first.id, 'storage.cleaner');

    final securityOnly = filterHelpArticles(brahmaHelpArticles, category: 'Security');
    expect(securityOnly, isNotEmpty);
    expect(securityOnly.every((a) => a.category == 'Security'), isTrue);

    expect(filterHelpArticles(brahmaHelpArticles, query: 'no-such-topic-xyz'), isEmpty);
  });

  testWidgets('HelpPage searches, filters by category, and expands answers', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWithValue(brahmaIdentity),
          syncProvider.overrideWith(_Sync.new),
        ],
        child: const MaterialApp(home: HelpPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Help & FAQ'), findsOneWidget);
    expect(find.text('How do I use Quick Search (Ctrl+K)?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'symlinks');
    await tester.pumpAndSettle();
    expect(find.text('What does the Storage cleaner delete?'), findsOneWidget);
    expect(find.text('How do I use Quick Search (Ctrl+K)?'), findsNothing);

    await tester.tap(find.text('What does the Storage cleaner delete?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('never follows symlinks'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('How do I use Quick Search (Ctrl+K)?'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Security'));
    await tester.pumpAndSettle();
    expect(find.text('What does Sentinel check?'), findsOneWidget);
    expect(find.text('How do I use Quick Search (Ctrl+K)?'), findsNothing);

    await tester.enterText(find.byType(TextField), 'no-such-topic-xyz');
    await tester.pumpAndSettle();
    expect(find.text('No help topics match "no-such-topic-xyz".'), findsOneWidget);
  });
}
