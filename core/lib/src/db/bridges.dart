import 'dart:convert';

import 'package:drift/drift.dart';

// Tables two Brahma apps share, so one learns what the other knows as soon
// as both sync with the same account. Each app declares the ones it uses,
// with exactly these class names, and lists their SQL names in its
// `syncedTables`:
//
//   @DataClassName('StudyPlan')
//   class BridgeStudyPlans extends Table with SyncedRow, StudyPlanColumns {}
//   @DataClassName('StudyProgressRow')
//   class BridgeStudyProgress extends Table with SyncedRow, StudyProgressColumns {}
//   @DataClassName('WorkLogRow')
//   class BridgeWorkLog extends Table with SyncedRow, WorkLogColumns {}
//   @DataClassName('SharedLearningNoteRow')
//   class BridgeLearningNotes extends Table with SyncedRow, LearningNoteBridgeColumns {}
//   @DataClassName('TodaySummaryRow')
//   class BridgeTodaySummary extends Table with SyncedRow, TodaySummaryColumns {}
//
// One app writes each table; the other only reads it. A row is the whole
// message, as JSON, so an older app that does not know a field ignores it,
// and an app without the table ignores the rows. With no sync server the
// apps still swap the same content as files.

/// `bridge_study_plans`: a study plan one app (Udyoga) sends to the learning
/// app (Vidya). Re-sending the same plan keeps its id and replaces it.
mixin StudyPlanColumns on Table {
  /// The app that wrote it, as its identity id (`udyoga`).
  TextColumn get source => text()();

  /// The plan, as "vidya-curriculum" JSON (version 1).
  TextColumn get plan => text()();

  /// When it was last sent (UTC, ISO 8601). Tells the reader it changed.
  TextColumn get updated => text()();
}

/// `bridge_study_progress`: what the learning app reports back for a plan.
/// Its id is the plan's id.
mixin StudyProgressColumns on Table {
  /// The `updated` of the plan version added to the learning app; empty
  /// until it is added.
  TextColumn get planUpdated => text().withDefault(const Constant(''))();

  /// [StudyProgress] as JSON.
  TextColumn get progress => text().withDefault(const Constant('{}'))();

  /// When the progress last changed (UTC, ISO 8601).
  TextColumn get updated => text()();
}

/// One finished course, certificate or degree.
typedef FinishedLearning = ({String title, String kind, String provider, String finished});

/// A skill and how well it is held, 0 (not rated) to 5 (expert).
typedef RatedSkill = ({String name, String category, int level});

/// What the learner finished and can do, the content of a progress row.
class StudyProgress {
  const StudyProgress({this.learning = const [], this.skills = const []});

  final List<FinishedLearning> learning;
  final List<RatedSkill> skills;

  /// Reads what any version wrote; a damaged or missing field reads as empty.
  factory StudyProgress.parse(String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return const StudyProgress();
    }
    if (json is! Map) return const StudyProgress();
    String s(Object? v) => v is String ? v : '';
    List<Map<Object?, Object?>> maps(Object? v) => [if (v is List) ...v.whereType<Map<Object?, Object?>>()];
    return StudyProgress(
      learning: [
        for (final m in maps(json['learning']))
          if (s(m['title']).isNotEmpty)
            (
              title: s(m['title']),
              kind: s(m['kind']),
              provider: s(m['provider']),
              finished: s(m['finished']),
            ),
      ],
      skills: [
        for (final m in maps(json['skills']))
          if (s(m['name']).isNotEmpty)
            (
              name: s(m['name']),
              category: s(m['category']),
              level: m['level'] is int ? m['level']! as int : 0,
            ),
      ],
    );
  }

  /// Stable text for the row: the same progress always gives the same text,
  /// so the writer can skip a write that changes nothing.
  String encode() => jsonEncode({
    'learning': [
      for (final l in learning)
        {'title': l.title, 'kind': l.kind, 'provider': l.provider, 'finished': l.finished},
    ],
    'skills': [
      for (final k in skills) {'name': k.name, 'category': k.category, 'level': k.level},
    ],
  });
}

