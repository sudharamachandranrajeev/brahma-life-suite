// The area profile card on a job page. Every place, code and count is made
// up; the postcodes use the unused ZZ area.
import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show today;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/app/providers.dart';
import 'package:udyoga/domain/area_profile.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/feeds.dart';
import 'package:udyoga/domain/polite.dart';
import 'package:udyoga/domain/postcodes.dart';
import 'package:udyoga/ui/job_page.dart';

import 'app_harness.dart';

CensusTable _table() {
  List<int> spread(int each) => List.filled(19, each);
  String row(List<int> c) => [c.fold(0, (a, b) => a + b), ...c].join('\t');
  return CensusTable.parse(
    CensusNation.englandWales,
    [
      ['G', ...CensusNation.englandWales.columns].join('\t'),
      'A\tE02999991\tExample Green\tNorthtown 001\tE06999999\t${row(spread(10))}',
      'L\tE06999999\tNorthtown\t${row(spread(100))}',
      'C\tE92000001\tEngland\t${row(spread(1000))}',
    ].join('\n'),
  );
}

void main() {
  tearDown(() => useCensusTable(null));

  Future<String> seedJob(CareerBook b, {bool on = true}) async {
    if (on) await b.db.setLocalSetting(LocalKeys.areaProfile, 'on');
    return (await b.importPostings(
      [
        const Posting(
          source: 'reed',
          sourceId: 'area-1',
          title: 'Care Assistant',
          company: 'Bright Meadow Care',
          location: 'Northtown, ZZ1 1AA',
          country: 'GB',
        ),
      ],
      await b.profile(),
      today: today(),
    )).single;
  }

  final postcodes = MockClient((r) async {
    if (r.url.path == '/robots.txt') return http.Response('', 404);
    return http.Response(
      jsonEncode({
        'result': [
          {
            'query': 'ZZ1 1AA',
            'result': {
              'latitude': 53.8,
              'longitude': -1.5,
              'admin_district': 'Northtown',
              'codes': {'msoa21': 'E02999991', 'lsoa21': 'E01999991', 'admin_district': 'E06999999'},
            },
          },
        ],
      }),
      200,
    );
  });

  testWidgets('the card is off until turned on in Settings', (tester) async {
    final app = AppHarness(tester)..desktop();
    late String id;
    await app.open(seed: (b) async => id = await seedJob(b, on: false));
    await app.run(home: JobPage(id));
    expect(find.byKey(const ValueKey('area-profile')), findsNothing);
    await app.close();
  });

  testWidgets('turned on, a job page shows who lives around the workplace', (tester) async {
    useCensusTable(_table());
    final app = AppHarness(tester)..desktop();
    late String id;
    await app.open(seed: (b) async => id = await seedJob(b));
    await app.run(
      home: JobPage(id),
      overrides: [
        postcodesProvider.overrideWith(
          (_) => Postcodes(app.session.db, PoliteFetcher(app.session.db, postcodes, sleep: (_) async {})),
        ),
      ],
    );
    final card = find.byKey(const ValueKey('area-profile'));
    await tester.scrollUntilVisible(card, 300, scrollable: find.byType(Scrollable).first);
    await app.settle();
    expect(find.text('People living near this workplace'), findsOneWidget);
    expect(find.textContaining('not the staff'), findsOneWidget);
    expect(find.textContaining('Example Green (Northtown 001), Northtown'), findsOneWidget);
    // Five groups, alphabetical, Other last; each against Northtown and England.
    final labels = [
      'Asian, Asian British or Asian Welsh',
      'Black, Black British, Black Welsh, Caribbean or African',
      'Mixed or Multiple ethnic groups',
      'White',
      'Other ethnic group',
    ];
    final ys = [for (final l in labels) tester.getTopLeft(find.text(l).first).dy];
    expect(ys, [...ys]..sort());
    expect(find.text('Northtown 26.3% · England 26.3%'), findsWidgets);
    await app.tap(find.text('Show all 19 groups'));
    expect(find.text('Bangladeshi'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await app.close();
  });
}
