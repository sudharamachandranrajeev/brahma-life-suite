/// UK sponsorship rules per SOC 2020 code, shipped as data
/// (assets/rules/uk_sponsor_rules.json, made by tool/gen_sponsor_rules.dart
/// from tool/data/uk_sponsor_rules.yaml). Each rule carries the day it was
/// checked and the page it was checked on, so the app can say how old the
/// rules are and warn when they want checking again.
///
/// The pure functions here turn a code, a band and a day into plain lines:
/// "switch from inside the UK only, after 3 months with this employer",
/// "certificate by 30 Dec 2026", "cannot be sponsored for new applicants".
/// None of it is legal advice.
library;

import 'package:brahma_core/brahma_core.dart' show addDays, daysBetween;
import 'package:flutter/services.dart';

import 'json.dart';

/// The shipped rules.
const sponsorRulesAsset = 'assets/rules/uk_sponsor_rules.json';

/// An hourly minimum and the day it starts.
class HourlyFloor {
  const HourlyFloor({required this.from, required this.amount, this.why = '', this.sourceUrl = ''});
  final String from;
  final double amount;
  final String why, sourceUrl;
}

/// What the rules say about one group of SOC 2020 codes.
class SocRule {
  const SocRule({
    required this.codes,
    required this.title,
    required this.newApplicants,
    required this.inCountrySwitch,
    required this.checkedOn,
    required this.sourceUrl,
    this.sourceTitle = '',
    this.examples = const [],
    this.switchOnly = false,
    this.sameSponsorMonths = 0,
    this.applyBefore,
    this.cosIssuedBefore,
    this.cqcRequired = false,
    this.nurseSettingRequired = false,
    this.never = false,
    this.yearFloor,
    this.hourFloor,
    this.newEntrantFloor,
    this.bandsAllowed = const [],
    this.list = '',
    this.conditions = const [],
    this.unconfirmed = const [],
  });

  final List<String> codes;
  final String title;

  /// Open to someone who never held Skilled Worker permission before
  /// 22 July 2025, from abroad.
  final bool newApplicants;

  /// Open to that person as a switch from inside the UK.
  final bool inCountrySwitch;

  /// Only as a switch from inside the UK (care workers).
  final bool switchOnly;

  /// Months with the same sponsor before it may issue the certificate.
  final int sameSponsorMonths;

  /// The application must be made before this day (yyyy-MM-dd), or null.
  final String? applyBefore;

  /// The certificate must be issued before this day (yyyy-MM-dd), or null.
  final String? cosIssuedBefore;

  /// The sponsor must be registered with CQC (England).
  final bool cqcRequired;

  /// The setting must employ registered nurses (6131).
  final bool nurseSettingRequired;

  /// Never eligible (Table 6).
  final bool never;

  /// Pay a year (GBP) and an hour the job must reach; null when not set.
  final int? yearFloor;
  final double? hourFloor;

  /// The new-entrant floor a year, when one applies.
  final int? newEntrantFloor;

  /// NHS bands that may be sponsored in this code ("3", "4"); empty: any.
  final List<String> bandsAllowed;
  final String list, sourceTitle, sourceUrl, checkedOn;
  final List<String> examples, conditions, unconfirmed;

  String get code => codes.join('/');

  /// No route at all for someone new to Skilled Worker.
  bool get closed => never || (!newApplicants && !inCountrySwitch);

