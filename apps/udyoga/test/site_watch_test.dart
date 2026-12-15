import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/domain/background.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_file.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/refresh.dart';
import 'package:udyoga/domain/site_watch.dart';

import 'support.dart';

const today = '2026-11-29';

/// A made-up HSC Jobs list page in the site's own markup (no real advert).
String hscPage(List<String> articles) =>
    '''
<html><body>
<div class="searchHeader-counter">Total Jobs : <span id="jcount">${articles.length} </span></div>
<div class="jobs">
${articles.join('\n')}
</div></body></html>''';

String hscArticle({
  required String id,
  required String title,
  String trust = 'Example-Health-&amp;-Social-Care-Trust',
  String band = 'Band-3',
  String category = 'Administration-&amp;-Clerical',
  String contract = 'Permanent',
  String area = 'Exampletown-Area',
  String salary = '<a href="/Information/8">Band 3</a>  (&#163;24,937 - &#163;26,598)',
  String closing = 'Mon, 14 December 2026 12:00 PM',
}) =>
    '''
<article class="job-result Standard" data-id="$id" data-category="$trust $band $category  $contract $area">
  <div class="job-result-org"><div class="job-result-header-title"><h2>
    <a class="font-black" href="/Job/$id/${title.toLowerCase().replaceAll(' ', '-')}">$title</a>
    <span class="label label-closing-tomorrow">Closes tomorrow</span>
  </h2></div>
  <div class="job-result-org-logo"><span class="job-ref pull-right">Ref: R$id</span></div></div>
  <div class="job-result-overview"><ul class="job-overview">
    <li><strong>Salary: </strong>$salary</li>
    <li><strong>Location: </strong>Example HSCT</li>
    <li><strong>Contract Type: </strong>$contract</li>
  </ul></div>
  <div class="job-result-closingapply"><div class="job-closing"><strong>Closing:</strong> $closing</div></div>
</article>''';

final samplePage = hscPage([
  hscArticle(id: '101', title: 'Administrative Assistant Band 3'),
  hscArticle(
    id: '102',
    title: 'Clerical Officer Band 4 Waiting List',
    band: 'Band-4',
    contract: 'To create a waiting list',
    salary: '<a href="/Information/8">Band 4</a>  (&#163;27,485 - &#163;30,162)',
  ),
  hscArticle(id: '103', title: 'Senior Nursing Assistant Band 3', category: 'Nursing-&amp;-Midwifery'),
  hscArticle(id: '104', title: 'Admin Assistant Band 3 Temporary', contract: 'Temporary'),
  hscArticle(
    id: '105',
    title: 'Project Officer Band 5',
    band: 'Band-5',
    salary: '<a href="/Information/8">Band 5</a>  (&#163;31,049 - &#163;37,796)',
  ),
]);

const band34 = SiteWatchRule(
  id: 'hsc-3-4',
  name: 'HSC Band 3-4',
  site: 'hscni',
  bands: ['3', '4'],
  contracts: ['Permanent', 'waiting list'],
);

http.Response ok(String body) => http.Response.bytes(utf8.encode(body), 200);

