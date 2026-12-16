import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../db/database.dart';
import '../domain/activity.dart' show ActivityBook;
import '../domain/advisor.dart';
import '../domain/bluesky.dart';
import '../domain/career_file_sync.dart';
import '../domain/career_handoff.dart';
import '../domain/career_maps.dart';
import '../domain/helper_drafts.dart';
import '../domain/helper_posts.dart';
import '../domain/book.dart';
import '../domain/career_data.dart';
import '../domain/ai.dart';
import '../domain/ats.dart';
import '../domain/background.dart';
import '../domain/claude.dart';
import '../domain/claude_code.dart';
import '../domain/codex.dart';
import '../domain/companion.dart' show ReadinessHistory;
import '../domain/companion_book.dart';
import '../domain/companion_service.dart';
import '../domain/conversations.dart';
import '../domain/employers.dart';
import '../domain/expiry.dart';
import '../domain/feeds.dart';
import '../domain/gemini.dart';
import '../domain/insights.dart';
import '../domain/json.dart' show decodeList;
import '../domain/linkedin_messages.dart';
import '../domain/mail.dart';
import '../domain/mail_sync.dart';
import '../domain/mail_transport.dart';
import '../domain/pay.dart';
import '../domain/profile.dart';
import '../domain/preferences.dart';
import '../domain/recipes.dart';
import '../domain/site_watch.dart';
import '../domain/refresh.dart';
import '../domain/route_refresh.dart';
import '../domain/role_insight.dart';
import '../domain/saved_searches.dart';
import '../domain/search_plans.dart';
import '../domain/companies_house.dart';
import '../domain/cqc.dart';
import '../domain/employer_finder.dart';
import '../domain/postcodes.dart';
import '../domain/social_advert.dart';
import '../domain/employer_check.dart';
import '../domain/learn_use.dart' show LearnUseBook;
import '../domain/licence_watch.dart';
import '../domain/occupations.dart' show loadSocIndex, socMatches;
import '../domain/polite.dart';
import '../domain/switch_path.dart';
import '../domain/sponsor_rules.dart';
import '../domain/sponsors.dart';
import '../domain/n8n.dart';
import '../domain/subscription.dart';
import '../domain/update.dart';
import '../domain/work_log.dart';
import '../ui/hints.dart';
import 'mail_alerts.dart';
import 'security_checks.dart';
import 'background.dart' show platformNotify;
import 'case_checks.dart';
import 'session.dart';

/// The open session; main() overrides this before the first frame.
final sessionProvider = Provider<AppSession>((ref) => throw StateError('No session'));

/// HTTP for the AI and the job feeds; tests override it.
final httpClientProvider = Provider<http.Client>((ref) => http.Client());

/// The self-updater: main() sets it in a release build of the standalone app.
/// Null in the Brahma suite (which updates itself) and in tests.
final updaterProvider = Provider<Updater?>((ref) => null);

/// Set when the user asks for an update check, so one runs even with the
/// start-up check turned off.
class UpdateAsked extends Notifier<bool> {
  @override
  bool build() => false;
  void ask() => state = true;
}

final updateAskedProvider = NotifierProvider<UpdateAsked, bool>(UpdateAsked.new);

/// A newer release for this device, looked for once a run (at start unless
/// the user turned that off in Settings); null when this is the newest,
/// there is no updater, or nobody asked.
final updateProvider = FutureProvider<Release?>((ref) async {
  final updater = ref.watch(updaterProvider);
  if (updater == null) return null;
  final book = ref.read(sessionProvider).book;
  if (!ref.watch(updateAskedProvider) && !await book.updateOnStart()) return null;
  return updater.check(channel: await book.updateChannel());
});

/// Whether this device takes test builds (Settings > Updates).
final updateChannelProvider = FutureProvider<UpdateChannel>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.updateChannel();
});

/// The CLIs that run the user's subscriptions, by service.
const subscriptionClis = <AiProvider, SubscriptionCli>{
  AiProvider.claudeCode: ClaudeCodeCli(),
  AiProvider.codex: CodexCli(),
};

/// Permission to use this device's CLI for a subscription, or null when
/// never given.
final grantProvider = FutureProvider.family<SubscriptionGrant?, AiProvider>((ref, p) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.grant(p);
});

/// What main() and the tests override: the session, under both its Udyoga
/// and its shared type, and the app's identity and hints.
List<Override> udyogaOverrides(AppSession session, {http.Client? client, Updater? updater}) => [
  sessionProvider.overrideWithValue(session),
  coreSessionProvider.overrideWithValue(session),
  appIdentityProvider.overrideWithValue(udyogaIdentity),
  hintTextsProvider.overrideWithValue({...coreHints, ...udyogaHints}),
  sentinelChecksProvider.overrideWithValue([...coreChecks, lockCheck, ...udyogaChecks]),
  if (client != null) httpClientProvider.overrideWithValue(client),
  if (updater != null) updaterProvider.overrideWithValue(updater),
];

extension Mutate on WidgetRef {
  /// Runs a write, refreshes the screens and queues a sync.
  Future<T> mutate<T>(Future<T> Function(AppSession s) write) async {
    final result = await write(read(sessionProvider));
    changed();
    return result;
  }
}

