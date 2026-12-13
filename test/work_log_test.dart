// Sachiva's work log in Udyoga (activity-log plan L7): the file route and
// the synced row, the stories it brings into the story bank, CV lines from
// its totals and the daily check-in. The fixture is Sachiva's own
// docs/fixtures/work-log-v1.json, made from synthetic data; copy it again
// when Sachiva changes it.
import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/advisor.dart';
import 'package:udyoga/domain/ai.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/companion.dart';
import 'package:udyoga/domain/companion_book.dart';
import 'package:udyoga/domain/companion_service.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/work_log.dart';

import 'support.dart';

final fixture = File('test/fixtures/work-log-v1.json').readAsStringSync();

/// The fixture with [change] applied to its JSON.
String edited(void Function(Map<String, Object?> j) change) {
  final j = jsonDecode(fixture) as Map<String, Object?>;
  change(j);
  return jsonEncode(j);
}

Map<String, Object?> storyA(Map<String, Object?> j) => (j['stories']! as List).first as Map<String, Object?>;

/// Writes the synced row as Sachiva's sync would.
Future<void> syncRow(CareerBook book, String log, {String updated = '2026-11-30T09:00:00Z'}) => book.db
    .into(book.db.bridgeWorkLog)
    .insertOnConflictUpdate(
      BridgeWorkLogCompanion.insert(id: WorkLog.rowId, source: 'sachiva', log: log, updated: updated),
    );

/// Remembers what the check-in question request carried.
class _QuestionAi implements Ai {
  final sent = <String>[];

  @override
  String get model => 'test';

  @override
  Future<AiResult> ask({
    required String system,
    required List<Json> content,
    required Json schema,
    bool web = false,
    int searches = 8,
    String effort = 'high',
    int maxTokens = 32000,
    void Function(String status)? onProgress,
  }) async {
    sent.add(content.map((c) => str(c['text'])).join('\n'));
    return const AiResult({'question': 'Who did the slots help most?'});
  }
}

