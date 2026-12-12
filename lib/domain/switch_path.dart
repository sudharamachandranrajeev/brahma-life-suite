/// The care worker switch tracker (sponsorship plan S3): someone already in
/// the UK works in a care job (6135 or 6136) and, after three months with
/// that employer, the employer can sponsor them to switch to a Health and
/// Care visa. This works out the dates and checks from the job's facts and
/// the shipped rules (assets/rules/uk_sponsor_rules.json). It is a guide to
/// the published rules, not immigration advice.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show addDays, newId;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'eligibility.dart' show addMonths;
import 'json.dart';
import 'sponsor_rules.dart';
import 'work_rights.dart';

/// Contract kinds. Only [guaranteed] hours can meet the salary rules.
abstract final class SwitchContract {
  static const guaranteed = 'guaranteed';
  static const zeroHours = 'zero';
  static const bank = 'bank';

  static const labels = {
    guaranteed: 'Guaranteed hours',
    zeroHours: 'Zero-hours',
    bank: 'Bank or as required',
    '': 'Not known yet',
  };
}

/// One thing to have ready before applying.
class SwitchItem {
  const SwitchItem(this.id, this.title, this.detail);
  final String id, title, detail;
}

/// The checklist, in the order it is usually done.
const switchChecklist = [
  SwitchItem(
    'employer',
    "The employer's written confirmation",
    'An email or letter saying it will sponsor your switch after three months, for this job and code.',
  ),
  SwitchItem(
    'english',
    'English at B2 in all four skills',
    'Reading, writing, speaking and listening: an approved English test (SELT), or another proof the '
        'rules accept.',
  ),
  SwitchItem(
    'enic',
    'UK ENIC statement, if you need one',
    'If you prove your English or a qualification with a degree from outside the UK.',
  ),
  SwitchItem('dbs', 'DBS check', 'The employer arranges it for care work; keep the certificate number.'),
  SwitchItem(
    'shareCode',
    'Right to work share code',
    'From the "Prove your right to work" service on GOV.UK, for the employer\'s checks.',
  ),
];

/// A neutral note on settlement, with where to get advice.
const switchSettlementNote =
    'Switching to your own Skilled Worker permission can change your route to settlement. Time on it may '
    'count from the switch rather than from your current visa, a partner who settles alongside you may be '
    'affected, and settlement rules are changing. Before you apply, ask a regulated immigration adviser '
    '(registered with the Immigration Advice Authority) or a solicitor. Udyoga does not give advice.';

const switchAdviceUrl = 'https://www.gov.uk/find-an-immigration-adviser';

/// A care worker switch the person is tracking.
class SwitchPath {
  const SwitchPath({
    required this.id,
    required this.employer,
    this.jobTitle = '',
    this.soc = '6135',
    this.started,
    this.weeklyHours,
    this.hourlyRate,
    this.contract = '',
    this.done = const {},
    this.notes = '',
    this.created = '',
    this.updated = '',
  });

  final String id, employer, jobTitle, soc;

  /// The job's first day (yyyy-MM-dd), or null while it is planned.
  final String? started;
  final double? weeklyHours, hourlyRate;
  final String contract;

  /// Checklist item id: the day it was done.
  final Map<String, String> done;
  final String notes, created, updated;

  factory SwitchPath.fromRow(SwitchPathRow r) => SwitchPath(
    id: r.id,
    employer: r.employer,
    jobTitle: r.jobTitle,
    soc: r.soc,
    started: r.started,
    weeklyHours: r.weeklyHours,
    hourlyRate: r.hourlyRate,
    contract: r.contract,
    done: {for (final e in decodeObject(r.checklist).entries) e.key: str(e.value)},
    notes: r.notes,
    created: r.created,
    updated: r.updated,
  );

