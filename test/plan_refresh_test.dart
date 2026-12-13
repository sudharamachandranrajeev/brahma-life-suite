import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/domain/ats.dart';
import 'package:udyoga/domain/background.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/countries.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/profile.dart';
import 'package:udyoga/domain/recipes.dart';
import 'package:udyoga/domain/refresh.dart';
import 'package:udyoga/domain/search_plans.dart';

import 'support.dart';

const today = '2026-12-01';

/// A job site that answers each place with made-up postings, and records
/// what it was asked.
class _Feed extends JobFeed {
  _Feed(this.id, {this.countries = const {'GB', 'AE', 'IN'}, this.byPlace = const {}});
  @override
  final String id;
  final Set<String> countries;

  /// Place: the locations of the postings it answers with.
  final Map<String, List<String>> byPlace;
  final asked = <FeedQuery>[];

  @override
  String get name => 'Feed $id';
  @override
  bool get usesPlace => true;
  @override
  bool covers(FeedQuery q) => countries.contains(q.country) || q.country.isEmpty;

  @override
  Future<List<Posting>> search(FeedQuery q) async {
    asked.add(q);
    return [
      for (final (i, where) in (byPlace[q.place] ?? const <String>[]).indexed)
        Posting(
          source: id,
          sourceId: '${q.place}-$i',
          title: 'Clinical Informatics Nurse',
          company: 'Example Employer ${q.place} $i',
          location: where,
          country: q.country,
        ),
    ];
  }
}

