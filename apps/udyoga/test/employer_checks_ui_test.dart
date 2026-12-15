import 'dart:io';

import 'package:brahma_core/brahma_core.dart' show today;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/app/employer_checks_settings.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/cqc.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/licence_watch.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/sponsors.dart';
import 'package:udyoga/ui/job_page.dart';

import 'app_harness.dart';

// Every employer and place here is made up.

CqcLocation _loc(String id, String provider) => CqcLocation(
  locationId: id,
  providerId: 'P$id',
  providerName: provider,
  locationName: provider,
  town: 'Northtown',
  postcode: 'ZZ1 1ZZ',
  localAuthority: 'Northshire',
  providerLocalAuthority: 'Northshire',
  activities: 'Personal care',
  rating: 'Good',
  dormant: false,
  careHome: true,
  companiesHouse: '',
  providerKey: cqcKey(provider),
  locationKey: cqcKey(provider),
  website: '',
  phone: '',
);

void main() {
  final now = today();
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('udyoga-checks'));
  tearDown(() => tmp.deleteSync(recursive: true));

  final register = SponsorRegister.of(const [
    Sponsor(name: 'Bright Meadow Care Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'A'),
    Sponsor(name: 'Agency Staffing Ltd', town: 'Northtown', routes: {'Skilled Worker'}, rating: 'A'),
  ]);
  final quiet = MockClient((_) async => http.Response('', 404));

  Future<void> showJob(WidgetTester tester, String company, List<String> expected) async {
    final app = AppHarness(tester)..phone();
    late String id;
    await app.open(
      seed: (b) async {
        await b.db.batch((x) => x.insertAll(b.db.cqcLocations, [_loc('1', 'Bright Meadow Care Ltd')]));
        id = (await b.importPostings(
          [
            Posting(
              source: 'reed',
              sourceId: company,
              title: 'Care Assistant',
              company: company,
              location: 'Northtown',
              country: 'GB',
            ),
          ],
          await b.profile(),
          today: now,
        )).single;
      },
    );
    await app.run(
      home: JobPage(id),
      overrides: [
        sponsorRegisterProvider.overrideWith((_) async => register),
        cqcStoreProvider.overrideWith(
          (_) async => CqcStore(app.session.db, PoliteFetcher(app.session.db, quiet), tmp),
        ),
      ],
    );
    for (final t in expected) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    expect(tester.takeException(), isNull);
    await app.close();
  }

  testWidgets('a care sponsor registered with CQC shows both, and can sponsor', (tester) async {
    await showJob(tester, 'Bright Meadow Care', [
      'Licensed sponsor (Skilled Worker / Health and Care)',
      'CQC registered for care (Good)',
      'Can sponsor care workers: yes',
    ]);
  });

  testWidgets('a sponsor with no CQC registration is flagged for a care job', (tester) async {
    await showJob(tester, 'Agency Staffing', [
      'Sponsor but not CQC-registered',
      'Can sponsor care workers: no',
    ]);
  });

  testWidgets('Today shows a saved employer whose licence may be revoked, and dismisses it', (tester) async {
    final app = AppHarness(tester)..desktop();
    await app.open(
      seed: (b) => b.setPref(licenceNoticesKey, [
        const LicenceNotice(employer: 'Saved Care Ltd', change: 'removed', on: '2099-01-02').toJson(),
      ]),
    );
    await app.run();
    expect(find.text('Sponsor licence changes'), findsOneWidget);
    expect(find.text('Licence may be revoked: Saved Care Ltd'), findsOneWidget);
    await app.tap(find.byTooltip('Dismiss'));
    expect(find.text('Sponsor licence changes'), findsNothing);
    expect((await tester.runAsync(app.book.licenceNotices))!, isEmpty);
    await app.close();
  });

  testWidgets('the settings card offers the CQC download and a Companies House key', (tester) async {
    final app = AppHarness(tester)..phone();
    await app.open();
    await app.run(
      home: Scaffold(body: ListView(children: const [EmployerChecksCard(phone: true)])),
      overrides: [
        cqcStoreProvider.overrideWith(
          (_) async => CqcStore(app.session.db, PoliteFetcher(app.session.db, quiet), tmp),
        ),
      ],
    );
    expect(find.text('Care employer checks (UK)'), findsOneWidget);
    expect(find.text('CQC data: not downloaded.'), findsOneWidget);
    expect(find.text('Download CQC data'), findsOneWidget);
    expect(find.text('Add Companies House key'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });
}
