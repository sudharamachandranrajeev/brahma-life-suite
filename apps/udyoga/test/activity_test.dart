import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/mail.dart' show MailException;
import 'package:udyoga/domain/todos.dart';

import 'support.dart';

void main() {
  late CareerBook book;
  setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
  tearDown(() => book.db.close());

  test('a step is kept, newest first, with its rating and note, and syncs', () async {
    final first = await book.addStep(
      ActivityKind.search,
      'Searched care jobs near Exampletown',
      at: DateTime(2026, 12, 14, 9, 30),
    );
    final second = await book.addStep(
      ActivityKind.openPage,
      'Opened the job site',
      url: 'https://jobs.example/apply/7',
      applicationId: 'app-1',
      at: DateTime(2026, 12, 15, 10, 5, 7),
    );
    await book.attachFeedback(second, rating: 9, note: '  Long form, saved halfway.  ');

    final all = await book.activity();
    expect(all.map((s) => s.id), [second, first]);
    expect(all.first.at, '2026-12-15T10:05:07');
    expect((all.first.feedbackRating, all.first.feedbackNote), (5, 'Long form, saved halfway.'));
    expect((await book.activity(applicationId: 'app-1')).single.id, second);
    expect((await book.activity(kind: ActivityKind.search)).single.id, first);
    expect(ActivityKind.of('somethingNew'), ActivityKind.other);
    // Synced like every other row: queued for the server.
    final queued = await book.db.select(book.db.outbox).get();
    expect(queued.where((o) => o.entity == 'career_activity').map((o) => o.rowId).toSet(), {first, second});
  });

  test('feedback on a step that is gone is ignored', () async {
    await book.attachFeedback('no-such-step', rating: 3);
    expect(await book.activity(), isEmpty);
  });

  test('Log a call keeps who, when, outcome and next step, and can add a to-do', () async {
    final id = await book.logCall(
      who: 'Sam Sample, recruiter',
      when: '2026-12-15T14:30',
      outcome: 'Shortlisted for interview',
      nextStep: 'Send two references',
      applicationId: 'app-1',
      addTodo: true,
      todoDue: '2026-12-19',
      today: '2026-12-15',
    );
    final step = (await book.activity()).single;
    expect(step.id, id);
    expect(step.kind, ActivityKind.callLogged.name);
    expect(step.title, 'Call with Sam Sample, recruiter');
    expect(step.at, '2026-12-15T14:30:00');
    expect(step.detail, 'Outcome: Shortlisted for interview\nNext step: Send two references');
    final todo = (await book.todos()).single;
    expect((todo.title, todo.target), ('Send two references', '2026-12-19'));

    await book.logCall(who: 'Sample Trust HR', when: '2026-12-16T09:00', today: '2026-12-16');
    expect((await book.todos()).length, 1, reason: 'no to-do unless asked');
  });

  test('the journal exports as Markdown by day, with application, detail, link and rating', () async {
    final s1 = await book.addStep(
      ActivityKind.followUp,
      'Chased it up',
      applicationId: 'app-1',
      at: DateTime(2026, 12, 15, 11, 0),
    );
    await book.attachFeedback(s1, rating: 4, note: 'Quick reply');
    await book.addStep(
      ActivityKind.openPage,
      'Opened the job site',
      url: 'https://jobs.example/apply/7',
      applicationId: 'app-1',
      at: DateTime(2026, 12, 15, 10, 0),
    );
    await book.addStep(
      ActivityKind.practice,
      'Spoken practice round finished',
      detail: 'Care Assistant',
      at: DateTime(2026, 12, 14, 18, 0),
    );
    final md = journalMarkdown(
      await book.activity(),
      applications: {'app-1': 'Care Assistant at Sample Trust'},
      filter: 'Kind: Every kind',
    );
    expect(
      md,
      '# Udyoga journal\n'
      '\n'
      'Kind: Every kind\n'
      '\n'
      '## 2026-12-15\n'
      '\n'
      '- 11:00 **Follow-up**: Chased it up (Care Assistant at Sample Trust)\n'
      '  - How it went: 4 of 5. Quick reply\n'
      '- 10:00 **Opened a page**: Opened the job site (Care Assistant at Sample Trust)\n'
      '  - Link: https://jobs.example/apply/7\n'
      '\n'
      '## 2026-12-14\n'
      '\n'
      '- 18:00 **Interview practice**: Spoken practice round finished\n'
      '  - Care Assistant\n',
    );
    expect(journalMarkdown(const []), contains('No steps logged yet.'));
  });

  group('problem reports', () {
    test('personal details are stripped: names, addresses, links, paths, numbers, job and employer', () {
      final out = stripPersonal(
        'Sam Sample <sam.sample@example.com> could not apply for Care Assistant at Sample Trust: '
        'GET https://jobs.example/apply?ref=123&name=Sam failed (HTTP 403). Saved to '
        r'C:\Users\Sam Sample2\Documents\cv.pdf and C:/Users/Sam/cv.pdf and \\nas\sam\cv.pdf and '
        'file:///home/sam/cv.pdf and /home/sam/cv.pdf. See www.jobs.example/apply?who=sam. Call 07700 900123.',
        personal: ['Sam Sample', 'Care Assistant', 'Sample Trust'],
      );
      for (final leak in [
        'Sam Sample',
        'sam.sample',
        'example.com',
        'Care Assistant',
        'Sample Trust',
        '?ref',
        'name=Sam',
        '/apply',
        r'Users\Sam',
        '/home/sam',
        'Sample2',
        'Users/Sam',
        r'nas\sam',
        'who=sam',
        '07700',
        '900123',
      ]) {
        expect(out, isNot(contains(leak)), reason: leak);
      }
      expect(out, contains('https://jobs.example'), reason: 'the site stays, for the developer');
      expect(out, contains('HTTP 403'), reason: 'short technical facts stay');
      expect(out, contains('www.jobs.example'), reason: 'the site stays');
      expect(stripPersonal('x' * 500).length, 300);
    });

    test('a message written for the user is kept, with the mail server taken out', () async {
      await book.reportProblem(
        'mail',
        'Mail check failed',
        const MailException('Could not reach imap.mail.example for alex@example.org'),
        personal: ['alex@example.org', 'imap.mail.example'],
        now: DateTime.utc(2026, 12, 15, 8),
      );
      expect((await book.problemReports()).single.error, 'Could not reach [removed] for [removed]');
    });

    test('a report keeps kind, version, platform, time and a short error, and counts repeats', () async {
      final now = DateTime.utc(2026, 12, 15, 8);
      for (var i = 0; i < 2; i++) {
        await book.reportProblem(
          'mail',
          'Mail check failed',
          MailFailure('Login failed for alex@example.org on imap.mail.example'),
          personal: ['alex@example.org'],
          version: '0.12.0-beta.1',
          platform: 'windows',
          now: now.add(Duration(minutes: i)),
        );
      }
      final r = (await book.problemReports()).single;
      expect(r.kind, 'mail');
      expect(r.what, 'Mail check failed');
      expect(
        r.error,
        'MailFailure',
        reason: 'an unknown error keeps only its type: its text can quote personal details',
      );
      expect((r.version, r.platform, r.times), ('0.12.0-beta.1', 'windows', 2));
      expect(r.at, '2026-12-15T08:01:00.000Z');

      // Another day is another report.
      await book.reportProblem('mail', 'Mail check failed', 'x', now: now.add(const Duration(days: 1)));
      expect((await book.problemReports()).length, 2);
      final queued = await book.db.select(book.db.outbox).get();
      expect(queued.where((o) => o.entity == 'career_problem_reports').length, 2, reason: 'synced');
    });

    test('the queue is written to the chosen folder, kept up to date and cleared when fixed', () async {
      final dir = await Directory.systemTemp.createTemp('udyoga-reports-');
      addTearDown(() => dir.delete(recursive: true));
      expect(await book.writeProblemReports(), isNull, reason: 'no folder chosen');
      await book.db.setLocalSetting(reportsFolderKey, dir.path);
      await book.reportProblem(
        'browser',
        'A form was not understood: no boxes found',
        'Timed out on https://jobs.example/apply?who=alex@example.org',
        version: '0.12.0',
        platform: 'windows',
        now: DateTime.utc(2026, 12, 16, 8),
      );
      final file = File('${dir.path}${Platform.pathSeparator}$reportsFileName');
      final text = await file.readAsString();
      expect(text, contains('## A form was not understood: no boxes found'));
      expect(text, contains('- Error: Timed out on https://jobs.example'));
      expect(text, contains('- Version: 0.12.0'));
      expect(text, isNot(contains('alex@example.org')));
      expect(text, isNot(contains('who=')));
      expect(await book.clearProblemReports(), 1);
      expect(await book.problemReports(), isEmpty);
      expect(await file.readAsString(), contains('No open reports.'));
    });
  });
}

class MailFailure implements Exception {
  MailFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
