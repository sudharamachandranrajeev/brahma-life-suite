// Confirmation e-mails matched to applications (plan A3 step log): what
// reads as a confirmation, how a mail is matched (and when it is not), the
// step with its reasons and link, the move to Applied, undo, and the mail
// check that finds them. Every name and address is made up; no network.
import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/mail.dart';
import 'package:udyoga/domain/mail_match.dart';
import 'package:udyoga/domain/mail_sync.dart';
import 'package:udyoga/domain/pipeline.dart';

import 'fake_mail.dart';
import 'support.dart';

JobApplication app(
  String id, {
  String title = 'Ward Clerk',
  String company = 'Example Health Trust',
  String url = 'https://www.jobs.example.org/apply/1',
  String reference = '',
  String stage = 'preparing',
}) => JobApplication(
  id: id,
  hlc: '',
  deleted: false,
  title: title,
  company: company,
  location: '',
  url: url,
  stage: stage,
  followUpNote: '',
  reference: reference,
  notes: '',
  updated: '2026-12-01',
);

MailItem item({
  String from = 'noreply@jobs.example.org',
  String fromName = 'Example Jobs',
  String subject = 'Thank you for your application',
  String body = '',
  String id = '<m1@jobs.example.org>',
}) => MailItem(
  messageId: id,
  from: from,
  fromName: fromName,
  to: const [me],
  subject: subject,
  body: body,
  date: DateTime.utc(2026, 12, 10, 9),
);

Future<void> keep(CareerBook book, JobApplication a) =>
    book.save(book.db.jobApplications, a.toCompanion(false), a.id);

