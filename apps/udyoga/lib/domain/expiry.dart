/// The expired-job archive: when an advert counts as closed, and what the
/// person did with it before it closed.
///
/// A job expires on one of these signals, checked after each refresh:
///
/// * **closed**: its closing date has passed;
/// * **dropped**: an employer's job board was read in full (a
///   [CompleteList]) and the job was no longer on it. A failed or partial
///   read never expires anything, and a full read that lists under half as
///   many jobs as the last one is not trusted;
/// * **gone**: its advert page answered 404 or 410, or said it is no longer
///   accepting applications, twice at least 24 hours apart;
/// * **age**: no closing date, and posted (or found) longer ago than the
///   age limit.
///
/// An expired job keeps its row, with [Job.expired] and [Job.expiredWhy]
/// set: it moves to the archive, syncs like any job and is never deleted
/// for expiring. An application for it stays on the application tracker.
/// A job the person restores is not archived again by its closing date or
/// age.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' show addDays;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'ats.dart' show CompleteList;
import 'book.dart';
import 'pipeline.dart' show Stage;
import 'feeds.dart' show FeedException;
import 'json.dart';
import 'pipeline.dart';
import 'polite.dart';
import 'recipes.dart' show isFetchDenied;

/// Why a job expired (the values of [Job.expiredWhy]).
abstract final class ExpiredWhy {
  static const closed = 'closed';
  static const dropped = 'dropped';
  static const gone = 'gone';
  static const age = 'age';
  static const duplicate = 'duplicate';

  /// Moved to the archive by hand.
  static const manual = 'manual';
}

/// The archive's categories, in the order they are listed.
enum ArchiveCategory {
  applied('Applied'),
  saved('Saved, not applied'),
  viewed('Viewed only'),
  untouched('No action taken'),
  withdrawn('Withdrawn'),
  rejected('Rejected'),
  duplicate('Duplicate');

  const ArchiveCategory(this.label);
  final String label;
}

/// Days without a closing date before a job counts as closed: adverts in
/// the UK and Ireland mostly run two to four weeks; elsewhere longer.
int ageLimitDays(String country) => country == 'GB' || country == 'IE' ? 30 : 45;

/// A full read must list at least this share of the last full read's jobs
/// to be trusted for drops.
const dropCountGuard = 0.5;

/// At most this many advert pages are checked per refresh (each refresh runs
/// when the app opens and then hourly).
const goneChecksPerRun = 8;

/// A job the person added (saved, or with an open application) has its advert
/// page checked again after this long.
const addedRecheckAfter = Duration(hours: 24);

/// A page that said "gone" is checked again after this long before the job
/// expires.
const goneRecheckAfter = Duration(hours: 24);

/// Words on an advert page that say it has closed. NHS Jobs says "This
/// job is now closed".
final closedWords = RegExp(
  r'no longer accepting applications|(this|the) (job|vacancy|position|role) (has |is )?(now )?(closed|expired)|'
  r'(job|vacancy|advert) is no longer (available|open)|applications? (for this (job|role|vacancy) )?(are|is) now closed',
  caseSensitive: false,
);

/// What one expiry pass did.
class ExpiryReport {
  final byWhy = <String, int>{};
  int get expired => byWhy.values.fold(0, (a, b) => a + b);

  /// Advert pages checked.
  var checked = 0;
}

/// The local keys the expiry pass keeps on this device.
abstract final class ExpiryKeys {
  /// Job id: when its advert page first said it was gone (ISO time).
  static const gone = 'udyoga.expiry.gone';

  /// Job id: when its advert page was last checked (ISO time).
  static const checked = 'udyoga.expiry.checked';
}

/// Reads an advert page and says whether it has gone: true for 404, 410
/// or closed wording, false for a live page, null when it could not tell
/// (any other error, robots.txt, a site Udyoga never fetches).
typedef GoneProbe = Future<bool?> Function(Uri uri);

/// A [GoneProbe] through the polite fetcher: robots.txt, a gap between
/// requests to one site, and a daily cap.
GoneProbe politeGoneProbe(PoliteFetcher fetcher) => (uri) async {
  try {
    final page = await fetcher.get(uri, gap: const Duration(seconds: 5), use: 'expiry-check', dailyCap: 40);
    return closedWords.hasMatch(page);
  } on FeedException catch (e) {
    if (e.message == 'error 404' || e.message == 'error 410') return true;
    return null;
  } on Object {
    return null;
  }
};