  factory SocRule.fromJson(Json j) => SocRule(
    codes: strs(j['codes']),
    title: str(j['title']),
    examples: strs(j['examples']),
    newApplicants: j['new_applicants'] == true,
    inCountrySwitch: j['in_country_switch'] == true,
    switchOnly: j['switch_only'] == true,
    sameSponsorMonths: intOf(j['same_sponsor_months']) ?? 0,
    applyBefore: isDay(str(j['apply_before'])) ? str(j['apply_before']) : null,
    cosIssuedBefore: isDay(str(j['cos_issued_before'])) ? str(j['cos_issued_before']) : null,
    cqcRequired: j['cqc_required'] == true,
    nurseSettingRequired: j['nurse_setting_required'] == true,
    never: j['never'] == true,
    yearFloor: intOf(j['year_floor']),
    hourFloor: numOf(j['hour_floor']),
    newEntrantFloor: intOf(j['new_entrant_floor']),
    bandsAllowed: strs(j['bands_allowed']),
    list: str(j['list']),
    conditions: strs(j['conditions']),
    unconfirmed: strs(j['unconfirmed']),
    checkedOn: str(j['checked_on']),
    sourceTitle: str(j['source_title']),
    sourceUrl: str(j['source_url']),
  );
}

/// The whole rules file.
class SponsorRules {
  const SponsorRules({
    required this.checkedOn,
    required this.rules,
    this.rulesVersion = '',
    this.reviewAfterDays = 90,
    this.careSwitchApplyBefore = '2028-07-22',
    this.careSwitchSourceUrl = '',
    this.careYearFloor = 25000,
    this.maxCountedHours = 48,
    this.hourlyFloors = const [],
    this.newEntrantFloor = 33400,
    this.newEntrantCareFloor = 25000,
    this.newEntrantShare = 0.7,
    this.newEntrantConditions = const [],
    this.newEntrantSourceUrl = '',
    this.bandRates = const {},
    this.bandsNever = const {'1', '2'},
    this.bandSourceUrl = '',
  });

  final String checkedOn, rulesVersion;
  final int reviewAfterDays;
  final List<SocRule> rules;

  /// SW 6.1B: a care worker's in-country application must be made before this day.
  final String careSwitchApplyBefore, careSwitchSourceUrl;
  final int careYearFloor, maxCountedHours;
  final List<HourlyFloor> hourlyFloors;
  final int newEntrantFloor, newEntrantCareFloor;
  final double newEntrantShare;
  final List<String> newEntrantConditions;
  final String newEntrantSourceUrl;

  /// NHS band going rates a year (Table 4, England).
  final Map<String, int> bandRates;
  final Set<String> bandsNever;
  final String bandSourceUrl;

  factory SponsorRules.fromJson(Json j) {
    final ne = obj(j['new_entrant']);
    final bands = obj(j['nhs_bands']);
    return SponsorRules(
      checkedOn: str(j['checked_on']),
      rulesVersion: str(j['rules_version']),
      reviewAfterDays: intOf(j['review_after_days']) ?? 90,
      careSwitchApplyBefore: isDay(str(j['care_switch_apply_before']))
          ? str(j['care_switch_apply_before'])
          : '2028-07-22',
      careSwitchSourceUrl: str(j['care_switch_source_url']),
      careYearFloor: intOf(j['care_year_floor']) ?? 25000,
      maxCountedHours: intOf(j['max_counted_hours']) ?? 48,
      hourlyFloors: [
        for (final f in objs(j['hourly_floors']))
          if (isDay(str(f['from'])) && numOf(f['amount']) != null)
            HourlyFloor(
              from: str(f['from']),
              amount: numOf(f['amount'])!,
              why: str(f['why']),
              sourceUrl: str(f['source_url']),
            ),
      ]..sort((a, b) => a.from.compareTo(b.from)),
      newEntrantFloor: intOf(ne['floor']) ?? 33400,
      newEntrantCareFloor: intOf(ne['care_floor']) ?? 25000,
      newEntrantShare: numOf(ne['share']) ?? 0.7,
      newEntrantConditions: strs(ne['conditions']),
      newEntrantSourceUrl: str(ne['source_url']),
      bandRates: {for (final e in obj(bands['rates']).entries) e.key.toLowerCase(): ?intOf(e.value)},
      bandsNever: {...strs(bands['never']).map((b) => b.toLowerCase())},
      bandSourceUrl: str(bands['source_url']),
      rules: [for (final r in objs(j['rules'])) SocRule.fromJson(r)],
    );
  }