  CareerSwitchPathsCompanion toRow() => CareerSwitchPathsCompanion.insert(
    id: id,
    employer: employer,
    jobTitle: Value(jobTitle),
    soc: Value(soc),
    started: Value(started),
    weeklyHours: Value(weeklyHours),
    hourlyRate: Value(hourlyRate),
    contract: Value(contract),
    checklist: Value(jsonEncode(done)),
    notes: Value(notes),
    created: created,
    updated: updated,
    deleted: const Value(false),
  );

  SwitchPath copyWith({
    String? employer,
    String? jobTitle,
    String? soc,
    String? Function()? started,
    double? Function()? weeklyHours,
    double? Function()? hourlyRate,
    String? contract,
    Map<String, String>? done,
    String? notes,
    String? updated,
  }) => SwitchPath(
    id: id,
    employer: employer ?? this.employer,
    jobTitle: jobTitle ?? this.jobTitle,
    soc: soc ?? this.soc,
    started: started == null ? this.started : started(),
    weeklyHours: weeklyHours == null ? this.weeklyHours : weeklyHours(),
    hourlyRate: hourlyRate == null ? this.hourlyRate : hourlyRate(),
    contract: contract ?? this.contract,
    done: done ?? this.done,
    notes: notes ?? this.notes,
    created: created,
    updated: updated ?? this.updated,
  );
}

/// How one check stands.
enum SwitchTone { ok, warning, blocked, unknown }

class SwitchCheck {
  const SwitchCheck(this.tone, this.text);
  final SwitchTone tone;
  final String text;

  @override
  String toString() => '${tone.name}: $text';
}

/// The dates and checks for a [SwitchPath] on one day.
class SwitchPlan {
  const SwitchPlan({
    required this.path,
    required this.applyBy,
    required this.applyByWhy,
    required this.latestStart,
    required this.checks,
    this.cosFrom,
    this.yearPay,
  });
  final SwitchPath path;

  /// The day three months with the employer are up: the first day it can
  /// issue the certificate of sponsorship. Null before a start date.
  final String? cosFrom;

  /// The last day to apply: the earlier of the right to work's end and the
  /// last day before the care switch closes.
  final String applyBy;

  /// Why [applyBy] is that day.
  final String applyByWhy;

  /// The latest start date that still leaves three months before [applyBy].
  final String latestStart;

  /// Pay a year counted the way the rules count it (up to 48 hours a week).
  final double? yearPay;

  final List<SwitchCheck> checks;

  bool get blocked => checks.any((c) => c.tone == SwitchTone.blocked);
  bool get allOk => checks.every((c) => c.tone == SwitchTone.ok);

  /// Checklist items not done yet.
  List<SwitchItem> get todo => [
    for (final i in switchChecklist)
      if (!path.done.containsKey(i.id)) i,
  ];
}

/// The right to work in the UK that ends soonest and has not ended, or null.
String? ukRightEnds(WorkRights rights, {required String today}) {
  final ends = [
    for (final r in rights.rightToWork)
      if (r.country == 'GB' && r.until != null && r.until!.compareTo(today) >= 0) r.until!,
  ]..sort();
  return ends.firstOrNull;
}

