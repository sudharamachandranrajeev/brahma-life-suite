import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'book.dart';
import 'employer_finder.dart' show FinderAreas;
import 'employers.dart';
import 'json.dart';
import 'profile.dart';
import 'search_plans.dart';
import 'site_watch.dart';
import 'todos.dart';
import 'work_rights.dart';

/// The settings a candidate keeps in their own career folder, at
/// `settings/udyoga.json` inside one of the document folders Udyoga reads.
/// Every part is optional:
///
/// ```json
/// {
///   "targets": {"roles": [], "keywords": [], "places": [], "countries": ["GB"],
///               "salaryFloor": 30000, "exclusions": []},
///   "rightToWork": [{"country": "GB", "status": "Skilled Worker visa", "until": "2028-01-31"}],
///   "passport": {"country": "IE", "confirmed": true},
///   "languages": [{"language": "French", "level": "fluent"}],
///   "todos": [{"id": "renew-licence", "title": "Renew licence", "notes": "", "due": "2027-03-01"}],
///   "watchEmployers": [{"id": "example-health-trust", "name": "Example Health Trust",
///                       "aliases": ["Example Health"], "why": "", "sources": ["nhs"], "keywords": []}],
///   "siteWatches": [{"id": "hsc-band-3-4", "name": "HSC Band 3-4", "site": "hscni",
///                    "bands": ["3", "4"], "contracts": ["Permanent", "waiting list"]}],
///   "checkIn": {"time": "18:30"}
/// }
/// ```
///
/// `checkIn.time` (24-hour HH:MM) sets the daily check-in time on each
/// device the file is applied on; a time that is not valid is ignored.
///
/// A place may also be an object, {"place": "Exampleton", "radiusMiles": 15,
/// "commuteTowns": ["Sampleby"]}, and `targets.radiusMiles` sets the radius
/// for the rest:
///
/// ```json
/// {"targets": {"places": ["Exampleton", {"place": "Sampleby", "commuteTowns": []}], "radiusMiles": 20}}
/// ```
///
/// `targets.excludeAreas` (local authority names) fills the employer
/// finder's "Exclude areas" until the person sets their own, and
/// `targets.keyDates` ([{"date": "2027-01-15", "what": "Visa interview"}])
/// become to-dos due on those days, so they show with the other deadlines:
///
/// ```json
/// {"targets": {"excludeAreas": ["Exampleshire"], "keyDates": [{"date": "2027-01-15", "what": "Course starts"}]}}
/// ```
///
/// `targets.plans` holds search plans (lib/domain/search_plans.dart): each
/// with its own places, countries, commute limit and timing. Without it the
/// targets above are the one default plan:
///
/// ```json
/// {"targets": {"plans": [{"id": "near-home", "name": "Near home", "priority": "immediate",
///   "places": ["Exampleton"], "commuteMinutes": 60, "radiusMiles": 25, "countries": ["GB"],
///   "needsSponsorship": false, "flagSponsors": true, "roles": "profile", "everyMinutes": 30}]}}
/// ```
///
/// Other keys are left alone, but listed ([unknownKeys]) so the person sees
/// that Udyoga does not use them (a priority written under a key Udyoga
/// does not know would otherwise vanish without a word). Keys starting
/// with `$` or `_` (such as `$schema` or `_comment`) are not listed.
class CareerFileSettings {
  const CareerFileSettings({
    this.roles,
    this.keywords,
    this.places,
    this.countries,
    this.salaryFloor,
    this.exclusions,
    this.rightToWork,
    this.passport,
    this.languages,
    this.todos = const [],
    this.areas,
    this.radiusMiles,
    this.watchEmployers = const [],
    this.siteWatches = const [],
    this.checkInTime,
    this.excludeAreas,
    this.plans = const [],
    this.unknownKeys = const [],
  });