extension MutateContainer on ProviderContainer {
  /// [Mutate.mutate] for work that outlives the widget that started it (a
  /// Today row goes once its job is marked): take the container with
  /// `ProviderScope.containerOf` before the first await.
  Future<T> mutate<T>(Future<T> Function(AppSession s) write) async {
    final result = await write(read(sessionProvider));
    read(revisionProvider.notifier).bump();
    read(syncProvider.notifier).soon();
    return result;
  }
}

/// The rows of [table] that are not deleted, re-read after every write.
FutureProvider<List<D>> _rows<T extends SyncedRow, D>(
  TableInfo<T, D> Function(AppDatabase db) table, {
  List<OrderingTerm Function(T t)> orderBy = const [],
}) => FutureProvider<List<D>>((ref) {
  ref.watch(revisionProvider);
  final db = ref.watch(sessionProvider).db;
  final q = db.select(table(db))
    ..where((t) => t.deleted.not())
    ..orderBy(orderBy);
  return q.get();
});

final jobsProvider = _rows<$JobListingsTable, Job>(
  (db) => db.jobListings,
  orderBy: [(j) => OrderingTerm.desc(j.found), (j) => OrderingTerm.desc(j.fit)],
);

/// The jobs not in the archive (domain/expiry.dart), for the lists; an
/// expired job already applied for stays, as the application goes on.
/// Look a job up by id in [jobsProvider], which has them all.
final liveJobsProvider = FutureProvider<List<Job>>((ref) async {
  final all = await ref.watch(jobsProvider.future);
  return [
    for (final j in all)
      if (j.expired == null || j.status == 'applied') j,
  ];
});

/// The expired-job archive, newest first.
final jobArchiveProvider = FutureProvider<List<ArchivedJob>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.jobArchive();
});

final applicationsProvider = _rows<$JobApplicationsTable, JobApplication>(
  (db) => db.jobApplications,
  orderBy: [(a) => OrderingTerm.desc(a.updated)],
);

final eventsProvider = _rows<$JobEventsTable, JobEvent>(
  (db) => db.jobEvents,
  orderBy: [(e) => OrderingTerm.desc(e.at)],
);

final checksProvider = _rows<$JobChecksTable, JobCheck>((db) => db.jobChecks);

/// Why the person did not apply (domain/skip_reasons.dart), newest first.
final skipsProvider = _rows<$CareerSkipReasonsTable, SkipRow>(
  (db) => db.careerSkipReasons,
  orderBy: [(s) => OrderingTerm.desc(s.created)],
);

final archiveProvider = _rows<$JobArchiveTable, Archived>(
  (db) => db.jobArchive,
  orderBy: [(a) => OrderingTerm.desc(a.at)],
);

final leadsProvider = _rows<$CareerContactsTable, Lead>(
  (db) => db.careerContacts,
  orderBy: [(c) => OrderingTerm(expression: c.name)],
);

final resumesProvider = _rows<$CareerResumesTable, Resume>(
  (db) => db.careerResumes,
  orderBy: [(r) => OrderingTerm.desc(r.created)],
);

final reportsProvider = _rows<$CareerReportsTable, Report>(
  (db) => db.careerReports,
  orderBy: [(r) => OrderingTerm.desc(r.created)],
);

final growthProvider = _rows<$CareerGrowthTable, GrowthItem>(
  (db) => db.careerGrowth,
  orderBy: [
    (g) => OrderingTerm(expression: g.status),
    (g) => OrderingTerm(expression: g.title),
  ],
);

final practiceProvider = _rows<$CareerPracticeTable, PracticeSession>(
  (db) => db.careerPractice,
  orderBy: [(p) => OrderingTerm.desc(p.started)],
);

final roleProfilesProvider = _rows<$CareerRoleProfilesTable, RoleProfileRow>(
  (db) => db.careerRoleProfiles,
  orderBy: [(p) => OrderingTerm.desc(p.updated)],
);

final processesProvider = _rows<$CareerProcessesTable, ProcessRow>(
  (db) => db.careerProcesses,
  orderBy: [(p) => OrderingTerm.desc(p.updated)],
);

final answersProvider = _rows<$CareerAnswersTable, PracticeAnswer>(
  (db) => db.careerAnswers,
  orderBy: [(a) => OrderingTerm(expression: a.question)],
);

final documentsProvider = _rows<$CareerDocumentsTable, CareerDocument>(
  (db) => db.careerDocuments,
  orderBy: [
    (d) => OrderingTerm.desc(d.found),
    (d) => OrderingTerm(expression: d.name),
  ],
);

final questionsProvider = _rows<$CareerQuestionsTable, ProfileQuestion>(
  (db) => db.careerQuestions,
  orderBy: [(q) => OrderingTerm(expression: q.asked)],
);

final journalProvider = _rows<$CareerJournalTable, CheckIn>(
  (db) => db.careerJournal,
  orderBy: [(c) => OrderingTerm.desc(c.day)],
);

final storiesProvider = _rows<$CareerStoriesTable, Story>(
  (db) => db.careerStories,
  orderBy: [
    (s) => OrderingTerm(expression: s.confirmed),
    (s) => OrderingTerm.desc(s.added),
  ],
);