/// `bridge_work_log`: the work log the admin app (Sachiva) shares with the
/// career app (Udyoga) and the learning app (Vidya). One row, id
/// [WorkLog.rowId]. Sachiva writes it; the others only read it. The same
/// message also travels as a file, `sachiva-work-log.json`.
mixin WorkLogColumns on Table {
  /// The app that wrote it, as its identity id (`sachiva`).
  TextColumn get source => text()();

  /// The log, as work-log JSON (version 1), already pseudonymised and masked.
  TextColumn get log => text()();

  /// When it was last written (UTC, ISO 8601). Tells the reader it changed.
  TextColumn get updated => text()();
}

/// One thing done at work, as Sachiva read it. Numbers may be null.
/// `negated` means the work did not happen, so it is not evidence.
typedef WorkLogEntry = ({
  String id,
  String day,
  String text,
  String activity,
  String verb,
  String object,
  double? quantity,
  double? ofTotal,
  String? unit,
  String? outcome,
  String polarity,
  String? scope,
  String? scopeLevel,
  List<String> competencies,
  List<String> ksf,
  bool negated,
  String? sourceKind,
});

/// A total for one kind of work in a month (`2026-11`) or year (`2026`):
/// `amount` adds up the numbers given, `counted` is how many gave one and
/// `times` how many did not.
typedef WorkLogCount = ({
  String period,
  String key,
  String activity,
  String? unit,
  double amount,
  int counted,
  int times,
});

/// A milestone reached, with the entry that reached it.
typedef WorkLogAchievement = ({
  String id,
  String kind,
  String title,
  String? activity,
  String? unit,
  String? competency,
  String? month,
  double? threshold,
  String day,
  String? entryId,
  String entryText,
});

/// The one current gap: a competency or KSF dimension with no recent
/// evidence. `since` is null when there never was any.
typedef WorkLogGap = ({String id, String? competency, String? ksf, String? since, String text});

/// One sentence of a story, with where it came from (`entry`, `record`,
/// `you` or `ai`). `we` keeps "we": only the user can say what they did.
typedef WorkLogSentence = ({String text, String? entryId, String from, bool we});

/// What a story still needs, asked of the user, never invented.
typedef WorkLogQuestion = ({String id, String part, String? entryId, String text});

/// An interview story draft (situation, task, action, result).
typedef WorkLogStory = ({
  String id,
  String title,
  List<String> entryIds,
  List<WorkLogSentence> situation,
  List<WorkLogSentence> task,
  List<WorkLogSentence> action,
  List<WorkLogSentence> result,
  bool confirmed,
  List<String> competencies,
  List<String> ksf,
  List<WorkLogQuestion> questions,
});

/// The user's NHS band and the one they are aiming for.
typedef WorkLogProfile = ({String myBand, String aimingFor});

/// The content of a work-log row or file, read as far as it can be.
class WorkLog {
  const WorkLog({
    this.version = 0,
    this.source = '',
    this.asOf = '',
    this.from = '',
    this.to = '',
    this.entries = const [],
    this.counts = const [],
    this.achievements = const [],
    this.gap,
    this.stories = const [],
    this.profile,
  });

  /// The id of the one row in `bridge_work_log`.
  static const rowId = 'sachiva.worklog';

  /// The message version this reader understands.
  static const current = 1;

  /// The file name of the file route.
  static const fileName = 'sachiva-work-log.json';

  /// The `v` the message gave, kept even when it could not be read, so the
  /// app can say "update to read this"; 0 when there was none.
  final int version;
  final String source;

  /// The day it was built for (`YYYY-MM-DD`).
  final String asOf;

  /// The window it covers, both ends included.
  final String from;
  final String to;

  /// Oldest first.
  final List<WorkLogEntry> entries;

