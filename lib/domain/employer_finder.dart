/// The employer finder (sponsorship plan S4): care providers near home that
/// could sponsor a care worker, found from the employers rather than from
/// adverts. A provider is listed when it has an active CQC location within
/// the distance, registered for personal care, care-home accommodation or
/// nursing care; whether it is a licensed sponsor is shown beside it (and
/// is a filter, on by default).
///
/// Distances use the location's position from the CQC file when it has
/// one, else its postcode's position from postcodes.io (cached). Without
/// either, the location is left out rather than guessed at.
///
/// Also here: what the person has learned about each employer's stance on
/// sponsoring a switch, and the email draft that asks.
library;

import 'package:brahma_core/brahma_core.dart' show newId;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'conversations.dart';
import 'cqc.dart';
import 'fill_drafts.dart';
import 'json.dart';
import 'postcodes.dart';
import 'sponsors.dart';

// ---- stances ----

/// What an employer said about sponsoring a switch.
enum Stance {
  supports('Confirmed: supports a switch'),
  refuses('Refuses to sponsor'),
  unknown('Stance not known');

  const Stance(this.label);
  final String label;

  static Stance parse(String s) => values.where((v) => v.name == s).firstOrNull ?? unknown;
}

/// The person's note of one employer's stance, with the day and where it
/// came from.
class EmployerStance {
  const EmployerStance({
    this.id = '',
    required this.employer,
    this.stance = Stance.unknown,
    required this.day,
    this.source = '',
    this.note = '',
    this.created = '',
  });
  final String id, employer, day, source, note, created;
  final Stance stance;

  String get key => sponsorKey(employer);

  /// "Confirmed: supports a switch (3 Dec 2026, email from HR)".
  String get summary => [stance.label, '($day${source.isEmpty ? '' : ', $source'})'].join(' ');

  factory EmployerStance.fromRow(EmployerStanceRow r) => EmployerStance(
    id: r.id,
    employer: r.employer,
    stance: Stance.parse(r.stance),
    day: r.day,
    source: r.source,
    note: r.note,
    created: r.created,
  );
}

String _now() => DateTime.now().toUtc().toIso8601String();

extension EmployerStances on CareerBook {
  /// Every stance noted, newest first.
  Future<List<EmployerStance>> employerStances() async => [
    for (final r
        in await (db.select(db.careerEmployerStances)
              ..where((s) => s.deleted.not())
              ..orderBy([(s) => OrderingTerm.desc(s.day), (s) => OrderingTerm.desc(s.updated)]))
            .get())
      EmployerStance.fromRow(r),
  ];

  /// The latest stance for each employer, by reduced name.
  Future<Map<String, EmployerStance>> stancesByKey() async {
    final out = <String, EmployerStance>{};
    for (final s in await employerStances()) {
      out.putIfAbsent(s.key, () => s);
    }
    return out;
  }

  /// Saves [s]; one row per employer, so a new note replaces the last.
  Future<EmployerStance> saveEmployerStance(EmployerStance s) async {
    final now = _now();
    final key = sponsorKey(s.employer);
    final same = await (db.select(
      db.careerEmployerStances,
    )..where((r) => r.employerKey.equals(key) & r.deleted.not())).get();
    final id = s.id.isNotEmpty ? s.id : (same.firstOrNull?.id ?? newId());
    await save(
      db.careerEmployerStances,
      CareerEmployerStancesCompanion.insert(
        id: id,
        employer: s.employer.trim(),
        employerKey: key,
        stance: Value(s.stance.name),
        day: s.day,
        source: Value(s.source.trim()),
        note: Value(s.note.trim()),
        created: s.created.isEmpty ? (same.firstOrNull?.created ?? now) : s.created,
        updated: now,
        deleted: const Value(false),
      ),
      id,
    );
    return EmployerStance(
      id: id,
      employer: s.employer.trim(),
      stance: s.stance,
      day: s.day,
      source: s.source.trim(),
      note: s.note.trim(),
    );
  }

  Future<void> removeEmployerStance(String id) => remove(db.careerEmployerStances, id);
}

// ---- exclude areas ----

abstract final class FinderPrefs {
  /// Local authorities the person never wants listed (synced, JSON list).
  static const excludeAreas = 'udyoga.finder.excludeAreas';
}

/// Device-only settings for the finder.
abstract final class FinderKeys {
  /// The postcode the distances are measured from.
  static const home = 'udyoga.finder.home';
}

extension FinderAreas on CareerBook {
  /// The areas left out, or null when the person never set them.
  Future<List<String>?> excludeAreas() async {
    final row = await (db.select(
      db.prefs,
    )..where((p) => p.id.equals(FinderPrefs.excludeAreas))).getSingleOrNull();
    if (row == null || row.deleted) return null;
    return strs(decodeList(row.value));
  }

  Future<void> setExcludeAreas(List<String> areas) => setPref(FinderPrefs.excludeAreas, [
    for (final a in {
      for (final x in areas)
        if (x.trim().isNotEmpty) x.trim(),
    })
      a,
  ]);
}

// ---- the finder ----