/// Where each story was used (A4).
final storyUsesProvider = _rows<$CareerStoryUsesTable, StoryUse>(
  (db) => db.careerStoryUses,
  orderBy: [(u) => OrderingTerm.desc(u.at)],
);

final handlesProvider = _rows<$ContactHandlesTable, ContactHandle>((db) => db.contactHandles);

/// Every conversation with its person and newest message, newest first.
final threadRowsProvider = FutureProvider<List<ThreadRow>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.threadRows();
});

/// A thread's messages and notes, oldest first.
final threadMessagesProvider = FutureProvider.family<List<ThreadMessage>, String>((ref, id) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.messagesIn(id);
});

/// People to get back to today or earlier: thread follow-ups and "keep in
/// touch" dates (see [ConversationBook.dueFollowUps]).
final dueFollowUpsProvider = FutureProvider<List<FollowUpDue>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.dueFollowUps(today());
});

/// Saved employers that left the sponsor register or went B-rated
/// (domain/licence_watch.dart), for Today.
/// The saved social adverts and searches (domain/social_advert.dart).
final socialLeadsProvider = FutureProvider<List<SocialLead>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.socialLeads();
});

final socialSearchesProvider = FutureProvider<List<SocialSearch>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.socialSearches();
});

final licenceNoticesProvider = FutureProvider<List<LicenceNotice>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.licenceNotices();
});

/// What the person has noted about each employer's stance on sponsoring a
/// switch, by reduced name (domain/employer_finder.dart).
final employerStancesProvider = FutureProvider<Map<String, EmployerStance>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.stancesByKey();
});

/// The employer finder's "Exclude areas" (null: never set).
final excludeAreasProvider = FutureProvider<List<String>?>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.excludeAreas();
});

/// postcodes.io through the polite fetcher, cached in the database.
final postcodesProvider = Provider<Postcodes>((ref) {
  final s = ref.watch(sessionProvider);
  return Postcodes(s.db, PoliteFetcher(s.db, ref.watch(httpClientProvider)));
});

/// The care worker switch plans (domain/switch_path.dart).
final switchPathsProvider = FutureProvider<List<SwitchPath>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.switchPaths();
});

/// The switch plans worked out for today, with the person's UK right to
/// work.
final switchPlansProvider = FutureProvider<List<SwitchPlan>>((ref) async {
  final paths = await ref.watch(switchPathsProvider.future);
  if (paths.isEmpty) return const [];
  final rules = await ref.watch(sponsorRulesProvider.future);
  final profile = await ref.watch(profileProvider.future);
  final now = today();
  final ends = ukRightEnds(profile.rights, today: now);
  return [for (final p in paths) planSwitch(p, rules, today: now, rightEnds: ends)];
});

/// A thread another page asked the Conversations page to open, such as a
/// reply waiting on Today. The Conversations page opens it and clears it.
class OpenThread extends Notifier<String?> {
  @override
  String? build() => null;
  void open(String id) => state = id;
  void clear() => state = null;
}

final openThreadProvider = NotifierProvider<OpenThread, String?>(OpenThread.new);

/// What the user has sent by hand on LinkedIn lately (see [Pace]); while a
/// helper app sends for the user and its status.json is fresh, the
/// helper's own budget instead.
final paceProvider = FutureProvider<Pace>((ref) async {
  ref.watch(revisionProvider);
  final li = ref.watch(helperStatusProvider).value?.usable('linkedin', DateTime.now());
  if (li != null) return Pace.helper(messages: li.messages, invites: li.invites);
  return ref.watch(sessionProvider).book.pace(DateTime.now());
});

/// Contact records that look like the same person.
final mergeSuggestionsProvider = FutureProvider<List<MergeSuggestion>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.mergeSuggestions();
});

/// First-degree connections at the employers the user is aiming for.
final knownAtTargetsProvider = FutureProvider<List<KnownAt>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.knownAtTargets();
});

/// The employers the user watches, by name.
final watchedEmployersProvider = FutureProvider<List<WatchedEmployer>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.watchedEmployers();
});

final siteWatchRulesProvider = FutureProvider<List<SiteWatchRule>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.siteWatchRules();
});

/// The job-feed keys, the device-only ones (USAJOBS, Jooble) included.
final feedKeysProvider = FutureProvider<FeedKeys>((ref) async {
  ref.watch(revisionProvider);
  final s = ref.watch(sessionProvider);
  return (await s.book.feedKeys()).withSecrets(s.keys.store);
});

final targetEmployersProvider = FutureProvider<List<String>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.targetEmployers();
});

/// IMAP and SMTP over the network; tests put a fake in its place.
final mailTransportProvider = Provider<MailTransport>((ref) => const EnoughMailTransport());

/// Connected mail accounts: settings on this device, passwords in its
/// keychain.
final mailServiceProvider = Provider<MailService>((ref) {
  final s = ref.watch(sessionProvider);
  return MailService(s.book, s.keys.store, ref.watch(mailTransportProvider));
});

final mailAccountsProvider = FutureProvider<List<ChannelAccount>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(mailServiceProvider).accounts();
});