/// Works out [p]'s dates and checks on [today]. [rightEnds] is the last day
/// of the person's current UK right to work, when it ends.
SwitchPlan planSwitch(SwitchPath p, SponsorRules rules, {required String today, String? rightEnds}) {
  final closeDay = rules.careSwitchLastDay;
  final byRight = rightEnds != null && rightEnds.compareTo(closeDay) < 0;
  final applyBy = byRight ? rightEnds : closeDay;
  final applyByWhy = byRight
      ? 'the day your current permission ends'
      : 'the last day before care worker switches close on ${ruleDay(rules.careSwitchApplyBefore)}';
  final latestStart = addMonths(applyBy, -3);
  final cosFrom = p.started == null ? null : addMonths(p.started!, 3);
  final checks = <SwitchCheck>[];

  // Timing.
  if (cosFrom != null) {
    if (cosFrom.compareTo(applyBy) > 0) {
      checks.add(
        SwitchCheck(
          SwitchTone.blocked,
          'Three months in this job end on ${ruleDay(cosFrom)}, after the last day to apply '
          '(${ruleDay(applyBy)}).',
        ),
      );
    } else {
      final room = DateTime.parse(applyBy).difference(DateTime.parse(cosFrom)).inDays;
      checks.add(
        SwitchCheck(
          room < 28 ? SwitchTone.warning : SwitchTone.ok,
          'Three months in this job end on ${ruleDay(cosFrom)}; the employer can issue the certificate from '
          'then. ${room < 28 ? 'That leaves only $room days to apply.' : 'That leaves $room days to apply.'}',
        ),
      );
    }
  } else if (today.compareTo(latestStart) > 0) {
    checks.add(
      SwitchCheck(
        SwitchTone.blocked,
        'A job starting now would not reach three months by ${ruleDay(applyBy)}: the latest start was '
        '${ruleDay(latestStart)}.',
      ),
    );
  } else {
    checks.add(SwitchCheck(SwitchTone.unknown, 'Add the start date to work out the dates.'));
  }

  // Code.
  if (p.soc != '6135' && p.soc != '6136') {
    checks.add(
      SwitchCheck(
        SwitchTone.blocked,
        'This switch is for care workers (6135) and senior care workers (6136) only; the job is ${p.soc}.',
      ),
    );
  }

  // Contract.
  switch (p.contract) {
    case SwitchContract.guaranteed when (p.weeklyHours ?? 0) > 0:
      checks.add(SwitchCheck(SwitchTone.ok, 'Guaranteed hours: ${_hours(p.weeklyHours!)} a week.'));
    case SwitchContract.zeroHours || SwitchContract.bank:
      checks.add(
        SwitchCheck(
          SwitchTone.blocked,
          '${SwitchContract.labels[p.contract]} work cannot meet the salary rules: the pay must come from '
          'guaranteed hours. Ask for a contract with guaranteed weekly hours.',
        ),
      );
    default:
      checks.add(
        SwitchCheck(
          SwitchTone.unknown,
          'Add the guaranteed weekly hours from the contract (not zero-hours or bank).',
        ),
      );
  }

  // Pay.
  double? yearPay;
  final rate = p.hourlyRate, hours = p.weeklyHours;
  if (rate != null && rate > 0) {
    // The certificate's date is what counts; before a start date, today.
    final at = cosFrom != null && cosFrom.compareTo(today) > 0 ? cosFrom : today;
    final floor = rules.hourlyFloorOn(at);
    if (floor != null) {
      checks.add(
        rate + 1e-9 >= floor.amount
            ? SwitchCheck(SwitchTone.ok, '${pounds(rate)} an hour meets the ${pounds(floor.amount)} minimum.')
            : SwitchCheck(
                SwitchTone.blocked,
                '${pounds(rate)} an hour is below the ${pounds(floor.amount)} minimum in force on ${ruleDay(at)}.',
              ),
      );
    }
    final next = rules.nextHourlyFloorAfter(at);
    if (next != null && next.from.compareTo(applyBy) <= 0 && rate + 1e-9 < next.amount) {
      checks.add(
        SwitchCheck(
          SwitchTone.warning,
          'From ${ruleDay(next.from)} the minimum rises to ${pounds(next.amount)} an hour. If the certificate '
          'is issued on or after that day, the rate must be at least that.',
        ),
      );
    }
    if (hours != null && hours > 0) {
      final counted = hours > rules.maxCountedHours ? rules.maxCountedHours.toDouble() : hours;
      yearPay = rate * counted * 52;
      checks.add(
        yearPay + 1e-6 >= rules.careYearFloor
            ? SwitchCheck(
                SwitchTone.ok,
                '${pounds(yearPay.round())} a year meets the ${pounds(rules.careYearFloor)} minimum.',
              )
            : SwitchCheck(
                SwitchTone.blocked,
                '${pounds(yearPay.round())} a year (${_hours(counted)} hours a week) is below the '
                '${pounds(rules.careYearFloor)} minimum. It needs about '
                '${_hours((rules.careYearFloor / (rate * 52)).ceilToDouble())} guaranteed hours a week at this '
                'rate.',
              ),
      );
    }
  } else {
    checks.add(SwitchCheck(SwitchTone.unknown, 'Add the hourly rate to check the pay.'));
  }

  return SwitchPlan(
    path: p,
    cosFrom: cosFrom,
    applyBy: applyBy,
    applyByWhy: applyByWhy,
    latestStart: latestStart,
    yearPay: yearPay,
    checks: checks,
  );
}