/// CQC overall ratings, worst first.
const cqcRatings = ['Inadequate', 'Requires improvement', 'Good', 'Outstanding'];

/// A rating's rank (higher is better); -1 for "not yet rated".
int ratingRank(String r) => cqcRatings.indexOf(r.trim());

/// What the list is narrowed to.
class FinderFilter {
  const FinderFilter({
    this.miles = 10,
    this.minRating = '',
    this.nursingOnly = false,
    this.licensedOnly = true,
    this.excludeAreas = const [],
  });
  final double miles;

  /// A [cqcRatings] value, or '' for any (not yet rated included).
  final String minRating;

  /// Only providers registered for nursing care (what a healthcare
  /// assistant, 6131, needs).
  final bool nursingOnly;

  /// Only licensed sponsors (A-rated or B-rated).
  final bool licensedOnly;

  /// Local authorities to leave out, any case.
  final List<String> excludeAreas;

  FinderFilter copyWith({
    double? miles,
    String? minRating,
    bool? nursingOnly,
    bool? licensedOnly,
    List<String>? excludeAreas,
  }) => FinderFilter(
    miles: miles ?? this.miles,
    minRating: minRating ?? this.minRating,
    nursingOnly: nursingOnly ?? this.nursingOnly,
    licensedOnly: licensedOnly ?? this.licensedOnly,
    excludeAreas: excludeAreas ?? this.excludeAreas,
  );
}

/// One care location with its distance from home.
class NearLocation {
  const NearLocation(this.location, this.miles);
  final CqcLocation location;
  final double miles;
}

/// A care provider near home.
class CareProvider {
  const CareProvider({
    required this.providerId,
    required this.name,
    required this.near,
    required this.services,
    this.sponsor,
    this.stance,
    this.adverts = const [],
  });
  final String providerId, name;

  /// Its active care locations within the distance, nearest first.
  final List<NearLocation> near;

  /// Every active location it runs, anywhere.
  final int services;

  /// On the sponsor register, or null.
  final Sponsor? sponsor;
  final EmployerStance? stance;

  /// Jobs in Udyoga from this employer.
  final List<Job> adverts;

  double get miles => near.first.miles;

  Set<String> get activities => {
    for (final n in near) ...n.location.activities.split('|').where((a) => a.isNotEmpty),
  };

  bool get nursing => activities.contains('Nursing care');
  bool get careHome => near.any((n) => n.location.careHome);

  /// The best rating among the nearby locations, or '' (not yet rated).
  String get bestRating {
    var best = '';
    for (final n in near) {
      if (ratingRank(n.location.rating) > ratingRank(best)) best = n.location.rating;
    }
    return best;
  }

  String get website => near.map((n) => n.location.website).firstWhere((w) => w.isNotEmpty, orElse: () => '');
  String get phone => near.map((n) => n.location.phone).firstWhere((p) => p.isNotEmpty, orElse: () => '');

  /// The website as a link ("www.example.org" gets https://), or ''.
  String get websiteUrl {
    final w = website.trim();
    if (w.isEmpty) return '';
    return w.startsWith(RegExp('https?://', caseSensitive: false)) ? w : 'https://$w';
  }

  /// A search for its careers page in the person's browser.
  String get careersSearch =>
      'https://duckduckgo.com/?q=${Uri.encodeQueryComponent('"$name" careers OR vacancies')}';
}

/// The providers among [locations] within [filter], nearest first. [home]
/// is where distances start; [points] holds postcode positions for
/// locations without their own.
List<CareProvider> findCareProviders({
  required Iterable<CqcLocation> locations,
  required LatLng home,
  required Map<String, PostcodePoint> points,
  required FinderFilter filter,
  SponsorRegister? register,
  Map<String, EmployerStance> stances = const {},
  Iterable<Job> jobs = const [],
  Map<String, int> services = const {},
}) {
  final excluded = {for (final a in filter.excludeAreas) a.trim().toLowerCase()};
  final byProvider = <String, List<CqcLocation>>{};
  final counted = <String, int>{};
  for (final l in locations) {
    if (l.dormant) continue;
    counted[l.providerId] = (counted[l.providerId] ?? 0) + 1;
    if (!hasCareActivity(l.activities)) continue;
    if (excluded.contains(l.localAuthority.toLowerCase())) continue;
    (byProvider[l.providerId] ??= []).add(l);
  }
  final minRank = filter.minRating.isEmpty ? -2 : ratingRank(filter.minRating);
  final out = <CareProvider>[];
  for (final e in byProvider.entries) {
    final near = <NearLocation>[];
    for (final l in e.value) {
      final p = points[normalisePostcode(l.postcode)];
      final lat = l.latitude ?? p?.latitude, lng = l.longitude ?? p?.longitude;
      if (lat == null || lng == null) continue;
      final m = milesBetween(home.lat, home.lng, lat, lng);
      if (m > filter.miles) continue;
      if (ratingRank(l.rating) < minRank) continue;
      if (filter.nursingOnly && !l.activities.split('|').contains('Nursing care')) continue;
      near.add(NearLocation(l, m));
    }
    if (near.isEmpty) continue;
    near.sort((a, b) => a.miles.compareTo(b.miles));
    final name = near.first.location.providerName;
    final sponsor = register?.lookup(name);
    if (filter.licensedOnly && sponsor == null) continue;
    final key = sponsorKey(name);
    out.add(
      CareProvider(
        providerId: e.key,
        name: name,
        near: near,
        services: services[e.key] ?? counted[e.key] ?? near.length,
        sponsor: sponsor,
        stance: stances[key] ?? (sponsor == null ? null : stances[sponsorKey(sponsor.name)]),
        adverts: [
          for (final j in jobs)
            if (!j.deleted && j.company.isNotEmpty && sponsorKey(j.company) == key) j,
        ],
      ),
    );
  }
  out.sort((a, b) => a.miles.compareTo(b.miles));
  return out;
}