/// Bluesky: search, posting and DMs with the user's app password.
final blueskyProvider = Provider<Bluesky>((ref) {
  final s = ref.watch(sessionProvider);
  return Bluesky(s.book, ref.watch(httpClientProvider), s.keys.store);
});

final blueskyAccountProvider = FutureProvider<BlueskyAccount?>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(blueskyProvider).account();
});

/// The channels Udyoga can send on by itself, once the user connects an
/// account (e-mail, Bluesky DMs). Empty until then: every message is sent
/// by the user and logged. LinkedIn never has one.
final channelSendersProvider = Provider<List<ChannelSender>>((ref) {
  final service = ref.watch(mailServiceProvider);
  final bluesky = ref.watch(blueskyAccountProvider).value;
  return [
    for (final a in ref.watch(mailAccountsProvider).value ?? const <ChannelAccount>[])
      EmailSender(service, a),
    if (bluesky != null && bluesky.dms) BlueskySender(ref.watch(blueskyProvider), bluesky),
  ];
});

class MailSyncState {
  const MailSyncState({this.running = false, this.status = ''});
  final bool running;
  final String status;
}

/// Checks the connected mail accounts and Bluesky DMs: at start and with
/// the hourly refresh when the last check is over 15 minutes old, or now
/// when the user asks.
class MailSyncController extends Notifier<MailSyncState> {
  @override
  MailSyncState build() => const MailSyncState();

  Future<MailSyncReport?> run({bool force = false}) async {
    if (state.running) return null;
    state = const MailSyncState(running: true, status: 'Checking messages…');
    try {
      final mail = await ref.read(mailServiceProvider).syncDue(force: force);
      // Bluesky DMs ride along; a Bluesky problem does not hide the mail.
      var dms = (added: 0, alerts: const <MailAlert>[]);
      String? bskyProblem;
      try {
        dms = await ref.read(blueskyProvider).syncDue(force: force);
      } catch (e) {
        bskyProblem = 'Bluesky: ${describeError(e)}';
      }
      final report = (
        added: mail.added + dms.added,
        alerts: [...mail.alerts, ...dms.alerts],
        failed: [...mail.failed, ?bskyProblem],
        matched: mail.matched,
      );
      state = MailSyncState(
        status: [
          if (report.added == 0)
            'No new messages from your contacts.'
          else
            '${report.added} new message${report.added == 1 ? '' : 's'}.',
          ...report.matched,
          ...report.failed,
        ].join('\n'),
      );
      ref.read(revisionProvider.notifier).bump();
      await ref.read(mailNotifierProvider).show(report.alerts).catchError((_) {});
      return report;
    } catch (e) {
      state = MailSyncState(status: describeError(e));
      ref.read(revisionProvider.notifier).bump();
      rethrow;
    }
  }
}

final mailSyncProvider = NotifierProvider<MailSyncController, MailSyncState>(MailSyncController.new);

/// The folders this device reads documents from.
final documentFoldersProvider = FutureProvider<List<String>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.documentFolders();
});

/// The daily readiness snapshots, for the trend on the Coach page.
final readinessHistoryProvider = FutureProvider<ReadinessHistory>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.readinessHistory(today: today());
});

/// Saves today's readiness snapshot if it is not saved yet (from the
/// hourly tick, so at most once a day); errors are dropped, as the next
/// tick tries again.
Future<void> snapshotReadiness(Ref ref) async {
  try {
    if (await ref.read(sessionProvider).book.snapshotReadiness(today())) {
      ref.read(syncProvider.notifier).soon();
    }
  } on Object {
    // Tried again on the next tick.
  }
}

/// The check-in time on this device and whether it reminds.
final checkInSettingsProvider = FutureProvider<({String time, bool remind})>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.checkInSettings();
});

/// The companion with the user's adviser (or none: it still finds documents
/// and asks the built-in check-in questions).
Future<Companion> companionOf(WidgetRef ref) async =>
    Companion(ref.read(sessionProvider).book, advisor: await ref.read(advisorProvider.future));

/// The saved role searches, oldest first. An old profile's search terms
/// are moved over to saved searches first (once, see
/// [SavedSearchBook.migrateSavedSearches]).
final savedSearchesProvider = FutureProvider<List<SavedSearch>>((ref) async {
  ref.watch(revisionProvider);
  final book = ref.watch(sessionProvider).book;
  await book.migrateSavedSearches();
  return book.savedSearches();
});

/// The saved role insights ("Approach this role"), newest first.
final roleInsightsProvider = FutureProvider<List<RoleInsight>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.roleInsights();
});

/// The person's own keys for the National Careers Service and Skills
/// England, from this device's keychain; empty when not set (both off).
final careerDataKeysProvider = FutureProvider<CareerDataKeys>((ref) {
  ref.watch(revisionProvider);
  return CareerDataKeys.read(ref.watch(sessionProvider).keys.store);
});

/// The preferences interview's answers (lib/domain/preferences.dart).
final prefAnswersProvider = FutureProvider<Map<String, PrefAnswer>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.prefAnswers();
});

/// Whether the AI may add follow-up preference questions.
final prefAiProvider = FutureProvider<bool>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.prefAi();
});

final profileProvider = FutureProvider<CandidateProfile>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.profile();
});

