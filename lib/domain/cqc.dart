/// CQC registration, for the employer checks on UK care jobs. The person
/// opts in to download CQC's monthly "HSCA Active Locations" file (about
/// 24 MB, Open Government Licence); it is read on this device into the
/// cqc_locations table, and sponsors on the Home Office register are
/// matched to it.
///
/// The match follows the order the research settled on: the provider's
/// name (reduced, see [cqcKey]) in the job's area, then a location's name
/// in the area, then a close name (similarity 0.88 or more) in the area,
/// then a name that holds all the sponsor's words (two or more words, one
/// to three providers in the area). Only an exact provider match in the
/// area is "confirmed"; the rest are "check".
library;

import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../db/database.dart';
import 'ods.dart';
import 'polite.dart';

/// The CQC page that lists the data files.
const cqcDataPage = 'https://www.cqc.org.uk/about-us/transparency/using-cqc-data';

/// About how big the HSCA file is, for the consent before the first
/// download when the server does not say.
const cqcApproxBytes = 25 * 1000 * 1000;

const cqcCredit =
    'Contains Care Quality Commission data, licensed under the Open Government Licence v3.0. '
    'Sponsor data: Home Office register of licensed sponsors, Open Government Licence v3.0.';

/// Device-only settings for the CQC file.
abstract final class CqcKeys {
  /// "yes" once the person agreed to download CQC data on this device.
  static const consent = 'udyoga.cqc.consent';

  /// When the data page was last checked (ISO time).
  static const checked = 'udyoga.cqc.checked';

  /// The file last read into the table.
  static const url = 'udyoga.cqc.url';

  /// The day the table was filled (yyyy-MM-dd).
  static const loaded = 'udyoga.cqc.loaded';

  /// "waiting" while a phone waits for Wi-Fi, "running", or '' when idle;
  /// the last error after a failure.
  static const state = 'udyoga.cqc.state';
}

// ---- names ----

final _suffix = RegExp(r'\b(?:ltd|limited|plc|llp|cic|c i c|uk|u k|lp|co|company|the)\b');

