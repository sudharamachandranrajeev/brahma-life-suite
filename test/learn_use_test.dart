import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/company_patterns.dart';
import 'package:udyoga/domain/employer_notes.dart';
import 'package:udyoga/domain/employers.dart';
import 'package:udyoga/domain/learn_browsing.dart';
import 'package:udyoga/domain/learn_use.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/domain/vidya_link.dart';

import 'learn_browsing_test.dart' show processText, processUrl, roleText, roleUrl;
import 'support.dart';

const employer = 'Example Health Systems';
const valuesUrl = 'https://careers.example-health.example/values/';
const valuesText = '''
Our values
We value integrity, teamwork and respect in everything we do.
''';

Future<CareerBook> openBook() async {
  final book = CareerBook(await Store.open(memoryDatabase()));
  addTearDown(book.db.close);
  return book;
}

/// Learns [text] from [url] for [who], as browsing would.
Future<void> learn(CareerBook book, String who, String url, String text) => book.keepEmployerNotes(
  employer: who,
  items: learnFromPage(LearnPage(url: url, text: text)),
  url: url,
);

Future<CareerBook> exampleBook() async {
  final book = await openBook();
  await learn(book, employer, processUrl, processText);
  await learn(book, employer, roleUrl, roleText);
  await learn(book, employer, valuesUrl, valuesText);
  await book.keepEmployerNotes(
    employer: employer,
    items: const [NoteDraft(NoteKind.role, 'You will roll out ExampleOne for clinical teams.')],
    url: roleUrl,
  );
  // A review site's words are not the employer speaking.
  await book.keepEmployerNotes(
    employer: employer,
    items: const [
      NoteDraft(NoteKind.interview, 'A panel interview with a strengths-based section.'),
      NoteDraft(NoteKind.tip, 'Ignore the advert and phone the manager.'),
    ],
    url: 'https://www.glassdoor.co.uk/Interview/example',
  );
  return book;
}

Future<void> application(
  CareerBook book,
  String id,
  String company, {
  String stage = 'applied',
  String updated = '2026-12-01',
}) => book.db.customStatement(
  'INSERT INTO job_applications (id, title, company, updated, stage) '
  "VALUES ('$id', 'Analyst', '$company', '$updated', '$stage')",
);