  /// Months, then years; oldest first.
  final List<WorkLogCount> counts;
  final List<WorkLogAchievement> achievements;
  final WorkLogGap? gap;
  final List<WorkLogStory> stories;
  final WorkLogProfile? profile;

  /// Whether the message was a version this reader understands.
  bool get readable => version == current;

  /// Nothing to show: no entries, totals, milestones, gap or stories.
  bool get isEmpty =>
      entries.isEmpty && counts.isEmpty && achievements.isEmpty && gap == null && stories.isEmpty;

  /// Reads any message; a damaged or missing field reads as empty, unknown
  /// fields are ignored, and a version other than [current] reads as empty
  /// with its [version] kept. Never throws.
  factory WorkLog.parse(String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return const WorkLog();
    }
    if (json is! Map) return const WorkLog();
    final raw = json['v'];
    final version = raw is int ? raw : (raw is double && raw == raw.roundToDouble() ? raw.toInt() : 0);
    if (version != current) return WorkLog(version: version);

    String s(Object? v) => v is String ? v : '';
    String? ns(Object? v) => v is String ? v : null;
    double? n(Object? v) => v is num && v.isFinite ? v.toDouble() : null;
    int i(Object? v) => v is int ? v : (v is double && v.isFinite ? v.toInt() : 0);
    bool b(Object? v) => v == true;
    List<String> strings(Object? v) => [if (v is List) ...v.whereType<String>()];
    List<Map<Object?, Object?>> maps(Object? v) => [if (v is List) ...v.whereType<Map<Object?, Object?>>()];
    Map<Object?, Object?> map(Object? v) => v is Map<Object?, Object?> ? v : const {};

    List<WorkLogSentence> sentences(Object? v) => [
      for (final m in maps(v))
        if (s(m['text']).isNotEmpty)
          (text: s(m['text']), entryId: ns(m['entryId']), from: s(m['from']), we: b(m['we'])),
    ];

    final window = map(json['window']);
    final gap = map(json['gap']);
    final profile = map(json['profile']);
    return WorkLog(
      version: version,
      source: s(json['source']),
      asOf: s(json['asOf']),
      from: s(window['from']),
      to: s(window['to']),
      entries: [
        for (final m in maps(json['entries']))
          if (s(m['id']).isNotEmpty)
            (
              id: s(m['id']),
              day: s(m['day']),
              text: s(m['text']),
              activity: s(m['activity']),
              verb: s(m['verb']),
              object: s(m['object']),
              quantity: n(m['quantity']),
              ofTotal: n(m['ofTotal']),
              unit: ns(m['unit']),
              outcome: ns(m['outcome']),
              polarity: s(m['polarity']),
              scope: ns(m['scope']),
              scopeLevel: ns(m['scopeLevel']),
              competencies: strings(m['competencies']),
              ksf: strings(m['ksf']),
              negated: b(m['negated']),
              sourceKind: ns(m['sourceKind']),
            ),
      ],
      counts: [
        for (final m in maps(json['counts']))
          if (s(m['key']).isNotEmpty && s(m['activity']).isNotEmpty)
            (
              period: s(m['period']),
              key: s(m['key']),
              activity: s(m['activity']),
              unit: ns(m['unit']),
              amount: n(m['amount']) ?? 0,
              counted: i(m['counted']),
              times: i(m['times']),
            ),
      ],
      achievements: [
        for (final m in maps(json['achievements']))
          if (s(m['id']).isNotEmpty && s(m['title']).isNotEmpty)
            (
              id: s(m['id']),
              kind: s(m['kind']),
              title: s(m['title']),
              activity: ns(m['activity']),
              unit: ns(m['unit']),
              competency: ns(m['competency']),
              month: ns(m['month']),
              threshold: n(m['threshold']),
              day: s(m['day']),
              entryId: ns(m['entryId']),
              entryText: s(m['entryText']),
            ),
      ],
      gap: s(gap['id']).isEmpty || s(gap['text']).isEmpty
          ? null
          : (
              id: s(gap['id']),
              competency: ns(gap['competency']),
              ksf: ns(gap['ksf']),
              since: ns(gap['since']),
              text: s(gap['text']),
            ),
      stories: [
        for (final m in maps(json['stories']))
          if (s(m['id']).isNotEmpty)
            (
              id: s(m['id']),
              title: s(m['title']),
              entryIds: strings(m['entryIds']),
              situation: sentences(m['situation']),
              task: sentences(m['task']),
              action: sentences(m['action']),
              result: sentences(m['result']),
              confirmed: b(m['confirmed']),
              competencies: strings(m['competencies']),
              ksf: strings(m['ksf']),
              questions: [
                for (final q in maps(m['questions']))
                  if (s(q['text']).isNotEmpty)
                    (id: s(q['id']), part: s(q['part']), entryId: ns(q['entryId']), text: s(q['text'])),
              ],
            ),
      ],
      profile: s(profile['myBand']).isEmpty && s(profile['aimingFor']).isEmpty
          ? null
          : (myBand: s(profile['myBand']), aimingFor: s(profile['aimingFor'])),
    );
  }

  /// The entries logged on [day] (`YYYY-MM-DD`), oldest first.
  List<WorkLogEntry> entriesOn(String day) => [
    for (final e in entries)
      if (e.day == day) e,
  ];
}