  /// The keys at the top and under `targets` that Udyoga does not use, as
  /// written ("priorities", "targets.objective"), in file order.
  final List<String> unknownKeys;

  /// The keys Udyoga reads at the top of the file.
  static const topKeys = {
    'targets',
    'rightToWork',
    'passport',
    'languages',
    'todos',
    'keyDates',
    'watchEmployers',
    'siteWatches',
    'checkIn',
  };

  /// The keys Udyoga reads under `targets`.
  static const targetKeys = {
    'roles',
    'keywords',
    'places',
    'locations',
    'radiusMiles',
    'countries',
    'salaryFloor',
    'salaryMin',
    'exclusions',
    'excludeAreas',
    'keyDates',
    'plans',
  };

  /// The keys Udyoga reads on a search plan in `targets.plans`.
  static const planKeys = {
    'id',
    'name',
    'priority',
    'places',
    'locations',
    'commuteMinutes',
    'radiusMiles',
    'commute',
    'commuteTable',
    'countries',
    'needsSponsorship',
    'flagSponsors',
    'roles',
    'everyMinutes',
    'note',
    'paused',
  };

  /// The keys in [j] that Udyoga does not use: at the top, under `targets`
  /// as `targets.<key>`, and on a plan as `targets.plans[<name>].<key>`;
  /// and a plan priority other than immediate or backup, which is read as
  /// backup.
  static List<String> unknownIn(Json j) {
    bool note(String k) => k.startsWith(r'$') || k.startsWith('_');
    final t = j['targets'];
    final plans = t is Map ? t['plans'] : null;
    return [
      for (final k in j.keys)
        if (!topKeys.contains(k) && !note(k)) k,
      if (t is Map)
        for (final k in t.keys.map((k) => '$k'))
          if (!targetKeys.contains(k) && !note(k)) 'targets.$k',
      if (plans is List)
        for (final (i, o) in plans.indexed)
          if (o is Map) ...[
            for (final k in o.keys.map((k) => '$k'))
              if (!planKeys.contains(k) && !note(k)) 'targets.plans[${_planName(o, i)}].$k',
            if (o['priority'] case final v?
                when !const {PlanPriority.immediate, PlanPriority.backup}.contains('$v'.toLowerCase()))
              'targets.plans[${_planName(o, i)}].priority "$v" (read as backup: use immediate or backup)',
          ],
    ];
  }

  /// A plan's name for a message: its name, its id, or its place (from 1).
  static String _planName(Map<Object?, Object?> o, int i) {
    final n = str(o['name']).isNotEmpty ? str(o['name']) : str(o['id']);
    return n.isNotEmpty ? n : '${i + 1}';
  }

  /// Search plans from `targets.plans`; empty when the file has none, and
  /// then the targets are the default plan.
  final List<SearchPlan> plans;

  /// The finder's default "Exclude areas", or null when the file does not
  /// say.
  final List<String>? excludeAreas;

  /// Null when the file does not say.
  final List<String>? roles, keywords, places, countries, exclusions;
  final int? salaryFloor;
  final List<RightToWork>? rightToWork;

  /// A passport country, set only when the file marks it confirmed (or
  /// does not say).
  final String? passport;
  final List<SpokenLanguage>? languages;
  final List<SeedTodo> todos;

  /// Home areas, when a place gave a radius or commute towns, or
  /// [radiusMiles] was set.
  final List<HomeArea>? areas;
  final int? radiusMiles;
  final List<WatchedEmployer> watchEmployers;

  /// Site-watch rules (lib/domain/site_watch.dart).
  final List<SiteWatchRule> siteWatches;

  /// The daily check-in time, HH:MM (two-digit hour), or null when the file
  /// does not give a valid one.
  final String? checkInTime;

  /// [raw] as HH:MM when it is a real 24-hour time ("7:05" gives "07:05"),
  /// else null.
  static String? clockTime(String raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
    if (m == null) return null;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    if (h > 23 || min > 59) return null;
    return '${h.toString().padLeft(2, '0')}:${m[2]}';
  }

