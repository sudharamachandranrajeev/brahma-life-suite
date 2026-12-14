import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/ats.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/expiry.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/pipeline.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/ui/archive_page.dart';

import 'app_harness.dart';
import 'support.dart';

const today = '2026-12-12';

Posting _post(
  String id, {
  String source = 'demo',
  String company = 'Example Employer',
  String country = 'GB',
  String? posted,
  String? closing,
  String url = '',
}) => Posting(
  source: source,
  sourceId: id,
  title: 'Ward Clerk $id',
  company: company,
  location: 'Exampletown',
  country: country,
  posted: posted,
  closing: closing,
  url: url,
);

void main() {
  late CareerBook book;
  setUp(() async {
    book = CareerBook(await Store.open(memoryDatabase()));
    await book.saveProfile(sampleProfile);
  });

  Future<Job> byId(String sourceId) async =>
      (await book.db.select(book.db.jobListings).get()).singleWhere((j) => j.sourceId == sourceId);

  group('expiry signals', () {
    test('a passed closing date or the age limit archives; an open one stays', () async {
      await book.importPostings(
        [
          _post('closed', closing: '2026-12-11'),
          _post('open', closing: '2026-12-12', posted: '2026-10-01'),
          _post('old-uk', posted: '2026-11-11'),
          _post('young-uk', posted: '2026-11-13'),
          _post('old-gulf', country: 'AE', posted: '2026-10-27'),
          _post('young-gulf', country: 'AE', posted: '2026-10-29'),
        ],
        sampleProfile,
        today: '2026-11-01',
      );
      final r = await book.expireJobs(today: today);
      expect(r.byWhy, {ExpiredWhy.closed: 1, ExpiredWhy.age: 2});
      expect((await byId('closed')).expiredWhy, ExpiredWhy.closed);
      expect((await byId('closed')).expired, today);
      expect((await byId('open')).expired, isNull);
      expect((await byId('old-uk')).expiredWhy, ExpiredWhy.age);
      expect((await byId('young-uk')).expired, isNull);
      expect((await byId('old-gulf')).expiredWhy, ExpiredWhy.age);
      expect((await byId('young-gulf')).expired, isNull);
    });

    test('a full board read drops what it no longer lists; a short read is not trusted', () async {
      await book.importPostings(
        [
          for (final id in ['a', 'b', 'c', 'd']) _post(id, source: 'greenhouse', posted: '2026-12-10'),
        ],
        sampleProfile,
        today: today,
      );
      // The last full read listed 10; this one lists 2: not trusted.
      const shortRead = CompleteList(source: 'greenhouse', employer: 'Example Employer', ids: {'a', 'b'});
      await book.db.setLocalSetting(shortRead.countKey, '10');
      expect((await book.expireJobs(today: today, complete: [shortRead])).expired, 0);
      // Now 2 against 2: trusted, so c and d are dropped.
      final r = await book.expireJobs(today: today, complete: [shortRead]);
      expect(r.byWhy, {ExpiredWhy.dropped: 2});
      expect((await byId('c')).expiredWhy, ExpiredWhy.dropped);
      expect((await byId('a')).expired, isNull);
    });

    test('a board read for another employer or source drops nothing', () async {
      await book.importPostings(
        [_post('x', source: 'lever', posted: '2026-12-10')],
        sampleProfile,
        today: today,
      );
      const other = CompleteList(source: 'lever', employer: 'Another Employer', ids: {});
      const otherSource = CompleteList(source: 'greenhouse', employer: 'Example Employer', ids: {});
      expect((await book.expireJobs(today: today, complete: [other, otherSource])).expired, 0);
    });

    test('a job dropped then listed again comes back', () async {
      await book.importPostings(
        [_post('a', source: 'greenhouse', posted: '2026-12-10')],
        sampleProfile,
        today: today,
      );
      await book.expireJobs(
        today: today,
        complete: [const CompleteList(source: 'greenhouse', employer: 'Example Employer', ids: {})],
      );
      expect((await byId('a')).expired, isNotNull);
      await book.importPostings(
        [_post('a', source: 'greenhouse', posted: '2026-12-10')],
        sampleProfile,
        today: today,
      );
      expect((await byId('a')).expired, isNull);
    });

    test('a page that says gone twice, a day apart, archives; once, or an error, does not', () async {
      final ids = await book.importPostings(
        [
          _post('gone', url: 'https://jobs.example.org/1', posted: '2026-12-10'),
          _post('flaky', url: 'https://jobs.example.org/2', posted: '2026-12-10'),
          _post('denied', url: 'https://www.linkedin.com/jobs/3', posted: '2026-12-10'),
        ],
        sampleProfile,
        today: today,
      );
      for (final id in ids) {
        await book.setJobStatus(id, 'saved');
      }
      final asked = <String>[];
      Future<bool?> probe(Uri u) async {
        asked.add(u.toString());
        return u.path == '/1' ? true : null;
      }

      final t0 = DateTime.utc(2026, 12, 12, 9);
      expect((await book.expireJobs(today: today, probe: probe, now: t0)).expired, 0);
      expect(asked, unorderedEquals(['https://jobs.example.org/1', 'https://jobs.example.org/2']));
      // Too soon to confirm.
      asked.clear();
      await book.expireJobs(today: today, probe: probe, now: t0.add(const Duration(hours: 2)));
      expect(asked, isEmpty);
      final r = await book.expireJobs(today: today, probe: probe, now: t0.add(const Duration(hours: 25)));
      expect(r.byWhy, {ExpiredWhy.gone: 1});
      expect((await byId('gone')).expiredWhy, ExpiredWhy.gone);
      expect((await byId('flaky')).expired, isNull);
    });

    test('added jobs (saved, or with an open application) are re-checked daily, 8 a run', () async {
      await book.importPostings(
        [
          for (var i = 0; i < 10; i++)
            _post('s$i', url: 'https://jobs.example.org/s$i', posted: '2026-12-10'),
          _post('applied', url: 'https://jobs.example.org/applied', posted: '2026-12-10'),
          _post('plain', url: 'https://jobs.example.org/plain', posted: '2026-12-10'),
        ],
        sampleProfile,
        today: today,
      );
      final jobs = await book.db.select(book.db.jobListings).get();
      Job j(String sourceId) => jobs.singleWhere((x) => x.sourceId == sourceId);
      for (var i = 0; i < 10; i++) {
        await book.setJobStatus(j('s$i').id, 'saved');
      }
      // Applying marks the job 'applied', so only the open application ties it in.
      await book.applyFor(j('applied'), today: today);
      final asked = <String>[];
      Future<bool?> probe(Uri u) async {
        asked.add(u.path);
        return false;
      }

      final t0 = DateTime.utc(2026, 12, 12, 9);
      expect((await book.expireJobs(today: today, probe: probe, now: t0)).checked, goneChecksPerRun);
      expect(asked.length, 8);
      // The rest on the next run, then nothing until a day has passed.
      asked.clear();
      await book.expireJobs(today: today, probe: probe, now: t0.add(const Duration(hours: 1)));
      expect(asked.length, 3);
      expect(asked, contains('/applied'));
      expect(asked, isNot(contains('/plain')));
      asked.clear();
      await book.expireJobs(today: today, probe: probe, now: t0.add(const Duration(hours: 2)));
      expect(asked, isEmpty);
      await book.expireJobs(today: today, probe: probe, now: t0.add(const Duration(hours: 25)));
      expect(asked.length, 8);
    });

    test('the polite probe reads 404, 410 and closed wording as gone, other errors as unknown', () async {
      Future<bool?> answer(int code, String body) async {
        final client = MockClient(
          (req) async => req.url.path == '/robots.txt' ? http.Response('', 404) : http.Response(body, code),
        );
        return politeGoneProbe(PoliteFetcher(book.db, client, sleep: (_) async {}))(
          Uri.https('jobs.example.org', '/job/${code}_${body.length}'),
        );
      }

      expect(await answer(404, ''), isTrue);
      expect(await answer(410, ''), isTrue);
      expect(await answer(200, '<p>This job is no longer accepting applications.</p>'), isTrue);
      expect(await answer(200, '<p>The vacancy has now closed.</p>'), isTrue);
      // NHS Jobs' wording on a closed advert.
      expect(
        await answer(200, '<p class="closing-date"><strong>This job is now closed</strong></p>'),
        isTrue,
      );
      expect(await answer(200, '<p>Apply now for this role.</p>'), isFalse);
      expect(await answer(500, ''), isNull);
    });

    test('a restored job is not archived again by its date; it can be archived by hand', () async {
      final ids = await book.importPostings(
        [_post('a', closing: '2026-12-01')],
        sampleProfile,
        today: '2026-11-20',
      );
      await book.expireJobs(today: today);
      await book.restoreJob(ids.single, today: today);
      expect((await book.expireJobs(today: today)).expired, 0);
      expect((await byId('a')).restored, today);
      await book.archiveJob(ids.single, today: today, why: ExpiredWhy.duplicate);
      expect((await byId('a')).expiredWhy, ExpiredWhy.duplicate);
    });
  });

  group('the archive', () {
    test('sorts each job by what was done and says so in one line', () async {
      final ids = await book.importPostings(
        [
          for (final id in ['applied', 'saved', 'viewed', 'untouched', 'withdrawn', 'dup']) _post(id),
        ],
        sampleProfile,
        today: '2026-12-01',
      );
      final byName = {
        for (final (i, id) in ['applied', 'saved', 'viewed', 'untouched', 'withdrawn', 'dup'].indexed)
          id: ids[i],
      };
      final a = await book.applyFor(await book.job(byName['applied']!), today: '2026-12-02', sent: true);
      await book.moveTo(a, Stage.interview, date: '2026-12-05');
      final w = await book.applyFor(await book.job(byName['withdrawn']!), today: '2026-12-02', sent: true);
      await book.moveTo(w, Stage.withdrawn, date: '2026-12-04');
      await book.setJobStatus(byName['saved']!, 'saved');
      await book.noteViewed(byName['viewed']!, today: '2026-12-03');
      await book.noteViewed(byName['viewed']!, today: '2026-12-03');
      for (final id in ids) {
        await book.archiveJob(
          id,
          today: today,
          why: id == byName['dup'] ? ExpiredWhy.duplicate : ExpiredWhy.closed,
        );
      }
      final archive = {for (final x in await book.jobArchive()) x.job.sourceId: x};
      expect(archive['applied']!.category, ArchiveCategory.applied);
      expect(archive['applied']!.feedback, 'Closed 12 Dec. You applied; it reached interview.');
      expect(archive['saved']!.category, ArchiveCategory.saved);
      expect(archive['saved']!.feedback, 'Closed 12 Dec. You saved it but did not apply.');
      expect(archive['viewed']!.category, ArchiveCategory.viewed);
      expect(archive['viewed']!.feedback, contains('You looked at it on 3 Dec'));
      expect(archive['viewed']!.job.viewed, '["2026-12-03"]');
      expect(archive['untouched']!.category, ArchiveCategory.untouched);
      expect(archive['withdrawn']!.category, ArchiveCategory.withdrawn);
      expect(archive['dup']!.category, ArchiveCategory.duplicate);
      expect(expiredUntouchedThisWeek(archive.values, today), 1);
      expect(expiredUntouchedThisWeek(archive.values, '2026-12-20'), 0);
      // The application goes on: still on the board.
      final apps = await book.db.select(book.db.jobApplications).get();
      expect(apps.map((x) => x.jobId), containsAll([byName['applied'], byName['withdrawn']]));
    });

    test('expired jobs leave the live lists but are never deleted', () async {
      final ids = await book.importPostings(
        [_post('a', closing: '2026-12-01')],
        sampleProfile,
        today: '2026-11-20',
      );
      await book.expireJobs(today: today);
      final row = await book.job(ids.single);
      expect(row.deleted, isFalse);
      expect(row.expired, today);
    });
  });

  testWidgets('the archive page filters by category and restores a job', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) async {
        await b.saveProfile(sampleProfile);
        final ids = await b.importPostings(
          [_post('one', closing: '2026-11-30'), _post('two', closing: '2026-11-30')],
          sampleProfile,
          today: '2026-11-20',
        );
        await b.setJobStatus(ids.first, 'saved');
        await b.expireJobs(today: today);
        // A third, still live.
        await b.importPostings([_post('live')], sampleProfile, today: isoDate(DateTime.now()));
      },
    );
    await app.run();
    await app.go('Jobs');
    expect(find.text('Ward Clerk live'), findsOneWidget);
    expect(find.text('Ward Clerk one'), findsNothing);
    await app.tap(find.byKey(const Key('jobs-archive')));
    expect(find.byType(ArchivePage), findsOneWidget);
    expect(find.text('Ward Clerk one'), findsOneWidget);
    expect(find.text('Ward Clerk two'), findsOneWidget);
    await app.tap(find.byKey(const ValueKey('archive-saved')));
    expect(find.text('Ward Clerk two'), findsNothing);
    expect(find.text('Closed 12 Dec. You saved it but did not apply.'), findsOneWidget);
    final one = (await tester.runAsync(() => b(app).db.select(b(app).db.jobListings).get()))!
        .singleWhere((j) => j.sourceId == 'one');
    await app.tap(find.byKey(ValueKey('archived.${one.id}.restore')));
    expect(find.text('Ward Clerk one'), findsNothing);
    final back = (await tester.runAsync(() => b(app).job(one.id)))!;
    expect(back.expired, isNull);
    expect(tester.takeException(), isNull);
    await app.close();
  });
}

CareerBook b(AppHarness app) => app.book;