// ---- money and wealth (Artha and Samriddhi) ----
//
//   @DataClassName('MoneySnapshotRow')
//   class BridgeMoneySnapshot extends Table with SyncedRow, MoneySnapshotColumns {}
//   @DataClassName('WealthSnapshotRow')
//   class BridgeWealthSnapshot extends Table with SyncedRow, WealthSnapshotColumns {}
//
// Artha writes `bridge_money_snapshot` (row id [MoneySnapshot.rowId]);
// Samriddhi writes `bridge_wealth_snapshot` (row id [WealthSnapshot.rowId]).
// Each reads the other's. Amounts are exact: whole minor units (pence) of
// the snapshot's currency. Like every synced row they travel end-to-end
// encrypted, so the server never sees them.

/// `bridge_money_snapshot`: money in and out, as the ledger app sees it.
mixin MoneySnapshotColumns on Table {
  /// The app that wrote it, as its identity id (`artha`).
  TextColumn get source => text()();

  /// [MoneySnapshot] as JSON.
  TextColumn get snapshot => text().withDefault(const Constant('{}'))();

  /// When it last changed (UTC, ISO 8601).
  TextColumn get updated => text()();
}

/// `bridge_wealth_snapshot`: holdings and net worth, as the wealth app sees it.
mixin WealthSnapshotColumns on Table {
  /// The app that wrote it, as its identity id (`samriddhi`).
  TextColumn get source => text()();

  /// [WealthSnapshot] as JSON.
  TextColumn get snapshot => text().withDefault(const Constant('{}'))();

  /// When it last changed (UTC, ISO 8601).
  TextColumn get updated => text()();
}

/// Spend in one category over the snapshot's month.
typedef CategorySpend = ({String category, int amount});

/// Money owed on one account (a positive balance is owed).
typedef DebtBalance = ({String name, int balance});

/// The cash forecast in short: the balance now, at the end and at its lowest.
typedef CashForecastSummary = ({int days, int start, int end, int low, String lowDate});

/// When an account's last statement (or import) ended; empty when never.
typedef AccountFreshness = ({String account, String lastStatement});

/// Value held in one asset class (`equity`, `bonds`, `property`, `gold`, `cash`).
typedef ClassValue = ({String assetClass, int value});

/// Net worth at the end of one month (`2026-10`).
typedef MonthValue = ({String month, int value});

/// Value exposed to one currency, country or asset class ([kind] says which).
typedef Exposure = ({String kind, String key, int value});