/// The newest report of [kind] ('assessment', 'career_map'), or null.
final latestReportProvider = FutureProvider.family<Report?, String>((ref, kind) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.latestReport(kind);
});

/// Every kept career map, newest first (lib/domain/career_maps.dart).
final careerMapsProvider = FutureProvider<List<Report>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.careerMaps();
});

/// The latest research on an employer, by name.
final employerBriefProvider = FutureProvider.family<EmployerBrief?, String>((ref, employer) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.employerBrief(employer);
});

/// The candidate's current pay and rent.
final payBaselineProvider = FutureProvider<PayBaseline>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.payBaseline();
});

/// The user's n8n lead workflow (not set until they connect one).
final n8nLinkProvider = FutureProvider<N8nLink>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.n8nLink();
});

/// The adviser with the user's model and its key, or null until a key is set.
final advisorProvider = FutureProvider<Advisor?>((ref) async {
  ref.watch(revisionProvider);
  return advisorFor(ref.watch(sessionProvider).book, ref.watch(httpClientProvider));
});

/// The adviser for [book]'s chosen model, or null without a key. Shared by
/// the app and the background refresh, which has no providers.
Future<Advisor?> advisorFor(CareerBook book, http.Client client) async {
  final keys = await book.aiKeys();
  final model = effectiveModel(await book.pref<String>(PrefKeys.aiModel, ''), keys);
  if (model == null) return null;
  final provider = AiProvider.of(model);
  final key = keys[provider]!;
  void onUsage(AiUsage u) => book.addSpend(u, month: today().substring(0, 7)).ignore();
  return Advisor(switch (provider) {
    AiProvider.claudeCode => ClaudeCode(grant: (await book.grant(provider))!, model: model),
    AiProvider.codex => Codex(grant: (await book.grant(provider))!, model: model),
    AiProvider.claude => Claude(apiKey: key, model: model, client: client, onUsage: onUsage),
    AiProvider.gemini => Gemini(apiKey: key, model: model, client: client, onUsage: onUsage),
  }, today: today());
}

/// The adviser, or an error telling the user to add a key.
Future<Advisor> requireAdvisor(WidgetRef ref) async {
  final advisor = await ref.read(advisorProvider.future);
  if (advisor == null) throw AiException(needsAiKey);
  return advisor;
}

class RefreshState {
  const RefreshState({this.running = false, this.status = '', this.last});
  final bool running;
  final String status;
  final RefreshReport? last;
}

/// The routine refresh (see Refresher), run at start-up, every few hours
/// while the app is open, and from the Jobs page.
class RefreshController extends Notifier<RefreshState> {
  @override
  RefreshState build() => const RefreshState();

  /// [plans] runs just those search plans now ("Search now"); [watch] runs
  /// the employer and site watches now (the case study's checks).
  Future<RefreshReport?> run({
    bool force = false,
    bool ai = false,
    Set<String>? plans,
    bool watch = false,
  }) async {
    if (state.running) return null;
    state = RefreshState(running: true, status: 'Starting…', last: state.last);
    // The background refresh may be running in another process.
    final lock = await ref.read(refreshLockProvider.future);
    if (lock != null && !await lock.acquire('app')) {
      state = RefreshState(
        status: 'A background refresh is running; the jobs it finds appear when it ends.',
        last: state.last,
      );
      return null;
    }
    try {
      final s = ref.read(sessionProvider);
      final client = ref.read(httpClientProvider);
      final report =
          await Refresher(
            s.book,
            client,
            advisor: await ref.read(advisorProvider.future),
            sponsors: await ref.read(sponsorStoreProvider.future),
            cqc: Platform.isAndroid ? null : await ref.read(cqcStoreProvider.future),
            secrets: s.keys.store,
            watch: EmployerWatch(s.book, client),
            siteWatch: SiteWatch(s.db, client),
            recipes: () => recipeFetchFor(s.db, client),
            routes: RouteRefresh(client, s.db),
            goneProbe: politeGoneProbe(PoliteFetcher(s.db, client)),
          ).run(
            today: today(),
            force: force,
            watchNow: watch,
            ai: ai,
            onlyPlans: plans,
            onProgress: (m) {
              lock?.renew().ignore();
              state = RefreshState(running: true, status: m, last: state.last);
            },
          );
      state = RefreshState(last: report);
      ref.read(revisionProvider.notifier).bump();
      // New matches on an immediate plan are announced at once.
      final urgent = HeadlessRefresh.urgentLines(report);
      final notify = ref.read(jobAlertProvider);
      if (urgent.isNotEmpty && notify != null) {
        await notify('Udyoga', 'New on your immediate plans: ${urgent.join('; ')}.').catchError((_) {});
      }
      return report;
    } catch (e) {
      state = RefreshState(status: describeError(e), last: state.last);
      rethrow;
    } finally {
      await lock?.release();
    }
  }
}

final refreshProvider = NotifierProvider<RefreshController, RefreshState>(RefreshController.new);

/// Shows a notification for new matches on immediate plans while the app
/// is open: the shade on Android, notify-send on Linux, a toast on Windows;
/// null in tests and where there is none.
final jobAlertProvider = Provider<Notify?>(
  (ref) => Platform.environment.containsKey('FLUTTER_TEST') ? null : platformNotify(),
);