  factory CareerFileSettings.fromJson(Json j) {
    final t = obj(j['targets']);
    List<String>? list(Json from, String key) => from.containsKey(key) ? strs(from[key]) : null;
    final passport = obj(j['passport']);
    final confirmed = passport['confirmed'];
    final passportCode = countryCode(str(passport['country']));
    final rawPlaces = t['places'] ?? t['locations'];
    final areas = rawPlaces is List
        ? [
            for (final p in rawPlaces)
              if (p is Map) HomeArea.fromJson(obj(p)) else HomeArea(place: str(p)),
          ].where((a) => a.place.isNotEmpty).toList()
        : null;
    final radius = switch (intOf(t['radiusMiles'])) {
      final v? when v > 0 => v,
      _ => null,
    };
    return CareerFileSettings(
      roles: list(t, 'roles'),
      keywords: list(t, 'keywords'),
      places: areas?.map((a) => a.place).toList(),
      areas: areas,
      radiusMiles: radius,
      watchEmployers: [
        for (final o in objs(j['watchEmployers']))
          if (WatchedEmployer.fromJson(o) case final e when e.id.isNotEmpty && e.name.isNotEmpty) e,
      ],
      siteWatches: [
        for (final o in objs(j['siteWatches']))
          if (SiteWatchRule.fromJson(o) case final w when w.id.isNotEmpty && w.site.isNotEmpty) w,
      ],
      countries: list(t, 'countries')?.map(countryCode).where((c) => c.isNotEmpty).toList(),
      salaryFloor: switch (intOf(t['salaryFloor'] ?? t['salaryMin'])) {
        final v? when v > 0 => v,
        _ => null,
      },
      exclusions: list(t, 'exclusions'),
      rightToWork: j.containsKey('rightToWork')
          ? objs(j['rightToWork']).map(_rightToWork).where((r) => r.country.isNotEmpty).toList()
          : null,
      passport: passportCode.isEmpty || confirmed == false ? null : passportCode,
      languages: j.containsKey('languages')
          ? objs(j['languages']).map(SpokenLanguage.fromJson).where((l) => l.language.isNotEmpty).toList()
          : null,
      todos: [
        for (final o in objs(j['todos']))
          SeedTodo(
            id: str(o['id']),
            title: str(o['title']),
            notes: str(o['notes']),
            due: isDay(str(o['due'])) ? str(o['due']) : null,
          ),
        for (final d in _keyDates(t['keyDates'] ?? j['keyDates'])) d,
      ],
      excludeAreas: switch (t['excludeAreas']) {
        final List<Object?> v => [
          for (final a in v)
            if (str(a).trim().isNotEmpty) str(a).trim(),
        ],
        final String v when v.trim().isNotEmpty => [
          for (final a in v.split(','))
            if (a.trim().isNotEmpty) a.trim(),
        ],
        _ => null,
      },
      checkInTime: clockTime(str(obj(j['checkIn'])['time'])),
      plans: [
        for (final o in objs(t['plans']))
          if (SearchPlan.fromJson(o, origin: PlanOrigin.file) case final p
              when p.id.isNotEmpty && !p.isDefault)
            p,
      ],
      unknownKeys: unknownIn(j),
    );
  }

  /// The profile with the file's targets in place of its own.
  CandidateProfile applyTo(CandidateProfile p) {
    final t = p.targets;
    return p.copyWith(
      targets: t.copyWith(
        roles: roles,
        keywords: keywords,
        locations: places,
        countries: countries,
        salaryMin: salaryFloor,
        exclusions: exclusions,
        areas: areas,
        radiusMiles: radiusMiles,
      ),
    );
  }

  /// The rights with the file's in place of their own; a passport is added,
  /// never taken away.
  WorkRights applyToRights(WorkRights r) => r.copyWith(
    rightToWork: rightToWork,
    passports: passport == null || r.passports.contains(passport) ? null : [...r.passports, passport!],
    languages: languages,
  );

