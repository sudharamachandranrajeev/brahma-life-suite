// The area profile (sponsorship plan S6). Every area, code, name and count
// in the fixtures is made up; the postcodes use the unused ZZ area. Only the
// shipped-asset checks read the real census files.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/area_profile.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/postcodes.dart';

import 'support.dart';

/// A tiny England and Wales table: one neighbourhood, its authority and
/// England. Counts are made up; each row's groups add up to its total.
String ewFixture() {
  String row(List<int> c) => [c.fold(0, (a, b) => a + b), ...c].join('\t');
  // 19 columns: White x5, Mixed x4, Asian x5, Black x3, Other x2.
  const area = [550, 20, 0, 3, 77, 10, 10, 10, 10, 60, 30, 20, 10, 30, 40, 100, 10, 0, 10];
  const la = [8000, 100, 10, 10, 400, 50, 50, 50, 50, 300, 300, 100, 100, 100, 100, 200, 20, 30, 30];
  const england = [
    80000,
    1000,
    100,
    100,
    6000,
    900,
    500,
    900,
    800,
    3000,
    2800,
    1100,
    800,
    1700,
    1100,
    2600,
    500,
    600,
    1500,
  ];
  return [
    '# made-up fixture',
    ['G', ...CensusNation.englandWales.columns].join('\t'),
    'A\tE02999991\tExample Green\tExampletown 001\tE06999999\t${row(area)}',
    'L\tE06999999\tExampletown\t${row(la)}',
    'C\tE92000001\tEngland\t${row(england)}',
  ].join('\n');
}

/// An asset bundle serving gzipped fixtures.
class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);
  final Map<String, String> files;
  @override
  Future<ByteData> load(String key) async {
    final text = files[key];
    if (text == null) throw FlutterError('No asset $key');
    return ByteData.sublistView(Uint8List.fromList(GZipEncoder().encodeBytes(utf8.encode(text))));
  }
}

Map<String, Object?> _pc(String q, {String msoa = '', String lsoa = '', String district = ''}) => {
  'query': q,
  'result': {
    'postcode': q,
    'latitude': 53.8,
    'longitude': -1.5,
    'admin_district': 'Exampletown',
    'country': 'England',
    'codes': {'msoa21': msoa, 'lsoa21': lsoa, 'admin_district': district},
  },
};