/// The ids of the search plans picked on the Jobs page, kept on this
/// device. Empty means none is picked: the list shows every plan's jobs.
class PickedPlans extends Notifier<Set<String>> {
  var _changed = false;

  @override
  Set<String> build() {
    unawaited(_load());
    return const {};
  }

  Future<void> _load() async {
    final raw = await ref.read(sessionProvider).book.db.localSetting(LocalKeys.pickedPlans);
    if (_changed || raw == null) return;
    state = decodeList(raw).whereType<String>().toSet();
  }

  Future<void> set(Set<String> ids) async {
    _changed = true;
    state = Set.unmodifiable(ids);
    await ref.read(sessionProvider).book.db.setLocalSetting(LocalKeys.pickedPlans, jsonEncode([...ids]));
  }

  /// Picks plan [id], or unpicks it when picked.
  Future<void> toggle(String id) => set(state.contains(id) ? ({...state}..remove(id)) : {...state, id});
}

final pickedPlansProvider = NotifierProvider<PickedPlans, Set<String>>(PickedPlans.new);

/// The search plans in force (lib/domain/search_plans.dart).
final searchPlansProvider = FutureProvider<List<SearchPlan>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.searchPlans();
});

/// Each plan's last run, by plan id.
final planRunsProvider = FutureProvider<Map<String, PlanRun>>((ref) async {
  final book = ref.watch(sessionProvider).book;
  final plans = await ref.watch(searchPlansProvider.future);
  return {for (final p in plans) p.id: await book.planRun(p.id)};
});

/// True when a search plan is due on this device now (the app is open, so
/// the open-app floor applies).
Future<bool> anyPlanDue(CareerBook book, {DateTime? now}) async {
  final at = now ?? DateTime.now();
  for (final p in await book.searchPlans()) {
    if (p.isDefault) continue;
    if ((await book.planRun(p.id)).dueFor(p, at)) return true;
  }
  return false;
}

/// The lock shared with the background refresh, or null where there is no
/// app folder (tests).
final refreshLockProvider = FutureProvider<RefreshLock?>((ref) async {
  try {
    return RefreshLock.inFolder((await getApplicationSupportDirectory()).path);
  } on Object {
    return null;
  }
});

/// The UK sponsor register's store on this device, or null where there is
/// no app folder (tests).
final sponsorStoreProvider = FutureProvider<SponsorStore?>((ref) async {
  final s = ref.watch(sessionProvider);
  try {
    final dir = await getApplicationSupportDirectory();
    return SponsorStore(
      Directory('${dir.path}${Platform.pathSeparator}sponsors'),
      ref.watch(httpClientProvider),
      s.db,
    );
  } on Object {
    return null;
  }
});

/// The cached register (null before its first download). Re-read after a
/// refresh; the store keeps it in memory until the file changes.
/// CQC's care locations on this device (domain/cqc.dart), or null where
/// there is no app folder.
final cqcStoreProvider = FutureProvider<CqcStore?>((ref) async {
  final s = ref.watch(sessionProvider);
  try {
    final dir = await getApplicationSupportDirectory();
    final client = ref.watch(httpClientProvider);
    return CqcStore(s.db, PoliteFetcher(s.db, client), Directory('${dir.path}${Platform.pathSeparator}cqc'));
  } on Object {
    return null;
  }
});

/// The CQC table's state; refreshed with [revisionProvider].
final cqcStatusProvider = FutureProvider<CqcStatus?>((ref) async {
  ref.watch(revisionProvider);
  return (await ref.watch(cqcStoreProvider.future))?.status();
});

/// The person's Companies House client, or null without a key.
final companiesHouseProvider = FutureProvider<CompaniesHouse?>((ref) async {
  ref.watch(revisionProvider);
  final s = ref.watch(sessionProvider);
  return CompaniesHouse.from(s.keys.store, ref.watch(httpClientProvider), s.db);
});

/// The employer checks for one job: (employer, places, title).
final employerCheckProvider = FutureProvider.family<EmployerCheck, (String, String, String)>((ref, k) async {
  final (employer, places, title) = k;
  await ref.watch(sponsorRulesProvider.future);
  final register = await ref.watch(sponsorRegisterProvider.future);
  final cqc = await ref.watch(cqcStoreProvider.future);
  await ref.watch(cqcStatusProvider.future);
  final sponsor = register?.lookup(employer);
  final area = cqc == null
      ? <String>{}
      : await cqc.areaOf([places, if (sponsor != null) sponsor.town, if (sponsor != null) sponsor.county]);
  return checkEmployer(
    employer: employer,
    register: register,
    cqc: cqc,
    area: area,
    companiesHouse: await ref.watch(companiesHouseProvider.future),
    careJob: isCareJob(title, socMatches(title)),
  );
});

/// The shipped UK sponsorship rules, with the SOC coding index loaded
/// alongside so job titles can be coded.
final sponsorRulesProvider = FutureProvider<SponsorRules>((ref) async {
  await loadSocIndex();
  return loadSponsorRules();
});

final sponsorRegisterProvider = FutureProvider<SponsorRegister?>((ref) async {
  ref.watch(revisionProvider);
  final store = await ref.watch(sponsorStoreProvider.future);
  try {
    return await store?.load();
  } on Object {
    return null;
  }
});

