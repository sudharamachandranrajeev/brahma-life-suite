import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart';

import 'tables.dart';

export 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    JobListings,
    JobApplications,
    JobEvents,
    JobChecks,
    JobArchive,
    CareerContacts,
    CareerResumes,
    CareerReports,
    CareerGrowth,
    CareerPractice,
    CareerAnswers,
    CareerDocuments,
    CareerQuestions,
    CareerJournal,
    CareerStories,
    CareerStoryUses,
    ContactHandles,
    Conversations,
    Messages,
    CareerPosts,
    CareerTracks,
    CareerRoleProfiles,
    CareerProcesses,
    BridgeStudyPlans,
    BridgeStudyProgress,
    BridgeWorkLog,
    CareerFileDocs,
    CareerSavedSearches,
    CareerRoleInsights,
    CqcLocations,
    CareerSwitchPaths,
    PostcodePoints,
    CareerEmployerStances,
    CareerSocialLeads,
    CareerActivity,
    CareerProblemReports,
    CareerFormQuestions,
    CareerFormAnswers,
    CareerAnswerUses,
    CareerEmployerNotes,
    CareerSections,
    CareerSectionItems,
    CareerInterviewAnswers,
    CareerEvidenceLines,
    CareerSkipReasons,
    Prefs,
    Outbox,
    SyncCursors,
    LocalSettings,
  ],
)
class AppDatabase extends _$AppDatabase with SyncedDatabase {
  AppDatabase(super.e);

  /// Opens Udyoga's encrypted database (see [openEncryptedDatabase]).
  AppDatabase.open(String key) : this(openEncryptedDatabase('udyoga', key));

  @override
  final syncedTables = const [
    'job_listings',
    'job_applications',
    'job_events',
    'job_checks',
    'job_archive',
    'career_contacts',
    'career_resumes',
    'career_reports',
    'career_growth',
    'career_practice',
    'career_answers',
    'career_documents',
    'career_questions',
    'career_journal',
    'career_stories',
    'career_story_uses',
    'career_handles',
    'career_conversations',
    'career_messages',
    'career_posts',
    'career_tracks',
    'career_role_profiles',
    'career_processes',
    'bridge_study_plans',
    'bridge_study_progress',
    'bridge_work_log',
    'career_file_docs',
    'career_saved_searches',
    'career_role_insights',
    'career_switch_paths',
    'career_employer_stances',
    'career_social_leads',
    'career_activity',
    'career_problem_reports',
    'career_form_questions',
    'career_form_answers',
    'career_answer_uses',
    'career_employer_notes',
    'career_sections',
    'career_section_items',
    'career_interview_answers',
    'career_evidence_lines',
    'career_skip_reasons',
    'prefs',
  ];