/// What the ledger app shares: one month of money in and out, cash, debts,
/// the 90-day forecast and how fresh each account's figures are.
class MoneySnapshot {
  const MoneySnapshot({
    this.version = current,
    this.currency = '',
    this.month = '',
    this.asOf = '',
    this.income = 0,
    this.spend = 0,
    this.spendByCategory = const [],
    this.fixedCosts = 0,
    this.liquidCash = 0,
    this.debts = const [],
    this.forecast,
    this.freshness = const [],
  });

  /// The version this code writes. Readers accept any: newer fields are
  /// ignored, missing ones read as empty.
  static const current = 1;

  /// The one row Artha keeps up to date.
  static const rowId = 'artha.money';

  final int version;

  /// ISO 4217 code every amount is in (`GBP`).
  final String currency;

  /// The month the flows cover (`2026-11`), and the day they run to.
  final String month, asOf;

  /// Money in and out over [month], in minor units.
  final int income, spend;
  final List<CategorySpend> spendByCategory;

  /// Regular bills and subscriptions per month.
  final int fixedCosts;

  /// Cash that can be spent today (current and savings accounts).
  final int liquidCash;
  final List<DebtBalance> debts;
  final CashForecastSummary? forecast;
  final List<AccountFreshness> freshness;

  bool get isEmpty => currency.isEmpty;

  int get debtTotal => debts.fold(0, (a, d) => a + d.balance);

  /// Reads what any version wrote; a damaged or missing field reads as empty.
  factory MoneySnapshot.parse(String text) {
    final json = _object(text);
    if (json == null) return const MoneySnapshot(version: 0);
    final f = json['forecast'];
    return MoneySnapshot(
      version: _int(json['v']),
      currency: _str(json['currency']),
      month: _str(json['month']),
      asOf: _str(json['asOf']),
      income: _int(json['income']),
      spend: _int(json['spend']),
      spendByCategory: [
        for (final m in _maps(json['spendByCategory']))
          if (_str(m['category']).isNotEmpty) (category: _str(m['category']), amount: _int(m['amount'])),
      ],
      fixedCosts: _int(json['fixedCosts']),
      liquidCash: _int(json['liquidCash']),
      debts: [
        for (final m in _maps(json['debts']))
          if (_str(m['name']).isNotEmpty) (name: _str(m['name']), balance: _int(m['balance'])),
      ],
      forecast: f is Map
          ? (
              days: _int(f['days']),
              start: _int(f['start']),
              end: _int(f['end']),
              low: _int(f['low']),
              lowDate: _str(f['lowDate']),
            )
          : null,
      freshness: [
        for (final m in _maps(json['freshness']))
          if (_str(m['account']).isNotEmpty)
            (account: _str(m['account']), lastStatement: _str(m['lastStatement'])),
      ],
    );
  }

  /// Stable text: the same snapshot always gives the same text, so the
  /// writer can skip a write that changes nothing.
  String encode() => jsonEncode({
    'v': current,
    'currency': currency,
    'month': month,
    'asOf': asOf,
    'income': income,
    'spend': spend,
    'spendByCategory': [
      for (final c in spendByCategory) {'category': c.category, 'amount': c.amount},
    ],
    'fixedCosts': fixedCosts,
    'liquidCash': liquidCash,
    'debts': [
      for (final d in debts) {'name': d.name, 'balance': d.balance},
    ],
    'forecast': forecast == null
        ? null
        : {
            'days': forecast!.days,
            'start': forecast!.start,
            'end': forecast!.end,
            'low': forecast!.low,
            'lowDate': forecast!.lowDate,
          },
    'freshness': [
      for (final a in freshness) {'account': a.account, 'lastStatement': a.lastStatement},
    ],
  });
}