void main() {
  late CareerBook book;
  setUp(() async {
    book = CareerBook(await Store.open(memoryDatabase()));
    await book.saveProfile(sampleProfile);
  });

  Future<void> plans() async {
    await book.savePlan(
      const SearchPlan(
        id: 'near',
        name: 'Near home',
        priority: PlanPriority.immediate,
        places: [HomeArea(place: 'Exampleton')],
        commuteMinutes: 60,
        commute: [CommuteStop('Sampleby', 25), CommuteStop('Farfield', 90)],
        countries: ['GB'],
        everyMinutes: 30,
      ),
    );
    await book.savePlan(
      const SearchPlan(
        id: 'gulf',
        name: 'Gulf backup',
        places: [HomeArea(place: 'Sandport')],
        countries: ['AE'],
        everyMinutes: 180,
      ),
    );
  }

  group('plans in a refresh', () {
    test('each due plan asks for its own places; jobs are tagged and the commute limit holds', () async {
      await plans();
      final feed = _Feed(
        'demo',
        byPlace: {
          'Exampleton': ['Sampleby', 'Farfield', 'Unknownville'],
          'Sandport': ['Sandport'],
        },
      );
      final r = await Refresher(book, quietClient(), feeds: [feed]).run(today: today);
      expect(feed.asked.map((q) => '${q.country}:${q.place}'), containsAll(['GB:Exampleton', 'AE:Sandport']));
      expect(
        feed.asked.where((q) => q.country.isEmpty),
        isEmpty,
        reason: 'plans tied to countries leave out the worldwide search',
      );
      expect(r.plansRun, ['Near home', 'Gulf backup'], reason: 'immediate first');
      final jobs = await book.db.select(book.db.jobListings).get();
      expect(jobs.map((j) => j.location), unorderedEquals(['Sampleby', 'Unknownville', 'Sandport']));
      expect(planIdsOf(jobs.firstWhere((j) => j.location == 'Sandport').plans), ['gulf']);
      expect(planIdsOf(jobs.firstWhere((j) => j.location == 'Sampleby').plans), ['near']);
      expect(r.immediateNew, 2);
      expect(HeadlessRefresh.urgentLines(r), ['2 on Near home']);
    });

    test('each plan keeps its own timing; another device sees the run and waits', () async {
      await plans();
      final feed = _Feed('demo');
      await Refresher(book, quietClient(), feeds: [feed]).run(today: today);
      final first = feed.asked.length;
      // Straight after: nothing is due.
      await Refresher(book, quietClient(), feeds: [feed]).run(today: today);
      expect(feed.asked.length, first);
      // 31 minutes on, as another device would see it: the immediate plan only.
      final ran = DateTime.now().toUtc().subtract(const Duration(minutes: 31));
      await book.recordPlanRun('near', PlanRun(ran: ran));
      feed.asked.clear();
      final r = await Refresher(book, quietClient(), feeds: [feed]).run(today: today);
      expect(r.plansRun, ['Near home']);
      expect(feed.asked.every((q) => q.country == 'GB'), isTrue);
    });

    test('a paused plan is skipped; Search now runs one plan and nothing else', () async {
      await plans();
      final gulf = (await book.searchPlans()).firstWhere((p) => p.id == 'gulf');
      await book.savePlan(gulf.copyWith(paused: true));
      final feed = _Feed('demo');
      final r = await Refresher(book, quietClient(), feeds: [feed]).run(today: today);
      expect(r.plansRun, ['Near home']);
      feed.asked.clear();
      final now = await Refresher(book, quietClient(), feeds: [feed]).run(today: today, onlyPlan: 'gulf');
      expect(now.plansRun, ['Gulf backup'], reason: 'Search now runs a paused plan too');
      expect(feed.asked.every((q) => q.country == 'AE'), isTrue);
    });

    test('a failed plan is tried again on the next tick', () async {
      await plans();
      final down = _Failing();
      final r = await Refresher(book, quietClient(), feeds: [down]).run(today: today);
      expect(r.problems.where((p) => p.startsWith('Near home, ')), isNotEmpty);
      expect((await book.planRun('near')).ran, isNull);
      expect((await book.planRun('near')).tried, isNotNull);
    });

    test('a quota-limited feed is asked at most hourly per plan, unless the person asks', () async {
      await book.savePlan(
        const SearchPlan(
          id: 'near',
          name: 'Near',
          places: [HomeArea(place: 'Exampleton')],
          countries: ['GB'],
          everyMinutes: 5,
        ),
      );
      final adzuna = _Feed('adzuna');
      await Refresher(book, quietClient(), feeds: [adzuna]).run(today: today);
      final first = adzuna.asked.length;
      await book.recordPlanRun(
        'near',
        PlanRun(ran: DateTime.now().toUtc().subtract(const Duration(minutes: 6))),
      );
      await Refresher(book, quietClient(), feeds: [adzuna]).run(today: today);
      expect(adzuna.asked.length, first);
      await Refresher(book, quietClient(), feeds: [adzuna]).run(today: today, onlyPlan: 'near');
      expect(adzuna.asked.length, greaterThan(first));
    });

    test('the employer watches keep pace with the busiest plan, at most hourly', () {
      expect(Refresher.extrasEvery(const [SearchPlan.byDefault]), feedInterval);
      expect(
        Refresher.extrasEvery(const [
          SearchPlan(id: 'a', name: 'A', everyMinutes: 30),
          SearchPlan(id: 'b', name: 'B', everyMinutes: 180),
        ]),
        const Duration(hours: 1),
      );
    });

    test('with no plans the default plan runs the old search, worldwide search included', () async {
      final feed = _Feed('demo');
      final r = await Refresher(book, quietClient(), feeds: [feed]).run(today: today);
      expect(r.plansRun, ['My search']);
      expect(feed.asked.where((q) => q.country.isEmpty), isNotEmpty);
    });
  });

  group('conditional requests', () {
    test('an ETag is sent back, and a 304 is an answer with nothing new', () async {
      final seen = <String?>[];
      final client = MockClient((req) async {
        seen.add(req.headers['if-none-match']);
        if (req.headers['if-none-match'] == 'W/"v1"') return http.Response('', 304);
        return http.Response('{"results": []}', 200, headers: {'etag': 'W/"v1"'});
      });
      final c = ConditionalClient(client, book.db, scope: 'near');
      final uri = Uri.https('api.example.org', '/jobs');
      expect((await c.get(uri)).statusCode, 200);
      expect((await c.get(uri)).statusCode, 304);
      expect(seen, [null, 'W/"v1"']);
      // Another plan asking the same thing reads it in full.
      final other = ConditionalClient(client, book.db, scope: 'gulf');
      expect((await other.get(uri)).statusCode, 200);
    });

    test('validators are forgotten after a day, so a full read happens daily', () async {
      var now = DateTime(2026, 12, 1, 9);
      String? sent;
      final client = MockClient((req) async {
        sent = req.headers['if-none-match'];
        return http.Response('{}', 200, headers: {'etag': 'W/"v1"'});
      });
      final c = ConditionalClient(client, book.db, clock: () => now);
      final uri = Uri.https('api.example.org', '/jobs');
      await c.get(uri);
      now = now.add(const Duration(hours: 25));
      await c.get(uri);
      expect(sent, isNull);
    });

    test('a feed that gets 304 counts as answered, not failed', () async {
      final client = MockClient((_) async => http.Response('', 304));
      final r = await Refresher(
        book,
        client,
        feeds: [AdzunaFeed(client, appId: 'id', appKey: 'key')],
      ).run(today: today);
      expect(r.feedsChecked, isTrue);
      expect(r.problems.where((p) => p.contains('Adzuna')), isEmpty);
    });

    test('an ATS board that answers 304 is neither a failure nor a full read', () async {
      final ats = AtsClient(MockClient((_) async => http.Response('', 304)));
      expect(
        () => ats.jobs(const AtsBoard(AtsKind.greenhouse, 'example'), employer: 'E'),
        throwsA(isA<NotModified>()),
      );
    });
  });

  group('job boards that stay links only', () {
    const boards = ['bayt.com', 'www.gulftalent.com', 'www.naukri.com', 'uk.indeed.com', 'www.linkedin.com'];

    test('are never fetched by the polite fetcher or the conditional client', () async {
      var asked = 0;
      final client = MockClient((_) async {
        asked++;
        return http.Response('', 200);
      });
      for (final host in boards) {
        expect(isFetchDenied(host), isTrue, reason: host);
        await expectLater(
          PoliteFetcher(book.db, client).get(Uri.https(host, '/jobs')),
          throwsA(isA<FetchDenied>()),
        );
        await expectLater(
          ConditionalClient(client, book.db).get(Uri.https(host, '/jobs')),
          throwsA(isA<FetchDenied>()),
        );
      }
      expect(asked, 0);
    });

    test('appear in the code only as portal links, never as a request', () {
      final request = RegExp(r'Uri\.(https?|parse)\([^)]*(bayt|gulftalent|naukri|indeed|linkedin)\.');
      final hits = [
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
          if (f.path.endsWith('.dart'))
            for (final (i, line) in f.readAsLinesSync().indexed)
              if (request.hasMatch(line)) '${f.path}:${i + 1}',
      ];
      expect(hits, isEmpty);
      // The portals are still there to open in the browser.
      expect(Country.of('AE')!.portals.map((p) => p.name), containsAll(['Bayt', 'GulfTalent']));
      expect(Country.of('IN')!.portals.map((p) => p.name), contains('Naukri'));
    });
  });

  test('Workday "postedOn" gives a posted day', () {
    final at = DateTime(2026, 12, 10);
    expect(AtsClient.workdayPosted('Posted Today', today: at), '2026-12-10');
    expect(AtsClient.workdayPosted('Posted Yesterday', today: at), '2026-12-09');
    expect(AtsClient.workdayPosted('Posted 3 Days Ago', today: at), '2026-12-07');
    expect(AtsClient.workdayPosted('Posted 30+ Days Ago', today: at), isNull);
  });

  test('a full board read is told apart from a page of it', () {
    const gh = AtsBoard(AtsKind.greenhouse, 'x');
    const wd = AtsBoard(AtsKind.workday, 'x', host: 'x.example', site: 'jobs');
    expect(AtsClient.isComplete(gh, 500), isTrue);
    expect(AtsClient.isComplete(wd, 20), isFalse);
    expect(AtsClient.isComplete(wd, 7), isTrue);
  });
}

class _Failing extends _Feed {
  _Failing() : super('down');
  @override
  Future<List<Posting>> search(FeedQuery q) async => throw const SocketException('offline');
}
