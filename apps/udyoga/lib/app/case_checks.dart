import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/case_study.dart';
import '../domain/mail_sync.dart' show MailSyncReport;
import 'providers.dart';

/// The case study's state, re-read after every write.
final caseStudyProvider = FutureProvider<CaseStudy>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.caseStudy();
});

/// When this device last ran the case's morning or evening check.
final caseLastCheckProvider = FutureProvider<DateTime?>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(caseChecksProvider).lastRun();
});

/// A check waits for a refresh that is already running: it asks again
/// every [caseSitesPause], up to [caseSitesTries] times (10 minutes), then
/// gives up (the morning or evening check then tries again later).
const caseSitesPause = Duration(seconds: 10);
const caseSitesTries = 60;

/// The case's checks over the app's own mail check and refresh.
final caseChecksProvider = Provider<CaseChecks>((ref) {
  final book = ref.watch(sessionProvider).book;
  return CaseChecks(
    book,
    mail: ({required bool force}) async {
      if ((await ref.read(mailServiceProvider).accounts()).isEmpty) {
        return const CheckPart.notRun('no mail account set up');
      }
      return mailPart(await ref.read(mailSyncProvider.notifier).run(force: force));
    },
    sites: () async {
      // A refresh already running (here or in the background) holds the
      // sites: wait for it to finish, then check the watches.
      final refresh = ref.read(refreshProvider.notifier);
      for (var i = 0; i < caseSitesTries; i++) {
        if (i > 0) await Future<void>.delayed(caseSitesPause);
        final r = await refresh.run(watch: true);
        if (r != null) return CheckPart.found(r.added, unchecked: r.problems.length);
      }
      return const CheckPart.notRun('another check was still running');
    },
  );
});

/// A mail check's report as a part of a case check: null means a check
/// was already running.
CheckPart mailPart(MailSyncReport? r) => r == null
    ? const CheckPart.notRun('a mail check was already running')
    : CheckPart.found(r.added, unchecked: r.failed.length);

class CaseCheckState {
  const CaseCheckState({this.running = false, this.status = '', this.failed = false});
  final bool running;

  /// What the check is doing, or what the last one found or why it failed.
  final String status;
  final bool failed;
}

/// Runs the case's checks and says what they are doing: Check now, and the
/// morning and evening checks when due (the open app asks every few
/// minutes; the case being paused or ended stops them). One check runs at
/// a time: asking again while one runs waits for that one.
class CaseCheckController extends Notifier<CaseCheckState> {
  Future<void>? _inFlight;

  @override
  CaseCheckState build() => const CaseCheckState();

  /// Check now, from the case study page.
  Future<void> checkNow() => _once(now: true);

  /// The morning or evening check, when due.
  Future<void> runIfDue() => _once(now: false);

  Future<void> _once({required bool now}) =>
      _inFlight ??= _check(now: now).whenComplete(() => _inFlight = null);

  Future<void> _check({required bool now}) async {
    final checks = ref.read(caseChecksProvider);
    if (!now && !await checks.isDue()) return;
    state = const CaseCheckState(running: true, status: 'Checking job sites and mail…');
    try {
      final r = await checks.run(now: now);
      if (!r.logged) {
        state = const CaseCheckState(
          status: 'The job sites were busy with another check. Udyoga tries again in a few minutes.',
        );
        return;
      }
      state = CaseCheckState(
        failed: r.mail.error || r.sites.error,
        status: [
          r.sites.line('Job sites, watched employers and pages', 'job', 'jobs'),
          r.mail.line('Mail', 'message', 'messages'),
        ].join('. '),
      );
      ref.read(revisionProvider.notifier).bump();
      ref.read(syncProvider.notifier).soon();
    } on Object catch (e) {
      state = CaseCheckState(status: 'The check did not finish: ${describeError(e)}', failed: true);
    }
  }

  /// After the app's hourly mail check ([failed]: it threw): noted while
  /// the case runs.
  Future<void> mailChecked(MailSyncReport? r, {bool failed = false}) async {
    if (!failed && (await ref.read(mailServiceProvider).accounts()).isEmpty) return;
    final wrote = await ref
        .read(caseChecksProvider)
        .mailChecked(failed ? const CheckPart.failed() : mailPart(r));
    if (!wrote) return;
    ref.read(revisionProvider.notifier).bump();
    ref.read(syncProvider.notifier).soon();
  }
}

final caseCheckProvider = NotifierProvider<CaseCheckController, CaseCheckState>(CaseCheckController.new);
