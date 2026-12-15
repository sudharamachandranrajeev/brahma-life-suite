import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' show today;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/cqc.dart';
import 'package:udyoga/domain/employer_finder.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/postcodes.dart';
import 'package:udyoga/domain/sponsors.dart';
import 'package:udyoga/ui/care_finder_page.dart';
import 'package:udyoga/ui/job_page.dart';

import 'app_harness.dart';

// Every employer, place and postcode here is made up.

CqcLocation _loc(String id, String provider, {double lat = 53.81}) => CqcLocation(
  locationId: id,
  providerId: 'P$id',
  providerName: provider,
  locationName: '$provider House',
  town: 'Northtown',
  postcode: 'ZZ1 1AA',
  localAuthority: 'Northshire',
  providerLocalAuthority: 'Northshire',
  activities: 'Personal care|Nursing care',
  rating: 'Good',
  dormant: false,
  careHome: true,
  companiesHouse: '',
  providerKey: cqcKey(provider),
  locationKey: cqcKey('$provider House'),
  website: 'www.bright-meadow.example',
  phone: '',
  latitude: lat,
  longitude: -1.55,
);

void main() {
  final now = today();
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('udyoga-finder'));
  tearDown(() => tmp.deleteSync(recursive: true));

  final register = SponsorRegister.of(const [
    Sponsor(name: 'Bright Meadow Care Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'A'),
  ]);

  testWidgets('a job page shows the employer\'s sponsorship stance', (tester) async {
    final app = AppHarness(tester)..phone();
    late String id;
    await app.open(
      seed: (b) async {
        await b.saveEmployerStance(
          const EmployerStance(
            employer: 'Bright Meadow Care Ltd',
            stance: Stance.supports,
            day: '2026-12-08',
            source: 'email from HR',
          ),
        );
        id = (await b.importPostings(
          [
            const Posting(
              source: 'reed',
              sourceId: 'x',
              title: 'Care Assistant',
              company: 'Bright Meadow Care',
              location: 'Northtown',
              country: 'GB',
            ),
          ],
          await b.profile(),
          today: now,
        )).single;
      },
    );
    await app.run(home: JobPage(id));
    expect(find.text('Confirmed: supports a switch (2026-12-08, email from HR)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });

  testWidgets('the finder lists licensed care providers near a postcode', (tester) async {
    final app = AppHarness(tester)..phone();
    await app.open(
      seed: (b) => b.db.batch(
        (x) => x.insertAll(b.db.cqcLocations, [
          _loc('1', 'Bright Meadow Care Ltd'),
          _loc('2', 'Unlicensed Care Ltd'),
          _loc('3', 'Faraway Care Ltd', lat: 55.5),
        ]),
      ),
    );
    final postcodes = MockClient((r) async {
      if (r.url.path == '/robots.txt') return http.Response('', 404);
      if (r.url.path.contains('/nearest')) return http.Response(jsonEncode({'result': []}), 200);
      return http.Response(
        jsonEncode({
          'result': [
            {
              'query': 'ZZ1 1AA',
              'result': {'latitude': 53.80, 'longitude': -1.55},
            },
          ],
        }),
        200,
      );
    });
    await app.run(
      home: const CareFinderPage(),
      overrides: [
        sponsorRegisterProvider.overrideWith((_) async => register),
        cqcStoreProvider.overrideWith(
          (_) async => CqcStore(app.session.db, PoliteFetcher(app.session.db, postcodes), tmp),
        ),
        postcodesProvider.overrideWith(
          (_) => Postcodes(app.session.db, PoliteFetcher(app.session.db, postcodes, sleep: (_) async {})),
        ),
      ],
    );
    await app.enter('Your postcode', 'zz1 1aa');
    await app.tap(find.byKey(const Key('finder-search')));
    await app.settle();
    expect(find.text('Bright Meadow Care Ltd'), findsOneWidget);
    expect(find.text('Unlicensed Care Ltd'), findsNothing);
    expect(find.text('Faraway Care Ltd'), findsNothing);
    expect(find.text('Licensed sponsor'), findsOneWidget);
    expect(find.text('Sponsorship stance: not known'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });
}
