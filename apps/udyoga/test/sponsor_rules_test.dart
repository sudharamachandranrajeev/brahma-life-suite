import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/occupations.dart';
import 'package:udyoga/domain/sponsor_route.dart';
import 'package:udyoga/domain/sponsor_rules.dart';
import 'package:udyoga/domain/sponsorship_wording.dart';
import 'package:yaml/yaml.dart';

import '../tool/gen_sponsor_rules.dart' as gen;

final shipped = SponsorRules.parse(File(sponsorRulesAsset).readAsStringSync());

List<String> texts(List<RouteLine> lines) => [for (final l in lines) l.text];

void main() {
  group('the shipped rules file', () {
    test('every rule has a code, a checked-on day and an official source', () {
      expect(shipped.rules, isNotEmpty);
      expect(shipped.checkedOn, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      for (final r in shipped.rules) {
        expect(r.codes, isNotEmpty);
        expect(r.checkedOn, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')), reason: r.code);
        expect(r.sourceUrl, startsWith('https://www.gov.uk/'), reason: r.code);
      }
    });

    test('the asset matches the YAML it is made from', () async {
      final yaml = File(gen.yamlPath).readAsStringSync();
      final data = gen.plain(loadYaml(yaml)) as Map<String, Object?>;
      expect(gen.check(data), isEmpty);
      expect(data['checked_on'], shipped.checkedOn);
      expect((data['rules'] as List).length, shipped.rules.length);
    });

    test('the generator refuses a rule with no source or a bad date', () {
      final problems = gen.check({
        'checked_on': '2026-12-08',
        'care_switch_apply_before': '2028-07-22',
        'rules': [
          {
            'codes': ['6135'],
            'checked_on': 'last week',
            'new_applicants': false,
            'in_country_switch': true,
          },
        ],
      });
      expect(problems, hasLength(2));
    });

    test('rules older than 90 days are stale', () {
      final r = SponsorRules(checkedOn: '2026-01-01', rules: const []);
      expect(r.staleOn('2026-03-31'), isFalse);
      expect(r.staleOn('2026-04-02'), isTrue);
    });

    test('the hourly floor rises on 1 April 2027', () {
      expect(shipped.hourlyFloorOn('2027-03-31')!.amount, 12.82);
      expect(shipped.hourlyFloorOn('2027-04-01')!.amount, 13.21);
      expect(shipped.nextHourlyFloorAfter('2026-12-09')!.from, '2027-04-01');
      expect(shipped.nextHourlyFloorAfter('2027-04-01'), isNull);
    });

    test('the last safe day for a care switch is 21 Jul 2028', () {
      expect(shipped.careSwitchLastDay, '2028-07-21');
    });
  });

  group('what a code means', () {
    test('care workers: switch inside the UK only, after 3 months with the same sponsor', () {
      final lines = routeLines(shipped.ruleFor('6135')!, shipped, today: '2026-12-09');
      final t = texts(lines).join('\n');
      expect(t, contains('Switch from inside the UK only, after 3 months'));
      expect(t, contains('Apply by 21 Jul 2028'));
      expect(t, contains('registered with CQC'));
      expect(t, contains('£25,000 a year and £12.82 an hour'));
      expect(t, contains('From 1 Apr 2027 the hourly minimum is £13.21'));
      expect(lines.any((l) => l.tone == RouteTone.blocked), isFalse);
    });

    test('senior care workers have the same switch rule', () {
      expect(
        texts(routeLines(shipped.ruleFor('6136')!, shipped, today: '2026-12-09')).join(),
        contains('after 3 months'),
      );
    });

    test('healthcare assistants: certificate by 30 Dec 2026, then the list entry ends', () {
      final before = routeLines(shipped.ruleFor('6131')!, shipped, today: '2026-12-09');
      expect(before.first.tone, RouteTone.deadline);
      expect(before.first.text, contains('issued by 30 Dec 2026 (21 days left)'));
      final after = routeLines(shipped.ruleFor('6131')!, shipped, today: '2027-01-05');
      expect(after.first.tone, RouteTone.blocked);
    });

    test('admin codes cannot be sponsored for new applicants', () {
      for (final code in ['4131', '4211', '4216', '4159', '3543']) {
        final lines = routeLines(shipped.ruleFor(code)!, shipped, today: '2026-12-09');
        expect(lines.single.tone, RouteTone.blocked, reason: code);
      }
      expect(
        routeLines(shipped.ruleFor('4216')!, shipped, today: '2026-12-09').single.text,
        contains('can never be sponsored'),
      );
      expect(
        routeLines(shipped.ruleFor('4159')!, shipped, today: '2026-12-09').single.text,
        contains('cannot be sponsored for new applicants'),
      );
    });

    test('a code with a new-entrant rate says so', () {
      final t = texts(routeLines(shipped.ruleFor('3549')!, shipped, today: '2026-12-09')).join('\n');
      expect(t, contains('New entrants'));
      expect(t, contains('£33,400'));
    });
  });

  group('NHS bands', () {
    test('reads the band from an advert', () {
      expect(nhsBandIn('Healthcare Assistant, Band 3'), '3');
      expect(nhsBandIn('AfC Band 8a manager'), '8a');
      expect(nhsBandIn('A band of volunteers'), isNull);
    });

    test('Bands 1 and 2 are never sponsorable; Band 5 is not allowed for 6131', () {
      final hca = shipped.ruleFor('6131');
      expect(bandLine('2', hca, shipped)!.tone, RouteTone.blocked);
      expect(bandLine('5', hca, shipped)!.text, contains('only Band 3 or 4'));
      final b3 = bandLine('3', hca, shipped)!;
      expect(b3.tone, RouteTone.condition);
      expect(b3.text, contains('£25,000'));
      expect(b3.text, contains('going rate £24,071'));
      expect(bandLine('4', hca, shipped)!.text, contains('£26,530'));
    });
  });

  group('an advert', () {
    const m6135 = OccupationMatch(
      title: 'Care Assistant',
      soc: '6135',
      socTitle: 'Care workers',
      exact: true,
    );
    const m6131 = OccupationMatch(
      title: 'Healthcare Assistant',
      soc: '6131',
      socTitle: 'Nursing auxiliaries',
    );

    test('a care job below the hourly floor is blocked; one between floors is warned', () {
      final low = assessSponsorRoute(
        title: 'Care Assistant',
        description: 'Guaranteed hours. £12.50 per hour.',
        socs: const [m6135],
        rules: shipped,
        today: '2026-12-09',
      );
      expect(low.hourly, 12.5);
      expect(low.blocked, isTrue);
      final mid = assessSponsorRoute(
        title: 'Care Assistant',
        description: 'Visa Sponsorship is available for UK based candidates only. £12.90 an hour.',
        socs: const [m6135],
        rules: shipped,
        today: '2026-12-09',
      );
      expect(mid.blocked, isFalse);
      expect(mid.wording!.wording, SponsorshipWording.ukBasedOnly);
      expect(texts(mid.lines).last, contains('below the £13.21 needed from 1 Apr 2027'));
    });

    test('an NHS Band 2 advert with the standard line is blocked and not an offer', () {
      final r = assessSponsorRoute(
        title: 'Healthcare Support Worker Band 2',
        description:
            'Applications from job seekers who require current Skilled worker sponsorship to work in '
            'the UK are welcome and will be considered alongside all other applications.',
        socs: const [m6131],
        rules: shipped,
        today: '2026-12-09',
        salaryMin: 24465,
        salaryMax: 24465,
        currency: 'GBP',
      );
      expect(r.band, '2');
      expect(r.wording!.wording, SponsorshipWording.boilerplate);
      expect(r.blocked, isTrue);
      expect(texts(r.lines).join('\n'), contains('Band 2 jobs cannot be sponsored'));
    });

    test('yearly pay below the floor is a block', () {
      final r = assessSponsorRoute(
        title: 'Healthcare Assistant Band 3',
        description: '',
        socs: const [m6131],
        rules: shipped,
        today: '2026-12-09',
        salaryMin: 24071,
        salaryMax: 24071,
        currency: 'GBP',
      );
      expect(texts(r.lines).join('\n'), contains('below the £25,000'));
    });

    test('a title with no rule falls back to the next likely code', () {
      final r = assessSponsorRoute(
        title: 'Support Worker',
        description: '',
        socs: const [
          OccupationMatch(title: 'Support Worker', soc: '3223'),
          m6135,
        ],
        rules: shipped,
        today: '2026-12-09',
      );
      expect(r.soc, '6135');
      expect(r.otherCodes, ['3223']);
    });

    test('reads hourly rates in the usual forms', () {
      expect(hourlyRateIn('£12.82 per hour'), 12.82);
      expect(hourlyRateIn('£13.50/hr'), 13.5);
      expect(hourlyRateIn('£13 - £14 an hour'), 13);
      expect(hourlyRateIn('£25,000 a year'), isNull);
    });
  });
}