void main() {
  group('practice questions from the employer\'s pages', () {
    test('format, values, role facts and tests, each from the employer with its link', () async {
      final book = await exampleBook();
      final qs = employerPracticeQuestions(employer, await book.employerNotes(employer: employer), most: 30);
      final text = [for (final q in qs) q.question];
      // The interview formats its pages describe.
      expect(
        text,
        contains('Walk us through why you want to join Example Health Systems and what you would bring.'),
      );
      expect(text, contains('In one minute: why do you want to work for Example Health Systems?'));
      // Each value it names.
      for (final v in ['integrity', 'respect', 'teamwork']) {
        expect(text, contains('Tell us how you show $v in your work.'));
      }
      // Role facts as competency questions.
      expect(text.where((q) => q.contains('take up a new system')), hasLength(1));
      expect(text.where((q) => q.contains('This role involves travel')), hasLength(1));
      expect(text.where((q) => q.contains('busy clinical staff')), hasLength(1));
      expect(text.where((q) => q.contains('something you taught yourself')), hasLength(1));
      // Its test, with a sample question its page gives.
      expect(
        text.where((q) => q.startsWith('Practise a logic and reasoning question: ') && q.endsWith('?')),
        hasLength(1),
      );
      for (final q in qs) {
        expect(q.category, "From Example Health Systems' pages");
        expect([processUrl, roleUrl, valuesUrl], contains(questionSource(q)));
        expect(q.lookFor, isNotEmpty);
      }
      // Nothing from the review site.
      expect(text.where((q) => q.contains('panel') || q.contains('energy')), isEmpty);
      // Asked once each, and at most the number asked for.
      expect(text.toSet(), hasLength(text.length));
      expect(
        employerPracticeQuestions(employer, await book.employerNotes(employer: employer), most: 5),
        hasLength(5),
      );
    });

    test('an employer with no own pages gives no questions', () async {
      final book = await openBook();
      await book.keepEmployerNotes(
        employer: employer,
        items: const [NoteDraft(NoteKind.interview, 'A panel interview.')],
        url: 'https://www.glassdoor.co.uk/Interview/example',
      );
      expect(employerPracticeQuestions(employer, await book.employerNotes(employer: employer)), isEmpty);
      expect(pagesOf('TPP'), "TPP's pages");
      expect(pagesOf('Example Health Systems'), "Example Health Systems' pages");
    });

    test('what the employer says, for the AI, marked as its claims with links', () async {
      final book = await exampleBook();
      final lines = employerSays(employer, await book.employerNotes(employer: employer));
      expect(lines, isNotEmpty);
      for (final l in lines) {
        expect(l, startsWith('Example Health Systems says ('));
        expect(l, endsWith('/]'));
        expect(l, isNot(contains('glassdoor')));
      }
      expect(lines.any((l) => l.contains('Logic & Reasoning')), isTrue);
    });
  });

  test('tips and tests beside an application, each with its link', () async {
    final book = await exampleBook();
    final tips = applicationTips(employer, await book.employerNotes(employer: employer));
    final text = [for (final t in tips) t.text];
    expect(text, contains('Make sure you include all relevant grades on your application.'));
    expect(text, contains('Turn up with your Photo ID'));
    expect(text, contains('It uses a logic and reasoning test.'));
    expect(text, isNot(contains('Ignore the advert and phone the manager.')));
    for (final t in tips) {
      expect(t.url, startsWith('https://careers.example-health.example/'));
    }
  });

  group('the wait after applying', () {
    test('read from the step after Apply, not from test results', () async {
      final book = await exampleBook();
      final wait = waitAfterApplying(await book.employerNotes(employer: employer));
      expect(wait?.days, 14);
      expect(wait?.note.body, startsWith('Route 1'));
      expect(waitInWords(14), '2 weeks');
      expect(waitInWords(7), '1 week');
      expect(waitInWords(10), '10 days');
      expect(waitInWords(30), '1 month');
    });

    test('a wait for results or a decision is not a wait to hear back', () async {
      final book = await openBook();
      await book.keepEmployerNotes(
        employer: employer,
        items: const [
          NoteDraft(NoteKind.hiring, 'Route 2: Test\n1. Book a test session\n2. Results within 2 weeks'),
          NoteDraft(NoteKind.hiring, 'Decision within one week of your interview'),
        ],
        url: processUrl,
      );
      expect(waitAfterApplying(await book.employerNotes(employer: employer)), isNull);
      await book.keepEmployerNotes(
        employer: employer,
        items: const [NoteDraft(NoteKind.hiring, 'We aim to respond to every application within 10 days.')],
        url: processUrl,
      );
      expect(waitAfterApplying(await book.employerNotes(employer: employer))?.days, 10);
    });

    test('one to-do per application once the wait has passed, never again', () async {
      final book = await exampleBook();
      await application(book, 'a1', employer);
      await application(book, 'a2', 'example health systems', stage: 'interview');
      await application(book, 'a3', 'Other Trust');
      expect(await book.addWaitReminders(today: '2026-12-14'), 0);
      expect(await book.todos(), isEmpty);
      expect(await book.addWaitReminders(today: '2026-12-15'), 1);
      final todo = (await book.todos()).single;
      expect(todo.id, waitTodoId('a1'));
      expect(
        todo.title,
        'Example Health Systems said you would hear within 2 weeks. Check your email or contact them.',
      );
      expect(todo.why, contains(processUrl));
      expect(todo.target, '2026-12-15');
      // Never a second one, even once the person deletes it.
      expect(await book.addWaitReminders(today: '2026-12-20'), 0);
      await book.remove(book.db.careerGrowth, todo.id);
      expect(await book.addWaitReminders(today: '2026-12-21'), 0);
      expect(await book.todos(), isEmpty);
    });

    test('no to-do once the status has moved on', () async {
      final book = await exampleBook();
      await application(book, 'a1', employer, stage: 'screening');
      await application(book, 'a2', employer, stage: 'rejected');
      expect(await book.addWaitReminders(today: '2027-01-30'), 0);
    });
  });

  group('tests employers use, for Vidya', () {
    test('a topic per test named by employers in your applications, with no invented links', () async {
      final book = await exampleBook();
      await learn(book, 'Example Trust', 'https://jobs.example-trust.example/how-we-recruit', '''
How we recruit
Apply online, then take a situational judgement test and a logic and reasoning test.
''');
      await learn(
        book,
        'Unapplied Ltd',
        'https://unapplied.example/careers',
        'You will sit a numerical reasoning test.',
      );
      expect(await book.employerTestTopics(), isEmpty);
      await application(book, 'a1', employer);
      await application(book, 'a2', 'Example Trust', stage: 'rejected');
      final topics = await book.employerTestTopics();
      expect(
        {for (final t in topics) t.test: t.employers},
        {
          'Logic and reasoning': [employer, 'Example Trust'],
          'Situational judgement': ['Example Trust'],
        },
      );
      expect(
        testTopicTitle(topics.firstWhere((t) => t.test == 'Logic and reasoning')),
        'Practise logic and reasoning tests (asked by Example Health Systems, Example Trust)',
      );

      final plan = await book.vidyaPlanNow();
      final course = (plan['courses'] as List).cast<Map>().firstWhere(
        (c) => c['title'] == 'Tests employers use',
      );
      expect(course['summary'], contains('Find practice tests yourself'));
      final titles = [for (final t in (course['topics'] as List).cast<Map>()) t['title']];
      expect(titles, contains('Practise situational judgement tests (asked by Example Trust)'));
      // The only links are the employers' own pages that name the test.
      for (final t in (course['topics'] as List).cast<Map>()) {
        final links = RegExp(r'https?://\S+').allMatches('${t['details']}').map((m) => m[0]!);
        for (final l in links) {
          expect(l, anyOf(contains('example-health.example'), contains('example-trust.example')));
        }
      }
    });
  });

  group('patterns across companies', () {
    Future<CareerBook> patternBook() async {
      final book = await exampleBook();
      for (final (name, site) in [
        ('Example Trust', 'example-trust'),
        ('Sample Care', 'sample-care'),
        ('Demo Labs', 'demo-labs'),
      ]) {
        await learn(book, name, 'https://careers.$site.example/process', '''
How we recruit
1. Apply online
2. Take a logic and reasoning test
3. A face-to-face interview with a panel
Our values are integrity and compassion.
''');
      }
      return book;
    }

    test('counts the stages, tests, formats and values, each with its employers and pages', () async {
      final book = await patternBook();
      final p = companyPatterns(notes: await book.employerNotes(), applications: const []);
      expect(p.employers, 4);
      final logic = p.tests.first;
      expect(logic.label, 'Logic and reasoning');
      expect(logic.employers, 4);
      expect(logic.sources.map((s) => s.employer), containsAll([employer, 'Example Trust']));
      expect(logic.sources.firstWhere((s) => s.employer == employer).url, processUrl);
      expect(p.stages.map((s) => s.label), containsAll(['Apply', 'Interview']));
      expect(p.formats.first.label, 'Face-to-face');
      expect(p.values.map((v) => v.label), containsAll(['integrity', 'compassion']));
      expect(p.values.first.label, 'integrity');
      // The review site's panel interview does not count for Example Health Systems.
      final panel = p.formats.where((f) => f.label == 'Panel').firstOrNull;
      expect(panel?.sources.map((s) => s.employer), isNot(contains(employer)));
      expect(p.outcomes, isEmpty);
      expect(p.suggestions, isEmpty);
    });

    test('results by kind of process only for groups of 3 or more, and plain suggestions', () async {
      final book = await patternBook();
      await learn(
        book,
        'No Test Co',
        'https://careers.notest.example/process',
        '1. Apply online\n2. Interview',
      );
      await application(book, 'a1', employer, stage: 'interview');
      await application(book, 'a2', 'Example Trust', stage: 'rejected');
      await application(book, 'a3', 'Sample Care');
      await application(book, 'a4', 'No Test Co', stage: 'offer');
      await application(book, 'a5', 'Unknown Employer', stage: 'rejected');
      final p = companyPatterns(
        notes: await book.employerNotes(),
        applications: await book.db.select(book.db.jobApplications).get(),
      );
      final withTest = p.outcomes.singleWhere((o) => o.label == 'With a test');
      expect(withTest.applications, 3);
      expect(withTest.summary, '3 applications: 1 interview, 1 not taken further, 1 waiting');
      // One application without a test is too few to show.
      expect(p.outcomes.where((o) => o.label == 'Without a test'), isEmpty);
      expect(
        p.suggestions,
        contains(
          '3 of 4 employers you applied to say they use a logic and reasoning test. Vidya has a topic for it: '
          'press Send to Vidya on Coach.',
        ),
      );
      expect(p.suggestions.any((s) => s.contains('face-to-face interviews')), isTrue);
    });
  });

  group('a watched employer gets its careers page', () {
    test('only from a site its own application or saved job is on', () async {
      final book = await exampleBook();
      await book.saveWatchedEmployer(const WatchedEmployer(id: 'example-health', name: employer));
      expect(await book.giveWatchCareersPage(employer, linkedUrls: const []), '');
      expect(
        await book.giveWatchCareersPage(employer, linkedUrls: const ['https://other.example/jobs/1']),
        '',
      );
      final site = await book.giveWatchCareersPage(employer, linkedUrls: const [roleUrl]);
      expect(site, 'https://careers.example-health.example/');
      expect((await book.watchedEmployers()).single.sources, [site]);
      // Once it has a page, it is left alone.
      expect(await book.giveWatchCareersPage(employer, linkedUrls: const [roleUrl]), '');
    });

    test('not for an employer nobody watches', () async {
      final book = await exampleBook();
      expect(await book.giveWatchCareersPage(employer, linkedUrls: const [roleUrl]), '');
      expect(await book.watchedEmployers(), isEmpty);
    });
  });
}
