// Every schema upgrade keeps every row (J10 whole-system check). For each
// older version from 1 on, a synthetic database is made: today's schema
// with the tables and columns added after that version taken away, three
// rows in every table, then opened with today's code. Row counts and every
// value in the old columns must be the same afterwards. No real database is
// read.
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';

/// Today's schema version.
const latest = 27;

/// What each version added, read from AppDatabase.migration's onUpgrade.
({Map<int, List<String>> tables, Map<int, Map<String, List<String>>> columns}) added(AppDatabase db) => (
  tables: {
    2: [db.jobChecks.actualTableName, db.jobArchive.actualTableName],
    3: [
      db.careerDocuments.actualTableName,
      db.careerQuestions.actualTableName,
      db.careerJournal.actualTableName,
      db.careerStories.actualTableName,
    ],
    4: [db.contactHandles.actualTableName, db.conversations.actualTableName, db.messages.actualTableName],
    5: [db.careerPosts.actualTableName],
    6: [db.bridgeStudyPlans.actualTableName, db.bridgeStudyProgress.actualTableName],
    8: [db.careerTracks.actualTableName],
    9: [db.careerRoleProfiles.actualTableName, db.careerProcesses.actualTableName],
    11: [db.careerFileDocs.actualTableName],
    12: [db.careerSavedSearches.actualTableName],
    13: [db.careerRoleInsights.actualTableName],
    14: [db.careerStoryUses.actualTableName],
    16: [db.cqcLocations.actualTableName],
    17: [db.careerSwitchPaths.actualTableName],
    18: [
      db.postcodePoints.actualTableName,
      db.careerEmployerStances.actualTableName,
      db.careerSocialLeads.actualTableName,
    ],
    20: [db.bridgeWorkLog.actualTableName],
    22: [db.careerActivity.actualTableName, db.careerProblemReports.actualTableName],
    23: [
      db.careerFormQuestions.actualTableName,
      db.careerFormAnswers.actualTableName,
      db.careerAnswerUses.actualTableName,
      db.careerEmployerNotes.actualTableName,
    ],
    24: [db.careerSections.actualTableName, db.careerSectionItems.actualTableName],
    25: [db.careerInterviewAnswers.actualTableName, db.careerEvidenceLines.actualTableName],
    26: [db.careerSkipReasons.actualTableName],
  },
  columns: {
    4: {
      db.careerContacts.actualTableName: [
        db.careerContacts.sourceUrl.name,
        db.careerContacts.sourceKind.name,
        db.careerContacts.foundOn.name,
        db.careerContacts.basis.name,
        db.careerContacts.basisNote.name,
        db.careerContacts.doNotContact.name,
        db.careerContacts.keepInTouchWeeks.name,
      ],
    },
    7: {
      db.jobListings.actualTableName: [db.jobListings.fitBy.name],
    },
    9: {
      db.careerPractice.actualTableName: [db.careerPractice.profileId.name, db.careerPractice.debrief.name],
      db.careerStories.actualTableName: [db.careerStories.criteria.name],
    },
    10: {
      db.careerPractice.actualTableName: [
        db.careerPractice.nervesBefore.name,
        db.careerPractice.nervesAfter.name,
      ],
    },
    14: {
      db.careerStories.actualTableName: [db.careerStories.tags.name, db.careerStories.happened.name],
    },
    15: {
      db.conversations.actualTableName: [db.conversations.scam.name, db.conversations.reasons.name],
    },
    18: {
      db.cqcLocations.actualTableName: [
        db.cqcLocations.website.name,
        db.cqcLocations.phone.name,
        db.cqcLocations.latitude.name,
        db.cqcLocations.longitude.name,
      ],
      db.careerSavedSearches.actualTableName: [db.careerSavedSearches.newEntrant.name],
    },
    19: {
      db.postcodePoints.actualTableName: [
        db.postcodePoints.districtCode.name,
        db.postcodePoints.censusArea.name,
      ],
    },
    20: {
      db.careerStories.actualTableName: [db.careerStories.imported.name],
    },
    21: {
      db.jobListings.actualTableName: [
        db.jobListings.plans.name,
        db.jobListings.expired.name,
        db.jobListings.expiredWhy.name,
        db.jobListings.viewed.name,
        db.jobListings.restored.name,
      ],
    },
    27: {
      db.careerActivity.actualTableName: [db.careerActivity.linkedId.name],
    },
  },
);