void main() {
  late CareerBook book;
  late Directory dir;
  setUp(() async {
    book = CareerBook(await Store.open(memoryDatabase()));
    dir = await Directory.systemTemp.createTemp('udyoga-worklog-');
  });
  tearDown(() async {
    await book.db.close();
    await dir.delete(recursive: true);
  });

  Future<File> writeFile(String text) async {
    final f = File('${dir.path}/${WorkLog.fileName}');
    await f.writeAsString(text);
    return f;
  }

  group('file route', () {
    test('reads the picked file once, then only when its bytes change', () async {
      expect(await book.readWorkLogFile(), WorkLogFileRead.none);
      final f = await writeFile(fixture);
      await book.setWorkLogPath(f.path);
      expect(await book.readWorkLogFile(), WorkLogFileRead.read);
      expect(await book.readWorkLogFile(), WorkLogFileRead.unchanged);
      final now = await book.currentWorkLog();
      expect(now.origin, WorkLogOrigin.file);
      expect(now.log.asOf, '2026-11-30');
      expect(now.log.entries, hasLength(12));

      await f.writeAsString(edited((j) => j['asOf'] = '2026-12-01'));
      expect(await book.readWorkLogFile(), WorkLogFileRead.read);
      expect((await book.currentWorkLog()).log.asOf, '2026-12-01');
    });

    test('a newer version or a damaged file keeps the last log it could read', () async {
      final f = await writeFile(fixture);
      await book.setWorkLogPath(f.path);
      await book.readWorkLogFile();

      await f.writeAsString(edited((j) => j['v'] = 2));
      expect(await book.readWorkLogFile(), WorkLogFileRead.newerVersion);
      expect(await book.readWorkLogFile(), WorkLogFileRead.unchanged);
      var now = await book.currentWorkLog();
      expect(now.log.asOf, '2026-11-30');
      expect(now.unreadVersion, 2);

      await f.writeAsString('{"half": ');
      expect(await book.readWorkLogFile(), WorkLogFileRead.unreadable);
      now = await book.currentWorkLog();
      expect(now.log.entries, hasLength(12));
      expect(now.unreadVersion, 0);

      await f.delete();
      expect(await book.readWorkLogFile(), WorkLogFileRead.missing);
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.file);
    });

    test('forgetting the file forgets what was read from it', () async {
      final f = await writeFile(fixture);
      await book.setWorkLogPath(f.path);
      await book.readWorkLogFile();
      await book.setWorkLogPath(null);
      expect(await book.workLogPath(), isNull);
      final now = await book.currentWorkLog();
      expect(now.origin, WorkLogOrigin.none);
      expect(now.log.isEmpty, isTrue);
    });
  });

  group('synced row', () {
    test('is used on its own; a newer version keeps the last row it could read, with its number', () async {
      await syncRow(book, fixture);
      var now = await book.currentWorkLog();
      expect(now.origin, WorkLogOrigin.sync);
      expect(now.updated, '2026-11-30T09:00:00Z');
      await syncRow(book, edited((j) => j['v'] = 3), updated: '2026-12-01T09:00:00Z');
      now = await book.currentWorkLog();
      expect(
        (now.origin, now.updated, now.log.entries.length),
        (WorkLogOrigin.sync, '2026-11-30T09:00:00Z', 12),
      );
      expect(now.unreadVersion, 3);
      // Stories are not marked removed while the new row cannot be read.
      expect((await book.refreshWorkLog(today: '2026-12-01')).stories.gone, 0);
      // Once a row reads again, it is used.
      await syncRow(book, edited((j) => j['asOf'] = '2026-12-02'), updated: '2026-12-02T09:00:00Z');
      now = await book.currentWorkLog();
      expect((now.log.asOf, now.unreadVersion), ('2026-12-02', 0));
    });

    test('a newer version as the first row ever seen reads as nothing, with its number', () async {
      await syncRow(book, edited((j) => j['v'] = 3));
      final now = await book.currentWorkLog();
      expect((now.origin, now.unreadVersion), (WorkLogOrigin.none, 3));
    });

    test('wins when newer; the file wins when it is newer; a tie goes to the row', () async {
      final f = await writeFile(fixture);
      await book.setWorkLogPath(f.path);
      await book.readWorkLogFile();
      final fileTime = (await f.lastModified()).toUtc();

      await syncRow(book, edited((j) => j['asOf'] = '2026-12-01'));
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.sync);

      await syncRow(book, edited((j) => j['asOf'] = '2026-11-29'));
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.file);

      // Same day: by when each was written.
      await syncRow(book, fixture, updated: fileTime.subtract(const Duration(hours: 1)).toIso8601String());
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.file);
      await syncRow(book, fixture, updated: fileTime.add(const Duration(hours: 1)).toIso8601String());
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.sync);
      await syncRow(book, fixture, updated: fileTime.toIso8601String());
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.sync);
    });

    test('a deleted row is not read', () async {
      await syncRow(book, fixture);
      await book.remove(book.db.bridgeWorkLog, WorkLog.rowId);
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.none);
    });
  });

  group('stories', () {
    test('arrive unconfirmed, with their competencies, STAR text and questions', () async {
      final r = await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-02');
      expect(r, (added: 1, updated: 0, kept: 0, gone: 0));
      final s = (await book.stories()).single;
      expect(s.id, 'sachiva.story-a');
      expect(s.source, sachivaSource);
      expect(s.sourceId, 'story-a');
      // Sachiva says confirmed; Udyoga asks again.
      expect(s.confirmed, isFalse);
      expect(s.title, 'Filled 12 of 16 cancellation slots, so no RTT breaches');
      expect(s.situation, 'There were 16 cancellation slots. The risk was RTT breaches.');
      expect(s.task, isEmpty);
      expect(s.action, startsWith('I filled 12 of 16 cancellation slots. I filled 14 of 16'));
      expect(s.result, contains('75% of the cancellation slots were filled (12 of 16).'));
      expect(CompanionBook.competenciesOf(s), ['prioritising', 'service', 'pressure']);
      expect(importedOf(s)!.questions, ['What were you asked to do, or what needed to happen?']);
      expect(importedOf(s)!.gone, isFalse);
    });

    test('count for readiness only once confirmed', () async {
      await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-02');
      expect(await book.storyCounts(), isEmpty);
      final s = (await book.stories()).single;
      await book.saveStory(s.copyWith(confirmed: true));
      final counts = await book.storyCounts();
      expect(counts['service'], (confirmed: 1, drafts: 0));
      expect(readiness(counts)['service'], 50);
    });

    test('importing the same log again changes nothing', () async {
      final log = WorkLog.parse(fixture);
      await book.importWorkLogStories(log, today: '2026-12-02');
      final before = (await book.stories()).single;
      expect(await book.importWorkLogStories(log, today: '2026-12-03'), (
        added: 0,
        updated: 0,
        kept: 0,
        gone: 0,
      ));
      expect((await book.stories()).single, before);
    });

    test(
      'a story still untouched follows Sachiva; an edited or confirmed one keeps the user\'s words',
      () async {
        await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-02');
        final newer = WorkLog.parse(
          edited((j) {
            storyA(j)['title'] = 'Cancellation slots in autumn';
            storyA(j)['questions'] = [];
          }),
        );
        expect((await book.importWorkLogStories(newer, today: '2026-12-03')).updated, 1);
        var s = (await book.stories()).single;
        expect(s.title, 'Cancellation slots in autumn');
        expect(importedOf(s)!.questions, isEmpty);

        // The user changes it but has not confirmed it yet.
        await book.saveStory(s.copyWith(action: 'I rang the waiting list each morning.'));
        final third = WorkLog.parse(edited((j) => storyA(j)['title'] = 'Third title'));
        expect((await book.importWorkLogStories(third, today: '2026-12-04')).kept, 1);
        s = (await book.stories()).single;
        expect(s.title, 'Cancellation slots in autumn');
        expect(s.action, 'I rang the waiting list each morning.');
        // The questions still follow Sachiva.
        expect(importedOf(s)!.questions, hasLength(1));

        // Confirmed as it came.
        final other = CareerBook(await Store.open(memoryDatabase()));
        addTearDown(other.db.close);
        await other.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-02');
        await other.saveStory((await other.stories()).single.copyWith(confirmed: true));
        expect((await other.importWorkLogStories(third, today: '2026-12-04')).kept, 1);
        expect(
          (await other.stories()).single.title,
          'Filled 12 of 16 cancellation slots, so no RTT breaches',
        );
      },
    );

    test('a story gone from Sachiva stays, marked; a removed one is not brought back', () async {
      await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-02');
      final without = WorkLog.parse(edited((j) => j['stories'] = []));
      expect((await book.importWorkLogStories(without, today: '2026-12-03')).gone, 1);
      var s = (await book.stories()).single;
      expect(importedOf(s)!.gone, isTrue);
      expect((await book.importWorkLogStories(without, today: '2026-12-04')).gone, 0);

      // Back in Sachiva: no longer marked.
      await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-05');
      s = (await book.stories()).single;
      expect(importedOf(s)!.gone, isFalse);

      await book.remove(book.db.careerStories, s.id);
      expect(await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-06'), (
        added: 0,
        updated: 0,
        kept: 0,
        gone: 0,
      ));
      expect(await book.stories(), isEmpty);
    });

    test('an unreadable log imports nothing and marks nothing gone', () async {
      await book.importWorkLogStories(WorkLog.parse(fixture), today: '2026-12-02');
      expect(await book.importWorkLogStories(WorkLog.parse(edited((j) => j['v'] = 2)), today: '2026-12-03'), (
        added: 0,
        updated: 0,
        kept: 0,
        gone: 0,
      ));
      expect(importedOf((await book.stories()).single)!.gone, isFalse);
    });
  });

  test('the fixture makes the same story by file and by sync', () async {
    final f = await writeFile(fixture);
    await book.setWorkLogPath(f.path);
    final r = await book.refreshWorkLog(today: '2026-12-02');
    expect(r.file, WorkLogFileRead.read);
    expect(r.now.origin, WorkLogOrigin.file);
    expect(r.stories.added, 1);
    expect((await book.refreshWorkLog(today: '2026-12-02')).file, WorkLogFileRead.unchanged);

    final other = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(other.db.close);
    await syncRow(other, fixture);
    final s = await other.refreshWorkLog(today: '2026-12-02');
    expect(s.now.origin, WorkLogOrigin.sync);
    expect(s.stories.added, 1);

    final a = (await book.stories()).single, b = (await other.stories()).single;
    expect(
      (a.id, a.title, a.situation, a.task, a.action, a.result, a.competencies, a.imported),
      (b.id, b.title, b.situation, b.task, b.action, b.result, b.competencies, b.imported),
    );
    // Every part of the message survived the file.
    expect(r.now.log.counts.length, s.now.log.counts.length);
    expect(r.now.log.achievements.length, s.now.log.achievements.length);
    expect(r.now.log.gap?.id, 'competency:accuracy');
  });

  group('CV lines', () {
    test('come from the year totals, newest year and biggest first', () {
      expect(cvBullets(WorkLog.parse(fixture)).map((b) => b.text), [
        'Filled 42 cancellation slots in 2026',
        'Chased 11 purchase orders in 2026',
        'Filled 2 slots in 2026',
        'Trained 1 colleague in 2026',
        'Filled 4 cancellation slots in 2024',
      ]);
    });

    test('leave out percentages, totals without a number and work with no unit or object', () {
      final log = WorkLog.parse(
        jsonEncode({
          'v': 1,
          'entries': [
            {
              'id': 'a',
              'day': '2026-03-01',
              'activity': 'procurement',
              'verb': 'order',
              'quantity': 1250,
              'unit': '£',
            },
            {
              'id': 'b',
              'day': '2026-03-02',
              'activity': 'reporting',
              'verb': 'run',
              'object': 'audits',
              'quantity': 3,
            },
          ],
          'counts': [
            {
              'period': 'month',
              'key': '2026-03',
              'activity': 'procurement',
              'unit': '£',
              'amount': 1250,
              'counted': 1,
            },
            {
              'period': 'year',
              'key': '2026',
              'activity': 'procurement',
              'unit': '£',
              'amount': 1250,
              'counted': 1,
            },
            {
              'period': 'year',
              'key': '2026',
              'activity': 'reporting',
              'unit': null,
              'amount': 3,
              'counted': 1,
            },
            {'period': 'year', 'key': '2026', 'activity': 'booking', 'unit': null, 'amount': 6, 'counted': 1},
            {
              'period': 'year',
              'key': '2026',
              'activity': 'waiting_list',
              'unit': '%',
              'amount': 90,
              'counted': 1,
            },
            {
              'period': 'year',
              'key': '2026',
              'activity': 'meetings',
              'unit': 'meetings',
              'amount': 0,
              'times': 4,
            },
          ],
        }),
      );
      expect(cvBullets(log).map((b) => b.text), ['Ordered £1,250 in 2026', 'Ran 3 audits in 2026']);
    });

    test('past tenses', () {
      expect(
        [
          'fill',
          'chase',
          'book',
          'train',
          'log',
          'plan',
          'copy',
          'audit',
          'set up',
          'lead',
          'rebook',
        ].map(pastTense),
        [
          'filled',
          'chased',
          'booked',
          'trained',
          'logged',
          'planned',
          'copied',
          'audited',
          'set up',
          'led',
          'rebooked',
        ],
      );
    });

    test('milestones keep the highest step and latest month per kind of work', () {
      final top = topAchievements(WorkLog.parse(fixture));
      expect(top.first.title, '10 purchase orders chased');
      expect(top.map((a) => a.title).toSet(), {
        '10 purchase orders chased',
        '50 cancellation slots filled',
        'Your best month for cancellation slots: October 2026',
        'October 2026 was above your usual range for cancellation slots',
      });
    });

    test('are added to the profile only when asked, once', () async {
      await book.saveProfile(sampleProfile);
      await book.refreshWorkLog(today: '2026-12-02');
      expect((await book.profile()).achievements, isEmpty);
      expect(await book.addAchievement('Filled 42 cancellation slots in 2026'), isTrue);
      expect(await book.addAchievement(' filled 42 cancellation slots in 2026 '), isFalse);
      final p = await book.profile();
      expect(p.achievements, ['Filled 42 cancellation slots in 2026']);
      // The rest of the profile is as it was.
      expect(p.name, sampleProfile.name);
      expect(p.experience.single.title, 'Staff Nurse');
    });
  });

  group('check-in', () {
    test('asks what an entry logged today leaves out, not what the day was', () async {
      await syncRow(book, fixture);
      final c = await Companion(book).today('2026-11-05', at: '18:30');
      expect(
        c.prompt,
        'You logged "Booked 6 and chased 2 POs" in Sachiva today. What difference did it make, and for whom?',
      );
    });

    test('when today\'s entries have their results, asks about a competency they do not show', () async {
      await syncRow(book, fixture);
      final c = await Companion(book).today('2026-10-03', at: '18:30');
      final shown = {'prioritising', 'service', 'pressure'};
      expect(checkInQuestions.values, contains(c.prompt));
      for (final id in shown) {
        expect(c.prompt, isNot(checkInQuestions[id]), reason: id);
      }
    });

    test('work that did not happen, or no log, keeps the usual question', () async {
      await syncRow(book, fixture);
      final c = await Companion(book).today('2026-11-02', at: '18:30');
      expect(checkInQuestions.values, contains(c.prompt));
      final bare = CareerBook(await Store.open(memoryDatabase()));
      addTearDown(bare.db.close);
      expect(
        checkInQuestions.values,
        contains((await Companion(bare).today('2026-11-05', at: '18:30')).prompt),
      );
    });

    test('tells the AI what was logged and not to ask about it again', () async {
      await syncRow(book, fixture);
      await book.saveProfile(sampleProfile);
      final ai = _QuestionAi();
      final c = await Companion(
        book,
        advisor: Advisor(ai, today: '2026-11-05'),
      ).today('2026-11-05', at: '18:30');
      expect(c.prompt, 'Who did the slots help most?');
      expect(ai.sent.single, contains('<logged_today>\nBooked 6 and chased 2 POs\n</logged_today>'));
      expect(ai.sent.single, contains('do not ask what they did at work today'));
    });

    test('the AI is not told about a day with nothing logged', () async {
      await syncRow(book, fixture);
      await book.saveProfile(sampleProfile);
      final ai = _QuestionAi();
      await Companion(book, advisor: Advisor(ai, today: '2026-11-20')).today('2026-11-20', at: '18:30');
      expect(ai.sent.single, isNot(contains('logged_today')));
    });
  });

  test('a story written by hand has no import note', () async {
    await book.save(
      book.db.careerStories,
      CareerStoriesCompanion.insert(
        id: 'x',
        title: 'Mine',
        added: '2026-12-02',
        action: const Value('Did it.'),
      ),
      'x',
    );
    expect(importedOf((await book.stories()).single), isNull);
  });
}