extension Expiry on CareerBook {
  /// Archives the jobs that have closed, as of [today]. [complete] are the
  /// boards read in full this refresh; [probe] checks the advert pages of
  /// jobs the person added (none when null). [now] is for tests.
  Future<ExpiryReport> expireJobs({
    required String today,
    List<CompleteList> complete = const [],
    GoneProbe? probe,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now().toUtc();
    final report = ExpiryReport();
    final live = await (db.select(db.jobListings)..where((j) => j.deleted.not() & j.expired.isNull())).get();

    Future<void> expire(Job j, String why) async {
      await save(db.jobListings, j.copyWith(expired: Value(today), expiredWhy: why), j.id);
      report.byWhy[why] = (report.byWhy[why] ?? 0) + 1;
    }

    final done = <String>{};
    for (final j in live) {
      if (j.restored != null) continue;
      final closes = j.closing;
      if (closes != null && closes.length >= 10 && closes.substring(0, 10).compareTo(today) < 0) {
        await expire(j, ExpiredWhy.closed);
        done.add(j.id);
      } else if (closes == null) {
        final since = (j.posted != null && j.posted!.length >= 10 ? j.posted! : j.found).substring(0, 10);
        if (addDays(since, ageLimitDays(j.country)).compareTo(today) < 0) {
          await expire(j, ExpiredWhy.age);
          done.add(j.id);
        }
      }
    }

    for (final list in complete) {
      final before = int.tryParse(await db.localSetting(list.countKey) ?? '');
      await db.setLocalSetting(list.countKey, '${list.ids.length}');
      if (before != null && list.ids.length < before * dropCountGuard) continue;
      final employer = list.employer.toLowerCase();
      for (final j in live) {
        if (done.contains(j.id) || j.source != list.source) continue;
        if (j.company.toLowerCase() != employer || list.ids.contains(j.sourceId)) continue;
        await expire(j, ExpiredWhy.dropped);
        done.add(j.id);
      }
    }

    if (probe != null) {
      final gone = _times(await db.localSetting(ExpiryKeys.gone));
      final checked = _times(await db.localSetting(ExpiryKeys.checked));
      // Pages that said gone first (to confirm), then the jobs the person
      // added (saved, or with an open application) not checked for a day,
      // the longest unchecked first.
      final withApplication = {
        for (final a in await (db.select(db.jobApplications)..where((a) => a.deleted.not())).get())
          if (a.jobId != null && Stage.of(a.stage).open) a.jobId!,
      };
      bool fetchable(Job j) {
        final u = Uri.tryParse(j.url);
        return u != null && u.hasScheme && u.host.isNotEmpty && !isFetchDenied(u.host);
      }

      final confirm = [
        for (final j in live)
          if (!done.contains(j.id) && fetchable(j) && gone.containsKey(j.id))
            if (at.difference(gone[j.id]!) >= goneRecheckAfter) j,
      ];
      final saved = [
        for (final j in live)
          if (!done.contains(j.id) &&
              fetchable(j) &&
              !gone.containsKey(j.id) &&
              (j.status == 'saved' || withApplication.contains(j.id)))
            if (checked[j.id] == null || at.difference(checked[j.id]!) >= addedRecheckAfter) j,
      ]..sort((a, b) => (checked[a.id] ?? DateTime(2000)).compareTo(checked[b.id] ?? DateTime(2000)));
      final candidates = [...confirm, ...saved];
      for (final j in candidates.take(goneChecksPerRun)) {
        final said = await probe(Uri.parse(j.url));
        report.checked++;
        checked[j.id] = at;
        if (said == true) {
          if (gone.containsKey(j.id)) {
            await expire(j, ExpiredWhy.gone);
            gone.remove(j.id);
          } else {
            gone[j.id] = at;
          }
        } else if (said == false) {
          gone.remove(j.id);
        }
      }
      // Forget jobs no longer live, so the maps stay small.
      final ids = {for (final j in live) j.id};
      gone.removeWhere((id, _) => !ids.contains(id));
      checked.removeWhere((id, _) => !ids.contains(id));
      await db.setLocalSetting(ExpiryKeys.gone, _encode(gone));
      await db.setLocalSetting(ExpiryKeys.checked, _encode(checked));
    }
    return report;
  }

  /// Brings job [id] back from the archive, as of [today].
  Future<void> restoreJob(String id, {required String today}) async {
    final j = await job(id);
    await save(
      db.jobListings,
      j.copyWith(expired: const Value(null), expiredWhy: '', restored: Value(today)),
      id,
    );
  }

  /// Moves job [id] to the archive by hand, as a duplicate or for no
  /// stated reason ([ExpiredWhy.manual]).
  Future<void> archiveJob(String id, {required String today, String why = ExpiredWhy.manual}) async {
    final j = await job(id);
    await save(db.jobListings, j.copyWith(expired: Value(today), expiredWhy: why), id);
  }

  /// Notes that the job page for [id] was opened on [today] (once a day).
  Future<void> noteViewed(String id, {required String today}) async {
    final j = await (db.select(db.jobListings)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (j == null) return;
    final days = strs(decodeList(j.viewed));
    if (days.contains(today)) return;
    final kept = [...days, today];
    await save(
      db.jobListings,
      j.copyWith(viewed: jsonEncode(kept.sublist((kept.length - 20).clamp(0, kept.length)))),
      id,
    );
  }

  /// The archived jobs, newest first, each with its application if any.
  Future<List<ArchivedJob>> jobArchive() async {
    final jobs =
        await (db.select(db.jobListings)
              ..where((j) => j.deleted.not() & j.expired.isNotNull())
              ..orderBy([(j) => OrderingTerm.desc(j.expired)]))
            .get();
    final apps = await (db.select(
      db.jobApplications,
    )..where((a) => a.deleted.not() & a.jobId.isNotNull())).get();
    final byJob = {for (final a in apps) a.jobId!: a};
    return [for (final j in jobs) ArchivedJob(j, byJob[j.id])];
  }
}

/// An archived job and what was done with it.
class ArchivedJob {
  const ArchivedJob(this.job, this.application);
  final Job job;
  final JobApplication? application;

  ArchiveCategory get category {
    if (job.expiredWhy == ExpiredWhy.duplicate) return ArchiveCategory.duplicate;
    final a = application;
    if (a != null) {
      final stage = Stage.of(a.stage);
      if (stage == Stage.withdrawn) return ArchiveCategory.withdrawn;
      if (stage == Stage.rejected) return ArchiveCategory.rejected;
      if (stage != Stage.preparing) return ArchiveCategory.applied;
    }
    if (job.status == 'applied') return ArchiveCategory.applied;
    if (job.status == 'saved' || a != null) return ArchiveCategory.saved;
    if (decodeList(job.viewed).isNotEmpty) return ArchiveCategory.viewed;
    return ArchiveCategory.untouched;
  }

  /// "Closed 12 Dec. You saved it but did not apply."
  String get feedback {
    final j = job;
    final day = shortDay(j.expired ?? '');
    final what = switch (j.expiredWhy) {
      ExpiredWhy.closed => 'Closed $day.',
      ExpiredWhy.dropped => 'Taken off the employer\'s site by $day.',
      ExpiredWhy.gone => 'Advert gone by $day.',
      ExpiredWhy.age => 'No closing date; archived $day as likely closed.',
      ExpiredWhy.duplicate => 'Archived $day as a duplicate.',
      _ => 'Archived $day.',
    };
    final views = strs(decodeList(j.viewed));
    final seen = views.isEmpty ? '' : ' on ${shortDay(views.last)}';
    final did = switch (category) {
      ArchiveCategory.applied =>
        'You applied${application == null ? '' : '; it reached ${Stage.of(application!.stage).label.toLowerCase()}'}.',
      ArchiveCategory.saved => 'You saved it but did not apply.',
      ArchiveCategory.viewed => 'You looked at it$seen but did not save or apply.',
      ArchiveCategory.untouched => 'You did not open it.',
      ArchiveCategory.withdrawn => 'You applied, then withdrew.',
      ArchiveCategory.rejected => 'You applied; it was not successful.',
      ArchiveCategory.duplicate => '',
    };
    return [what, did].where((s) => s.isNotEmpty).join(' ');
  }
}

/// How many archived jobs expired in the 7 days to [today] with no action
/// taken (not opened, saved or applied for).
int expiredUntouchedThisWeek(Iterable<ArchivedJob> archive, String today) {
  final from = addDays(today, -6);
  return archive
      .where((a) => a.category == ArchiveCategory.untouched)
      .where((a) => (a.job.expired ?? '').compareTo(from) >= 0 && (a.job.expired ?? '').compareTo(today) <= 0)
      .length;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "2026-12-03" as "3 Dec".
String shortDay(String iso) {
  final d = DateTime.tryParse(iso.length >= 10 ? iso.substring(0, 10) : iso);
  return d == null ? iso : '${d.day} ${_months[d.month - 1]}';
}

Map<String, DateTime> _times(String? json) => {
  for (final e in decodeObject(json ?? '').entries) e.key: ?DateTime.tryParse('${e.value}'),
};

String _encode(Map<String, DateTime> m) =>
    jsonEncode({for (final e in m.entries) e.key: e.value.toIso8601String()});