  bool get touchesProfile =>
      roles != null ||
      keywords != null ||
      places != null ||
      countries != null ||
      salaryFloor != null ||
      exclusions != null ||
      radiusMiles != null;

  bool get touchesRights => rightToWork != null || passport != null || languages != null;
}

/// Key dates as to-dos due on the day. Entries without a real day or a
/// "what" are skipped; "title" or "label" stand in for "what".
List<SeedTodo> _keyDates(Object? raw) => [
  for (final o in objs(raw))
    if (str(o['date'] ?? o['day'] ?? o['due']).trim() case final day when isDay(day))
      if (str(o['what'] ?? o['title'] ?? o['label']).trim() case final what when what.isNotEmpty)
        SeedTodo(
          id: 'key-date-$day-${what.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}',
          title: what,
          notes: 'A key date from the career file.',
          due: day,
        ),
];

/// Extra keys on a right-to-work entry (true/false flags) kept as notes.
RightToWork _rightToWork(Json j) {
  final r = RightToWork.fromJson(j);
  if (r.notes.isNotEmpty) return r;
  final flags = [
    for (final e in j.entries)
      if (e.value is bool && !const {'country', 'status', 'until', 'notes'}.contains(e.key))
        '${_words(e.key)}: ${e.value == true ? 'yes' : 'no'}',
  ];
  return flags.isEmpty
      ? r
      : RightToWork(country: r.country, status: r.status, until: r.until, notes: flags.join('; '));
}

/// "partnerRouteToSettlement" as "partner route to settlement".
String _words(String key) =>
    key.replaceAllMapped(RegExp(r'(?<=[a-z])([A-Z])'), (m) => ' ${m[1]!.toLowerCase()}').toLowerCase();

/// The plain line naming the career-file [keys] Udyoga does not use, or ''
/// when there are none.
String unknownKeysLine(List<String> keys) =>
    keys.isEmpty ? '' : 'Udyoga doesn\'t use these in your career file, so check them: ${keys.join('; ')}.';

/// What applying the career file did.
class CareerFileResult {
  const CareerFileResult({
    this.path = '',
    this.profile = false,
    this.rights = false,
    this.todos = 0,
    this.employers = 0,
    this.siteWatches = 0,
    this.checkIn = false,
    this.excludeAreas = false,
    this.plans = 0,
    this.unknownKeys = const [],
  });
  final String path;

  /// Keys in the file Udyoga does not use ([CareerFileSettings.unknownKeys]).
  final List<String> unknownKeys;

  /// "Udyoga doesn't use these keys in your career file: a, b.", or '' when
  /// it uses them all.
  String get unknownLine => unknownKeysLine(unknownKeys);

  /// Search plans added, updated or removed.
  final int plans;

  /// The finder's "Exclude areas" were set from the file.
  final bool excludeAreas;
  final bool profile, rights;

  /// The check-in time on this device changed.
  final bool checkIn;
  final int todos;

  /// Watched employers added or updated.
  final int employers;

  /// Site-watch rules added or updated.
  final int siteWatches;
}

/// Reads the career file from the candidate's folders and applies it.
class CareerFile {
  CareerFile(this.book);
  final CareerBook book;

  static const relativePath = 'settings/udyoga.json';

  /// The first `settings/udyoga.json` in [folders], or null.
  static File? find(List<String> folders) {
    for (final f in folders) {
      final file = File('$f${Platform.pathSeparator}${relativePath.replaceAll('/', Platform.pathSeparator)}');
      if (file.existsSync()) return file;
    }
    return null;
  }