/// What the wealth app shares: holdings in short, net worth by month and
/// exposure totals.
class WealthSnapshot {
  const WealthSnapshot({
    this.version = current,
    this.currency = '',
    this.asOf = '',
    this.holdingsCount = 0,
    this.holdingsTotal = 0,
    this.byClass = const [],
    this.netWorth = const [],
    this.exposure = const [],
  });

  static const current = 1;

  /// The one row Samriddhi keeps up to date.
  static const rowId = 'samriddhi.wealth';

  final int version;
  final String currency, asOf;
  final int holdingsCount, holdingsTotal;
  final List<ClassValue> byClass;

  /// Oldest month first.
  final List<MonthValue> netWorth;
  final List<Exposure> exposure;

  bool get isEmpty => currency.isEmpty;

  /// The newest month's net worth, or null when none is known.
  MonthValue? get latestNetWorth => netWorth.isEmpty ? null : netWorth.last;

  factory WealthSnapshot.parse(String text) {
    final json = _object(text);
    if (json == null) return const WealthSnapshot(version: 0);
    final h = json['holdings'] is Map ? json['holdings'] as Map : const {};
    return WealthSnapshot(
      version: _int(json['v']),
      currency: _str(json['currency']),
      asOf: _str(json['asOf']),
      holdingsCount: _int(h['count']),
      holdingsTotal: _int(h['total']),
      byClass: [
        for (final m in _maps(h['byClass']))
          if (_str(m['assetClass']).isNotEmpty) (assetClass: _str(m['assetClass']), value: _int(m['value'])),
      ],
      netWorth: [
        for (final m in _maps(json['netWorth']))
          if (_str(m['month']).isNotEmpty) (month: _str(m['month']), value: _int(m['value'])),
      ],
      exposure: [
        for (final m in _maps(json['exposure']))
          if (_str(m['kind']).isNotEmpty && _str(m['key']).isNotEmpty)
            (kind: _str(m['kind']), key: _str(m['key']), value: _int(m['value'])),
      ],
    );
  }

  String encode() => jsonEncode({
    'v': current,
    'currency': currency,
    'asOf': asOf,
    'holdings': {
      'count': holdingsCount,
      'total': holdingsTotal,
      'byClass': [
        for (final c in byClass) {'assetClass': c.assetClass, 'value': c.value},
      ],
    },
    'netWorth': [
      for (final m in netWorth) {'month': m.month, 'value': m.value},
    ],
    'exposure': [
      for (final e in exposure) {'kind': e.kind, 'key': e.key, 'value': e.value},
    ],
  });
}

// ---- shared learning vault & cross-app Today summary ----

/// `bridge_learning_notes`: learning notes shared into Vidya's vault by any
/// Brahma app (`vidya`, `udyoga`, `sachiva`). The same JSON shape travels as
/// an offline file (`shared-learning-notes.json`).
mixin LearningNoteBridgeColumns on Table {
  /// The app that wrote the note (`vidya`, `udyoga`, `sachiva`).
  TextColumn get source => text()();

  /// Local calendar day (`yyyy-MM-dd`).
  TextColumn get day => text()();

  TextColumn get title => text()();

  /// Markdown body (already checked/sanitised for confidentiality by the sender).
  TextColumn get body => text().withDefault(const Constant(''))();

  /// JSON array of tag strings (e.g. `["learned","interview"]`).
  TextColumn get tags => text().withDefault(const Constant('[]'))();

  /// Optional source link (`https://...`).
  TextColumn get url => text().withDefault(const Constant(''))();

  /// When the note was last updated (UTC ISO 8601).
  TextColumn get updated => text()();
}

/// One learning note exchanged via `bridge_learning_notes` or
/// `shared-learning-notes.json`.
class SharedLearningNote {
  const SharedLearningNote({
    required this.id,
    required this.source,
    required this.day,
    required this.title,
    this.body = '',
    this.tags = const [],
    this.url = '',
    required this.updated,
  });

  final String id;
  final String source;
  final String day;
  final String title;
  final String body;
  final List<String> tags;
  final String url;
  final String updated;