/// A name reduced for matching: lower case, "&" as "and", "'s" as "s",
/// punctuation as spaces, and legal words (Ltd, Limited, PLC, CIC, UK, Co,
/// Company, The) taken out wherever they are.
String cqcKey(String name) {
  var s = name.toLowerCase().replaceAll('&', ' and ').replaceAll('’', "'");
  s = s.replaceAll(RegExp(r"'s\b"), 's').replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(_suffix, ' ');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// The keys a name gives: the whole name and each side of "t/a", "t/as",
/// "T/ As" or "trading as"; keys of two letters or fewer are dropped.
List<String> cqcNames(String name) {
  final parts = name.split(RegExp(r'\b(?:t\s*/\s*as?|trading\s+as)\b|\bta\b', caseSensitive: false));
  return {
    for (final n in [name, ...parts]) cqcKey(n.replaceAll(RegExp(r'[()]'), ' ')),
  }.where((k) => k.length > 2).toList();
}

/// How alike two strings are, 0 to 1: Ratcliff/Obershelp, the measure of
/// Python's difflib.SequenceMatcher.ratio (no junk heuristic).
double similarity(String a, String b) {
  if (a.isEmpty && b.isEmpty) return 1;
  final positions = <int, List<int>>{};
  for (var j = 0; j < b.length; j++) {
    (positions[b.codeUnitAt(j)] ??= []).add(j);
  }
  int matches(int alo, int ahi, int blo, int bhi) {
    if (alo >= ahi || blo >= bhi) return 0;
    var besti = alo, bestj = blo, bestsize = 0;
    var lengths = <int, int>{};
    for (var i = alo; i < ahi; i++) {
      final next = <int, int>{};
      for (final j in positions[a.codeUnitAt(i)] ?? const <int>[]) {
        if (j < blo) continue;
        if (j >= bhi) break;
        final k = (lengths[j - 1] ?? 0) + 1;
        next[j] = k;
        if (k > bestsize) {
          besti = i - k + 1;
          bestj = j - k + 1;
          bestsize = k;
        }
      }
      lengths = next;
    }
    if (bestsize == 0) return 0;
    return bestsize + matches(alo, besti, blo, bestj) + matches(besti + bestsize, ahi, bestj + bestsize, bhi);
  }

  return 2 * matches(0, a.length, 0, b.length) / (a.length + b.length);
}

// ---- reading the HSCA file ----

const _care = {
  'Personal care',
  'Accommodation for persons who require nursing or personal care',
  'Nursing care',
};

/// True when [activities] ("|"-joined) include care a care worker could be
/// sponsored for: personal care, care-home accommodation or nursing care.
bool hasCareActivity(String activities) => activities.split('|').any(_care.contains);

/// The entry [readHsca] adds to a location's activities when it is a care
/// home with nursing. CQC registers nursing homes for "Accommodation for
/// persons who require nursing or personal care" and marks the nursing in
/// the service type column; its "Nursing care" activity is for nursing
/// outside care homes (about 140 locations, against some 4,500 nursing
/// homes in the December 2026 file).
const cqcNursingHome = 'Care home with nursing';

/// True when [activities] show nursing: a care home with nursing, or the
/// "Nursing care" regulated activity.
bool hasNursing(String activities) =>
    activities.split('|').any((a) => a == 'Nursing care' || a == cqcNursingHome);

/// The CQC locations in HSCA rows: a header row (found by its "Location ID"
/// and "Provider ID" cells), then one row per location. Columns are found
/// by name; the website, phone and position are read when the file has
/// them. A care home with nursing gets [cqcNursingHome] in its activities. Personal-data columns (the registered manager, the nominated
/// individual) are never read.
Future<List<CqcLocation>> readHsca(Stream<List<String>> rows) async {
  final out = <CqcLocation>[];
  Map<String, int>? at;
  var activities = <int, String>{};
  await for (final r in rows) {
    if (at == null) {
      if (r.contains('Location ID') && r.contains('Provider ID')) {
        at = {for (final (i, h) in r.indexed) h.trim(): i};
        activities = {
          for (final (i, h) in r.indexed)
            if (h.startsWith('Regulated activity - ')) i: h.substring('Regulated activity - '.length).trim(),
        };
      }
      continue;
    }
    String cell(String name) {
      final i = at![name];
      return i == null || i >= r.length ? '' : r[i].trim();
    }

    // Columns whose names have varied between files: the first found.
    String anyCell(List<String> names) {
      for (final n in names) {
        final v = cell(n);
        if (v.isNotEmpty) return v;
      }
      return '';
    }

    final id = cell('Location ID');
    final providerName = cell('Provider Name');
    if (id.isEmpty || providerName.isEmpty) continue;
    final locationName = cell('Location Name');
    out.add(
      CqcLocation(
        locationId: id,
        providerId: cell('Provider ID'),
        providerName: providerName,
        locationName: locationName,
        town: cell('Location City'),
        postcode: cell('Location Postal Code'),
        localAuthority: cell('Location Local Authority'),
        providerLocalAuthority: cell('Provider Local Authority'),
        activities: [
          for (final e in activities.entries)
            if (e.key < r.length && r[e.key].trim().toUpperCase() == 'Y') e.value,
          if (cell('Service type - Care home service with nursing').toUpperCase() == 'Y') cqcNursingHome,
        ].join('|'),
        rating: cell('Location Latest Overall Rating'),
        dormant: cell('Dormant (Y/N)').toUpperCase() == 'Y',
        careHome: cell('Care home?').toUpperCase() == 'Y',
        companiesHouse: cell('Provider Companies House Number'),
        website: anyCell(const ['Location Web Address', 'Location Website', 'Provider Web Address']),
        phone: anyCell(const [
          'Location Telephone Number',
          'Location Phone Number',
          'Provider Telephone Number',
        ]),
        latitude: double.tryParse(anyCell(const ['Location Latitude', 'Latitude'])),
        longitude: double.tryParse(anyCell(const ['Location Longitude', 'Longitude'])),
        providerKey: cqcKey(providerName),
        locationKey: cqcKey(locationName),
      ),
    );
  }
  if (at == null) throw const FormatException('the CQC file has no Location ID and Provider ID columns');
  return out;
}

/// Reads the HSCA .ods file at [path] on another isolate (it takes a
/// minute or so).
Future<List<CqcLocation>> readHscaFile(String path) => Isolate.run(
  () => readHsca(odsRows(File(path), sheet: (n) => n.toLowerCase().contains('active'), maxColumns: 160)),
);

/// The HSCA Active Locations link on CQC's data page, or null.
Uri? hscaLinkIn(String html, Uri page) {
  for (final m in RegExp(r'''href=["']([^"']+\.ods)["']''', caseSensitive: false).allMatches(html)) {
    final href = m[1]!;
    if (RegExp(r'HSCA(?:%20|[\s_-])*Active', caseSensitive: false).hasMatch(href)) return page.resolve(href);
  }
  return null;
}

// ---- the store ----

/// The CQC table's state on this device.
class CqcStatus {
  const CqcStatus({this.consent = false, this.locations = 0, this.loaded = '', this.state = ''});
  final bool consent;
  final int locations;

  /// The day the data was read in (yyyy-MM-dd), or ''.
  final String loaded;
  final String state;

  bool get ready => locations > 0;
  bool get waiting => state == 'waiting';
  bool get running => state == 'running';

  /// The last failure, or ''.
  String get error => waiting || running ? '' : state;
}

/// Downloads and reads the CQC file, politely, and answers lookups.
class CqcStore {
  CqcStore(this.db, this.fetcher, this.dir, {Future<List<CqcLocation>> Function(String path)? read})
    : _read = read ?? readHscaFile;
  final AppDatabase db;
  final PoliteFetcher fetcher;
  final Directory dir;
  final Future<List<CqcLocation>> Function(String path) _read;

  /// The data page is looked at once a week at most; the file changes
  /// monthly.
  static const every = Duration(days: 7);

  Future<CqcStatus> status() async {
    final n = await db.customSelect('SELECT COUNT(*) AS n FROM cqc_locations').getSingle();
    return CqcStatus(
      consent: await db.localSetting(CqcKeys.consent) == 'yes',
      locations: n.read<int>('n'),
      loaded: await db.localSetting(CqcKeys.loaded) ?? '',
      state: await db.localSetting(CqcKeys.state) ?? '',
    );
  }

  Future<void> setConsent(bool yes) => db.setLocalSetting(CqcKeys.consent, yes ? 'yes' : '');
  Future<void> setState(String s) => db.setLocalSetting(CqcKeys.state, s);

  /// The current HSCA file's link, from the data page.
  Future<Uri> currentFile() async {
    final page = Uri.parse(cqcDataPage);
    final link = hscaLinkIn(await fetcher.get(page, gap: const Duration(seconds: 5)), page);
    if (link == null) throw const FormatException('the CQC data page lists no HSCA Active Locations file');
    return link;
  }

  /// The size of [file] in bytes, or [cqcApproxBytes] when the server does
  /// not say.
  Future<int> sizeOf(Uri file) async => await fetcher.size(file) ?? cqcApproxBytes;

  /// Downloads [file] and replaces the table with it. Returns the number of
  /// locations read. [onProgress] gets bytes so far and the total.
  Future<int> load(Uri file, {void Function(int got, int? total)? onProgress, DateTime? now}) async {
    await setState('running');
    final ods = File('${dir.path}${Platform.pathSeparator}hsca.ods');
    try {
      await dir.create(recursive: true);
      await fetcher.download(file, ods, gap: const Duration(seconds: 5), onProgress: onProgress);
      final rows = await _read(ods.path);
      if (rows.length < 100) throw FormatException('the CQC file held only ${rows.length} locations');
      await db.transaction(() async {
        await db.delete(db.cqcLocations).go();
        await db.batch((b) => b.insertAll(db.cqcLocations, rows, mode: InsertMode.insertOrReplace));
      });
      final at = now ?? DateTime.now();
      await db.setLocalSetting(CqcKeys.url, '$file');
      await db.setLocalSetting(CqcKeys.loaded, at.toIso8601String().substring(0, 10));
      await db.setLocalSetting(CqcKeys.checked, at.toIso8601String());
      await setState('');
      return rows.length;
    } on Object catch (e) {
      await setState('Could not update: $e');
      rethrow;
    } finally {
      if (await ods.exists()) await ods.delete();
    }
  }

  /// With consent, looks for a new monthly file once a week and loads it.
  /// Returns true when it loaded one.
  Future<bool> refreshIfDue({DateTime? now}) async {
    if (await db.localSetting(CqcKeys.consent) != 'yes') return false;
    final at = now ?? DateTime.now();
    final checked = DateTime.tryParse(await db.localSetting(CqcKeys.checked) ?? '');
    if (checked != null && at.difference(checked) < every) return false;
    final file = await currentFile();
    if (await db.localSetting(CqcKeys.url) == '$file' && (await status()).ready) {
      await db.setLocalSetting(CqcKeys.checked, at.toIso8601String());
      return false;
    }
    await load(file, now: at);
    return true;
  }

  /// Every location of the providers whose reduced name is [key].
  Future<List<CqcLocation>> byProviderKey(String key) =>
      (db.select(db.cqcLocations)..where((l) => l.providerKey.equals(key))).get();

  /// Every location whose reduced location name is [key].
  Future<List<CqcLocation>> byLocationKey(String key) =>
      (db.select(db.cqcLocations)..where((l) => l.locationKey.equals(key))).get();

  /// Every location of [providerIds].
  Future<List<CqcLocation>> byProviders(Iterable<String> providerIds) =>
      (db.select(db.cqcLocations)..where((l) => l.providerId.isIn(providerIds))).get();

  /// The local authorities of [places] (towns or authorities, any case),
  /// as CQC names them.
  Future<Set<String>> areaOf(Iterable<String> places) async {
    final words = {
      for (final p in places)
        for (final part in p.split(','))
          if (part.trim().length > 2) part.trim().toLowerCase(),
    };
    if (words.isEmpty) return const {};
    final list = words.toList();
    final marks = List.filled(list.length, '?').join(', ');
    final rows = await db
        .customSelect(
          'SELECT DISTINCT local_authority AS la FROM cqc_locations '
          'WHERE lower(town) IN ($marks) OR lower(local_authority) IN ($marks)',
          variables: [
            for (final w in [...list, ...list]) Variable<String>(w),
          ],
        )
        .get();
    return {for (final r in rows) r.read<String>('la')};
  }

  /// The distinct provider keys and ids with a location in [area].
  Future<Map<String, Set<String>>> providersIn(Set<String> area) async {
    if (area.isEmpty) return const {};
    final rows =
        await (db.selectOnly(db.cqcLocations, distinct: true)
              ..addColumns([db.cqcLocations.providerKey, db.cqcLocations.providerId])
              ..where(
                db.cqcLocations.localAuthority.isIn(area) | db.cqcLocations.providerLocalAuthority.isIn(area),
              ))
            .get();
    final out = <String, Set<String>>{};
    for (final r in rows) {
      final key = r.read(db.cqcLocations.providerKey)!, id = r.read(db.cqcLocations.providerId)!;
      (out[key] ??= <String>{}).add(id);
    }
    return out;
  }
}

// ---- matching a sponsor ----

/// How a sponsor was matched to CQC.
enum CqcMatchKind {
  provider('Same name as a CQC provider in the area'),
  providerOutsideArea('Same name as a CQC provider elsewhere'),
  location('Same name as a CQC location in the area'),
  similar('A similar name in the area'),
  contains('A CQC provider in the area with all these words'),
  none('No CQC registration found');

  const CqcMatchKind(this.label);
  final String label;

  /// Only an exact provider name in the area counts as confirmed.
  bool get confirmed => this == provider;
}

/// A sponsor's CQC registration as matched.
class CqcMatch {
  const CqcMatch({
    required this.kind,
    this.providerId = '',
    this.providerName = '',
    this.companiesHouse = '',
    this.locations = const [],
    this.candidates = 0,
  });
  final CqcMatchKind kind;
  final String providerId, providerName, companiesHouse;

  /// The provider's locations, those in the area first.
  final List<CqcLocation> locations;

  /// How many providers the match could have been.
  final int candidates;

  static const none = CqcMatch(kind: CqcMatchKind.none);

  bool get found => kind != CqcMatchKind.none;

  List<CqcLocation> get active => locations.where((l) => !l.dormant).toList();

  /// Registered for personal care, care-home accommodation or nursing care
  /// at an active location.
  bool get careActivity => active.any((l) => hasCareActivity(l.activities));

  /// Ratings of the active locations, most common first ("Good" x 3).
  List<MapEntry<String, int>> get ratings {
    final n = <String, int>{};
    for (final l in active) {
      final r = l.rating.isEmpty ? 'Not yet rated' : l.rating;
      n[r] = (n[r] ?? 0) + 1;
    }
    return n.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  /// "Good" or "Good x3, Requires improvement x1".
  String get ratingText => ratings.length == 1 && ratings.first.value == 1
      ? ratings.first.key
      : ratings.map((e) => e.value == 1 ? e.key : '${e.key} x${e.value}').join(', ');
}

/// Matches [sponsorName] to CQC in [area] (local authorities), in the
/// order the module comment gives.
Future<CqcMatch> matchCqc(CqcStore store, String sponsorName, Set<String> area) async {
  final names = cqcNames(sponsorName);
  if (names.isEmpty) return CqcMatch.none;
  bool inArea(CqcLocation l) => area.contains(l.localAuthority) || area.contains(l.providerLocalAuthority);

  CqcMatch fromProviders(CqcMatchKind kind, List<CqcLocation> locs, {int? candidates}) {
    final byProvider = <String, List<CqcLocation>>{};
    for (final l in locs) {
      (byProvider[l.providerId] ??= []).add(l);
    }
    // The provider with most locations in the area.
    final best = byProvider.entries.toList()
      ..sort((a, b) => b.value.where(inArea).length.compareTo(a.value.where(inArea).length));
    final pick = best.first.value..sort((a, b) => (inArea(a) ? 0 : 1).compareTo(inArea(b) ? 0 : 1));
    return CqcMatch(
      kind: kind,
      providerId: pick.first.providerId,
      providerName: pick.first.providerName,
      companiesHouse: pick.first.companiesHouse,
      locations: pick,
      candidates: candidates ?? byProvider.length,
    );
  }

  // 1. The provider's own name.
  for (final n in names) {
    final locs = await store.byProviderKey(n);
    if (locs.isEmpty) continue;
    final here = locs.any(inArea);
    return fromProviders(here ? CqcMatchKind.provider : CqcMatchKind.providerOutsideArea, locs);
  }
  if (area.isEmpty) return CqcMatch.none;

  // 2. A location's name in the area.
  for (final n in names) {
    final ids = {
      for (final l in await store.byLocationKey(n))
        if (inArea(l)) l.providerId,
    };
    if (ids.isNotEmpty) return fromProviders(CqcMatchKind.location, await store.byProviders(ids));
  }

  final local = await store.providersIn(area);
  // 3. A close name in the area.
  for (final n in names) {
    final close = [
      for (final k in local.keys)
        if ((k.length - n.length).abs() <= (n.length * 0.3).ceil() + 2)
          if (similarity(n, k) case final r when r >= 0.88) (k, r),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (close.isNotEmpty) {
      return fromProviders(CqcMatchKind.similar, await store.byProviders(local[close.first.$1]!));
    }
  }

  // 4. A provider name with all the sponsor's words.
  for (final n in names) {
    final words = n.split(' ').toSet();
    if (words.length < 2) continue;
    final ids = {
      for (final e in local.entries)
        if (e.key.split(' ').toSet().containsAll(words)) ...e.value,
    };
    if (ids.isNotEmpty && ids.length <= 3) {
      return fromProviders(CqcMatchKind.contains, await store.byProviders(ids), candidates: ids.length);
    }
  }
  return CqcMatch.none;
}