void main() {
  group('HSC Jobs page', () {
    test('every post is read with its band, contract, pay and closing day', () {
      final l = const HscJobsSite().parse(samplePage);
      expect(l.map((x) => x.id), ['101', '102', '103', '104', '105']);
      final a = l[1];
      expect(a.title, 'Clerical Officer Band 4 Waiting List');
      expect(a.url, 'https://jobs.hscni.net/Job/102/clerical-officer-band-4-waiting-list');
      expect(a.employer, 'Example Health & Social Care Trust');
      expect((a.band, a.bandCode), ('Band 4', '4'));
      expect(a.category, 'Administration & Clerical');
      expect(a.contract, 'To create a waiting list');
      expect(a.location, 'Example HSCT');
      expect(a.area, 'Exampletown Area');
      expect(a.reference, 'R102');
      expect((a.salaryMin, a.salaryMax), (27485, 30162));
      expect(a.closing, '2026-12-14');
    });

    test('a post becomes a job saying how it was found', () {
      final p = const HscJobsSite().parse(samplePage).first.toPosting(rules: ['HSC Band 3-4']);
      expect((p.source, p.sourceId, p.country, p.currency), ('hscni', '101', 'GB', 'GBP'));
      expect(p.description, contains('Contract: Permanent'));
      expect(p.description, contains('Found by your site watch: HSC Band 3-4'));
    });

    test('a link off the site is replaced by the post on the site', () {
      final page = hscPage([hscArticle(id: '9', title: 'X')])
          .replaceFirst('href="/Job/9/x"', 'href="https://evil.example/x"');
      expect(const HscJobsSite().parse(page).single.url, 'https://jobs.hscni.net/Job/9');
    });

    test('a page with no posts reads as none', () {
      expect(const HscJobsSite().parse('<html><body>Sorry</body></html>'), isEmpty);
    });

    test('closing days and band codes', () {
      expect(hscClosingDay('Closing: Mon, 1 March 2027 12:00 PM'), '2027-03-01');
      expect(hscClosingDay('Closing: soon'), isNull);
      expect(bandCodeOf('Band 8a'), '8a');
      expect(bandCodeOf('Band-3'), '3');
      expect(bandCodeOf('4'), '4');
      expect(bandCodeOf('Other'), '');
    });
  });

  group('University of Leeds feed', () {
    // Made-up items in the feed's own shape (no real advert).
    String item(String title, String ref, String category, String body) =>
        '''
<item>
  <title><![CDATA[$title ($ref)]]></title>
  <link>https://jobs.leeds.ac.uk/rss/click.aspx?ref=$ref</link>
  <guid>https://jobs.leeds.ac.uk/rss/click.aspx?ref=$ref</guid>
  <description><![CDATA[<p>$body</p><p>Closing Date: 13 Dec 2026</p><p>Salary: &#163;26,000 to &#163;28,500 per annum</p>]]></description>
  <category><![CDATA[$category]]></category>
  <pubDate>Fri, 27 Nov 2026 00:00:00 GMT</pubDate>
</item>''';
    final feed =
        '''<?xml version="1.0" encoding="UTF-8" ?>
<rss version="2.0"><channel><title>Jobs</title>
${item('Project Support Officer', 'EXAMP1001', 'Administrative and Clerical Support', 'This is a permanent post.')}
${item('Research Fellow', 'EXAMP1002', 'Research', 'A fixed-term post for 24 months.')}
<item><title>Off-site</title><link>https://evil.example/x</link></item>
</channel></rss>''';

    test('every post is read with its job area, pay, contract and days', () {
      final l = const LeedsUniSite().parse(feed);
      expect(l.map((x) => x.id), ['EXAMP1001', 'EXAMP1002'], reason: 'the off-site link is dropped');
      final a = l.first;
      expect(
        (a.title, a.reference, a.employer, a.location),
        ('Project Support Officer', 'EXAMP1001', 'University of Leeds', 'Leeds'),
      );
      expect(a.url, 'https://jobs.leeds.ac.uk/rss/click.aspx?ref=EXAMP1001');
      expect(a.category, 'Administrative and Clerical Support');
      expect((a.contract, l[1].contract), ('Permanent', 'Fixed term'));
      expect((a.salaryMin, a.salaryMax), (26000, 28500));
      expect((a.closing, a.posted), ('2026-12-13', '2026-11-27'));
      final p = a.toPosting();
      expect((p.posted, p.salaryText), ('2026-11-27', '£26,000 to £28,500 per annum'));
      expect(p.description, contains('This is a permanent post.'));
    });

    test('an admin rule keeps only the admin post', () {
      const rule = SiteWatchRule(
        id: 'l',
        name: 'Leeds admin',
        site: 'leeds-uni',
        categories: ['administrative'],
      );
      expect(const LeedsUniSite().parse(feed).where(rule.accepts).map((l) => l.id), ['EXAMP1001']);
    });

    test('a page that is not the feed is a feed problem', () {
      expect(() => const LeedsUniSite().parse('<html>'), throwsA(isA<FeedException>()));
    });

    test('dates in words', () {
      expect(dayIn('Closing Date: 05 Jan 2027'), '2027-01-05');
      expect(dayIn('Mon, 1 March 2027'), '2027-03-01');
      expect(dayIn('4 Decade 2026'), isNull);
    });
  });

  group('a watch rule', () {
    final listed = const HscJobsSite().parse(samplePage);
    List<String> kept(SiteWatchRule r) => [
      for (final l in listed)
        if (r.accepts(l)) l.id,
    ];

    test('Band 3 or 4, permanent or a waiting list', () {
      // 103 is Band 3 and permanent too: the bare rule keeps it.
      expect(kept(band34), ['101', '102', '103']);
    });

    test('job areas and title words narrow it', () {
      expect(kept(band34.copyWith(categories: ['administration'])), ['101', '102']);
      expect(kept(band34.copyWith(notWords: ['nursing'])), ['101', '102']);
      expect(kept(band34.copyWith(words: ['clerical officer'])), ['102']);
    });

    test('empty lists mean any', () {
      expect(kept(const SiteWatchRule(id: 'all', name: 'All', site: 'hscni')), listed.map((l) => l.id));
    });

    test('places must match the location or area', () {
      expect(kept(band34.copyWith(places: ['Exampletown'])), ['101', '102', '103']);
      expect(kept(band34.copyWith(places: ['Elsewhere'])), isEmpty);
    });

    test('JSON keeps every part', () {
      final back = SiteWatchRule.fromJson(band34.copyWith(words: ['admin'], on: false).toJson());
      expect(back.toJson(), band34.copyWith(words: ['admin'], on: false).toJson());
      expect(
        SiteWatchRule.fromJson({
          'id': 'x',
          'site': 'hscni',
          'bands': ['Band 3', 'nonsense'],
        }).bands,
        ['3'],
      );
    });
  });

  group('the watch run', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));

    test('one read per site, robots.txt first, only the rules that are on', () async {
      final asked = <String>[];
      final watch = SiteWatch(
        book.db,
        MockClient((r) async {
          asked.add(r.url.path);
          if (r.url.path == '/robots.txt') return http.Response('', 404);
          return ok(samplePage);
        }),
      );
      final r = await watch.run([
        band34,
        band34.copyWith(name: 'Second rule'),
        const SiteWatchRule(id: 'off', name: 'Off', site: 'hscni', on: false),
      ]);
      expect(asked, ['/robots.txt', '/Search']);
      expect(r.postings.map((p) => p.sourceId), ['101', '102', '103']);
      expect(r.rulesFor['hscni:101'], ['HSC Band 3-4', 'Second rule']);
      expect((r.asked, r.failed, r.listed), (1, 0, 5));
    });

    test('a page that lists nothing is a problem, not "no new posts"', () async {
      final r = await SiteWatch(book.db, MockClient((_) async => ok('<html></html>'))).run([band34]);
      expect((r.asked, r.failed), (1, 1));
      expect(r.problems.single, contains('listed no posts'));
    });

    test('a site Udyoga cannot read is named', () async {
      final r = await SiteWatch(
        book.db,
        MockClient((_) async => ok('')),
      ).run([const SiteWatchRule(id: 'x', name: 'Mystery', site: 'example')]);
      expect(r.asked, 0);
      expect(r.problems.single, contains('cannot read "example"'));
    });
  });

  group('in a refresh', () {
    late CareerBook book;
    setUp(() async {
      book = CareerBook(await Store.open(memoryDatabase()));
      await book.saveProfile(
        sampleProfile.copyWith(targets: sampleProfile.targets.copyWith(countries: ['GB'])),
      );
      await book.saveSiteWatchRule(band34);
    });

    MockClient site() => MockClient((r) async => r.url.host == 'jobs.hscni.net' ? ok(samplePage) : ok(''));

    test('new posts are saved, named in the report, and only once', () async {
      var now = DateTime(2026, 11, 29, 8);
      SiteWatch watch() => SiteWatch(book.db, site(), clock: () => now);
      var r = await Refresher(book, site(), feeds: const [], siteWatch: watch()).run(today: today);
      expect(r.siteHits.map((h) => h.title), [
        'Administrative Assistant Band 3',
        'Clerical Officer Band 4 Waiting List',
        'Senior Nursing Assistant Band 3',
      ]);
      expect(r.siteHits.first.rules, ['HSC Band 3-4']);
      expect(r.siteHits.first.closing, '2026-12-14');
      expect(r.feedsChecked, isTrue);
      expect(r.summary, contains('3 from your site watch'));

      now = now.add(const Duration(hours: 1));
      r = await Refresher(book, site(), feeds: const [], siteWatch: watch()).run(today: today, force: true);
      expect(r.siteHits, isEmpty, reason: 'already saved');
    });

    test('the notification names the first posts', () {
      final lines = [
        for (var i = 1; i <= 4; i++)
          HeadlessRefresh.siteHitLine((
            title: 'Post $i',
            employer: 'Trust',
            closing: '2026-12-0$i',
            rules: const [],
          )),
      ];
      expect(
        HeadlessRefresh.alertText(added: 4, due: 0, watched: lines),
        '4 new jobs to look at. Your site watch found: Post 1 (Trust, closes 2026-12-01); '
        'Post 2 (Trust, closes 2026-12-02); Post 3 (Trust, closes 2026-12-03) and 1 more.',
      );
    });
  });

  group('the career file', () {
    test('brings in site watches; a removed one stays removed', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      final s = CareerFileSettings.fromJson({
        'siteWatches': [band34.toJson()],
      });
      final r = await CareerFile(book).apply(s, today: today);
      expect(r.siteWatches, 1);
      expect((await book.siteWatchRules()).single.bands, ['3', '4']);

      await book.removeSiteWatchRule(band34.id);
      expect((await CareerFile(book).apply(s, today: today)).siteWatches, 0);
      expect(await book.siteWatchRules(), isEmpty);
    });
  });
}