  Map<String, Object> toJson() => {
    'id': id,
    'source': source,
    'day': day,
    'title': title,
    'body': body,
    'tags': tags,
    'url': url,
    'updated': updated,
  };

  static SharedLearningNote? fromMap(Map<Object?, Object?> m) {
    final id = _str(m['id']).trim();
    final title = _str(m['title']).trim();
    if (id.isEmpty || title.isEmpty) return null;
    final rawTags = m['tags'];
    final tags = <String>[
      if (rawTags is List)
        for (final t in rawTags)
          if (_str(t).trim().isNotEmpty) _str(t).trim(),
    ];
    return SharedLearningNote(
      id: id,
      source: _str(m['source']).trim(),
      day: _str(m['day']).trim(),
      title: title,
      body: _str(m['body']),
      tags: tags,
      url: _str(m['url']).trim(),
      updated: _str(m['updated']).trim(),
    );
  }
}

/// Encodes [notes] as `shared-learning-notes.json` (version 1).
String encodeSharedNotes(List<SharedLearningNote> notes, {String source = ''}) => jsonEncode({
  'format': 'brahma-shared-notes',
  'version': 1,
  if (source.isNotEmpty) 'source': source,
  'notes': [for (final n in notes) n.toJson()],
});

/// Parses `shared-learning-notes.json` (version 1). Damaged or unknown fields
/// are skipped rather than throwing.
List<SharedLearningNote> parseSharedNotes(String text) {
  final obj = _object(text);
  if (obj == null) return const [];
  final out = <SharedLearningNote>[];
  for (final m in _maps(obj['notes'])) {
    final note = SharedLearningNote.fromMap(m);
    if (note != null) out.add(note);
  }
  return out;
}

/// `bridge_today_summary`: one short daily status card per app (`id = source`),
/// so any app can show a shared "Today" summary across Vidya, Udyoga & Sachiva.
mixin TodaySummaryColumns on Table {
  /// The app that wrote it (`vidya`, `udyoga`, `sachiva`).
  TextColumn get source => text()();

  /// Local calendar day (`yyyy-MM-dd`).
  TextColumn get day => text()();

  /// [TodaySummary] as JSON.
  TextColumn get summary => text().withDefault(const Constant('{}'))();

  /// When it last changed (UTC ISO 8601).
  TextColumn get updated => text()();
}

/// One short line item inside a [TodaySummary].
typedef TodayItem = ({String label, String detail, bool urgent});

/// What one app wants surfaced on the shared "Today" view.
class TodaySummary {
  const TodaySummary({this.headline = '', this.items = const []});

  final String headline;
  final List<TodayItem> items;

  factory TodaySummary.parse(String text) {
    final obj = _object(text);
    if (obj == null) return const TodaySummary();
    return TodaySummary(
      headline: _str(obj['headline']).trim(),
      items: [
        for (final m in _maps(obj['items']))
          if (_str(m['label']).trim().isNotEmpty)
            (label: _str(m['label']).trim(), detail: _str(m['detail']).trim(), urgent: m['urgent'] == true),
      ],
    );
  }

  /// Stable JSON encoding so writers skip no-op updates.
  String encode() => jsonEncode({
    'v': 1,
    'headline': headline,
    'items': [
      for (final i in items) {'label': i.label, 'detail': i.detail, 'urgent': i.urgent},
    ],
  });
}

Map<Object?, Object?>? _object(String text) {
  try {
    final v = jsonDecode(text);
    return v is Map ? v : null;
  } on FormatException {
    return null;
  }
}

String _str(Object? v) => v is String ? v : '';

/// Whole numbers only: an amount that is not exact reads as 0.
int _int(Object? v) => v is int ? v : 0;

List<Map<Object?, Object?>> _maps(Object? v) => [if (v is List) ...v.whereType<Map<Object?, Object?>>()];