/// Whether this device imports career items from a helper app (off by
/// default; kept on this device only).
final handoffEnabledProvider = FutureProvider<bool>(
  (ref) async => await ref.watch(sessionProvider).db.localSetting(LocalKeys.careerHandoff) == 'on',
);

/// The career hand-off folder a helper app writes to, or null where there
/// is none (phones).
final handoffFolderProvider = Provider<String?>((ref) => defaultHandoffFolder());

/// The helper app's status.json while the hand-off is on (read again every
/// half minute), or null.
final helperStatusProvider = FutureProvider<HelperStatus?>((ref) async {
  final dir = ref.watch(handoffFolderProvider);
  if (dir == null || !await ref.watch(handoffEnabledProvider.future)) return null;
  final t = Timer(const Duration(seconds: 30), ref.invalidateSelf);
  ref.onDispose(t.cancel);
  return readHelperStatus(dir);
});

/// Imports career items from the hand-off folder: on start, on the hourly
/// tick and, while switched on, soon after a helper drops a file (where the
/// system can watch folders). [state] is the last result for Settings.
class HandoffController extends Notifier<String> {
  bool _running = false;

  @override
  String build() {
    final dir = ref.watch(handoffFolderProvider);
    if (dir == null || !(ref.watch(handoffEnabledProvider).value ?? false)) return '';
    Timer? wait;
    final subs = <StreamSubscription<FileSystemEvent>>[];
    () async {
      // inbox/ for career items, status/ for the helper's answers to drafts.
      for (final sub in ['inbox', 'status']) {
        try {
          final d = Directory([dir, sub].join(Platform.pathSeparator));
          await d.create(recursive: true);
          if (!FileSystemEntity.isWatchSupported) continue;
          subs.add(
            d.watch().listen((_) {
              wait?.cancel();
              wait = Timer(const Duration(seconds: 1), () => run().catchError((_) => null).ignore());
            }, onError: (_) {}),
          );
        } on FileSystemException {
          // No watch; the timers still read the folder.
        }
      }
    }();
    // Answers to drafts also every minute, where folders cannot be watched.
    final tick = Timer.periodic(const Duration(minutes: 1), (_) => run().catchError((_) => null).ignore());
    ref.onDispose(() {
      wait?.cancel();
      tick.cancel();
      for (final s in subs) {
        s.cancel();
      }
    });
    return '';
  }

  Future<HandoffReport?> run() async {
    final dir = ref.read(handoffFolderProvider);
    if (_running || dir == null || !await ref.read(handoffEnabledProvider.future)) return null;
    _running = true;
    try {
      final book = ref.read(sessionProvider).book;
      final support = await getApplicationSupportDirectory();
      final evidence = [support.path, 'social-evidence'].join(Platform.pathSeparator);
      final r = await HandoffFolder(dir, evidence: evidence).run(book, today: today());
      final answers = await book.importHelperStatuses(dir) + await book.importHelperPostStatuses(dir);
      if (r.files > 0) state = 'Last import: $r.';
      if (r.imported > 0 || answers > 0) {
        ref.read(revisionProvider.notifier).bump();
        ref.read(syncProvider.notifier).soon();
      }
      return r;
    } catch (e) {
      state = 'Could not read the folder: ${describeError(e)}';
      rethrow;
    } finally {
      _running = false;
    }
  }
}

final handoffProvider = NotifierProvider<HandoffController, String>(HandoffController.new);

/// Whether this device's read at start sends new documents to the AI
/// ("Read new documents automatically" on the Coach page; off by default).
final readNewDocumentsProvider = FutureProvider<bool>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.readNewDocuments();
});

/// Reads the document folders quietly: a minute after start and on the
/// hourly tick, at most once a day, only when folders are set. It records
/// what it finds; only with "Read new documents automatically" on does it
/// send the AI the files new or changed since the last read, and nothing
/// when there are none. [state] is the last result, for the Coach page; a
/// failure ends up there too, never in a dialog.
class DocumentScanController extends Notifier<String> {
  bool _running = false;

  @override
  String build() => '';

  Future<ScanReport?> run() async {
    if (_running) return null;
    _running = true;
    try {
      final book = ref.read(sessionProvider).book;
      final day = today();
      final folders = await book.documentFolders();
      if (folders.isEmpty || await book.db.localSetting(LocalKeys.documentsScanned) == day) return null;
      // Marked first: a scan that fails is not tried again until tomorrow
      // (Read now on the Coach page always runs).
      await book.db.setLocalSetting(LocalKeys.documentsScanned, day);
      final companion = Companion(book, advisor: await ref.read(advisorProvider.future));
      final r = await companion.scan(folders, today: day, quiet: true);
      state = switch (r) {
        ScanReport(busy: true) => '',
        ScanReport(read: 0, waiting: final n) when n > 0 =>
          'Read on start: ${r.found} documents found. $n new file${n == 1 ? ' is' : 's are'} waiting for '
              'Read now.',
        _ => 'Read on start: ${r.summary}.',
      };
      if (r.added > 0 || r.read > 0 || r.profileFilled) {
        ref.read(revisionProvider.notifier).bump();
        ref.read(syncProvider.notifier).soon();
      }
      return r;
    } on Object catch (e) {
      state = 'Could not read your folders on start: ${describeError(e)}';
      return null;
    } finally {
      _running = false;
    }
  }