void main() {
  tearDown(() => useCensusTable(null));

  group('tables', () {
    test('a table reads its areas, authorities and countries', () {
      final t = CensusTable.parse(CensusNation.englandWales, ewFixture());
      expect(t.areas.keys, ['E02999991']);
      expect(t.authorities.keys, ['E06999999']);
      final p = t.profile('E02999991')!;
      expect(p.title, 'Example Green (Exampletown 001)');
      expect(p.authority!.name, 'Exampletown');
      expect(p.country!.name, 'England');
      expect(p.area.total, 1000);
      final h = p.headline;
      expect(h.map((r) => r.label), [
        'Asian, Asian British or Asian Welsh',
        'Black, Black British, Black Welsh, Caribbean or African',
        'Mixed or Multiple ethnic groups',
        'White',
        'Other ethnic group',
      ]);
      expect(h.map((r) => r.here), [15.0, 15.0, 4.0, 65.0, 1.0]);
      expect(h.fold(0.0, (a, r) => a + r.here), closeTo(100, 0.001));
      expect(h.first.authority, closeTo(9.0, 0.001));
      expect(p.detail.first.rows.map((r) => r.label), [
        'Indian',
        'Pakistani',
        'Bangladeshi',
        'Chinese',
        'Other Asian',
      ]);
      expect(p.detail.expand((g) => g.rows).length, 19);
      expect(t.profile('E02000000'), isNull);
    });

    test('a table with other columns is refused', () {
      final wrong = ewFixture().replaceFirst('White: Roma', 'White: Something else');
      expect(() => CensusTable.parse(CensusNation.englandWales, wrong), throwsFormatException);
    });

    test('every nation lists its groups alphabetically with Other last, covering each column once', () {
      for (final n in CensusNation.values) {
        final labels = n.groups.map((g) => g.label).toList();
        expect(labels.last.startsWith('Other'), isTrue, reason: n.name);
        final rest = labels.sublist(0, labels.length - 1);
        expect(rest, [...rest]..sort(), reason: n.name);
        final members = [for (final g in n.groups) ...g.members]..sort();
        expect(members, List.generate(n.columns.length, (i) => i), reason: n.name);
      }
    });

    test('small areas are told apart by their codes', () {
      expect(CensusNation.ofArea('E02999991'), CensusNation.englandWales);
      expect(CensusNation.ofArea('W02999991'), CensusNation.englandWales);
      expect(CensusNation.ofArea('S01999991'), CensusNation.scotland);
      expect(CensusNation.ofArea('N21999991'), CensusNation.northernIreland);
      expect(CensusNation.ofArea('N99999999'), isNull);
      expect(CensusNation.ofArea(''), isNull);
    });

    test('shares read plainly, with no false precision for tiny groups', () {
      expect(censusPercent(9.67), '9.7%');
      expect(censusPercent(0.3), '<0.5%');
      expect(censusPercent(0), '0%');
    });
  });

  group('postcodes', () {
    test('a workplace postcode comes from the location, then the advert, and only in the UK', () {
      expect(jobWorkplacePostcode(location: 'Northtown, zz1 1aa', description: 'ZZ9 9ZZ'), 'ZZ1 1AA');
      expect(jobWorkplacePostcode(location: 'Northtown', description: 'Our home at ZZ9 9ZZ.'), 'ZZ9 9ZZ');
      expect(jobWorkplacePostcode(location: 'Northtown', description: 'No postcode here.'), '');
      expect(jobWorkplacePostcode(location: 'ZZ1 1AA', description: '', country: 'IE'), '');
      expect(findUkPostcode('Ref ZZ12AB and more'), 'ZZ1 2AB');
    });

    test('the census area is the MSOA in England and Wales, lsoa21 in Scotland and Northern Ireland', () {
      expect(censusAreaOf({'msoa21': 'E02999991', 'lsoa21': 'E01999991'}), 'E02999991');
      expect(censusAreaOf({'msoa21': 'S02999991', 'lsoa21': 'S01999991'}), 'S01999991');
      expect(censusAreaOf({'msoa21': 'N99999999', 'lsoa21': 'N21999991'}), 'N21999991');
      expect(censusAreaOf({}), '');
    });

    test('rows asked before the census area existed are asked again, then kept', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      // A row from the employer finder (schema 18): a position, no census area.
      await db
          .into(db.postcodePoints)
          .insert(
            PostcodePointsCompanion.insert(
              postcode: 'ZZ1 1AA',
              latitude: const Value(53.8),
              longitude: const Value(-1.5),
              fetched: '2026-12-01',
            ),
          );
      var asks = 0;
      final client = MockClient((r) async {
        if (r.url.path == '/robots.txt') return http.Response('', 404);
        asks++;
        return http.Response(
          jsonEncode({
            'result': [_pc('ZZ1 1AA', msoa: 'E02999991', district: 'E06999999')],
          }),
          200,
        );
      });
      final codes = Postcodes(db, PoliteFetcher(db, client, sleep: (_) async {}));
      // Distances do not need the area: no request.
      expect((await codes.lookup(['ZZ1 1AA'])).keys, ['ZZ1 1AA']);
      expect(asks, 0);
      final row = (await codes.areas(['zz11aa']))['ZZ1 1AA']!;
      expect((row.censusArea, row.districtCode), ('E02999991', 'E06999999'));
      await codes.areas(['ZZ1 1AA']);
      expect(asks, 1);
    });

    test('a position finds its nearest postcode and area', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      final client = MockClient((r) async {
        if (r.url.path == '/robots.txt') return http.Response('', 404);
        expect(r.url.queryParameters['lat'], '53.8');
        return http.Response(
          jsonEncode({
            'result': [_pc('ZZ1 1AB', lsoa: 'S01999991')['result']],
          }),
          200,
        );
      });
      final codes = Postcodes(db, PoliteFetcher(db, client, sleep: (_) async {}));
      final row = await codes.nearest(53.8, -1.5);
      expect((row!.postcode, row.censusArea), ('ZZ1 1AB', 'S01999991'));
    });
  });

  group('lookup', () {
    test('a postcode becomes a profile from the shipped table', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      final client = MockClient((r) async {
        if (r.url.path == '/robots.txt') return http.Response('', 404);
        return http.Response(
          jsonEncode({
            'result': [_pc('ZZ1 1AA', msoa: 'E02999991', district: 'E06999999')],
          }),
          200,
        );
      });
      final codes = Postcodes(db, PoliteFetcher(db, client, sleep: (_) async {}));
      final bundle = _Bundle({CensusNation.englandWales.asset: ewFixture()});
      final p = await areaProfileFor(codes, 'ZZ1 1AA', bundle: bundle);
      expect(p!.area.name, 'Example Green');
      expect(p.authority!.code, 'E06999999');
      expect(await areaProfileFor(codes, 'not a postcode', bundle: bundle), isNull);
    });

    test('a failed lookup is reported, not shown as empty', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      final client = MockClient((r) async => http.Response('', r.url.path == '/robots.txt' ? 404 : 503));
      final codes = Postcodes(db, PoliteFetcher(db, client, sleep: (_) async {}));
      await expectLater(areaProfileFor(codes, 'ZZ1 1AA'), throwsA(anything));
    });
  });

  group('shipped figures', () {
    CensusTable shipped(CensusNation n) =>
        CensusTable.parse(n, utf8.decode(GZipDecoder().decodeBytes(File(n.asset).readAsBytesSync())));

    test('each asset has the columns Udyoga knows, every area and its comparisons', () {
      final ew = shipped(CensusNation.englandWales);
      final sc = shipped(CensusNation.scotland);
      final ni = shipped(CensusNation.northernIreland);
      expect(ew.areas.length, 7264);
      expect(ew.authorities.length, greaterThanOrEqualTo(318));
      expect(sc.areas.length, 7392);
      expect(ni.areas.length, 850);
      // Every MSOA and data zone names its local authority.
      expect(ew.areas.values.where((a) => !ew.authorities.containsKey(a.parent)), isEmpty);
      expect(sc.areas.values.where((a) => !sc.authorities.containsKey(a.parent)), isEmpty);
      // England as ONS publishes it (TS021): Asian 9.6, Black 4.2, Mixed 3.0, White 81.0, Other 2.2.
      final england = ew.countries['E92000001']!;
      final shares = [for (final g in CensusNation.englandWales.groups) england.share(g.members)];
      expect(shares.map((s) => s.toStringAsFixed(1)), ['9.6', '4.2', '3.0', '81.0', '2.2']);
      // Small enough to ship: about half a megabyte together.
      final bytes = CensusNation.values.fold(0, (a, n) => a + File(n.asset).lengthSync());
      expect(bytes, lessThan(700 * 1024));
    });
  });

  group('guard-rails', () {
    test('only the card, its settings and the finder reach the figures', () {
      const allowed = {
        'lib/domain/area_profile.dart',
        'lib/ui/area_profile_card.dart',
        'lib/ui/job_page.dart',
        'lib/ui/care_finder_page.dart',
        'lib/app/settings_page.dart',
      };
      final reach = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final text = f.readAsStringSync();
        if (RegExp(r"import '[^']*area_profile(_card)?\.dart'").hasMatch(text)) {
          reach.add(f.path.replaceAll(r'\', '/'));
        }
      }
      expect(reach.toSet().difference(allowed), isEmpty);
      // Nothing that ranks, filters, scores or prompts reads the census area.
      for (final f in Directory('lib/domain').listSync().whereType<File>()) {
        if (f.path.endsWith('postcodes.dart') || f.path.endsWith('area_profile.dart')) continue;
        expect(f.readAsStringSync().contains('censusArea'), isFalse, reason: f.path);
      }
    });

    test('the card says whose figures they are and what Udyoga never does with them', () {
      expect(areaProfileWho, contains('not the staff'));
      expect(areaProfilePurpose, allOf(contains('rank'), contains('filter'), contains('AI')));
    });
  });
}
