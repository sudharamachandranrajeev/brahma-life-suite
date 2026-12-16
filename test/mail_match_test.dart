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

    test('by job title with the employer or the site it was applied on', () {
      final byEmployer = matchConfirmation(
        item(
          from: 'recruit@mail.example.net',
          body: 'Thank you for applying for Ward Clerk at Example Health.',
        ),
        [app('a1', url: '')],
      );
      expect(byEmployer!.because, ['it names the job, Ward Clerk', 'it names the employer, Example Health']);
      final bySite = matchConfirmation(item(subject: 'Application received: Ward Clerk', fromName: ''), [
        app('a1', company: 'Another Employer'),
      ]);
      expect(bySite!.because, [
        'it names the job, Ward Clerk',
        'it came from example.org, the site you applied on',
      ]);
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
      await keep(book, app('a1'));
      final page = await book.addStep(
        ActivityKind.submitSeen,
        'Thank you',
        applicationId: 'a1',
        at: DateTime(2026, 12, 9, 15),
      );
      final mail = item(subject: 'Application received: Ward Clerk');
      final lines = await book.matchConfirmationMails([mail]);
      expect(lines.single, contains('Ward Clerk at Example Health Trust and it moved to Applied'));
      final step = (await book.activity(kind: ActivityKind.mailMatched)).single;
      expect(step.applicationId, 'a1');
      expect(step.linkedId, page);
      expect(step.detail, contains('Matched because it names the job, Ward Clerk;'));
      expect(step.detail, contains('From: noreply@jobs.example.org'));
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
      await keep(book, app('a1', stage: 'interview'));
      await keep(book, app('a2', title: 'Porter', stage: 'rejected'));
      expect(
        await book.matchConfirmationMails([item(subject: 'Application received: Ward Clerk')]),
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