/// Finds the CQC locations that could be within reach of [home] and the
/// positions they need: locations with their own position near home, and
/// locations in outcodes near home (asked of postcodes.io). Returns them,
/// the postcode positions found, and how many active locations each of
/// their providers runs anywhere.
Future<({List<CqcLocation> locations, Map<String, PostcodePoint> points, Map<String, int> services})>
nearbyLocations(
  AppDatabase db,
  Postcodes postcodes, {
  required String homePostcode,
  required LatLng home,
  required double miles,
}) async {
  final near = await postcodes.nearOutcodes(
    outcodeOf(homePostcode),
    metres: (miles * 1609.344).clamp(1000, 25000).round(),
  );
  final outcodes = {...near.keys, outcodeOf(homePostcode)}.where((o) => o.isNotEmpty).toList();
  // A degree of latitude is about 69 miles; the box is generous.
  final dLat = miles / 69 + 0.05, dLng = miles / 40 + 0.05;
  final t = db.cqcLocations;
  final picked =
      await (db.select(t)..where(
            (l) =>
                l.dormant.not() &
                ((l.latitude.isBetweenValues(home.lat - dLat, home.lat + dLat) &
                        l.longitude.isBetweenValues(home.lng - dLng, home.lng + dLng)) |
                    (l.latitude.isNull() &
                        CustomExpression<String>("substr(postcode, 1, instr(postcode || ' ', ' ') - 1)")
                            .isIn(outcodes))),
          ))
          .get();
  final points = await postcodes.lookup([
    for (final l in picked)
      if (l.latitude == null && hasCareActivity(l.activities)) l.postcode,
  ]);
  final ids = {for (final l in picked) l.providerId};
  final services = <String, int>{};
  if (ids.isNotEmpty) {
    final count = t.locationId.count();
    final rows =
        await (db.selectOnly(t)
              ..addColumns([t.providerId, count])
              ..where(t.providerId.isIn(ids) & t.dormant.not())
              ..groupBy([t.providerId]))
            .get();
    for (final r in rows) {
      services[r.read(t.providerId)!] = r.read(count) ?? 0;
    }
  }
  return (locations: picked, points: points, services: services);
}

// ---- asking the employer ----

/// The polite enquiry sent to a care employer, for the person to edit and
/// send themselves.
String enquiryText(String employer, {String service = '', String name = ''}) {
  final at = service.isEmpty || service == employer ? employer : '$service ($employer)';
  return [
    'Hello,',
    '',
    'I am interested in care worker vacancies at $at.',
    'Do you have any vacancies at the moment? And do you sponsor care workers who are already in the UK '
        'to switch to a Health and Care Worker visa after three months with you?',
    '',
    'Thank you for your time.',
    if (name.isNotEmpty) ...['', name],
  ].join('\n');
}

extension EmployerEnquiry on CareerBook {
  /// Starts an email thread with [employer]'s recruitment contact (made
  /// when there is none) and keeps a draft enquiry for it: Conversations
  /// puts the draft in the message box, and the person checks it and sends
  /// it themselves. Nothing is sent here. Returns the thread id.
  Future<String> startEmployerEnquiry({
    required String employer,
    String email = '',
    String phone = '',
    String website = '',
    String service = '',
    String name = '',
    required String at,
  }) async {
    final who = '$employer (recruitment)';
    final existing = await (db.select(
      db.careerContacts,
    )..where((c) => c.name.equals(who) & c.deleted.not())).get();
    var contactId = existing.firstOrNull?.id;
    if (contactId == null) {
      contactId = newId();
      await save(
        db.careerContacts,
        CareerContactsCompanion.insert(
          id: contactId,
          name: who,
          kind: const Value('other'),
          company: Value(employer),
          email: Value(email.trim()),
          phone: Value(phone.trim()),
          sourceUrl: Value(website.trim()),
          foundOn: Value(at.substring(0, 10)),
          notes: const Value('From the employer finder: the provider\'s public CQC listing.'),
        ),
        contactId,
      );
    }
    final id = await startConversation(
      contactId: contactId,
      channel: 'email',
      subject: 'Care worker vacancies and sponsorship',
      at: at,
    );
    await keepDraft(
      kind: 'conversation',
      ref: id,
      to: employer,
      text: enquiryText(employer, service: service, name: name),
      at: at,
    );
    return id;
  }
}