  factory SponsorRules.parse(String text) => SponsorRules.fromJson(decodeObject(text));

  /// The rule for [soc], or null when the file has none.
  SocRule? ruleFor(String soc) => rules.where((r) => r.codes.contains(soc.trim())).firstOrNull;

  /// Days since the rules were checked, on [today].
  int ageOn(String today) => isDay(checkedOn) ? daysBetween(checkedOn, today) : 1 << 20;

  /// True once the rules are older than [reviewAfterDays] on [today].
  bool staleOn(String today) => ageOn(today) > reviewAfterDays;

  /// The hourly minimum in force on [day], or null.
  HourlyFloor? hourlyFloorOn(String day) =>
      hourlyFloors.where((f) => f.from.compareTo(day) <= 0).lastOrNull ?? hourlyFloors.firstOrNull;

  /// The next rise in the hourly minimum after [day], or null.
  HourlyFloor? nextHourlyFloorAfter(String day) =>
      hourlyFloors.where((f) => f.from.compareTo(day) > 0).firstOrNull;

  /// The last safe day to apply for a care worker switch (the day before
  /// [careSwitchApplyBefore]).
  String get careSwitchLastDay => addDays(careSwitchApplyBefore, -1);
}

/// "8 Dec 2026" for a yyyy-MM-dd day.
String ruleDay(String d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final p = d.split('-');
  if (p.length != 3) return d;
  return '${int.parse(p[2])} ${months[int.parse(p[1]) - 1]} ${p[0]}';
}

/// "£25,000", "£12.82".
String pounds(num n) {
  final whole = n == n.roundToDouble();
  final digits = whole ? n.round().toString() : n.toStringAsFixed(2);
  final parts = digits.split('.');
  final grouped = parts.first.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '£${parts.length > 1 ? '$grouped.${parts[1]}' : grouped}';
}

SponsorRules? _loaded;
Future<SponsorRules>? _loading;

/// The rules once loaded, or null before [loadSponsorRules] finishes.
SponsorRules? get loadedSponsorRules => _loaded;

