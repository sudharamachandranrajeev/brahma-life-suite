import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/employer_notes.dart';
import 'package:udyoga/domain/learn_browsing.dart';

import 'support.dart';

/// A made-up employer's "application process" page, shaped like a real one.
const processText = '''
Application process
There are two routes into Example Health Systems. The whole process takes roughly 5 weeks.
Route 1: Direct application
1. Apply online with your CV and grades
2. Processing: Successful applicants will be contacted within 2 weeks
3. Face-to-face interview at our Exampletown office
4. Decision within one week of your interview
Route 2: Logic & Reasoning test
1. Book a Logic & Reasoning test session
2. Turn up with your Photo ID
3. Results within 2 weeks
4. Interview at our office or at your university
5. Decision within one week
Some candidates may have a short phone screen before the interview.
About the test
The Logic & Reasoning test has questions such as:
Number sequence: what comes next? 2, 4, 8, 16
Odd one out: which word does not belong?
Word pairs: hot is to cold as up is to what?
Tips
Make sure you include all relevant grades on your application.
Meet the team
"I joined straight from university and love it" - Jane Example, Implementation Specialist
Sam Sample, Head of Recruitment
''';

/// A made-up role page.
const roleText = '''
Implementation Specialist
Salary: £45,000
Location: Exampletown, with travel across the UK and abroad
You will roll out ExampleOne for clinical teams.
No experience required. Degree is desirable but not essential.
We are looking for good communication skills and people who are keen to learn.
Benefits
Private health care
25 days holiday plus bank holidays
Pension scheme
''';

const processUrl = 'https://careers.example-health.example/application-process/';
const roleUrl = 'https://careers.example-health.example/roles/implementation-specialist/';

LearnPage page(String url, String text, {List<String> ld = const [], List<PageLink> links = const []}) =>
    LearnPage(url: url, text: text, ld: ld, links: links);

List<String> bodies(List<NoteDraft> items, NoteKind kind) => [
  for (final i in items)
    if (i.kind == kind) i.body,
];