String _hours(double h) => h == h.roundToDouble() ? '${h.round()}' : h.toStringAsFixed(1);

/// A dated reminder from a switch plan, for Today.
class SwitchReminder {
  const SwitchReminder(this.title, this.date);
  final String title, date;
}

/// The plan's reminders still to come or overdue: the certificate date and
/// the last day to apply; the latest start while there is no start date.
List<SwitchReminder> switchReminders(SwitchPlan plan) => [
  if (plan.path.started == null) SwitchReminder('Latest start for a care switch', plan.latestStart),
  if (plan.cosFrom case final c?) SwitchReminder('Ask ${plan.path.employer} for your certificate', c),
  SwitchReminder('Last day to apply for your care switch', plan.applyBy),
];

/// The reminders that need the person on [today]: due within 30 days or
/// already passed, while the last day to apply has not gone by.
List<SwitchReminder> switchDue(SwitchPlan plan, String today) {
  if (plan.applyBy.compareTo(today) < 0) return const [];
  final soon = addDays(today, 30);
  return [
    for (final r in switchReminders(plan))
      if (r.date.compareTo(soon) <= 0) r,
  ];
}

String _now() => DateTime.now().toUtc().toIso8601String();

/// Switch plans on the book.
extension SwitchPaths on CareerBook {
  /// The switch plans, oldest first.
  Future<List<SwitchPath>> switchPaths() async => [
    for (final r
        in await (db.select(db.careerSwitchPaths)
              ..where((s) => s.deleted.not())
              ..orderBy([(s) => OrderingTerm.asc(s.created)]))
            .get())
      SwitchPath.fromRow(r),
  ];

  /// Saves [p] (a new one when its id is empty) and returns it as saved.
  Future<SwitchPath> saveSwitchPath(SwitchPath p) async {
    final now = _now();
    final out = SwitchPath(
      id: p.id.isEmpty ? newId() : p.id,
      employer: p.employer.trim(),
      jobTitle: p.jobTitle.trim(),
      soc: p.soc,
      started: p.started,
      weeklyHours: p.weeklyHours,
      hourlyRate: p.hourlyRate,
      contract: p.contract,
      done: p.done,
      notes: p.notes,
      created: p.created.isEmpty ? now : p.created,
      updated: now,
    );
    await save(db.careerSwitchPaths, out.toRow(), out.id);
    return out;
  }

  /// Ticks checklist item [item] on [day], or clears it when [day] is null.
  Future<void> markSwitchItem(String id, String item, String? day) async {
    final r = await (db.select(db.careerSwitchPaths)..where((s) => s.id.equals(id))).getSingleOrNull();
    if (r == null || r.deleted) return;
    final p = SwitchPath.fromRow(r);
    final done = {...p.done};
    if (day == null) {
      done.remove(item);
    } else {
      done[item] = day;
    }
    await saveSwitchPath(p.copyWith(done: done));
  }

  /// Removes the plan [id] from every device.
  Future<void> removeSwitchPath(String id) => remove(db.careerSwitchPaths, id);
}