/// Loads the shipped rules once. [bundle] is for tests.
Future<SponsorRules> loadSponsorRules({AssetBundle? bundle}) {
  final have = _loaded;
  if (have != null) return Future.value(have);
  return _loading ??= () async {
    try {
      final text = await (bundle ?? rootBundle).loadString(sponsorRulesAsset);
      return _loaded = SponsorRules.parse(text);
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }();
}

/// Uses [rules] as the loaded rules (tests), or forgets them with null.
void useSponsorRules(SponsorRules? rules) {
  _loaded = rules;
  _loading = null;
}

// ---- what a code means for someone who needs sponsorship ----

/// How a line about a code reads.
enum RouteTone { blocked, deadline, condition, info }

/// One plain line about sponsorship for a code.
class RouteLine {
  const RouteLine(this.tone, this.text);
  final RouteTone tone;
  final String text;

  @override
  String toString() => '${tone.name}: $text';
}

/// What [rule] means on [today] for someone who would need sponsorship and
/// is already in the UK, as plain lines, most important first.
List<RouteLine> routeLines(SocRule rule, SponsorRules rules, {required String today}) {
  final out = <RouteLine>[];
  if (rule.never) {
    out.add(RouteLine(RouteTone.blocked, '${rule.title} (${rule.code}) can never be sponsored.'));
    return out;
  }
  if (rule.closed) {
    out.add(
      RouteLine(
        RouteTone.blocked,
        '${rule.title} (${rule.code}) cannot be sponsored for new applicants: only for people who held '
        'Skilled Worker permission before 22 Jul 2025.',
      ),
    );
    return out;
  }
  if (rule.cosIssuedBefore case final before?) {
    final last = addDays(before, -1);
    if (today.compareTo(last) > 0) {
      out.add(
        RouteLine(
          RouteTone.blocked,
          'The list entry for ${rule.code} ended on ${ruleDay(before)}. New certificates may no longer be '
          'possible: check the latest rules.',
        ),
      );
    } else {
      final days = daysBetween(today, last);
      out.add(
        RouteLine(
          RouteTone.deadline,
          'The certificate of sponsorship must be issued by ${ruleDay(last)} '
          '(${days == 0 ? 'today' : '$days ${days == 1 ? 'day' : 'days'} left'}).',
        ),
      );
    }
  }
  if (rule.switchOnly) {
    final last = rule.applyBefore != null ? addDays(rule.applyBefore!, -1) : rules.careSwitchLastDay;
    out.add(
      RouteLine(
        RouteTone.condition,
        'Switch from inside the UK only, after ${rule.sameSponsorMonths} months working for this employer in '
        'the role. New visas from abroad are closed.',
      ),
    );
    out.add(
      RouteLine(
        today.compareTo(last) > 0 ? RouteTone.blocked : RouteTone.deadline,
        'Apply by ${ruleDay(last)}, and before your current permission ends.',
      ),
    );
  }
  if (rule.cqcRequired) {
    out.add(
      const RouteLine(
        RouteTone.condition,
        'In England the employer must be a licensed sponsor and registered with CQC for a regulated activity.',
      ),
    );
  }
  if (rule.nurseSettingRequired) {
    out.add(
      const RouteLine(
        RouteTone.condition,
        'Only where registered nurses or other registered health professionals also work.',
      ),
    );
  }
  if (rule.yearFloor case final y?) {
    final hour = rule.hourFloor == null ? null : rules.hourlyFloorOn(today);
    out.add(
      RouteLine(
        RouteTone.condition,
        'Pay at least ${pounds(y)} a year'
        '${hour == null ? '' : ' and ${pounds(hour.amount)} an hour'} of guaranteed basic pay.',
      ),
    );
    final next = hour == null ? null : rules.nextHourlyFloorAfter(today);
    if (next != null) {
      out.add(
        RouteLine(
          RouteTone.info,
          'From ${ruleDay(next.from)} the hourly minimum is ${pounds(next.amount)} (${next.why}).',
        ),
      );
    }
  }
  if (rule.newEntrantFloor case final ne?) {
    out.add(
      RouteLine(
        RouteTone.info,
        'New entrants (under 26, recently a student or graduate, or working towards registration or '
        'chartered status) need at least ${pounds(ne)}.',
      ),
    );
  }
  return out;
}

/// An NHS Agenda for Change band named in [text] ("Band 3", "band 8a"), in
/// lower case, or null.
String? nhsBandIn(String text) {
  final m = RegExp(r'\b(?:AfC\s+)?band\s*([1-9])\s*([a-d])?\b', caseSensitive: false).firstMatch(text);
  if (m == null) return null;
  return '${m[1]}${(m[2] ?? '').toLowerCase()}';
}

/// What an NHS band means for sponsorship in [rule]'s code: null when the
/// band is fine or there is nothing to say.
RouteLine? bandLine(String band, SocRule? rule, SponsorRules rules) {
  final b = band.toLowerCase();
  if (rules.bandsNever.contains(b)) {
    return RouteLine(RouteTone.blocked, 'Band $band jobs cannot be sponsored.');
  }
  if (rule != null && rule.bandsAllowed.isNotEmpty && !rule.bandsAllowed.contains(b)) {
    return RouteLine(
      RouteTone.blocked,
      'Band $band cannot be sponsored in ${rule.code}: only Band ${rule.bandsAllowed.join(' or ')}.',
    );
  }
  final rate = rules.bandRates[b];
  if (rate != null && rule != null && !rule.closed) {
    final floor = (rule.yearFloor ?? 0) > rate ? rule.yearFloor! : rate;
    return RouteLine(
      RouteTone.condition,
      'Band $band: the pay must be at least ${pounds(floor)} a year full time (going rate ${pounds(rate)}).',
    );
  }
  return null;
}
