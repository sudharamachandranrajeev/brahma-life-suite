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

/// The case's checks over the app's own mail check and refresh.
final caseChecksProvider = Provider<CaseChecks>((ref) {
  final book = ref.watch(sessionProvider).book;
  return CaseChecks(
    book,
    mail: ({required bool force}) async {
      if ((await ref.read(mailServiceProvider).accounts()).isEmpty) return null;
      return (await ref.read(mailSyncProvider.notifier).run(force: force))?.added ?? 0;
    },
    sites: () async => (await ref.read(refreshProvider.notifier).run(watch: true))?.added,
  );
});

class CaseCheckState {
  const CaseCheckState({this.running = false, this.status = '', this.failed = false});
  final bool running;

  /// What the check is doing, or what the last one found or why it failed.
  final String status;
  final bool failed;
}

/// Runs the case's checks and says what they are doing: Check now, and the
/// morning and evening checks when due (the open app asks every few
/// minutes; the case being paused or ended stops them).
class CaseCheckController extends Notifier<CaseCheckState> {
  @override
  CaseCheckState build() => const CaseCheckState();

  /// Check now, from the case study page.
  Future<void> checkNow() => _run(() => ref.read(caseChecksProvider).run(now: true));

  /// The morning or evening check, when due.
  Future<void> runIfDue() async {
    if (state.running) return;
    await _run(() => ref.read(caseChecksProvider).runIfDue(), quiet: true);
  }

  /// After the app's hourly mail check: noted while the case runs.
  Future<void> mailChecked(MailSyncReport? r) async {
    if (r == null) return;
    final accounts = await ref.read(mailServiceProvider).accounts();
    await ref.read(caseChecksProvider).mailChecked(accounts.isEmpty ? null : r.added);
    ref.read(revisionProvider.notifier).bump();
  }

  Future<void> _run(Future<CaseCheckResult?> Function() check, {bool quiet = false}) async {
    if (state.running) return;
    if (!quiet) state = const CaseCheckState(running: true, status: 'Checking mail and job sites…');
    try {
      final r = await check();
      if (r == null) {
        if (!quiet) state = const CaseCheckState();
        return;
      }
      state = CaseCheckState(
        status: [
          r.mail == null
              ? 'No mail account to check.'
              : '${r.mail} new ${r.mail == 1 ? 'message' : 'messages'}.',
          r.jobs == null
              ? 'The job sites were being checked already.'
              : '${r.jobs} new ${r.jobs == 1 ? 'job' : 'jobs'}.',
        ].join(' '),
      );
    } on Object catch (e) {
      state = CaseCheckState(status: 'The check did not finish: ${describeError(e)}', failed: true);
    } finally {
      ref.read(revisionProvider.notifier).bump();
      ref.read(syncProvider.notifier).soon();
    }
  }
}

final caseCheckProvider = NotifierProvider<CaseCheckController, CaseCheckState>(CaseCheckController.new);