  /// Applies the file in [folders], when there is one and it changed since
  /// it was last applied on this device: its targets and rights replace the
  /// profile's, and its to-dos are brought in (see [TodoBook.importTodos]).
  /// A file that cannot be read throws a [FormatException]; null when there
  /// is nothing new.
  Future<CareerFileResult?> applyFrom(List<String> folders, {required String today}) async {
    final file = find(folders);
    if (file == null) return null;
    return applyText(await file.readAsString(), today: today, path: file.path);
  }

  static Object? _tryDecode(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  /// Applies the file's [text] (from the folder or from sync) when it
  /// differs from what was last applied on this device. The error for
  /// broken JSON never quotes the file, so none of it reaches a report.
  Future<CareerFileResult?> applyText(String text, {required String today, String path = ''}) async {
    final mark = sha256.convert(utf8.encode(text)).toString();
    if (await book.db.localSetting(LocalKeys.careerFile) == mark) {
      // Applied by a version that did not list unknown keys or keep the
      // plans' order: catch up on those two only, so nothing the person
      // changed in the app since is overwritten.
      if (await book.db.localSetting(LocalKeys.careerFileUnknown) == null) {
        final j = obj(_tryDecode(text));
        final s = CareerFileSettings.fromJson(j);
        await book.importPlans(s.plans);
        await book.db.setLocalSetting(LocalKeys.careerFileUnknown, jsonEncode(s.unknownKeys));
      }
      return null;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (e) {
      throw FormatException('settings/udyoga.json is not valid JSON (${e.message})');
    }
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('settings/udyoga.json is not a JSON object');
    }
    final r = await apply(CareerFileSettings.fromJson(decoded), today: today, path: path);
    await book.db.setLocalSetting(LocalKeys.careerFileUnknown, jsonEncode(r.unknownKeys));
    await book.db.setLocalSetting(LocalKeys.careerFile, mark);
    return r;
  }

  /// Applies already-read settings.
  Future<CareerFileResult> apply(CareerFileSettings s, {required String today, String path = ''}) async {
    var profile = false, rights = false;
    if (s.touchesProfile) {
      final before = await book.profile();
      final after = s.applyTo(before);
      if (jsonEncode(after.toJson()) != jsonEncode(before.toJson())) {
        await book.setPref(PrefKeys.profile, after.toJson());
        profile = true;
      }
    }
    if (s.touchesRights) {
      final before = await book.workRights();
      final after = s.applyToRights(before);
      if (jsonEncode(after.toJson()) != jsonEncode(before.toJson())) {
        await book.setPref(PrefKeys.rights, after.toJson());
        rights = true;
      }
    }
    if (profile || rights) await book.rescoreJobs(today: today);
    final todos = await book.importTodos(s.todos, today: today);
    final employers = await book.importWatchedEmployers(s.watchEmployers);
    final watches = await book.importSiteWatchRules(s.siteWatches);
    // A file without plans removes the plans an earlier version of it had.
    final plans = await book.importPlans(s.plans);
    // The check-in time is kept on this device; the reminders are
    // rescheduled when the app sees it change (check_in_reminder.dart).
    var checkIn = false;
    if (s.checkInTime case final time? when time != (await book.checkInSettings()).time) {
      await book.setCheckInSettings(time: time);
      checkIn = true;
    }
    // The file's areas are a default: the person's own choice wins.
    var areas = false;
    if (s.excludeAreas case final a? when await book.excludeAreas() == null) {
      await book.setExcludeAreas(a);
      areas = true;
    }
    return CareerFileResult(
      excludeAreas: areas,
      path: path,
      profile: profile,
      rights: rights,
      todos: todos,
      employers: employers,
      siteWatches: watches,
      checkIn: checkIn,
      plans: plans,
      unknownKeys: s.unknownKeys,
    );
  }

  /// The keys of the career file last applied on this device that Udyoga
  /// does not use.
  static Future<List<String>> unknownKeysApplied(CareerBook book) async =>
      strs(decodeList(await book.db.localSetting(LocalKeys.careerFileUnknown) ?? ''));
}