  /// Read now has read the folders: the result of the read at start is
  /// out of date.
  void readNow() => state = '';
}

final documentScanProvider = NotifierProvider<DocumentScanController, String>(DocumentScanController.new);

/// Runs the routine refresh, the mail check, the hand-off import, the
/// Sachiva work log read, the quiet document scan and the readiness
/// snapshot now and then hourly
/// while the app is open; each run does only what is due. The document
/// scan first runs a minute after start, so it does not slow the start.
/// Read once at start-up.
/// How often the open app looks for a search plan that is due.
const planTick = Duration(minutes: 5);

final refreshTickerProvider = Provider<void>((ref) {
  void scanDocuments() => ref.read(documentScanProvider.notifier).run().ignore();
  // Sachiva's work log: the picked file when it changed, or a newer synced
  // row; its stories go into the story bank (lib/domain/work_log.dart).
  var reading = false;
  Future<void> workLog() async {
    if (reading) return;
    reading = true;
    try {
      final r = await ref.read(sessionProvider).book.refreshWorkLog(today: today());
      if (r.file == WorkLogFileRead.read || r.stories.added + r.stories.updated + r.stories.gone > 0) {
        ref.read(revisionProvider.notifier).bump();
        ref.read(syncProvider.notifier).soon();
      }
    } on Object {
      // Coach shows the file's state; a bad read must not stop the rest.
    } finally {
      reading = false;
    }
  }

  // A to-do when an employer's stated wait for news has passed (plan L3).
  Future<void> waitReminders() async {
    try {
      if (await ref.read(sessionProvider).book.addWaitReminders(today: today()) > 0) {
        ref.read(revisionProvider.notifier).bump();
        ref.read(syncProvider.notifier).soon();
      }
    } on Object {
      // The next hourly tick tries again.
    }
  }

  void tick({bool start = false}) {
    ref.read(refreshProvider.notifier).run().catchError((_) => null).ignore();
    waitReminders().ignore();
    // The case study notes each hourly mail check while it runs.
    ref
        .read(mailSyncProvider.notifier)
        .run()
        .then(
          (r) => ref.read(caseCheckProvider.notifier).mailChecked(r),
          onError: (Object _) => ref.read(caseCheckProvider.notifier).mailChecked(null, failed: true),
        )
        .catchError((_) => null)
        .ignore();
    ref.read(handoffProvider.notifier).run().catchError((_) => null).ignore();
    workLog().ignore();
    if (!start) scanDocuments();
    snapshotReadiness(ref).ignore();
    // The problem reports file, when a folder is chosen: written on start
    // too, with reports another device sent.
    if (start) ref.read(sessionProvider).book.writeProblemReports().then((_) {}, onError: (_) {}).ignore();
  }

  tick(start: true);
  final firstScan = Timer(const Duration(seconds: 60), scanDocuments);
  ref.onDispose(firstScan.cancel);
  final timer = Timer.periodic(const Duration(hours: 1), (_) => tick());
  ref.onDispose(timer.cancel);
  // Search plans on a short clock: every few minutes, a refresh when a plan
  // is due (each plan's own timing decides; nothing else is fetched early).
  final plans = Timer.periodic(planTick, (_) async {
    // The case study's morning and evening checks, when it runs and one is
    // due (nothing when paused or ended).
    ref.read(caseCheckProvider.notifier).runIfDue().catchError((_) {}).ignore();
    try {
      if (await anyPlanDue(ref.read(sessionProvider).book)) {
        await ref.read(refreshProvider.notifier).run();
      }
    } on Object {
      // The hourly tick and the Jobs page show what went wrong.
    }
  });
  ref.onDispose(plans.cancel);

  // The career file from sync: after the screens reload (a sync that
  // brought changes, or a write), apply what arrived. Debounced, and a
  // no-op when nothing changed (by SHA-256), so its own reload ends it.
  Timer? wait;
  var running = false;
  Future<void> apply() async {
    if (running) return;
    running = true;
    try {
      final book = ref.read(sessionProvider).book;
      if (await applySyncedCareerFile(book, await book.documentFolders(), today: today())) {
        ref.read(revisionProvider.notifier).bump();
        ref.read(syncProvider.notifier).soon();
      }
    } on Object {
      // A broken file is reported by the routine refresh, which applies
      // the same file.
    } finally {
      running = false;
    }
    // A sync may have brought a newer work log from Sachiva, and problem
    // reports from another device for the reports file.
    await workLog();
    await ref.read(sessionProvider).book.writeProblemReports().then((_) {}, onError: (_) {});
  }

  ref.listen(revisionProvider, (_, _) {
    wait?.cancel();
    wait = Timer(const Duration(seconds: 2), apply);
  });
  ref.onDispose(() => wait?.cancel());
});

/// Sachiva's work log in use (lib/domain/work_log.dart), re-read after
/// every write and every sync that brings changes.
final workLogProvider = FutureProvider<WorkLogNow>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.currentWorkLog();
});