  @override
  int get schemaVersion => 27;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      for (final sql in _indexes) {
        await customStatement(sql);
      }
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(jobChecks);
        await m.createTable(jobArchive);
        for (final sql in _v2Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 3) {
        await m.createTable(careerDocuments);
        await m.createTable(careerQuestions);
        await m.createTable(careerJournal);
        await m.createTable(careerStories);
        for (final sql in _v3Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 4) {
        // Only the columns not there yet, so a half-finished upgrade can run
        // again.
        final have = await customSelect('PRAGMA table_info(career_contacts)')
            .map((r) => r.read<String>('name'))
            .get();
        for (final c in [
          careerContacts.sourceUrl,
          careerContacts.sourceKind,
          careerContacts.foundOn,
          careerContacts.basis,
          careerContacts.basisNote,
          careerContacts.doNotContact,
          careerContacts.keepInTouchWeeks,
        ]) {
          if (!have.contains(c.name)) await m.addColumn(careerContacts, c);
        }
        await m.createTable(contactHandles);
        await m.createTable(conversations);
        await m.createTable(messages);
        for (final sql in _v4Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 5) {
        await m.createTable(careerPosts);
        for (final sql in _v5Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 6) {
        // createTable is CREATE TABLE IF NOT EXISTS, so this can run again.
        await m.createTable(bridgeStudyPlans);
        await m.createTable(bridgeStudyProgress);
      }
      if (from < 7) {
        // Who set each job's fit, so a profile change redoes only the
        // offline scores. Only if not there yet, so it can run again.
        final have = await customSelect('PRAGMA table_info(job_listings)')
            .map((r) => r.read<String>('name'))
            .get();
        if (!have.contains(jobListings.fitBy.name)) await m.addColumn(jobListings, jobListings.fitBy);
        await customStatement("UPDATE job_listings SET fit_by = 'ai' WHERE assessment != ''");
      }
      if (from < 8) {
        // Route tracks (Explore). CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(careerTracks);
        for (final sql in _v8Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 9) {
        // Interview I3: role profiles, saved processes, the debrief and the
        // criteria a practice story evidenced. Only what is not there yet,
        // so it can run again.
        await m.createTable(careerRoleProfiles);
        await m.createTable(careerProcesses);
        Future<void> add(TableInfo t, String table, List<GeneratedColumn> cols) async {
          final have = await customSelect('PRAGMA table_info($table)')
              .map((r) => r.read<String>('name'))
              .get();
          for (final c in cols) {
            if (!have.contains(c.name)) await m.addColumn(t, c);
          }
        }

        await add(careerPractice, 'career_practice', [careerPractice.profileId, careerPractice.debrief]);
        await add(careerStories, 'career_stories', [careerStories.criteria]);
      }
      if (from < 10) {
        // Interview I4: nerves before and after a round. Only if missing.
        final have = await customSelect('PRAGMA table_info(career_practice)')
            .map((r) => r.read<String>('name'))
            .get();
        for (final c in [careerPractice.nervesBefore, careerPractice.nervesAfter]) {
          if (!have.contains(c.name)) await m.addColumn(careerPractice, c);
        }
      }
      if (from < 11) {
        // The synced career file. CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(careerFileDocs);
      }
      if (from < 12) {
        // Saved role searches. CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(careerSavedSearches);
      }
      if (from < 13) {
        // Role insights. CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(careerRoleInsights);
      }
      if (from < 14) {
        // Evidence tags (A4): framework tags and the date a story happened,
        // and where each story was used. Only what is missing, so it can
        // run again.
        final have = await customSelect('PRAGMA table_info(career_stories)')
            .map((r) => r.read<String>('name'))
            .get();
        for (final c in [careerStories.tags, careerStories.happened]) {
          if (!have.contains(c.name)) await m.addColumn(careerStories, c);
        }
        await m.createTable(careerStoryUses);
        await customStatement(_v14Index);
      }
      if (from < 15) {
        // Career items from a helper app: the scam check and the reasons a
        // thread was picked. Only if missing, so it can run again.
        final have = await customSelect('PRAGMA table_info(career_conversations)')
            .map((r) => r.read<String>('name'))
            .get();
        for (final c in [conversations.scam, conversations.reasons]) {
          if (!have.contains(c.name)) await m.addColumn(conversations, c);
        }
      }
      if (from < 16) {
        // CQC locations for the employer checks (device only, not synced).
        // CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(cqcLocations);
        for (final sql in _v16Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 17) {
        // Care worker switch plans (synced). CREATE TABLE IF NOT EXISTS, so
        // it can run again.
        await m.createTable(careerSwitchPaths);
      }
      if (from < 18) {
        // The employer finder and the social advert check: CQC contact and
        // position columns (the table fills them at the next CQC load),
        // looked-up postcodes (device only), employer stances and social
        // leads (synced), and the new-entrant switch on saved searches.
        // Only what is missing, so it can run again.
        Future<List<String>> have(String table) =>
            customSelect('PRAGMA table_info($table)').map((r) => r.read<String>('name')).get();
        final cqc = await have('cqc_locations');
        for (final c in [
          cqcLocations.website,
          cqcLocations.phone,
          cqcLocations.latitude,
          cqcLocations.longitude,
        ]) {
          if (!cqc.contains(c.name)) await m.addColumn(cqcLocations, c);
        }
        final saved = await have('career_saved_searches');
        if (!saved.contains(careerSavedSearches.newEntrant.name)) {
          await m.addColumn(careerSavedSearches, careerSavedSearches.newEntrant);
        }
        await m.createTable(postcodePoints);
        await m.createTable(careerEmployerStances);
        await m.createTable(careerSocialLeads);
        await customStatement(_v18Index);
      }
      if (from < 19) {
        // The area profile: each looked-up postcode's census small area and
        // local authority code (device only). Old rows keep null, so they
        // are asked again when the card needs them. Only what is missing.
        final have = await customSelect('PRAGMA table_info(postcode_points)')
            .map((r) => r.read<String>('name'))
            .get();
        for (final c in [postcodePoints.districtCode, postcodePoints.censusArea]) {
          if (!have.contains(c.name)) await m.addColumn(postcodePoints, c);
        }
      }
      if (from < 20) {
        // Sachiva's work log (read only) and what a story imported from it
        // looked like. Only what is not there yet, so it can run again.
        await m.createTable(bridgeWorkLog);
        final have = await customSelect('PRAGMA table_info(career_stories)')
            .map((r) => r.read<String>('name'))
            .get();
        if (!have.contains(careerStories.imported.name)) {
          await m.addColumn(careerStories, careerStories.imported);
        }
      }
      if (from < 21) {
        // Search plans and the expired-job archive: which plans found each
        // job, when and why its advert closed, the days it was opened and
        // when it was restored. Only what is missing, so it can run again.
        final have = await customSelect('PRAGMA table_info(job_listings)')
            .map((r) => r.read<String>('name'))
            .get();
        for (final c in [
          jobListings.plans,
          jobListings.expired,
          jobListings.expiredWhy,
          jobListings.viewed,
          jobListings.restored,
        ]) {
          if (!have.contains(c.name)) await m.addColumn(jobListings, c);
        }
      }
      if (from < 22) {
        // The activity log and the problem report queue (both synced).
        // CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(careerActivity);
        await m.createTable(careerProblemReports);
        await customStatement(_v22Index);
      }
      if (from < 23) {
        // Apply inside Udyoga: the question inventory (questions, answer
        // wordings and where each was used) and the employer brief and
        // research notes (all synced). CREATE TABLE IF NOT EXISTS, so it can
        // run again.
        await m.createTable(careerFormQuestions);
        await m.createTable(careerFormAnswers);
        await m.createTable(careerAnswerUses);
        await m.createTable(careerEmployerNotes);
        for (final sql in _v23Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 24) {
        // Custom sections and their items (both synced). CREATE TABLE IF
        // NOT EXISTS, so it can run again.
        await m.createTable(careerSections);
        await m.createTable(careerSectionItems);
        for (final sql in _v24Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 25) {
        // The profile interview: answers and evidence lines (both synced).
        // CREATE TABLE IF NOT EXISTS, so it can run again.
        await m.createTable(careerInterviewAnswers);
        await m.createTable(careerEvidenceLines);
        for (final sql in _v25Indexes) {
          await customStatement(sql);
        }
      }
      if (from < 26) {
        // Why the person did not apply (synced). CREATE TABLE IF NOT EXISTS,
        // so it can run again.
        await m.createTable(careerSkipReasons);
        await customStatement(_v26Index);
      }
      if (from < 27) {
        // A matched confirmation e-mail links to the confirmation page seen
        // for the same application. Only when missing, so it can run again
        // (a log made at version 22 already has it).
        final have = await customSelect('PRAGMA table_info(career_activity)')
            .map((r) => r.read<String>('name'))
            .get();
        if (!have.contains(careerActivity.linkedId.name)) {
          await m.addColumn(careerActivity, careerActivity.linkedId);
        }
      }
    },
    // The background refresh opens the same file from another process (or
    // isolate) while the app may be open: wait for the other's write to end
    // instead of failing with "database is locked".
    beforeOpen: (_) => customStatement('PRAGMA busy_timeout = 10000'),
  );

  static const _indexes = [
    'CREATE INDEX IF NOT EXISTS job_listings_source ON job_listings (source, source_id)',
    'CREATE INDEX IF NOT EXISTS job_events_application ON job_events (application_id)',
    'CREATE INDEX IF NOT EXISTS career_answers_session ON career_answers (session_id)',
    'CREATE INDEX IF NOT EXISTS career_reports_kind ON career_reports (kind, created)',
    ..._v2Indexes,
    ..._v3Indexes,
    ..._v4Indexes,
    ..._v5Indexes,
    ..._v8Indexes,
    _v14Index,
    ..._v16Indexes,
    _v18Index,
    _v22Index,
    ..._v23Indexes,
    ..._v24Indexes,
    ..._v25Indexes,
    _v26Index,
  ];

  /// Added in schema 26 (why the person did not apply).
  static const _v26Index =
      'CREATE INDEX IF NOT EXISTS career_skip_reasons_job ON career_skip_reasons (job_id)';

  /// Added in schema 25 (the profile interview).
  static const _v25Indexes = [
    'CREATE INDEX IF NOT EXISTS career_interview_answers_question ON career_interview_answers (question_id, subject)',
    'CREATE INDEX IF NOT EXISTS career_evidence_lines_answer ON career_evidence_lines (answer_id)',
  ];

  /// Added in schema 24 (custom sections).
  static const _v24Indexes = [
    'CREATE INDEX IF NOT EXISTS career_sections_application ON career_sections (application_id)',
    'CREATE INDEX IF NOT EXISTS career_section_items_section ON career_section_items (section_id, position)',
  ];

  /// Added in schema 23 (question inventory, employer notes).
  static const _v23Indexes = [
    'CREATE INDEX IF NOT EXISTS career_form_questions_group ON career_form_questions (group_id)',
    'CREATE INDEX IF NOT EXISTS career_form_answers_group ON career_form_answers (group_id)',
    'CREATE INDEX IF NOT EXISTS career_answer_uses_answer ON career_answer_uses (answer_id)',
    'CREATE INDEX IF NOT EXISTS career_employer_notes_employer ON career_employer_notes (employer_key, seen)',
  ];

  /// Added in schema 22 (the activity log).
  static const _v22Index =
      'CREATE INDEX IF NOT EXISTS career_activity_application ON career_activity (application_id, at)';

  /// Added in schema 18 (employer stances).
  static const _v18Index =
      'CREATE INDEX IF NOT EXISTS career_employer_stances_key ON career_employer_stances (employer_key)';

  /// Added in schema 16 (CQC locations).
  static const _v16Indexes = [
    'CREATE INDEX IF NOT EXISTS cqc_locations_provider_key ON cqc_locations (provider_key)',
    'CREATE INDEX IF NOT EXISTS cqc_locations_location_key ON cqc_locations (location_key)',
    'CREATE INDEX IF NOT EXISTS cqc_locations_provider ON cqc_locations (provider_id)',
  ];

  /// Added in schema 14 (story uses).
  static const _v14Index =
      'CREATE INDEX IF NOT EXISTS career_story_uses_story ON career_story_uses (story_id)';

  /// Added in schema 8 (route tracks).
  static const _v8Indexes = ['CREATE INDEX IF NOT EXISTS career_tracks_country ON career_tracks (country)'];

  /// Added in schema 2 (pre-employment checks and the archive).
  static const _v2Indexes = [
    'CREATE INDEX IF NOT EXISTS job_checks_application ON job_checks (application_id)',
    'CREATE INDEX IF NOT EXISTS job_archive_application ON job_archive (application_id)',
  ];

  /// Added in schema 3 (documents, profile questions, check-ins, stories).
  static const _v3Indexes = [
    'CREATE INDEX IF NOT EXISTS career_documents_hash ON career_documents (hash)',
    'CREATE INDEX IF NOT EXISTS career_journal_day ON career_journal (day)',
    'CREATE INDEX IF NOT EXISTS career_questions_status ON career_questions (status)',
  ];

  /// Added in schema 4 (conversations, handles and messages).
  static const _v4Indexes = [
    'CREATE INDEX IF NOT EXISTS career_handles_contact ON career_handles (contact_id)',
    'CREATE INDEX IF NOT EXISTS career_conversations_contact ON career_conversations (contact_id)',
    'CREATE INDEX IF NOT EXISTS career_conversations_last ON career_conversations (last_at)',
    'CREATE INDEX IF NOT EXISTS career_messages_conversation ON career_messages (conversation_id, sent_at)',
  ];

  /// Added in schema 5 (the post plan).
  static const _v5Indexes = ['CREATE INDEX IF NOT EXISTS career_posts_at ON career_posts (at)'];
}