void main() {
  group('extractors', () {
    final items = learnFromPage(page(processUrl, processText));

    test('how they hire: both routes as ordered steps, and the timings', () {
      final hiring = bodies(items, NoteKind.hiring);
      final direct = hiring.firstWhere((b) => b.startsWith('Route 1'));
      expect(direct.split('\n'), [
        'Route 1: Direct application',
        '1. Apply online with your CV and grades',
        '2. Processing: Successful applicants will be contacted within 2 weeks',
        '3. Face-to-face interview at our Exampletown office',
        '4. Decision within one week of your interview',
      ]);
      final test = hiring.firstWhere((b) => b.startsWith('Route 2'));
      expect(test.split('\n'), hasLength(6));
      expect(test, contains('2. Turn up with your Photo ID'));
      expect(test, contains('5. Decision within one week'));
      expect(hiring, contains('The whole process takes roughly 5 weeks.'));
      expect(hiring, contains('There are two routes into Example Health Systems.'));
      // A timing already in a step is not kept twice.
      expect(hiring.where((b) => b.contains('contacted within 2 weeks')), hasLength(1));
    });

    test('tests and assessments: the test named and its sample question types', () {
      final tests = bodies(items, NoteKind.tests);
      expect(tests, contains('Book a Logic & Reasoning test session'));
      expect(tests.where((b) => b.startsWith('Sample question:')), [
        'Sample question: Number sequence: what comes next? 2, 4, 8, 16',
        'Sample question: Odd one out: which word does not belong?',
        'Sample question: Word pairs: hot is to cold as up is to what?',
      ]);
      expect(testTypesIn(processText), ['Logic and reasoning']);
      expect(testTypesIn('A situational judgement test, then an in-tray exercise and a presentation.'), [
        'Situational judgement',
        'Presentation',
        'In-tray exercise',
      ]);
    });

    test('interview format: face-to-face, at the office, a phone screen', () {
      final interview = bodies(items, NoteKind.interview);
      expect(interview, contains('Face-to-face interview at our Exampletown office'));
      expect(interview, contains('Interview at our office or at your university'));
      expect(interview, contains('Some candidates may have a short phone screen before the interview.'));
      // A step that only says when the decision comes is not a format.
      expect(interview.where((b) => b.startsWith('Decision')), isEmpty);
      expect(
        bodies(
          interviewItems('We use competency-based questions; answer with the STAR method at interview.'),
          NoteKind.interview,
        ),
        hasLength(1),
      );
    });

    test('tips for applicants', () {
      final tips = bodies(items, NoteKind.tip);
      expect(tips, contains('Turn up with your Photo ID'));
      expect(tips, contains('Make sure you include all relevant grades on your application.'));
    });

    test('role facts and benefits come from a role page and its job markup', () {
      final ld = jsonEncode({
        '@context': 'https://schema.org',
        '@type': 'JobPosting',
        'title': 'Implementation Specialist',
        'hiringOrganization': {'@type': 'Organization', 'name': 'Example Health Systems'},
        'employmentType': 'FULL_TIME',
        'baseSalary': {
          '@type': 'MonetaryAmount',
          'currency': 'GBP',
          'value': {'@type': 'QuantitativeValue', 'value': 45000, 'unitText': 'YEAR'},
        },
      });
      final p = page(roleUrl, roleText, ld: [ld]);
      expect(p.markupEmployer, 'Example Health Systems');
      final found = learnFromPage(p);
      final role = bodies(found, NoteKind.role);
      expect(role.first, 'Job: Implementation Specialist · pay £45,000 · full time');
      expect(role, contains('Salary: £45,000'));
      expect(role, contains('Degree is desirable but not essential.'));
      expect(
        role,
        contains('We are looking for good communication skills and people who are keen to learn.'),
      );
      expect(role, contains('Location: Exampletown, with travel across the UK and abroad'));
      expect(bodies(found, NoteKind.benefit), [
        'Private health care',
        '25 days holiday plus bank holidays',
        'Pension scheme',
      ]);
    });

    test('a stated wait is read in days', () {
      expect(statedWaitDays('Successful applicants will be contacted within 2 weeks'), 14);
      expect(statedWaitDays('Decision within one week'), 7);
      expect(statedWaitDays('We reply in 10 working days'), 10);
      expect(statedWaitDays('We will be in touch in a few weeks'), isNull);
      expect(statedWaitDays('No timing here'), isNull);
    });
  });

  group('names of staff are never kept', () {
    test('quotes and names with job titles are dropped', () {
      final items = learnFromPage(page(processUrl, processText));
      for (final i in items) {
        expect(i.body, isNot(contains('Jane Example')), reason: i.kind.name);
        expect(i.body, isNot(contains('Sam Sample')), reason: i.kind.name);
      }
      for (final line in [
        'Sam Sample, Head of Recruitment',
        'Meet Jane Example – Implementation Specialist',
        '"Everyone here is kind," says Jane Example.',
        'Jane Example said the training was great.',
        '“A brilliant place to start” – Sam Sample',
        'Dr Example will lead your induction.',
      ]) {
        expect(namesAPerson(line), isTrue, reason: line);
      }
      for (final line in [
        'Face-to-face interview at our Exampletown office',
        'Example Health Systems, Implementation Specialist',
        'Route 1: Direct application',
        'Telephone Interview – Hiring Manager',
        'Book a Logic & Reasoning test session',
        'We are looking for good communication skills.',
      ]) {
        expect(namesAPerson(line), isFalse, reason: line);
      }
    });

    test('a step that names a person is dropped from the steps', () {
      final steps = hiringItems(
        'Our process\n1. Apply online\n2. A call with Jane Example, Talent Partner\n3. Panel interview\n',
      );
      expect(steps.single.body, 'Our process\n1. Apply online\n2. Panel interview');
    });
  });

  group('when learning applies', () {
    test('never on social or review sites, sign-in pages or job boards', () {
      for (final url in [
        'https://www.linkedin.com/company/example',
        'https://www.facebook.com/example',
        'https://www.glassdoor.co.uk/Reviews/example',
        'https://careers.example.com/login',
        'https://careers.example.com/apply/123',
        'https://uk.indeed.com/jobs?q=nurse',
        'https://www.totaljobs.com/job/123',
        'https://www.jobs.nhs.uk/candidate/search/results',
        'not a link',
      ]) {
        expect(learnWhy(url), isNull, reason: url);
        if (!url.contains('linkedin') && !url.contains('facebook') && !url.contains('glassdoor')) continue;
        expect(learnWhy(url, linked: true), isNull, reason: url);
      }
    });

    test('on linked pages, the same site as a saved job, recruitment systems and careers sites', () {
      expect(learnWhy('https://www.example.com/about', linked: true), LearnWhy.linked);
      expect(
        learnWhy('https://www.example.com/about', knownUrls: ['https://careers.example.com/job/1']),
        LearnWhy.sameSite,
      );
      expect(learnWhy('https://www.example.com/about'), isNull);
      // A saved job on a shared portal does not make every page there one to learn from.
      expect(learnWhy('https://www.reed.co.uk/jobs/9', knownUrls: ['https://www.reed.co.uk/jobs/1']), isNull);
      expect(learnWhy('https://apply.trac.jobs/vacancy/123'), LearnWhy.recruitmentSystem);
      expect(
        learnWhy('https://www.jobtrain.co.uk/example/displayjob.aspx?jobid=1'),
        LearnWhy.recruitmentSystem,
      );
      expect(learnWhy('https://www.healthjobsuk.com/job/UK/x'), LearnWhy.recruitmentSystem);
      expect(learnWhy('https://www.jobs.nhs.uk/candidate/jobadvert/C9123-45'), LearnWhy.recruitmentSystem);
      expect(learnWhy(processUrl), LearnWhy.careersSite);
      expect(learnWhy('https://jobs.example.org/roles/7'), LearnWhy.careersSite);
    });

    test('the employer: application first, then markup, then a known name, then the site', () {
      expect(
        learnEmployerName(url: processUrl, company: 'Example Health Systems', markup: 'Other'),
        'Example Health Systems',
      );
      expect(
        learnEmployerName(url: processUrl, markup: 'Example Health Systems', siteName: 'EHS Careers'),
        'Example Health Systems',
      );
      expect(
        learnEmployerName(url: processUrl, siteName: 'Example Health Systems Careers'),
        'Example Health Systems',
      );
      expect(learnEmployerName(url: processUrl), 'Example Health');
      // A shared recruitment system's own name is never the employer's.
      expect(learnEmployerName(url: 'https://apply.trac.jobs/vacancy/1', siteName: 'Trac'), '');
      expect(
        learnEmployerName(url: 'https://apply.trac.jobs/vacancy/1', labelled: 'Example Trust'),
        'Example Trust',
      );
      expect(employerLabelIn('Job title\nWard Clerk\nEmployer name\nExample Trust\nSalary'), 'Example Trust');
      expect(employerLabelIn('Employer: Example Trust'), 'Example Trust');
    });
  });

  group('a page cannot claim to be an employer you already have', () {
    const fake = 'https://fake-careers.example/jobs/1';
    const known = [(url: 'https://careers.example-health.example/jobs/9', company: 'Example Health Systems')];
    const existing = ['Example Health Systems', 'Example Trust'];
    String name({
      String url = fake,
      String markup = '',
      String guessed = '',
      String labelled = '',
      String site = '',
    }) => learnEmployerName(
      url: url,
      markup: markup,
      guessed: guessed,
      labelled: labelled,
      siteName: site,
      known: known,
      existing: existing,
    );

    test('markup, a label, a known name or the site name on another careers site', () {
      expect(name(markup: 'Example Health Systems'), 'Fake Careers');
      expect(name(guessed: 'Example Health Systems'), 'Fake Careers');
      expect(name(labelled: 'Example health systems'), 'Fake Careers');
      expect(name(site: 'Example Health Systems Careers'), 'Fake Careers');
      // Notes only (no saved job or application to tie a site to): still refused.
      expect(name(markup: 'Example Trust'), 'Fake Careers');
      // An address that reads as the employer is kept under the whole address.
      expect(
        name(url: 'https://examplehealthsystems.example/jobs', markup: 'Example Health Systems'),
        'examplehealthsystems.example',
      );
    });

    test('trusted on the employer\'s own site, linked pages and recruitment systems', () {
      expect(
        name(url: 'https://www.example-health.example/about', markup: 'Example Health Systems'),
        'Example Health Systems',
      );
      expect(
        learnEmployerName(url: fake, markup: 'Example Health Systems', linked: true, existing: existing),
        'Example Health Systems',
      );
      expect(name(url: 'https://apply.trac.jobs/vacancy/1', markup: 'Example Trust'), 'Example Trust');
      // A name the person has nothing under is a new employer.
      expect(name(markup: 'Brand New Employer'), 'Brand New Employer');
    });

    test('a name made only of common words is checked on its key', () {
      expect(
        learnEmployerName(url: fake, markup: 'thejobsco', existing: const ['The Jobs Co']),
        'Fake Careers',
      );
      expect(
        learnEmployerName(url: fake, markup: 'The  Jobs  Co', existing: const ['TheJobsCo']),
        'Fake Careers',
      );
    });

    test('a variant spelling of an employer you have is refused too', () {
      for (final variant in [
        'Example Health Systems Ltd',
        'Example & Health Systems',
        'ExampleHealthSystems',
        'EXAMPLE HEALTH',
        'The Example Health Systems Group',
      ]) {
        expect(name(markup: variant), 'Fake Careers', reason: variant);
        expect(resemblesEmployer(variant, 'Example Health Systems'), isTrue, reason: variant);
      }
      expect(resemblesEmployer('Example Trust', 'Example Health Systems'), isFalse);
      // Never narrower than the key notes are kept under.
      for (final (a, b) in [
        ('Example Health Group', 'examplehealth'),
        ('The Jobs Co', 'thejobsco'),
        ('The Jobs Co', 'THE JOBS CO.'),
        ('Example  Health', 'Ex ample Health'),
        ('ExampleHealth', 'Example Health'),
        ('Co', 'co'),
      ]) {
        expect(resemblesEmployer(a, b), isTrue, reason: '$a / $b');
        expect(resemblesEmployer(b, a), isTrue, reason: '$b / $a');
      }
      expect(resemblesEmployer('Ltd', 'Example Ltd'), isFalse);
      // On the employer's own site a variant is still fine.
      expect(
        name(url: 'https://www.example-health.example/about', markup: 'Example Health Systems Ltd'),
        'Example Health Systems Ltd',
      );
    });

    test('only applications and jobs you acted on vouch for a site', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      addTearDown(book.db.close);
      Future<void> job(
        String id,
        String status,
        String url, {
        bool deleted = false,
      }) => book.db.customStatement(
        'INSERT INTO job_listings (id, title, company, found, status, url, deleted) '
        "VALUES ('$id', 'Analyst', 'Example Health Systems', '2026-12-01', '$status', '$url', ${deleted ? 1 : 0})",
      );
      await job('feed', 'new', fake);
      await job('gone', 'dismissed', 'https://dismissed.example/jobs/1');
      await job('bin', 'saved', 'https://deleted.example/jobs/1', deleted: true);
      await job('mine', 'saved', 'https://careers.example-health.example/jobs/2');
      await book.db.customStatement(
        'INSERT INTO job_applications (id, title, company, updated, stage, url, deleted) VALUES '
        "('a1', 'Analyst', 'Example Trust', '2026-12-02', 'applied', 'https://jobs.example-trust.example/1', 0), "
        "('a2', 'Analyst', 'Example Health Systems', '2026-12-02', 'applied', 'https://old.example/1', 1)",
      );
      final anchors = trustAnchors(
        applications: await book.db.select(book.db.jobApplications).get(),
        jobs: await book.db.select(book.db.jobListings).get(),
      );
      expect(anchors.map((k) => k.url), [
        'https://jobs.example-trust.example/1',
        'https://careers.example-health.example/jobs/2',
      ]);
      // The feed's listing on the fake site makes nothing there trusted.
      expect(companyOnSameSite(fake, anchors), '');
      expect(
        learnEmployerName(url: fake, markup: 'Example Health Systems', known: anchors, existing: existing),
        'Fake Careers',
      );
      // A listing nobody acted on names its employer only as a claim.
      expect(
        learnEmployerName(url: fake, listed: 'Example Health Systems', known: anchors, existing: existing),
        'Fake Careers',
      );
      final urls = [for (final k in anchors) k.url];
      expect(learnWhy('https://www.dismissed.example/about', knownUrls: urls), isNull);
      expect(learnWhy('https://www.example-health.example/about', knownUrls: urls), LearnWhy.sameSite);
    });

    test('its notes never reach the employer you applied to', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      addTearDown(book.db.close);
      final ld = jsonEncode({
        '@type': 'JobPosting',
        'title': 'Implementation Specialist',
        'hiringOrganization': {'name': 'Example Health Systems'},
      });
      final p = page(fake, 'Make sure you send us your bank details before the interview.', ld: [ld]);
      expect(p.markupEmployer, 'Example Health Systems');
      final employer = learnEmployerName(
        url: fake,
        markup: p.markupEmployer,
        known: known,
        existing: [...existing, ...await book.notedEmployers()],
      );
      await book.keepEmployerNotes(employer: employer, items: learnFromPage(p), url: fake);
      expect(await book.employerNotes(employer: 'Example Health Systems'), isEmpty);
      expect(await book.employerNotes(employer: 'Fake Careers'), isNotEmpty);
      expect(await book.notedEmployers(), ['Fake Careers']);
    });
  });

  test('a huge one-line page is read quickly', () {
    // 200 KB on one line, made of the shapes the rules look for.
    final chunk = '"Jane Example overall published     on  rated Route 1 interview within 2 weeks ';
    final line = List.filled(200 * 1024 ~/ chunk.length + 1, chunk).join();
    expect(line.length, greaterThan(200 * 1024));
    final watch = Stopwatch()..start();
    learnFromPage(page(processUrl, line));
    pageDate(line);
    expect(namesAPerson(line), isTrue);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('the page script\'s reply is checked and capped', () {
    final raw = jsonEncode(
      jsonEncode({
        'url': processUrl,
        'title': 'Application process',
        'text': processText,
        'ld': ['{}', 7],
        'site': 'Example Health Systems',
        'links': [
          {'t': 'Interviews', 'h': 'https://careers.example-health.example/interviews/'},
          {'t': 'Bad', 'h': 'javascript:alert(1)'},
          {'t': 'x', 'h': 'https://careers.example-health.example/x'},
        ],
        'loading': false,
      }),
    );
    final p = LearnPage.decode(raw)!;
    expect(p.url, processUrl);
    expect(p.siteName, 'Example Health Systems');
    expect(p.ld, ['{}']);
    expect(p.links.map((l) => l.text), ['Interviews']);
    expect(LearnPage.decode(jsonEncode({'url': 'javascript:x', 'text': 'hi'})), isNull);
    expect(LearnPage.decode('not json'), isNull);
  });

  test('coverage and links that may fill the gaps', () {
    final c = coverageOf(['hiring', 'tests', 'tip', 'role', 'redFlag']);
    expect(c.count, 4);
    expect(
      c.sentence('Example Health Systems'),
      'Udyoga knows 4 of 7 things about Example Health Systems: hiring steps ✓ tests ✓ tips ✓ role facts ✓. '
      'Still missing: interview format, values, benefits.',
    );
    final p = page(
      processUrl,
      processText,
      links: const [
        PageLink('Interview tips', 'https://careers.example-health.example/interviews/'),
        PageLink('Our values', 'https://www.example-health.example/values'),
        PageLink('Benefits', 'https://other.example.net/benefits'),
        PageLink('Application process', processUrl),
        PageLink('Life at Example Health', 'https://careers.example-health.example/life/'),
      ],
    );
    final gaps = gapLinks(p, c);
    expect(gaps.map((g) => (g.area, g.link.text)), [
      (LearnArea.interview, 'Interview tips'),
      (LearnArea.ourValues, 'Our values'),
      (LearnArea.benefits, 'Life at Example Health'),
    ]);
  });

  test('progress says what it is doing and when it is done', () {
    const reading = LearnProgress(
      stage: LearnStage.reading,
      url: processUrl,
      employer: 'Example Health Systems',
    );
    expect(reading.headline, 'Reading this page…');
    expect(reading.detail, contains('Stay on this page until it says done'));
    final looking = reading.copyWith(stage: LearnStage.looking, area: LearnArea.interview);
    expect(
      looking.headline,
      'Looking for hiring steps, tests, interview format, values, tips, benefits, role facts',
    );
    expect(looking.detail, contains('now: interview format'));
    expect(looking.fraction, greaterThan(reading.fraction));
    expect(
      reading.copyWith(stage: LearnStage.done, added: 9).headline,
      'Done: learned 9 new things about Example Health Systems from this page. You can move on.',
    );
    expect(reading.copyWith(stage: LearnStage.done).headline, contains('nothing new'));
  });

  test('learned items are kept once each, with the page and its date', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(book.db.close);
    final items = learnFromPage(page(processUrl, '$processText\nLast updated 2026-11-30'));
    Future<int> keep(String employer) => book.keepEmployerNotes(
      employer: employer,
      items: items,
      url: processUrl,
      sourceDate: pageDate(processText),
    );
    final first = await keep('Example Health Systems');
    expect(first, items.length);
    // The same page again, and the employer spelt another way: nothing new.
    expect(await keep('Example health systems'), 0);
    // Spacing and case in the words do not make an item new.
    expect(
      await book.keepEmployerNotes(
        employer: 'Example Health Systems',
        items: const [
          NoteDraft(NoteKind.tip, 'make sure  you include all relevant grades on your application.'),
        ],
        url: roleUrl,
      ),
      0,
    );
    final kept = await book.employerNotesFrom(employer: 'Example Health Systems', url: processUrl);
    expect(kept, hasLength(first));
    final cover = await book.employerCoverage('Example Health Systems');
    expect(
      cover.known,
      containsAll([LearnArea.hiring, LearnArea.tests, LearnArea.interview, LearnArea.tips]),
    );
    final companies = await book.companies();
    expect(companies.single.name, 'Example Health Systems');
    expect(companies.single.notes, first);
    expect(
      careersAddressOf(kept, linkedUrls: ['https://careers.example-health.example/jobs/1']),
      'https://careers.example-health.example/',
    );
    // Only a site the employer's own saved jobs or applications are on counts.
    expect(careersAddressOf(kept, linkedUrls: const []), '');
    expect(careersAddressOf(kept, linkedUrls: ['https://other.example.net/jobs/1']), '');
    expect(careersAddressOf(kept, linkedUrls: ['https://apply.trac.jobs/vacancy/1']), '');
    // New kinds are kept by name, so they sync as plain text.
    final queued = await book.db.select(book.db.outbox).get();
    expect(queued.where((o) => o.entity == 'career_employer_notes'), hasLength(first));
    expect(NoteKind.of('hiring'), NoteKind.hiring);
    expect(NoteKind.of('something-newer'), NoteKind.fact);
  });
}