void main() {
  group('reading a confirmation', () {
    test('subjects worth reading in full, and what counts as a confirmation', () {
      expect(mightConfirm('Application received: Ward Clerk'), isTrue);
      expect(mightConfirm('Thank you for applying'), isTrue);
      expect(mightConfirm('Your weekly newsletter'), isFalse);
      expect(looksLikeConfirmation('Thank you for your application', ''), isTrue);
      expect(
        looksLikeConfirmation('Ward Clerk', 'We have received your application for Ward Clerk.'),
        isTrue,
      );
      expect(
        looksLikeConfirmation(
          'Your application',
          'Unfortunately you have not been shortlisted on this occasion.',
        ),
        isFalse,
      );
      expect(looksLikeConfirmation('Your application', 'We would like to invite you to interview.'), isFalse);
      expect(looksLikeConfirmation('Team update', 'Rota for next week'), isFalse);
    });

    test('interview invitations and rejections are not confirmations', () {
      for (final body in [
        'Thank you for your application. We would like to invite you to attend an interview.',
        'Thank you for your application. We are inviting you to an assessment day.',
        'Thank you for your application. We will not be taking your application forward.',
        'Thank you for applying. You have not been selected for interview.',
        'Thank you for your application. We have decided not to progress your application.',
        'Thank you for your application. We will not be progressing it further.',
      ]) {
        expect(looksLikeConfirmation('Your application', body), isFalse, reason: body);
      }
      expect(looksLikeConfirmation('Hello', 'We have received your CV.'), isFalse);
      expect(looksLikeConfirmation('Hello', 'We have received your application.'), isTrue);
    });

    test('a bare "thank you" subject is not worth reading', () {
      expect(mightConfirm('Thank you'), isFalse);
      expect(mightConfirm('Thanks for your order'), isFalse);
      expect(mightConfirm('Thank you for your application'), isTrue);
    });

    test('shared job sites, and each GOV.UK service as a site of its own', () {
      expect(isSharedPortal('noreply@jobs.nhs.uk'), isTrue);
      expect(isSharedPortal('noreply@notifications.service.gov.uk'), isTrue);
      expect(isSharedPortal('acme.wd3.myworkdayjobs.com'), isTrue);
      expect(isSharedPortal('noreply@jobs.example.org'), isFalse);
      expect(siteOf('noreply@notifications.service.gov.uk'), 'notifications.service.gov.uk');
      expect(siteOf('apply.civil-service-jobs.service.gov.uk'), 'civil-service-jobs.service.gov.uk');
    });

    test('a broken character code in an HTML mail is kept as written, never an error', () {
      expect(htmlToText('<p>A &#99999999; B &#55296; C &#65;</p>'), 'A &#99999999; B &#55296; C A');
    });

    test('the site of an address or host', () {
      expect(siteOf('noreply@jobs.example.org'), 'example.org');
      expect(siteOf('www.jobs.nhs.uk'), 'jobs.nhs.uk');
      expect(siteOf('noreply@jobs.nhs.uk'), 'jobs.nhs.uk');
      expect(siteOf('careers.example.co.uk'), 'example.co.uk');
    });
  });

  group('matching', () {
    test('by reference alone', () {
      final m = matchConfirmation(item(body: 'Your reference is REF-4471.'), [
        app('a1', reference: 'REF-4471', title: 'Porter'),
        app('a2'),
      ]);
      expect(m!.application.id, 'a1');
      expect(m.because.first, 'it quotes your reference REF-4471');
    });

    test('by job title with the employer or the site it was applied on: a suggestion either way', () {
      final byEmployer = matchConfirmation(
        item(
          from: 'recruit@mail.example.net',
          body: 'Thank you for applying for Ward Clerk at Example Health.',
        ),
        [app('a1', url: '')],
      );
      expect(byEmployer!.because, ['it names the job, Ward Clerk', 'it names the employer, Example Health']);
      expect(byEmployer.sure, isFalse, reason: 'names in a mail can be forged');
      final bySite = matchConfirmation(item(subject: 'Application received: Ward Clerk', fromName: ''), [
        app('a1', company: 'Another Employer'),
      ]);
      expect(bySite!.because, [
        'it names the job, Ward Clerk',
        'it came from example.org, the site you applied on',
      ]);
      expect(bySite.sure, isFalse, reason: 'a sender address can be forged');
    });

    test("the employer's own site counts", () {
      final m = matchConfirmation(
        item(
          from: 'noreply@careers.example-health.org',
          fromName: '',
          subject: 'Application received: Ward Clerk',
        ),
        [app('a1', company: 'Another Employer', url: 'https://www.jobs.nhs.uk/apply/1')],
        employerSites: {
          'a1': {'example-health.org'},
        },
      );
      expect(m!.sure, isFalse);
      expect(m.because, contains("it came from example-health.org, the employer's own site"));
    });

    test('bare public suffixes and shared application systems are nobody\'s site', () {
      expect(siteOf('noreply@nhs.uk'), '');
      expect(siteOf('co.uk'), '');
      expect(siteOf('jobs@trust-a.jobtrain.co.uk'), 'jobtrain.co.uk');
      expect(isSharedPortal('noreply@trust-a.jobtrain.co.uk'), isTrue);
      expect(isSharedPortal('alerts@example.myworkdayjobs.com'), isTrue);
    });

    test('a forged sender name and body never move it: a suggestion at most', () {
      final m = matchConfirmation(
        item(
          from: 'jobs@attacker.example',
          fromName: 'Example Health Trust',
          subject: 'Application received: Ward Clerk',
          body: 'Thank you for applying to Example Health Trust. Reference REF.',
        ),
        [app('a1', reference: 'REF')],
      );
      expect(m!.sure, isFalse);
    });

    test('short references, or ones with no digit, do not match alone', () {
      final elsewhere = item(from: 'x@elsewhere.example', fromName: '', subject: 'Application received');
      for (final ref in ['AB12', 'ABCDEF']) {
        expect(
          matchConfirmation(item(from: 'x@elsewhere.example', fromName: '', body: 'Reference: $ref'), [
            app('a1', reference: ref, company: 'Other Employer'),
          ]),
          isNull,
          reason: ref,
        );
      }
      expect(
        matchConfirmation(item(from: elsewhere.from, fromName: '', body: 'Reference: REF-4471'), [
          app('a1', reference: 'REF-4471', company: 'Other Employer'),
        ])!.sure,
        isTrue,
      );
    });

    test('on a job site many employers share, the employer or reference must be named', () {
      final nhs = app('a1', url: 'https://www.jobs.nhs.uk/apply/1');
      expect(
        matchConfirmation(
          item(from: 'noreply@jobs.nhs.uk', fromName: 'NHS Jobs', subject: 'Received: Ward Clerk'),
          [nhs],
        ),
        isNull,
      );
      final m = matchConfirmation(
        item(
          from: 'noreply@jobs.nhs.uk',
          fromName: 'NHS Jobs',
          subject: 'Received: Ward Clerk',
          body: 'Your application to Example Health Trust has been received.',
        ),
        [nhs],
      );
      expect(m!.sure, isFalse);
      expect(
        m.because,
        contains('it came from jobs.nhs.uk, the job site you applied on (many employers use it)'),
      );
    });

    test('a mail naming another employer, or a longer job title, is not matched', () {
      expect(
        matchConfirmation(
          item(
            subject: 'Application received: Ward Clerk',
            body: 'Thank you for applying to Other Hospital.',
          ),
          [app('a1')],
          knownEmployers: ['Other Hospital', 'Example Health Trust'],
        ),
        isNull,
      );
      expect(
        matchConfirmation(item(subject: 'Application received: Senior Ward Clerk'), [app('a1')]),
        isNull,
      );
      final m = matchConfirmation(item(subject: 'Application received: Ward Clerk Receptionist'), [
        app('a1'),
        app('a2', title: 'Ward Clerk Receptionist'),
      ]);
      expect(m!.application.id, 'a2');
    });

    test('never guesses: a job title alone, two equal fits, or nothing in common', () {
      expect(
        matchConfirmation(item(from: 'x@elsewhere.example', fromName: '', subject: 'Received: Ward Clerk'), [
          app('a1', company: 'Another Employer'),
        ]),
        isNull,
      );
      expect(
        matchConfirmation(item(subject: 'Application received: Ward Clerk'), [app('a1'), app('a2')]),
        isNull,
      );
      expect(matchConfirmation(item(subject: 'Application received'), [app('a1', company: 'Other')]), isNull);
    });
  });

  group('on the records', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));
    tearDown(() => book.db.close());

    test('logs why, links the confirmation page, moves to Applied, and undo puts it back', () async {
      await keep(book, app('a1', reference: 'REF-4471'));
      final page = await book.addStep(
        ActivityKind.submitSeen,
        'Thank you',
        applicationId: 'a1',
        at: DateTime(2026, 12, 9, 15),
      );
      final mail = item(subject: 'Application received: Ward Clerk', body: 'Your reference is REF-4471.');
      final lines = await book.matchConfirmationMails([mail]);
      expect(lines.single, contains('Ward Clerk at Example Health Trust and it moved to Applied'));
      final step = (await book.activity(kind: ActivityKind.mailMatched)).single;
      expect(step.applicationId, 'a1');
      expect(step.linkedId, page);
      expect(step.detail, contains('Matched because it quotes your reference REF-4471;'));
      expect(step.detail, contains('From: example.org'));
      expect(step.detail, isNot(contains('noreply@')));
      expect(step.detail, isNot(contains('Subject')));
      expect(step.detail, contains('Confirms the confirmation page you saw on'));
      var a = await book.application('a1');
      expect((a.stage, a.applied), ('applied', '2026-12-10'));

      // Seen again (the next check, another device): matched once.
      expect(await book.matchConfirmationMails([mail]), isEmpty);

      expect(await book.undoMailMatch(step.id), isTrue);
      a = await book.application('a1');
      expect((a.stage, a.applied), ('preparing', null));
      expect(await book.activity(kind: ActivityKind.mailMatched), isEmpty);
      // An undone match stays undone.
      expect(await book.matchConfirmationMails([mail]), isEmpty);
    });

    test('an application further on keeps its stage; closed ones are not matched', () async {
      await keep(book, app('a1', stage: 'interview', reference: 'REF-4471'));
      await keep(book, app('a2', title: 'Porter', stage: 'rejected'));
      expect(
        await book.matchConfirmationMails([
          item(subject: 'Application received: Ward Clerk', body: 'Reference REF-4471'),
        ]),
        hasLength(1),
      );
      final a = await book.application('a1');
      expect(a.stage, 'interview');
      final step = (await book.activity(kind: ActivityKind.mailMatched)).single;
      expect(step.detail, isNot(contains('Moved to Applied')));
      expect(step.linkedId, isNull);
      expect(await book.undoMailMatch(step.id), isFalse);
      expect((await book.application('a1')).stage, 'interview');
      expect(await book.matchConfirmationMails([item(subject: 'Received: Porter', id: '<m2@x>')]), isEmpty);
    });

    test('undo keeps the Applied event once the application has moved on', () async {
      await keep(book, app('a1', reference: 'REF-4471'));
      await book.matchConfirmationMails([
        item(subject: 'Application received: Ward Clerk', body: 'Reference REF-4471'),
      ]);
      final step = (await book.activity(kind: ActivityKind.mailMatched)).single;
      await book.moveTo('a1', Stage.interview, date: '2026-12-14');
      expect(await book.undoMailMatch(step.id), isFalse);
      expect((await book.application('a1')).stage, 'interview');
      final e = await (book.db.select(
        book.db.jobEvents,
      )..where((x) => x.id.equals(mailMatchEventId(step.id)))).getSingle();
      expect(e.deleted, isFalse);
    });

    test('a suggestion waits: Yes, I applied moves it; Not this one drops it', () async {
      await keep(book, app('a1', url: ''));
      final forged = item(
        from: 'jobs@attacker.example',
        fromName: 'Example Health Trust',
        subject: 'Application received: Ward Clerk',
      );
      final lines = await book.matchConfirmationMails([forged]);
      expect(lines.single, contains('may confirm'));
      expect((await book.application('a1')).stage, 'preparing', reason: 'nothing moves on its own');
      var step = (await book.activity(kind: ActivityKind.mailMatched)).single;
      expect(isMailSuggestion(step), isTrue);
      expect(step.detail, contains('From: attacker.example'));

      expect(await book.confirmMailMatch(step.id), isTrue);
      expect((await book.application('a1')).stage, 'applied');
      step = (await book.activity(kind: ActivityKind.mailMatched)).single;
      expect(isMailSuggestion(step), isFalse);
      expect(step.title, 'Confirmation e-mail: Ward Clerk');
      expect(step.detail, contains('You confirmed it.'));

      await keep(book, app('a2', title: 'Porter', url: ''));
      await book.matchConfirmationMails([
        item(
          from: forged.from,
          fromName: forged.fromName,
          subject: 'Application received: Porter',
          id: '<m3@x>',
        ),
      ]);
      final porter = (await book.activity(kind: ActivityKind.mailMatched)).firstWhere(isMailSuggestion);
      expect(await book.undoMailMatch(porter.id), isFalse);
      expect((await book.application('a2')).stage, 'preparing');
      expect((await book.activity(kind: ActivityKind.mailMatched)).where(isMailSuggestion), isEmpty);
    });
  });

  test('the mail check reads confirmation-like mail in full, matches it and keeps no copy', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(book.db.close);
    final server = FakeMailServer();
    final service = MailService(
      book,
      MemorySecretStore(),
      server,
      clock: () => DateTime.utc(2026, 12, 12, 9),
    );
    await service.saveAccount(
      ChannelAccount.preset('gmail', me, name: 'Alex Example'),
      password: server.password,
    );
    await keep(book, app('a1', reference: 'HSC-123'));
    String raw(String id, String from, String subject, String body) => [
      'From: $from',
      'To: $me',
      'Subject: $subject',
      'Date: Thu, 10 Dec 2026 09:00:00 +0000',
      'Message-ID: $id',
      'MIME-Version: 1.0',
      'Content-Type: text/plain; charset=utf-8',
      '',
      body,
      '',
    ].join('\r\n');
    server.inbox.add(1, raw('<n1@example.com>', 'news@example.com', 'Weekly offers', 'Buy now'));
    server.inbox.add(
      2,
      raw(
        '<c2@jobs.example.org>',
        'Example Jobs <noreply@jobs.example.org>',
        'Application confirmation',
        'Thank you for your application. Reference: HSC-123.',
      ),
    );
    final r = await service.syncDue(force: true);
    expect(r.added, 0);
    expect(r.matched.single, contains('Ward Clerk'));
    expect(server.fullyRead, [2]);
    expect(await book.db.select(book.db.messages).get(), isEmpty);
    expect((await book.application('a1')).stage, Stage.applied.id);
    final step = (await book.activity(kind: ActivityKind.mailMatched)).single;
    expect(step.detail, contains('it quotes your reference HSC-123'));
    expect(step.detail, isNot(contains('Thank you for your application')));
  });

  test(
    'the mail check reads at most 30, from the sites applied on first, none too big, past a bad one',
    () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      addTearDown(book.db.close);
      final server = FakeMailServer();
      final service = MailService(
        book,
        MemorySecretStore(),
        server,
        clock: () => DateTime.utc(2026, 12, 12, 9),
      );
      await service.saveAccount(ChannelAccount.preset('gmail', me), password: server.password);
      await keep(book, app('a1', reference: 'HSC-123'));
      String raw(String id, String from, String subject, String body, {bool html = false}) => [
        'From: $from',
        'To: $me',
        'Subject: $subject',
        'Date: Thu, 10 Dec 2026 09:00:00 +0000',
        'Message-ID: $id',
        'MIME-Version: 1.0',
        'Content-Type: text/${html ? 'html' : 'plain'}; charset=utf-8',
        '',
        body,
        '',
      ].join('\r\n');
      // The oldest is from the site applied on; 35 newer ones are not.
      server.inbox.add(
        1,
        raw(
          '<c1@jobs.example.org>',
          'noreply@jobs.example.org',
          'Application received',
          'Reference: HSC-123.',
        ),
      );
      for (var u = 2; u <= 36; u++) {
        server.inbox.add(u, raw('<o$u@shop.example>', 'news@shop.example', 'Order confirmed', 'Thanks'));
      }
      // Too big to read in full, and an HTML mail with a broken character code.
      server.inbox.add(
        37,
        raw('<big@jobs.example.org>', 'noreply@jobs.example.org', 'Application received', 'x' * 1000100),
      );
      server.inbox.add(
        38,
        raw(
          '<bad@jobs.example.org>',
          'noreply@jobs.example.org',
          'Application received',
          '<p>&#99999999;</p>',
          html: true,
        ),
      );
      final r = await service.syncDue(force: true);
      expect(server.fullyRead, hasLength(maxConfirmationReads));
      expect(server.fullyRead, contains(1));
      expect(server.fullyRead, contains(38));
      expect(server.fullyRead, isNot(contains(37)));
      expect(r.matched.single, contains('Ward Clerk'));
      expect((await book.application('a1')).stage, Stage.applied.id);
    },
  );

  test('with no open application, no mail is read in full', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(book.db.close);
    final server = FakeMailServer();
    final service = MailService(
      book,
      MemorySecretStore(),
      server,
      clock: () => DateTime.utc(2026, 12, 12, 9),
    );
    await service.saveAccount(ChannelAccount.preset('gmail', me), password: server.password);
    server.inbox.add(1, 'From: noreply@jobs.example.org\r\nSubject: Application received\r\n\r\nThanks\r\n');
    await book.save(
      book.db.jobApplications,
      app('a1', stage: 'withdrawn').toCompanion(false).copyWith(deleted: const Value(false)),
      'a1',
    );
    final r = await service.syncDue(force: true);
    expect(r.matched, isEmpty);
    expect(server.fullyRead, isEmpty);
  });
}
