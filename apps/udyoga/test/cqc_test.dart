import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/companies_house.dart';
import 'package:udyoga/domain/cqc.dart';
import 'package:udyoga/domain/employer_check.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/occupations.dart' show socMatches;
import 'package:udyoga/domain/ods.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/sponsors.dart';

import 'support.dart';

// Every provider, place and number here is made up.

const _ns =
    'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
    'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0" '
    'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"';

String _cell(String v) =>
    v.isEmpty ? '<table:table-cell/>' : '<table:table-cell><text:p>$v</text:p></table:table-cell>';

String _row(List<String> cells) => '<table:table-row>${cells.map(_cell).join()}</table:table-row>';

String _content(Map<String, List<List<String>>> sheets) =>
    '<?xml version="1.0" encoding="UTF-8"?><office:document-content $_ns><office:body><office:spreadsheet>'
    '${[for (final e in sheets.entries) '<table:table table:name="${e.key}">${e.value.map(_row).join()}</table:table>'].join()}'
    '</office:spreadsheet></office:body></office:document-content>';

/// A small .ods file with [sheets], content.xml deflated as in a real one.
File _ods(Directory dir, Map<String, List<List<String>>> sheets, {bool deflate = true}) {
  final xml = _content(sheets).codeUnits;
  final a = Archive()
    ..add(
      ArchiveFile.string('mimetype', 'application/vnd.oasis.opendocument.spreadsheet')
        ..compression = CompressionType.none,
    )
    ..add(
      ArchiveFile.bytes('content.xml', xml)
        ..compression = deflate ? CompressionType.deflate : CompressionType.none,
    );
  final f = File('${dir.path}/t.ods')..writeAsBytesSync(ZipEncoder().encode(a));
  return f;
}

const _header = [
  'Location ID',
  'Location Name',
  'Care home?',
  'Dormant (Y/N)',
  'Location City',
  'Location Postal Code',
  'Location Local Authority',
  'Location Latest Overall Rating',
  'Provider ID',
  'Provider Name',
  'Provider Local Authority',
  'Provider Companies House Number',
  'Regulated activity - Personal care',
  'Regulated activity - Treatment of disease, disorder or injury',
];

List<String> _loc(
  String id,
  String name,
  String provider,
  String providerId, {
  String town = 'Northtown',
  String la = 'Northshire',
  String rating = 'Good',
  bool care = true,
  bool dormant = false,
  String ch = '',
}) => [
  id,
  name,
  'N',
  dormant ? 'Y' : 'N',
  town,
  'ZZ1 1ZZ',
  la,
  rating,
  providerId,
  provider,
  la,
  ch,
  care ? 'Y' : '',
  care ? '' : 'Y',
];

CqcLocation _row1(
  String id,
  String provider,
  String providerId, {
  String location = '',
  String la = 'Northshire',
  String town = 'Northtown',
  String activities = 'Personal care',
  String rating = 'Good',
  bool dormant = false,
  String ch = '',
}) => CqcLocation(
  locationId: id,
  providerId: providerId,
  providerName: provider,
  locationName: location.isEmpty ? provider : location,
  town: town,
  postcode: 'ZZ1 1ZZ',
  localAuthority: la,
  providerLocalAuthority: la,
  activities: activities,
  rating: rating,
  dormant: dormant,
  careHome: false,
  companiesHouse: ch,
  providerKey: cqcKey(provider),
  locationKey: cqcKey(location.isEmpty ? provider : location),
  website: '',
  phone: '',
);

