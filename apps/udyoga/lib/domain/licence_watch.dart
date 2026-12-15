/// Tells the person when an employer they care about leaves the sponsor
/// register or drops to a B rating: its licence may have been revoked,
/// suspended or surrendered, which matters to anyone it sponsors or who is
/// waiting for a certificate from it. "Care about" means a watched
/// employer, a saved or applied-for job, or an application.
library;

import 'package:drift/drift.dart' show BooleanExpressionOperators;

import 'book.dart';
import 'employers.dart';
import 'json.dart';
import 'sponsors.dart';

/// The synced pref holding the notices, so every device shows them.
const licenceNoticesKey = 'udyoga.sponsors.notices';

/// One change to an employer's licence that the person should know about.
class LicenceNotice {
  const LicenceNotice({required this.employer, required this.change, required this.on});

  /// The employer as the person knows it (a job's or watch's name).
  final String employer;

  /// "removed" (no longer on the register) or "downgraded" (A to B).
  final String change;

  /// The day the change was seen (yyyy-MM-dd).
  final String on;

  bool get removed => change == 'removed';

  String get message => removed
      ? '$employer is no longer on the register of licensed sponsors: its licence may be revoked, suspended '
            'or surrendered.'
      : '$employer is now B-rated: it cannot assign new certificates of sponsorship until it is A-rated again.';

  factory LicenceNotice.fromJson(Json j) =>
      LicenceNotice(employer: str(j['employer']), change: str(j['change']), on: str(j['on']));

  Json toJson() => {'employer': employer, 'change': change, 'on': on};
}

extension LicenceWatch on CareerBook {
  /// The employers the person cares about: watched ones (with their other
  /// names), and those of saved or applied-for jobs and of applications.
  Future<List<String>> savedEmployers() async {
    final out = <String>{};
    for (final e in await watchedEmployers()) {
      out
        ..add(e.name)
        ..addAll(e.aliases);
    }
    final jobs = await (db.select(
      db.jobListings,
    )..where((j) => j.deleted.not() & j.status.isIn(['saved', 'applied']))).get();
    out.addAll(jobs.map((j) => j.company));
    final apps = await (db.select(db.jobApplications)..where((a) => a.deleted.not())).get();
    out.addAll(apps.map((a) => a.company));
    return out.where((n) => n.trim().isNotEmpty).toList();
  }

  Future<List<LicenceNotice>> licenceNotices() async => [
    for (final j in objs(await pref<List<Object?>>(licenceNoticesKey, const []))) LicenceNotice.fromJson(j),
  ];

  /// Adds a notice for each saved employer [changes] touch. Returns how
  /// many were added.
  Future<int> noteLicenceChanges(SponsorChanges changes, {required String today}) async {
    if (changes.isEmpty) return 0;
    final removed = SponsorRegister.of(changes.removed);
    final downgraded = SponsorRegister.of(changes.downgraded);
    final have = await licenceNotices();
    final known = {for (final n in have) '${sponsorKey(n.employer)}|${n.change}'};
    final added = <LicenceNotice>[];
    for (final e in await savedEmployers()) {
      final change = removed.lookup(e) != null
          ? 'removed'
          : downgraded.lookup(e) != null
          ? 'downgraded'
          : null;
      if (change == null || !known.add('${sponsorKey(e)}|$change')) continue;
      added.add(LicenceNotice(employer: e, change: change, on: today));
    }
    if (added.isEmpty) return 0;
    await setPref(licenceNoticesKey, [
      for (final n in [...have, ...added]) n.toJson(),
    ]);
    return added.length;
  }

  /// Clears the notice about [employer].
  Future<void> dismissLicenceNotice(String employer) async {
    final kept = [
      for (final n in await licenceNotices())
        if (n.employer != employer) n.toJson(),
    ];
    await setPref(licenceNoticesKey, kept);
  }
}