Future<List<String>> _tables(AppDatabase db) async => [
  for (final r
      in await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")
          .get())
    r.read<String>('name'),
];

Future<List<String>> _cols(AppDatabase db, String table) async => [
  for (final r in await db.customSelect('PRAGMA table_info("$table")').get()) r.read<String>('name'),
];

/// Three rows in every table, each value made from table, column and row.
Future<void> _fill(AppDatabase db) async {
  for (final t in await _tables(db)) {
    final sql =
        (await db
                .customSelect("SELECT sql FROM sqlite_master WHERE name = ?", variables: [Variable(t)])
                .getSingle())
            .read<String>('sql');
    final info = await db.customSelect('PRAGMA table_info("$t")').get();
    for (var i = 1; i <= 3; i++) {
      final names = <String>[], values = <Variable>[];
      for (final c in info) {
        final name = c.read<String>('name'), type = c.read<String>('type').toUpperCase();
        names.add('"$name"');
        if (RegExp('"$name" IN \\(0, 1\\)').hasMatch(sql)) {
          values.add(Variable<int>(i % 2));
        } else if (type.contains('INT')) {
          values.add(Variable<int>(i * 7));
        } else if (type.contains('REAL')) {
          values.add(Variable<double>(i + 0.5));
        } else if (type.contains('BLOB')) {
          values.add(Variable<Uint8List>(Uint8List.fromList([i, 9])));
        } else {
          values.add(Variable<String>('$t.$name.$i'));
        }
      }
      await db.customInsert(
        'INSERT INTO "$t" (${names.join(', ')}) VALUES (${List.filled(names.length, '?').join(', ')})',
        variables: values,
      );
    }
  }
}

/// Every row of every table, old columns only, in rowid order.
Future<Map<String, List<String>>> _snapshot(AppDatabase db, Map<String, List<String>> columns) async => {
  for (final e in columns.entries)
    e.key: [
      for (final r
          in await db
              .customSelect('SELECT ${e.value.map((c) => '"$c"').join(', ')} FROM "${e.key}" ORDER BY rowid')
              .get())
        e.value.map((c) => '${r.data[c]}').join('|'),
    ],
};

