import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_file.dart';
import 'package:udyoga/domain/conversations.dart';
import 'package:udyoga/domain/cqc.dart';
import 'package:udyoga/domain/employer_finder.dart';
import 'package:udyoga/domain/fill_drafts.dart';
import 'package:udyoga/domain/new_entrant.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/postcodes.dart';
import 'package:udyoga/domain/saved_searches.dart';
import 'package:udyoga/domain/sponsor_rules.dart';
import 'package:udyoga/domain/sponsors.dart';
import 'package:udyoga/domain/todos.dart';

import 'support.dart';

// Every employer, place and postcode here is made up. The postcodes use
// the unused ZZ area.

CqcLocation loc(
  String id,
  String provider, {
  String pid = '',
  String postcode = 'ZZ1 1AA',
  String la = 'Northshire',
  String rating = 'Good',
  String activities = 'Personal care',
  bool careHome = false,
  bool dormant = false,
  double? lat,
  double? lng,
  String website = '',
}) => CqcLocation(
  locationId: id,
  providerId: pid.isEmpty ? 'P$id' : pid,
  providerName: provider,
  locationName: '$provider $id',
  town: 'Northtown',
  postcode: postcode,
  localAuthority: la,
  providerLocalAuthority: la,
  activities: activities,
  rating: rating,
  dormant: dormant,
  careHome: careHome,
  companiesHouse: '',
  providerKey: cqcKey(provider),
  locationKey: cqcKey('$provider $id'),
  website: website,
  phone: '',
  latitude: lat,
  longitude: lng,
);

PostcodePoint point(String pc, double lat, double lng) =>
    PostcodePoint(postcode: pc, latitude: lat, longitude: lng, district: 'Northshire', fetched: '2026-12-09');

const home = (lat: 53.80, lng: -1.55);

final rules = SponsorRules.parse(File('assets/rules/uk_sponsor_rules.json').readAsStringSync());

