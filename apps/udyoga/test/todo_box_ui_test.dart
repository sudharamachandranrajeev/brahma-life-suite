import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/todos.dart';

import 'app_harness.dart';

void main() {
  test('a to-do points at the links and the app places in its text', () {
    final p = todoPointers(
      'Get a key\nFree. Request at https://example.org/api/about then paste it in Udyoga Settings > Job sites > '
      'Keys. See (https://example.com/x).',
    );
    expect(p.links, ['https://example.org/api/about', 'https://example.com/x']);
    expect(p.places, ['Settings']);
    expect(todoPointers('Plain words, 3 > 2 and nothing else').places, isEmpty);
  });

  testWidgets('the to-do box sets the status, picks a date, and goes to the place it names', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) => b.importTodos([
        const SeedTodo(
          id: 'key',
          title: 'Get a job-site key',
          notes: 'Add the person in Udyoga Contacts > People.',
          due: '2026-12-05',
        ),
      ], today: '2026-12-01'),
    );
    await app.run();
    await app.go('Growth');

    await app.tapText('Get a job-site key');
    expect(find.byKey(const Key('todo-status')), findsOneWidget);
    expect(find.text('Go to Contacts'), findsOneWidget);

    await app.tapText('Dropped');
    await app.tapText('No date');
    await app.tapText('Save');
    var t = (await tester.runAsync(app.book.todos))!.single;
    expect((t.status, t.target), ('dropped', null));
    expect(find.text('Get a job-site key'), findsNothing, reason: 'dropped is off the open list');

    await app.tapText('Show done and dropped');
    await app.tapText('Get a job-site key');
    await app.tapText('Doing');
    await app.tapText('Tomorrow');
    await app.tapText('Save');
    t = (await tester.runAsync(app.book.todos))!.single;
    expect(t.status, 'doing');
    expect(t.target, isNotNull);

    await app.tapText('Get a job-site key');
    await app.tapText('Go to Contacts');
    expect(find.byKey(const Key('todo-status')), findsNothing, reason: 'the box closes');
    expect(find.text('Add contact'), findsWidgets, reason: 'Contacts is showing');
    await app.close();
  });
}