http.Response _page(String body, {int status = 200}) => http.Response(body, status);

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('udyoga-cqc'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('ods', () {
    test('reads the named sheet, with repeated and empty cells', () async {
      final f = _ods(tmp, {
        'README': [
          ['About this file'],
        ],
        'HSCA_Active_Locations': [
          ['a', '', 'c'],
          ['d', 'e', ''],
        ],
      });
      final rows = await odsRows(f, sheet: (n) => n.toLowerCase().contains('active')).toList();
      expect(rows, [
        ['a', '', 'c'],
        ['d', 'e'],
      ]);
    });

    test('reads the first sheet by default, stored or deflated', () async {
      for (final deflate in [true, false]) {
        final f = _ods(tmp, {
          'One': [
            ['x'],
          ],
          'Two': [
            ['y'],
          ],
        }, deflate: deflate);
        expect(await odsRows(f).toList(), [
          ['x'],
        ]);
      }
    });

    test('expands repeated columns and rows, and keeps spaces', () async {
      const xml =
          '<office:document-content $_ns><office:body><office:spreadsheet><table:table table:name="S">'
          '<table:table-row table:number-rows-repeated="2">'
          '<table:table-cell table:number-columns-repeated="2"><text:p>Y</text:p></table:table-cell>'
          '<table:table-cell/><table:table-cell><text:p>a<text:s text:c="2"/>b</text:p></table:table-cell>'
          '<table:table-cell table:number-columns-repeated="1000"/>'
          '</table:table-row></table:table></office:spreadsheet></office:body></office:document-content>';
      final rows = await odsRowsFromXml(Stream.value(xml)).toList();
      expect(rows, [
        ['Y', 'Y', '', 'a  b'],
        ['Y', 'Y', '', 'a  b'],
      ]);
    });

    test('a file that is not a zip is refused', () async {
      final f = File('${tmp.path}/x.ods')..writeAsStringSync('not a zip');
      expect(odsRows(f).toList(), throwsFormatException);
    });
  });

  group('names', () {
    test('the key drops legal endings, "the" and punctuation', () {
      expect(cqcKey('The Bright Meadow Care Ltd.'), 'bright meadow care');
      expect(cqcKey('Oak & Elm Homecare (UK) Limited'), 'oak and elm homecare');
      expect(cqcKey("St Example's Care C.I.C."), 'st examples care');
    });

    test('the whole name, then each side of "trading as"', () {
      expect(cqcNames('Example Holdings Ltd t/a Bright Meadow Care'), [
        'example holdings t a bright meadow care',
        'example holdings',
        'bright meadow care',
      ]);
      expect(cqcNames('Bright Meadow Care'), ['bright meadow care']);
      expect(cqcNames('Example Solutions Ltd T/ As Bright Meadow (Northtown)'), [
        'example solutions t as bright meadow northtown',
        'example solutions',
        'bright meadow northtown',
      ]);
    });

    test('similarity matches Python difflib', () {
      expect(similarity('bright meadow care', 'bright meadows care'), closeTo(0.97297, 1e-4));
      expect(similarity('oak lane homecare', 'oak lane home care'), closeTo(0.97143, 1e-4));
      expect(similarity('alpha care', 'beta services'), closeTo(0.34783, 1e-4));
      expect(similarity('abc', 'abd'), closeTo(0.66667, 1e-4));
    });

    test('care activities are personal care, care homes and nursing care', () {
      expect(hasCareActivity('Personal care'), isTrue);
      expect(hasCareActivity('Treatment of disease, disorder or injury|Nursing care'), isTrue);
      expect(hasCareActivity('Diagnostic and screening procedures'), isFalse);
    });

    test('nursing is the Nursing care activity or a care home with nursing', () {
      expect(hasNursing('Nursing care'), isTrue);
      expect(
        hasNursing('Accommodation for persons who require nursing or personal care|$cqcNursingHome'),
        isTrue,
      );
      expect(hasNursing('Accommodation for persons who require nursing or personal care'), isFalse);
    });
  });

  group('the HSCA file', () {
    test('reads locations by column name, skipping the rows before the header', () async {
      final rows = Stream.fromIterable([
        ['HSCA Active Locations'],
        _header,
        _loc('1-001', 'Bright Meadow House', 'Bright Meadow Care Ltd', '1-100', ch: '00000001'),
        _loc('1-002', 'Elm Clinic', 'Elm Clinics Ltd', '1-200', care: false, dormant: true, rating: ''),
        ['', 'no id'],
      ]);
      final locs = await readHsca(rows);
      expect(locs, hasLength(2));
      expect(locs.first.providerKey, 'bright meadow care');
      expect(locs.first.locationKey, 'bright meadow house');
      expect(locs.first.activities, 'Personal care');
      expect(locs.first.companiesHouse, '00000001');
      expect(locs.first.localAuthority, 'Northshire');
      expect(locs.last.activities, 'Treatment of disease, disorder or injury');
      expect(locs.last.dormant, isTrue);
    });

    test('a care home with nursing is marked from its service type', () async {
      // CQC's layout: nursing homes have the accommodation activity and the
      // "Care home service with nursing" service type, not "Nursing care".
      const header = [
        'Location ID',
        'Location Name',
        'Care home?',
        'Provider ID',
        'Provider Name',
        'Regulated activity - Accommodation for persons who require nursing or personal care',
        'Regulated activity - Nursing care',
        'Service type - Care home service with nursing',
        'Service type - Care home service without nursing',
      ];
      final locs = await readHsca(
        Stream.fromIterable([
          header,
          ['1-001', 'Willow Rise', 'Y', '1-100', 'Willow Rise Care Ltd', 'Y', '', 'Y', ''],
          ['1-002', 'Ash Lodge', 'Y', '1-200', 'Ash Lodge Care Ltd', 'Y', '', '', 'Y'],
        ]),
      );
      expect(
        locs.first.activities,
        'Accommodation for persons who require nursing or personal care|$cqcNursingHome',
      );
      expect(hasNursing(locs.first.activities), isTrue);
      expect(hasNursing(locs.last.activities), isFalse);
    });

    test('a file with no header is refused', () {
      expect(readHsca(Stream.value(['nothing'])), throwsA(isA<FormatException>()));
    });

    test('reads a whole .ods file on another isolate', () async {
      final f = _ods(tmp, {
        'README': [
          ['x'],
        ],
        'HSCA_Active_Locations': [
          _header,
          _loc('1-001', 'Bright Meadow House', 'Bright Meadow Care Ltd', '1-100'),
        ],
      });
      final locs = await readHscaFile(f.path);
      expect(locs.single.providerName, 'Bright Meadow Care Ltd');
    });

    test('finds the HSCA link on the data page', () {
      final page = Uri.parse(cqcDataPage);
      const html =
          '<a href="/system/files/2099-01/01%20January%202099%20Care%20directory%20with%20filters.ods">x</a>'
          '<a href="/system/files/2099-01/01%20January%202099%20HSCA%20Active%20Locations.ods">y</a>';
      expect(
        hscaLinkIn(html, page).toString(),
        'https://www.cqc.org.uk/system/files/2099-01/01%20January%202099%20HSCA%20Active%20Locations.ods',
      );
      expect(hscaLinkIn('<a href="/other.ods">z</a>', page), isNull);
    });
  });

  group('download and store', () {
    late AppDatabase db;
    setUp(() => db = memoryDatabase());
    tearDown(() => db.close());

    MockClient client({String robots = '', List<int>? file, int? length}) =>
        MockClient.streaming((r, _) async {
          final path = r.url.path;
          if (path == '/robots.txt') return http.StreamedResponse(Stream.value(robots.codeUnits), 200);
          if (path.endsWith('using-cqc-data')) {
            return http.StreamedResponse(
              Stream.value('<a href="/system/files/2099-01/HSCA%20Active%20Locations.ods">f</a>'.codeUnits),
              200,
            );
          }
          final body = file ?? const [];
          return http.StreamedResponse(
            Stream.fromIterable([body.take(body.length ~/ 2).toList(), body.skip(body.length ~/ 2).toList()]),
            200,
            contentLength: length ?? body.length,
            headers: {'content-length': '${length ?? body.length}'},
          );
        });

    test('downloads through a .part file and reports progress', () async {
      final f = PoliteFetcher(db, client(file: List.filled(1000, 7)), sleep: (_) async {});
      final to = File('${tmp.path}/a.bin');
      final seen = <int>[];
      await f.download(Uri.parse('https://example.org/a.bin'), to, onProgress: (got, _) => seen.add(got));
      expect(to.lengthSync(), 1000);
      expect(seen.last, 1000);
      expect(File('${to.path}.part').existsSync(), isFalse);
    });

    test('a short download leaves no file', () async {
      final f = PoliteFetcher(db, client(file: List.filled(10, 7), length: 50), sleep: (_) async {});
      final to = File('${tmp.path}/a.bin');
      await expectLater(
        f.download(Uri.parse('https://example.org/a.bin'), to),
        throwsA(isA<FeedException>()),
      );
      expect(to.existsSync(), isFalse);
      expect(File('${to.path}.part').existsSync(), isFalse);
    });

    test('robots.txt is obeyed for downloads', () async {
      final f = PoliteFetcher(db, client(robots: 'User-agent: *\nDisallow: /files'), sleep: (_) async {});
      expect(
        f.download(Uri.parse('https://example.org/files/a.ods'), File('${tmp.path}/a.ods')),
        throwsA(isA<RobotsRefused>()),
      );
    });

    test('load replaces the table and deletes the file; refresh waits a week', () async {
      final fetch = PoliteFetcher(db, client(file: List.filled(100, 1)), sleep: (_) async {});
      var reads = 0;
      final store = CqcStore(
        db,
        fetch,
        tmp,
        read: (path) async {
          reads++;
          expect(File(path).existsSync(), isTrue);
          return [for (var i = 0; i < 120; i++) _row1('1-$i', 'Provider $i', 'P$i')];
        },
      );
      expect(await store.refreshIfDue(), isFalse, reason: 'no consent yet');
      await store.setConsent(true);
      final now = DateTime(2099, 1, 10);
      expect(await store.refreshIfDue(now: now), isTrue);
      final status = await store.status();
      expect(status.locations, 120);
      expect(status.loaded, '2099-01-10');
      expect(status.ready, isTrue);
      expect(File('${tmp.path}/hsca.ods').existsSync(), isFalse);
      expect(await store.refreshIfDue(now: now.add(const Duration(days: 3))), isFalse);
      // A week on, the same file is not read again.
      expect(await store.refreshIfDue(now: now.add(const Duration(days: 8))), isFalse);
      expect(reads, 1);
    });

    test('a file with too few locations keeps the old table and says why', () async {
      final fetch = PoliteFetcher(db, client(file: [1]), sleep: (_) async {});
      final store = CqcStore(db, fetch, tmp, read: (_) async => [_row1('1', 'A', 'P')]);
      await expectLater(
        store.load(Uri.parse('https://www.cqc.org.uk/system/files/x.ods')),
        throwsFormatException,
      );
      final status = await store.status();
      expect(status.locations, 0);
      expect(status.error, contains('only 1 locations'));
    });
  });

  group('matching a sponsor', () {
    late AppDatabase db;
    late CqcStore store;
    setUp(() async {
      db = memoryDatabase();
      store = CqcStore(db, PoliteFetcher(db, MockClient((_) async => _page(''))), tmp);
      await db.batch(
        (b) => b.insertAll(db.cqcLocations, [
          _row1('L1', 'Bright Meadow Care Ltd', 'P1', ch: '00000001'),
          _row1('L2', 'Bright Meadow Care Ltd', 'P1', location: 'Bright Meadow West', rating: 'Outstanding'),
          _row1('L3', 'Elsewhere Care Ltd', 'P2', la: 'Southshire', town: 'Southborough'),
          _row1('L4', 'Hilltop Group Ltd', 'P3', location: 'Hilltop Homecare'),
          _row1('L5', 'Riverside Homecare Services Ltd', 'P4'),
          _row1('L6', 'Willow Clinics Ltd', 'P5', activities: 'Treatment of disease, disorder or injury'),
          _row1('L7', 'Green Lane Support Ltd', 'P6', rating: 'Requires improvement'),
        ]),
      );
    });
    tearDown(() => db.close());

    test('the area comes from towns and authorities', () async {
      expect(await store.areaOf(['Northtown, Example County']), {'Northshire'});
      expect(await store.areaOf(['southshire']), {'Southshire'});
      expect(await store.areaOf(['Nowhere']), isEmpty);
    });

    test('1. the provider name in the area is confirmed', () async {
      final m = await matchCqc(store, 'The Bright Meadow Care Limited', {'Northshire'});
      expect(m.kind, CqcMatchKind.provider);
      expect(m.kind.confirmed, isTrue);
      expect(m.providerId, 'P1');
      expect(m.companiesHouse, '00000001');
      expect(m.careActivity, isTrue);
      expect(m.ratingText, 'Good, Outstanding');
    });

    test('the provider name elsewhere is found but not confirmed', () async {
      final m = await matchCqc(store, 'Elsewhere Care Ltd', {'Northshire'});
      expect(m.kind, CqcMatchKind.providerOutsideArea);
      expect(m.kind.confirmed, isFalse);
    });

    test('2. a location name in the area', () async {
      final m = await matchCqc(store, 'Hilltop Homecare', {'Northshire'});
      expect(m.kind, CqcMatchKind.location);
      expect(m.providerName, 'Hilltop Group Ltd');
    });

    test('3. a close name in the area', () async {
      final m = await matchCqc(store, 'Green Lanes Support', {'Northshire'});
      expect(m.kind, CqcMatchKind.similar);
      expect(m.providerId, 'P6');
    });

    test('4. a provider with all the words', () async {
      final m = await matchCqc(store, 'Riverside Homecare', {'Northshire'});
      expect(m.kind, CqcMatchKind.contains);
      expect(m.candidates, 1);
    });

    test('no match, and none outside the area by fuzzy names', () async {
      expect((await matchCqc(store, 'Unknown Staffing Ltd', {'Northshire'})).found, isFalse);
      expect((await matchCqc(store, 'Green Lanes Support', {'Southshire'})).found, isFalse);
      expect((await matchCqc(store, 'Green Lanes Support', const {})).found, isFalse);
    });

    test('dormant locations do not count', () async {
      await db.batch(
        (b) => b.insertAll(db.cqcLocations, [_row1('L9', 'Quiet Care Ltd', 'P9', dormant: true)]),
      );
      final m = await matchCqc(store, 'Quiet Care', {'Northshire'});
      expect(m.found, isTrue);
      expect(m.careActivity, isFalse);
    });
  });

  group('the employer check', () {
    late AppDatabase db;
    late CqcStore store;
    final register = SponsorRegister.of(const [
      Sponsor(name: 'Bright Meadow Care Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Agency Staffing Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Willow Clinics Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Green Lane Support Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'B'),
      Sponsor(name: 'Exchange Only Ltd', town: 'Northtown', routes: {'Government Authorised Exchange'}),
    ]);
    setUp(() async {
      db = memoryDatabase();
      store = CqcStore(db, PoliteFetcher(db, MockClient((_) async => _page(''))), tmp);
      await db.batch(
        (b) => b.insertAll(db.cqcLocations, [
          _row1('L1', 'Bright Meadow Care Ltd', 'P1', ch: '00000001'),
          _row1('L6', 'Willow Clinics Ltd', 'P5', activities: 'Treatment of disease, disorder or injury'),
          _row1('L7', 'Green Lane Support Ltd', 'P6'),
        ]),
      );
    });
    tearDown(() => db.close());

    Future<EmployerCheck> check(String name, {bool care = true, CqcStore? cqc, CompaniesHouse? ch}) =>
        checkEmployer(
          employer: name,
          register: register,
          cqc: cqc ?? store,
          area: {'Northshire'},
          careJob: care,
          companiesHouse: ch,
        );

    test('licensed and CQC-registered for care: yes', () async {
      final c = await check('Bright Meadow Care');
      expect(c.canSponsorCare, CanSponsorCare.yes);
      expect(c.redFlag, isFalse);
      expect(c.reasons, isEmpty);
    });

    test('a sponsor with no CQC registration is a red flag for care jobs only', () async {
      final c = await check('Agency Staffing');
      expect(c.redFlag, isTrue);
      expect(c.canSponsorCare, CanSponsorCare.no);
      expect(c.reasons.single, contains('No CQC registration'));
      expect((await check('Agency Staffing', care: false)).redFlag, isFalse);
    });

    test('registered but not for care: no', () async {
      final c = await check('Willow Clinics');
      expect(c.canSponsorCare, CanSponsorCare.no);
      expect(c.reasons.single, contains('not for personal care'));
    });

    test('B-rated, not a sponsor, or not Skilled Worker: no', () async {
      expect((await check('Green Lane Support')).canSponsorCare, CanSponsorCare.no);
      expect((await check('Green Lane Support')).reasons.first, contains('B-rated'));
      expect((await check('Nobody Care')).canSponsorCare, CanSponsorCare.no);
      expect((await check('Exchange Only')).canSponsorCare, CanSponsorCare.no);
    });

    test('without the CQC data: unclear, and no red flag', () async {
      final empty = CqcStore(memoryDatabase(), PoliteFetcher(db, MockClient((_) async => _page(''))), tmp);
      final c = await check('Agency Staffing', cqc: empty);
      expect(c.cqc, isNull);
      expect(c.redFlag, isFalse);
      expect(c.canSponsorCare, CanSponsorCare.unclear);
      expect(c.reasons.single, contains('Download the CQC data'));
    });

    test('a dissolved company cannot sponsor', () async {
      final ch = CompaniesHouse(
        MockClient(
          (r) async => _page(
            '{"company_number":"00000001","company_status":"dissolved","date_of_creation":"2001-02-03"}',
          ),
        ),
        'k',
        db,
      );
      final c = await check('Bright Meadow Care', ch: ch);
      expect(c.company!.status, 'dissolved');
      expect(c.canSponsorCare, CanSponsorCare.no);
    });

    test('care jobs come from the occupation code or the title', () {
      expect(isCareJob('Care Assistant', socMatches('Care Assistant')), isTrue);
      expect(isCareJob('Senior Care Worker', socMatches('Senior Care Worker')), isTrue);
      expect(isCareJob('Healthcare Assistant', socMatches('Healthcare Assistant')), isFalse);
      expect(isCareJob('Ward Clerk', socMatches('Ward Clerk')), isFalse);
      expect(isCareJob('Domiciliary carer', const []), isTrue);
      expect(isCareJob('Receptionist', const []), isFalse);
    });
  });

  group('Companies House', () {
    late AppDatabase db;
    setUp(() => db = memoryDatabase());
    tearDown(() => db.close());

    test('sends the key, reads the company and keeps it for 30 days', () async {
      final asked = <Uri>[];
      String? auth;
      final client = MockClient((r) async {
        asked.add(r.url);
        auth = r.headers['authorization'];
        return _page(
          '{"company_number":"00000002","company_name":"OAK LANE CARE LTD","company_status":"active",'
          '"date_of_creation":"2010-05-06","sic_codes":["88100"]}',
        );
      });
      var now = DateTime(2099, 1, 1);
      final ch = CompaniesHouse(client, 'test-key', db, clock: () => now);
      final c = (await ch.company('2'.padLeft(8, '0')))!;
      expect(c.active, isTrue);
      expect(c.careSic, isTrue);
      expect(c.created, '2010-05-06');
      expect(auth, 'Basic dGVzdC1rZXk6');
      await ch.company('00000002');
      expect(asked, hasLength(1));
      now = now.add(const Duration(days: 31));
      await ch.company('00000002');
      expect(asked, hasLength(2));
    });

    test('finds a company only by an exact reduced name', () async {
      final client = MockClient((r) async {
        if (r.url.path == '/search/companies') {
          return _page(
            '{"items":[{"title":"OAK LANE CARE HOLDINGS LTD","company_number":"00000003"},'
            '{"title":"OAK LANE CARE LIMITED","company_number":"00000002"}]}',
          );
        }
        return _page('{"company_number":"${r.url.pathSegments.last}","company_status":"active"}');
      });
      final ch = CompaniesHouse(client, 'k', db);
      expect((await ch.find('Oak Lane Care Ltd', reduce: cqcKey))!.number, '00000002');
      expect(await ch.find('Nobody At All', reduce: cqcKey), isNull);
    });

    test('a refused key says so', () {
      final ch = CompaniesHouse(MockClient((_) async => _page('', status: 401)), 'bad', db);
      expect(ch.company('00000001'), throwsA(isA<FeedException>()));
    });
  });
}