void main() {
  group('postcodes', () {
    test('postcodes are normalised and distances are in miles', () {
      expect(normalisePostcode('zz11aa'), 'ZZ1 1AA');
      expect(normalisePostcode(' zz9 9zz '), 'ZZ9 9ZZ');
      expect(normalisePostcode('not a postcode'), '');
      expect(outcodeOf('ZZ12 3AB'), 'ZZ12');
      // A tenth of a degree of latitude is about 6.9 miles.
      expect(milesBetween(53.8, -1.55, 53.9, -1.55), closeTo(6.9, 0.1));
    });

    test('lookups go out in one batch through the polite fetcher and are kept', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      final asked = <Object?>[];
      final client = MockClient((r) async {
        if (r.url.path == '/robots.txt') return http.Response('', 404);
        expect(r.method, 'POST');
        final body = jsonDecode(r.body) as Map;
        asked.add(body['postcodes']);
        return http.Response(
          jsonEncode({
            'status': 200,
            'result': [
              {
                'query': 'ZZ1 1AA',
                'result': {'latitude': 53.81, 'longitude': -1.56, 'admin_district': 'Northshire'},
              },
              {'query': 'ZZ9 9ZZ', 'result': null},
            ],
          }),
          200,
        );
      });
      final codes = Postcodes(db, PoliteFetcher(db, client, sleep: (_) async {}));
      final got = await codes.lookup(['zz1 1aa', 'ZZ9 9ZZ', 'nonsense']);
      expect(got.keys, ['ZZ1 1AA']);
      expect(got['ZZ1 1AA']!.district, 'Northshire');
      expect(asked, [
        ['ZZ1 1AA', 'ZZ9 9ZZ'],
      ]);
      // Both answers are kept, the unknown one too: nothing is asked again.
      await codes.lookup(['ZZ1 1AA', 'ZZ9 9ZZ']);
      expect(asked.length, 1);
    });
  });

  group('never-fetched sites', () {
    test('social networks are never read by the polite fetcher', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      var calls = 0;
      final f = PoliteFetcher(
        db,
        MockClient((_) async {
          calls++;
          return http.Response('', 200);
        }),
      );
      for (final url in [
        'https://www.facebook.com/groups/1',
        'https://m.facebook.com/x',
        'https://www.instagram.com/p/1',
        'https://www.tiktok.com/@x',
        'https://t.me/s/channel',
      ]) {
        await expectLater(f.get(Uri.parse(url)), throwsA(isA<FetchDenied>()), reason: url);
      }
      expect(calls, 0);
    });
  });

  group('finding providers', () {
    final register = SponsorRegister.of(const [
      Sponsor(name: 'Bright Meadow Care Ltd', routes: {'Skilled Worker'}, rating: 'A'),
      Sponsor(name: 'Hill Nursing Homes Ltd', routes: {'Skilled Worker'}, rating: 'B'),
    ]);
    final locations = [
      loc('1', 'Bright Meadow Care Ltd', pid: 'P1', postcode: 'ZZ1 1AA'),
      loc('2', 'Bright Meadow Care Ltd', pid: 'P1', postcode: 'ZZ3 3CC', rating: 'Outstanding'),
      loc(
        '3',
        'Hill Nursing Homes Ltd',
        activities: 'Accommodation for persons who require nursing or personal care|$cqcNursingHome',
        careHome: true,
        lat: 53.83,
        lng: -1.55,
      ),
      loc('4', 'Far Away Care Ltd', postcode: 'ZZ4 4DD'),
      loc('5', 'Unlicensed Care Ltd', postcode: 'ZZ1 1AA', rating: 'Requires improvement'),
      loc(
        '6',
        'Clinic Only Ltd',
        postcode: 'ZZ1 1AA',
        activities: 'Treatment of disease, disorder or injury',
      ),
      loc('7', 'Bright Meadow Care Ltd', pid: 'P1', postcode: 'ZZ5 5EE', la: 'Southshire'),
    ];
    final points = {
      'ZZ1 1AA': point('ZZ1 1AA', 53.81, -1.55),
      'ZZ3 3CC': point('ZZ3 3CC', 53.85, -1.55),
      'ZZ4 4DD': point('ZZ4 4DD', 54.50, -1.55),
      'ZZ5 5EE': point('ZZ5 5EE', 53.80, -1.56),
    };

    test('licensed care providers within the distance, nearest first', () {
      final list = findCareProviders(
        locations: locations,
        home: home,
        points: points,
        register: register,
        filter: const FinderFilter(miles: 10),
      );
      expect(list.map((p) => p.name), ['Bright Meadow Care Ltd', 'Hill Nursing Homes Ltd']);
      final bright = list.first;
      expect(bright.near.length, 3);
      expect(bright.services, 3);
      expect(bright.bestRating, 'Outstanding');
      expect(bright.sponsor!.rating, 'A');
      expect(list[1].nursing, isTrue);
      expect(list[1].careHome, isTrue);
      expect(list[1].sponsor!.bRated, isTrue);
    });

    test('filters: rating, nursing homes, exclude areas and unlicensed', () {
      List<String> names(FinderFilter f) => [
        for (final p in findCareProviders(
          locations: locations,
          home: home,
          points: points,
          register: register,
          filter: f,
        ))
          p.name,
      ];
      expect(names(const FinderFilter(nursingOnly: true)), ['Hill Nursing Homes Ltd']);
      expect(names(const FinderFilter(minRating: 'Outstanding')), ['Bright Meadow Care Ltd']);
      expect(names(const FinderFilter(licensedOnly: false)), contains('Unlicensed Care Ltd'));
      expect(names(const FinderFilter(licensedOnly: false)), isNot(contains('Clinic Only Ltd')));
      final excluded = findCareProviders(
        locations: locations,
        home: home,
        points: points,
        register: register,
        filter: const FinderFilter(excludeAreas: ['southSHIRE']),
      );
      expect(excluded.first.near.map((n) => n.location.localAuthority), everyElement('Northshire'));
      expect(names(const FinderFilter(miles: 3)), ['Bright Meadow Care Ltd', 'Hill Nursing Homes Ltd']);
      expect(names(const FinderFilter(miles: 0.5)), ['Bright Meadow Care Ltd']);
    });

    test('a location with no position is left out, not guessed at', () {
      final list = findCareProviders(
        locations: [loc('9', 'Bright Meadow Care Ltd', postcode: 'ZZ8 8HH')],
        home: home,
        points: points,
        register: register,
        filter: const FinderFilter(),
      );
      expect(list, isEmpty);
    });

    test('nearby locations come from the outcodes near home and the CQC positions', () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      await db.batch((b) => b.insertAll(db.cqcLocations, locations));
      final client = MockClient((r) async {
        if (r.url.path == '/robots.txt') return http.Response('', 404);
        if (r.url.path.startsWith('/outcodes/ZZ1/nearest')) {
          return http.Response(
            jsonEncode({
              'result': [
                {'outcode': 'ZZ1', 'latitude': 53.81, 'longitude': -1.55},
                {'outcode': 'ZZ3', 'latitude': 53.85, 'longitude': -1.55},
              ],
            }),
            200,
          );
        }
        final asked = (jsonDecode(r.body) as Map)['postcodes'] as List;
        return http.Response(
          jsonEncode({
            'result': [
              for (final p in asked)
                {
                  'query': p,
                  'result': {'latitude': 53.81, 'longitude': -1.55},
                },
            ],
          }),
          200,
        );
      });
      final codes = Postcodes(db, PoliteFetcher(db, client, sleep: (_) async {}));
      final near = await nearbyLocations(db, codes, homePostcode: 'ZZ1 1AA', home: home, miles: 10);
      expect(near.locations.map((l) => l.locationId), unorderedEquals(['1', '2', '3', '5', '6']));
      expect(near.points.keys, unorderedEquals(['ZZ1 1AA', 'ZZ3 3CC']));
      expect(near.services['P1'], 3);
    });
  });

  group('stances and enquiries', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));

    test('one stance per employer, the latest note replacing the last', () async {
      await book.saveEmployerStance(
        const EmployerStance(employer: 'Bright Meadow Care Ltd', day: '2026-12-01', source: 'phone call'),
      );
      await book.saveEmployerStance(
        const EmployerStance(
          employer: 'BRIGHT MEADOW CARE LIMITED',
          stance: Stance.supports,
          day: '2026-12-08',
          source: 'email from HR',
        ),
      );
      final all = await book.employerStances();
      expect(all.length, 1);
      final s = (await book.stancesByKey())[sponsorKey('Bright Meadow Care')]!;
      expect(s.stance, Stance.supports);
      expect(s.summary, 'Confirmed: supports a switch (2026-12-08, email from HR)');
    });

    test('a provider shows its stance and its adverts in Udyoga', () async {
      final db = book.db;
      await db
          .into(db.jobListings)
          .insert(
            JobListingsCompanion.insert(
              id: 'j1',
              title: 'Care assistant',
              company: const Value('Bright Meadow Care Limited'),
              found: '2026-12-01',
            ),
          );
      await book.saveEmployerStance(
        const EmployerStance(employer: 'Bright Meadow Care Ltd', stance: Stance.refuses, day: '2026-12-02'),
      );
      final list = findCareProviders(
        locations: [loc('1', 'Bright Meadow Care Ltd', lat: 53.81, lng: -1.55)],
        home: home,
        points: const {},
        filter: const FinderFilter(licensedOnly: false),
        stances: await book.stancesByKey(),
        jobs: await db.select(db.jobListings).get(),
      );
      expect(list.single.stance!.stance, Stance.refuses);
      expect(list.single.adverts.single.id, 'j1');
    });

    test('contact starts an email thread with a kept draft and sends nothing', () async {
      final id = await book.startEmployerEnquiry(
        employer: 'Bright Meadow Care Ltd',
        email: 'jobs@bright-meadow.example',
        service: 'Bright Meadow House',
        name: 'Sam Example',
        at: '2026-12-09T10:00:00Z',
      );
      final t = await book.conversation(id);
      expect(t.channel, 'email');
      expect(await book.messagesIn(id), isEmpty);
      final draft = await book.keptDraftFor(id);
      expect(draft, contains('Bright Meadow House (Bright Meadow Care Ltd)'));
      expect(draft, contains('switch to a Health and Care Worker visa'));
      expect(draft, endsWith('Sam Example'));
      final c = (await book.db.select(book.db.careerContacts).get()).single;
      expect(c.email, 'jobs@bright-meadow.example');
      // A second enquiry reuses the contact.
      await book.startEmployerEnquiry(employer: 'Bright Meadow Care Ltd', at: '2026-12-10T10:00:00Z');
      expect((await book.db.select(book.db.careerContacts).get()).length, 1);
    });
  });

  group('career file', () {
    late CareerBook book;
    setUp(() async => book = CareerBook(await Store.open(memoryDatabase())));

    test('excludeAreas fills the finder until the person sets their own', () async {
      final s = CareerFileSettings.fromJson({
        'targets': {
          'excludeAreas': ['Southshire', ' ', 'Eastshire'],
        },
      });
      expect(s.excludeAreas, ['Southshire', 'Eastshire']);
      final r = await CareerFile(book).apply(s, today: '2026-12-09');
      expect(r.excludeAreas, isTrue);
      expect(await book.excludeAreas(), ['Southshire', 'Eastshire']);
      await book.setExcludeAreas(['Westshire']);
      final again = await CareerFile(book).apply(s, today: '2026-12-09');
      expect(again.excludeAreas, isFalse);
      expect(await book.excludeAreas(), ['Westshire']);
      // A comma list reads too; anything else is ignored.
      expect(
        CareerFileSettings.fromJson({
          'targets': {'excludeAreas': 'Southshire, Eastshire'},
        }).excludeAreas,
        ['Southshire', 'Eastshire'],
      );
      expect(
        CareerFileSettings.fromJson({
          'targets': {'excludeAreas': 7},
        }).excludeAreas,
        isNull,
      );
    });

    test('keyDates become to-dos due on the day; broken ones are skipped', () async {
      final s = CareerFileSettings.fromJson({
        'targets': {
          'keyDates': [
            {'date': '2027-01-15', 'what': 'English test'},
            {'date': 'soon', 'what': 'No day'},
            {'date': '2027-02-01'},
            {'day': '2027-03-01', 'title': 'Course starts'},
            'not an object',
          ],
        },
      });
      expect(
        [for (final t in s.todos) '${t.due} ${t.title}'],
        ['2027-01-15 English test', '2027-03-01 Course starts'],
      );
      await CareerFile(book).apply(s, today: '2026-12-09');
      final todos = await book.todos();
      expect(todos.map((t) => t.target), containsAll(['2027-01-15', '2027-03-01']));
    });
  });

  group('new entrant', () {
    test('pay at the floor in an open code fits; care and low pay do not', () {
      // 2134's floor is 70% of its going rate, above £33,400.
      final dev = newEntrantFit(title: 'Software developer', salaryMin: 34000, rules: rules);
      expect(dev.fits, isFalse);
      expect(dev.floor, greaterThan(33400));
      expect(newEntrantFit(title: 'Software developer', salaryMin: 40000, rules: rules).fits, isTrue);
      expect(newEntrantFit(title: 'Software developer', salaryMin: 30000, rules: rules).fits, isFalse);
      expect(
        newEntrantFit(title: 'Software developer', salaryMin: 30000, salaryMax: 40000, rules: rules).fits,
        isTrue,
      );
      expect(newEntrantFit(title: 'Software developer', rules: rules).why, contains('no yearly pay'));
      expect(newEntrantFit(title: 'Care worker', salaryMin: 40000, rules: rules).fits, isFalse);
      expect(
        newEntrantFit(title: 'Software developer', salaryMin: 50000, country: 'IE', rules: rules).fits,
        isFalse,
      );
    });

    test('a saved search can keep only new-entrant jobs', () async {
      final book = CareerBook(await Store.open(memoryDatabase()));
      final db = book.db;
      useSponsorRules(rules);
      addTearDown(() => useSponsorRules(null));
      await db.batch(
        (b) => b.insertAll(db.jobListings, [
          JobListingsCompanion.insert(
            id: 'a',
            title: 'Software developer',
            salaryMin: const Value(40000),
            found: '2026-12-01',
          ),
          JobListingsCompanion.insert(
            id: 'b',
            title: 'Software developer',
            salaryMin: const Value(34000),
            found: '2026-12-01',
          ),
        ]),
      );
      final s = await book.saveSearch(
        const SavedSearch(
          id: 's',
          name: 'Dev',
          role: 'Software developer',
          exactOnly: true,
          created: '2026-12-01',
          newEntrant: true,
        ),
      );
      final again = (await book.savedSearches()).single;
      expect(again.newEntrant, isTrue);
      expect(s.matching(await db.select(db.jobListings).get(), sampleProfile).map((j) => j.id), ['a']);
    });
  });

  group('the CQC file', () {
    test('website, phone and position are read when the file has them', () async {
      final rows = Stream.fromIterable([
        [
          'Location ID',
          'Location Name',
          'Provider ID',
          'Provider Name',
          'Location Web Address',
          'Location Telephone Number',
          'Location Latitude',
          'Location Longitude',
          'Registered Manager',
        ],
        [
          '1-000000001',
          'Bright Meadow House',
          '1-100',
          'Bright Meadow Care Ltd',
          'www.bright-meadow.example',
          '01000 000000',
          '53.81',
          '-1.55',
          'A Person',
        ],
      ]);
      final l = (await readHsca(rows)).single;
      expect(l.website, 'www.bright-meadow.example');
      expect(l.phone, '01000 000000');
      expect(l.latitude, 53.81);
      expect(l.longitude, -1.55);
      expect(l.toString(), isNot(contains('A Person')));
    });
  });

  test('todos import keeps a key date once', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    final s = CareerFileSettings.fromJson({
      'keyDates': [
        {'date': '2027-01-15', 'what': 'English test'},
      ],
    });
    await CareerFile(book).apply(s, today: '2026-12-09');
    await CareerFile(book).apply(s, today: '2026-12-09');
    expect((await book.todos()).where((t) => t.title == 'English test').length, 1);
  });
}