void main() {
  // A fresh in-memory database is opened beside the upgraded one to compare schemas.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('udyoga-upgrade-'));
  tearDown(() => dir.delete(recursive: true));

  test('today\'s schema is version $latest', () {
    final db = AppDatabase(NativeDatabase.memory());
    expect(db.schemaVersion, latest);
    addTearDown(db.close);
  });

  for (var from = 1; from < latest; from++) {
    test('version $from upgrades to $latest and keeps every row', () async {
      final file = File('${dir.path}/v$from.db');
      var db = AppDatabase(NativeDatabase(file));
      await db.customSelect('SELECT 1').get();
      final a = added(db);
      // Back to version [from]: drop indexes, later tables and later columns.
      final indexes = [
        for (final r
            in await db
                .customSelect("SELECT sql FROM sqlite_master WHERE type = 'index' AND sql IS NOT NULL")
                .get())
          r.read<String>('sql'),
      ];
      for (final r
          in await db
              .customSelect("SELECT name FROM sqlite_master WHERE type = 'index' AND sql IS NOT NULL")
              .get()) {
        await db.customStatement('DROP INDEX "${r.read<String>('name')}"');
      }
      for (var v = latest; v > from; v--) {
        for (final t in a.tables[v] ?? const <String>[]) {
          await db.customStatement('DROP TABLE "$t"');
        }
        for (final e in (a.columns[v] ?? const <String, List<String>>{}).entries) {
          if (!(await _tables(db)).contains(e.key)) continue;
          for (final c in e.value) {
            await db.customStatement('ALTER TABLE "${e.key}" DROP COLUMN "$c"');
          }
        }
      }
      for (final sql in indexes) {
        try {
          await db.customStatement(sql);
        } on Object {
          // Its table or column came later.
        }
      }
      await _fill(db);
      final columns = {for (final t in await _tables(db)) t: await _cols(db, t)};
      final before = await _snapshot(db, columns);
      await db.customStatement('PRAGMA user_version = $from');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      await db.customSelect('SELECT 1').get();
      expect((await db.customSelect('PRAGMA user_version').getSingle()).data.values.single, latest);
      final after = await _snapshot(db, columns);
      for (final t in columns.keys) {
        expect(after[t]!.length, 3, reason: '$t row count');
        expect(after[t], before[t], reason: '$t values');
      }
      // Today's tables and columns are all there.
      final fresh = AppDatabase(NativeDatabase.memory());
      await fresh.customSelect('SELECT 1').get();
      for (final t in await _tables(fresh)) {
        expect((await _cols(db, t)).toSet(), (await _cols(fresh, t)).toSet(), reason: t);
      }
      await fresh.close();
      // ignore: avoid_print
      print('v$from -> $latest: ${columns.length} tables, ${columns.length * 3} rows kept');
      await db.close();
    });
  }

  test('a database from version 21 gains an empty activity log and report queue, synced', () async {
    final file = File('${dir.path}/activity.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    await db.customStatement('DROP TABLE career_activity');
    await db.customStatement('DROP TABLE career_problem_reports');
    await db.customStatement(
      "INSERT INTO job_applications (id, title, updated) VALUES ('a1', 'Care Assistant', '2026-12-01')",
    );
    await db.customStatement('PRAGMA user_version = 21');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await db.select(db.jobApplications).getSingle()).title, 'Care Assistant');
    expect(await db.select(db.careerActivity).get(), isEmpty);
    expect(await db.select(db.careerProblemReports).get(), isEmpty);
    expect(db.syncedTables, containsAll(['career_activity', 'career_problem_reports']));
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'career_activity_application'",
        )
        .get();
    expect(indexes, hasLength(1));
    await db.close();
  });

  test('a database from version 22 gains an empty question inventory and employer brief, synced', () async {
    final file = File('${dir.path}/inventory.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    for (final t in [
      'career_form_questions',
      'career_form_answers',
      'career_answer_uses',
      'career_employer_notes',
    ]) {
      await db.customStatement('DROP TABLE $t');
    }
    await db.customStatement(
      "INSERT INTO job_applications (id, title, updated) VALUES ('a1', 'Ward Clerk', '2026-12-01')",
    );
    await db.customStatement('PRAGMA user_version = 22');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await db.select(db.jobApplications).getSingle()).title, 'Ward Clerk');
    expect(await db.select(db.careerFormQuestions).get(), isEmpty);
    expect(await db.select(db.careerFormAnswers).get(), isEmpty);
    expect(await db.select(db.careerAnswerUses).get(), isEmpty);
    expect(await db.select(db.careerEmployerNotes).get(), isEmpty);
    expect(
      db.syncedTables,
      containsAll([
        'career_form_questions',
        'career_form_answers',
        'career_answer_uses',
        'career_employer_notes',
      ]),
    );
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'career_%' AND sql IS NOT NULL",
        )
        .get();
    expect(
      indexes.map((r) => r.data['name']),
      containsAll([
        'career_form_questions_group',
        'career_form_answers_group',
        'career_answer_uses_answer',
        'career_employer_notes_employer',
      ]),
    );
    await db.close();
  });

  test('a database from version 23 gains empty custom sections, synced', () async {
    final file = File('${dir.path}/sections.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    for (final t in ['career_sections', 'career_section_items']) {
      await db.customStatement('DROP TABLE $t');
    }
    await db.customStatement(
      "INSERT INTO job_applications (id, title, updated) VALUES ('a1', 'Ward Clerk', '2026-12-01')",
    );
    await db.customStatement('PRAGMA user_version = 23');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await db.select(db.jobApplications).getSingle()).title, 'Ward Clerk');
    expect(await db.select(db.careerSections).get(), isEmpty);
    expect(await db.select(db.careerSectionItems).get(), isEmpty);
    expect(db.syncedTables, containsAll(['career_sections', 'career_section_items']));
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'career_section%' AND sql IS NOT NULL",
        )
        .get();
    expect(
      indexes.map((r) => r.data['name']),
      containsAll(['career_sections_application', 'career_section_items_section']),
    );
    await db.close();
  });

  test('a database from version 24 gains an empty profile interview, synced', () async {
    final file = File('${dir.path}/interview.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    for (final t in ['career_interview_answers', 'career_evidence_lines']) {
      await db.customStatement('DROP TABLE $t');
    }
    await db.customStatement(
      "INSERT INTO career_questions (id, topic, question, asked) VALUES ('q1', 'Start date', 'When did you start?', '2026-12-01')",
    );
    await db.customStatement('PRAGMA user_version = 24');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    expect((await db.select(db.careerQuestions).getSingle()).question, 'When did you start?');
    expect(await db.select(db.careerInterviewAnswers).get(), isEmpty);
    expect(await db.select(db.careerEvidenceLines).get(), isEmpty);
    expect(db.syncedTables, containsAll(['career_interview_answers', 'career_evidence_lines']));
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name IN "
          "('career_interview_answers_question', 'career_evidence_lines_answer')",
        )
        .get();
    expect(indexes.length, 2);
    await db.close();
  });

  test('a database from version 25 gains empty reasons for not applying, synced', () async {
    final file = File('${dir.path}/skips.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    await db.customStatement('DROP TABLE career_skip_reasons');
    await db.customStatement(
      "INSERT INTO job_listings (id, title, found, status) VALUES ('j1', 'Ward Clerk', '2026-12-01', 'dismissed')",
    );
    await db.customStatement('PRAGMA user_version = 25');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    final job = await db.select(db.jobListings).getSingle();
    expect((job.title, job.status), ('Ward Clerk', 'dismissed'));
    expect(await db.select(db.careerSkipReasons).get(), isEmpty);
    expect(db.syncedTables, contains('career_skip_reasons'));
    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'career_skip_reasons_job'",
        )
        .get();
    expect(indexes, hasLength(1));
    await db.close();
  });

  test('a database from version 26 keeps its journal and gains step links', () async {
    final file = File('${dir.path}/links.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    await db.customStatement('ALTER TABLE career_activity DROP COLUMN linked_id');
    await db.customStatement(
      "INSERT INTO career_activity (id, at, kind, title) VALUES ('s1', '2026-12-01T09:00:00', 'submitSeen', 'Thank you')",
    );
    await db.customStatement('PRAGMA user_version = 26');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    final step = await db.select(db.careerActivity).getSingle();
    expect((step.title, step.kind, step.linkedId), ('Thank you', 'submitSeen', null));
    expect(db.syncedTables, contains('career_activity'));
    await db.close();
  });

  test('a story from before version 14 reads with no tags, no date and no uses', () async {
    final file = File('${dir.path}/stories.db');
    var db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    await db.customStatement('DROP TABLE career_story_uses');
    await db.customStatement('ALTER TABLE career_stories DROP COLUMN tags');
    await db.customStatement('ALTER TABLE career_stories DROP COLUMN happened');
    await db.customStatement(
      "INSERT INTO career_stories (id, title, action, added) VALUES ('s1', 'Diary clash', 'I rang them.', '2025-06-01')",
    );
    await db.customStatement('PRAGMA user_version = 13');
    await db.close();

    db = AppDatabase(NativeDatabase(file));
    final story = await db.select(db.careerStories).getSingle();
    expect((story.title, story.tags, story.happened), ('Diary clash', '[]', null));
    expect(await db.select(db.careerStoryUses).get(), isEmpty);
    await db.close();
  });
}
