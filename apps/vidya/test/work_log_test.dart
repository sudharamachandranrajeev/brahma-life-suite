// Sachiva's work log in Vidya (activity-log plan L8): the file route and
// the synced row (newer wins), the hash skip, "From your work" suggestions
// (gaps to an existing course or a new one, frequent work to deeper
// topics), Add / Not now / Never, nothing changing by itself, and work-log
// entries as framework evidence (negated ones never). Synthetic data only:
// the fixture is Sachiva's own made-up example.

import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidya/db/database.dart';
import 'package:vidya/domain/book.dart';
import 'package:vidya/domain/curriculum.dart';
import 'package:vidya/domain/framework.dart';
import 'package:vidya/domain/readiness.dart';
import 'package:vidya/domain/work_log.dart';

import 'support.dart';

const today = '2026-12-02';

final fixture = File('test/fixtures/work-log-v1.json').readAsStringSync();
final catalogue = WorkTopicCatalogue.parse(File(WorkTopicCatalogue.asset).readAsStringSync());

/// A made-up entry.
Map<String, Object?> entry(
  String id,
  String day, {
  String activity = 'other',
  List<String> competencies = const [],
  List<String> ksf = const [],
  bool negated = false,
  String text = 'Did a made-up thing',
}) => {
  'id': id,
  'day': day,
  'text': text,
  'activity': activity,
  'verb': 'do',
  'object': '',
  'quantity': null,
  'ofTotal': null,
  'unit': null,
  'outcome': null,
  'polarity': 'neutral',
  'scope': null,
  'scopeLevel': null,
  'competencies': competencies,
  'ksf': ksf,
  'negated': negated,
  'sourceKind': null,
};

/// A made-up log message (v1).
String message({
  String asOf = '2026-11-30',
  List<Map<String, Object?>> entries = const [],
  List<Map<String, Object?>> counts = const [],
  Map<String, Object?>? gap,
}) => jsonEncode({
  'v': 1,
  'source': 'sachiva',
  'asOf': asOf,
  'window': {'from': '2024-12-01', 'to': asOf},
  'entries': entries,
  'counts': counts,
  'achievements': [],
  'gap': gap,
  'stories': [],
});

Map<String, Object?> yearCount(String activity, String? unit, num amount, {int counted = 3, int times = 0}) =>
    {
      'period': 'year',
      'key': '2026',
      'activity': activity,
      'unit': unit,
      'amount': amount,
      'counted': counted,
      'times': times,
    };

CourseIndex emptyIndex() => (courses: [], topics: [], criteria: [], frameworks: {});

void main() {
  test('the fixture parses: entries, counts, the gap, milestones', () {
    final log = WorkLog.parse(fixture);
    expect(log.readable, isTrue);
    expect(log.entries, hasLength(12));
    expect(log.gap!.id, 'competency:accuracy');
    expect(log.counts.where((c) => c.period == 'year'), hasLength(7));
    // Top milestones skip "first time" ones and keep the highest step.
    final top = topMilestones(log);
    expect(top.map((a) => a.kind), isNot(contains('firstActivity')));
    expect(top.where((a) => a.id.startsWith('amount:cancellation_slots')).single.threshold, 50);
  });

  group('the topic catalogue', () {
    test('covers every Sachiva activity type, competency id and KSF dimension', () {
      const activities = [
        'booking', 'cancellation_slots', 'waiting_list', 'chasing', 'procurement', 'reporting', //
        'patient_contact', 'information_governance', 'improvement', 'supporting_colleagues',
        'own_learning', 'complaints', 'meetings', 'health_safety', 'correspondence', 'other',
      ];
      const competencies = [
        'prioritising', 'accuracy', 'communication', 'teamwork', 'problem_solving', 'improvement', //
        'service', 'confidentiality', 'systems', 'supporting', 'pressure', 'values',
      ];
      const ksf = [
        'core1', 'core2', 'core3', 'core4', 'core5', 'core6', 'hwb1', 'hwb2', 'hwb3', 'hwb4', //
        'hwb5', 'hwb6', 'hwb7', 'hwb8', 'hwb9', 'hwb10', 'ef1', 'ef2', 'ef3', 'ik1', 'ik2', 'ik3',
        'g1', 'g2', 'g3', 'g4', 'g5', 'g6', 'g7', 'g8',
      ];
      expect(catalogue.activities.keys.toSet(), activities.toSet());
      for (final a in activities.where((a) => a != 'other')) {
        expect(catalogue.activity(a)!.topics, isNotEmpty, reason: a);
        expect(catalogue.activity(a)!.did, isNotEmpty, reason: a);
      }
      expect(catalogue.competencies.keys.toSet(), competencies.toSet());
      expect(catalogue.ksf.keys.toSet(), ksf.toSet());
      for (final c in [
        ...competencies.map((c) => catalogue.tag('competency', c)),
        ...ksf.map((k) => catalogue.tag('ksf', k)),
      ]) {
        expect(c!.topics, isNotEmpty);
      }
      expect(
        catalogue.activity('procurement')!.topics.first.title,
        'Purchase order lifecycle and invoice matching',
      );
      expect(catalogue.activity('waiting_list')!.topics.first.title, 'RTT rules and validation');
    });

    test('a damaged catalogue reads as empty, never throws', () {
      for (final t in ['', 'nope', '[]', '{"activities": 3}', '{"activities": {"x": {"topics": [1, {}]}}}']) {
        final c = WorkTopicCatalogue.parse(t);
        expect(c.newCourse, 'From my work');
        expect(c.activity('x')?.topics ?? const [], isEmpty);
      }
    });
  });

  group('suggestions (pure)', () {
    test('the fixture: the accuracy gap goes to a new course; frequent work gets deeper topics', () {
      final s = workSuggestions(WorkLog.parse(fixture), catalogue, emptyIndex(), today: today);
      expect(s.map((x) => x.id), ['gap:competency:accuracy', 'deepen:cancellation_slots', 'deepen:chasing']);
      final gap = s.first;
      expect(gap.kind, SuggestionKind.gap);
      expect(gap.newCourse, isTrue);
      expect(gap.courseTitle, 'From my work');
      expect(gap.why, 'Nothing in your work log shows Accuracy and attention to detail yet.');
      expect(gap.topics.map((t) => t.title), contains('Checking your own work: a simple routine'));
      final slots = s[1];
      expect(slots.why, 'You filled 42 cancellation slots this year.');
      expect(slots.topics.first.title, 'RTT rules and validation');
      expect(s[2].why, 'You chased 11 purchase orders this year.');
      expect(s[2].topics.first.title, 'Purchase order lifecycle and invoice matching');
      // Booking (one entry with a number) and one colleague trained are not frequent.
      expect(s.map((x) => x.id), isNot(contains('deepen:booking')));
      // Read in a later year, the log says which year it counted.
      final later = workSuggestions(WorkLog.parse(fixture), catalogue, emptyIndex(), today: '2027-01-05');
      expect(later[1].why, 'You filled 42 cancellation slots in 2026.');
    });

    test('a tag last seen before the 90 days is a gap; work that did not happen is no evidence', () {
      final log = WorkLog.parse(
        message(
          entries: [
            entry('a', '2026-05-01', competencies: ['confidentiality', 'values']),
            // Recent, but negated: still no evidence of values.
            entry('b', '2026-11-20', competencies: ['values'], negated: true),
            // Recent and real: confidentiality is evidenced (KSF id with a dash).
            entry('c', '2026-11-21', competencies: ['confidentiality'], ksf: ['ik-1']),
          ],
        ),
      );
      final s = workSuggestions(log, catalogue, emptyIndex(), today: today);
      expect(s.map((x) => x.id), ['gap:competency:values']);
      expect(
        s.single.why,
        'You last logged work showing NHS values on 1 May 2026: nothing in the last 90 days.',
      );
      expect(evidencedSince(log, '2026-09-01'), {'confidentiality', 'ik_1'});
    });

    test('a gap goes to an existing course: framework standard, then criterion, then title', () {
      final log = WorkLog.parse(fixture);
      Course course(String id, String title, {String? program, String status = 'doing'}) => Course(
        id: id,
        hlc: '',
        deleted: false,
        programId: program,
        title: title,
        provider: '',
        url: '',
        kind: 'course',
        status: status,
        hours: 0,
        added: '2026-01-0${id.length}',
      );
      Topic topic(String id, String course, String title, {String criteria = ''}) => Topic(
        id: id,
        hlc: '',
        deleted: false,
        courseId: course,
        title: title,
        minutes: 30,
        ord: 0,
        status: '',
        noteId: '',
        criteria: criteria,
        tickNote: '',
      );
      Criterion criterion(String ref, String body) => Criterion(
        id: 'k$ref',
        hlc: '',
        deleted: false,
        programId: 'p',
        ref: ref,
        body: body,
        essential: true,
        kind: '',
        source: '',
        ord: 0,
      );
      final courses = [
        course('c1', 'Records admin', program: 'p'),
        course('c2', 'Spreadsheets', program: 'p'),
      ];
      final topics = [
        topic('t1', 'c1', 'Filing and scanning', criteria: 'e1'),
        topic('t2', 'c2', 'Lookups', criteria: 'e2'),
      ];

      // By criterion: "Accuracy" in a criterion's words, through its topic.
      var s = workSuggestions(log, catalogue, (
        courses: courses,
        topics: topics,
        criteria: [criterion('e1', 'Accuracy and attention to detail with records')],
        frameworks: {},
      ), today: today).first;
      expect((s.courseId, s.courseTitle, s.matchedBy), ('c1', 'Records admin', 'criterion'));

      // A framework standard with the competency's id wins over words.
      final f = Framework.fromJson({
        'id': 'band4',
        'name': 'Band 4 admin (made up)',
        'standards': [
          {
            'id': 'Accuracy',
            'title': 'Gets details right',
            'topics': ['Lookups'],
          },
        ],
      })!;
      s = workSuggestions(log, catalogue, (
        courses: courses,
        topics: topics,
        criteria: [criterion('e1', 'Accuracy and attention to detail with records')],
        frameworks: {'p': f},
      ), today: today).first;
      expect((s.courseId, s.matchedBy), ('c2', 'framework standard'));

      // By course title; a done course never takes topics.
      s = workSuggestions(log, catalogue, (
        courses: [
          course('c3', 'Data quality', status: 'done'),
          course('c4', 'Data quality and checking'),
        ],
        topics: [],
        criteria: [],
        frameworks: {},
      ), today: today).first;
      expect((s.courseId, s.matchedBy), ('c4', 'course title'));
    });

    test('frequent work goes to a matching course; topics it has are skipped, none left drops it', () {
      final log = WorkLog.parse(
        message(
          counts: [yearCount('procurement', 'purchase orders', 40), yearCount('reporting', 'reports', 2)],
        ),
      );
      Course c = Course(
        id: 'buy',
        hlc: '',
        deleted: false,
        title: 'Purchasing for clinics',
        provider: '',
        url: '',
        kind: 'course',
        status: 'planned',
        hours: 0,
        added: '2026-01-01',
      );
      Topic t(String title) => Topic(
        id: title,
        hlc: '',
        deleted: false,
        courseId: 'buy',
        title: title,
        minutes: 30,
        ord: 0,
        status: '',
        noteId: '',
        criteria: '',
        tickNote: '',
      );
      var s = workSuggestions(log, catalogue, (
        courses: [c],
        topics: [t('purchase order lifecycle and invoice matching')],
        criteria: [],
        frameworks: {},
      ), today: today);
      // Reporting 2 is below the bar.
      expect(s.map((x) => x.id), ['deepen:procurement']);
      expect(s.single.why, 'You ordered 40 purchase orders this year.');
      expect(s.single.courseId, 'buy');
      expect(s.single.topics.map((x) => x.title), [
        'Requisitions, approvals and budget codes',
        'Stock control and reorder levels',
      ]);
      s = workSuggestions(log, catalogue, (
        courses: [c],
        topics: [for (final x in catalogue.activity('procurement')!.topics) t(x.title)],
        criteria: [],
        frameworks: {},
      ), today: today);
      expect(s, isEmpty);
    });

    test('top three kinds of work only, by year total; times count when there is no number', () {
      final log = WorkLog.parse(
        message(
          counts: [
            yearCount('booking', 'appointments', 300),
            yearCount('correspondence', 'letters', 120),
            yearCount('meetings', null, 0, counted: 0, times: 30),
            yearCount('complaints', null, 0, counted: 0, times: 9),
            yearCount('reporting', '%', 99),
          ],
        ),
      );
      final s = workSuggestions(log, catalogue, emptyIndex(), today: today);
      expect(s.map((x) => x.id), ['deepen:booking', 'deepen:correspondence', 'deepen:meetings']);
      expect(s[2].why, 'You logged meetings 30 times this year.');
    });

    test('an unreadable or empty log suggests nothing', () {
      expect(workSuggestions(WorkLog.parse('{"v": 2}'), catalogue, emptyIndex(), today: today), isEmpty);
      expect(workSuggestions(WorkLog.parse(message()), catalogue, emptyIndex(), today: today), isEmpty);
    });

    test('snoozed until its day, never and added for good', () {
      expect(suggestionHidden(null, today), isFalse);
      final snoozed = (choice: SuggestionChoice.snoozed, day: today, until: addDays(today, 30));
      expect(suggestionHidden(snoozed, addDays(today, 29)), isTrue);
      expect(suggestionHidden(snoozed, addDays(today, 30)), isFalse);
      expect(suggestionHidden((choice: SuggestionChoice.never, day: today, until: ''), '2099-01-01'), isTrue);
      expect(suggestionHidden((choice: SuggestionChoice.added, day: today, until: ''), '2099-01-01'), isTrue);
    });
  });

  group('in the book', () {
    late LearningBook book;
    late Directory dir;
    setUp(() async {
      book = LearningBook(await Store.open(memoryDatabase()));
      dir = await Directory.systemTemp.createTemp('vidya-worklog-');
    });
    tearDown(() async {
      await book.db.close();
      await dir.delete(recursive: true);
    });

    Future<void> syncRow(String log, String updated) => book.db
        .into(book.db.bridgeWorkLog)
        .insertOnConflictUpdate(
          BridgeWorkLogCompanion.insert(id: WorkLog.rowId, source: 'sachiva', log: log, updated: updated),
        );

    Future<File> file(String text, {DateTime? at}) async {
      final f = File('${dir.path}/${WorkLog.fileName}');
      await f.writeAsString(text);
      await f.setLastModified(at ?? DateTime.utc(2026, 11, 30, 9));
      return f;
    }

    test('schema 13 declares and syncs bridge_work_log; Vidya never writes it', () async {
      expect(book.db.schemaVersion, 13);
      expect(book.db.syncedTables, contains('bridge_work_log'));
      await book.refreshWorkLog();
      expect(await book.db.select(book.db.bridgeWorkLog).get(), isEmpty);
    });

    test('the file route: picked once, read when it changed (SHA-256), newer versions kept aside', () async {
      expect(await book.readWorkLogFile(), WorkLogFileRead.none);
      final f = await file(fixture);
      await book.setWorkLogPath(f.path);
      expect(await book.readWorkLogFile(), WorkLogFileRead.read);
      // The same bytes: not read again, even with a new file time.
      await f.setLastModified(DateTime.utc(2026, 12, 1));
      expect(await book.readWorkLogFile(), WorkLogFileRead.unchanged);
      var now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.length), (WorkLogOrigin.file, 12));

      // A newer Sachiva: the last readable log stays, the version is noted.
      await file('{"v": 2, "entries": []}');
      expect(await book.readWorkLogFile(), WorkLogFileRead.newerVersion);
      expect(await book.readWorkLogFile(), WorkLogFileRead.unchanged);
      now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.length, now.unreadVersion), (WorkLogOrigin.file, 12, 2));

      await file('not json');
      expect(await book.readWorkLogFile(), WorkLogFileRead.unreadable);
      expect((await book.currentWorkLog()).log.entries, hasLength(12));

      await f.delete();
      expect(await book.readWorkLogFile(), WorkLogFileRead.missing);
      expect((await book.currentWorkLog()).log.entries, hasLength(12));

      // Forgetting the file forgets what was read.
      await book.setWorkLogPath(null);
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.none);
    });

    test('file and synced row: later asOf, then later write; a tie goes to the synced row', () async {
      final older = message(asOf: '2026-11-01', entries: [entry('s', '2026-11-01')]);
      final newer = message(asOf: '2026-11-30', entries: [entry('f', '2026-11-30')]);
      // The file is newer by day.
      await book.setWorkLogPath((await file(newer)).path);
      await book.readWorkLogFile();
      await syncRow(older, '2026-12-01T09:00:00Z');
      var now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.single.id), (WorkLogOrigin.file, 'f'));

      // The row is newer by day.
      await syncRow(
        message(asOf: '2026-12-01', entries: [entry('s2', '2026-12-01')]),
        '2026-12-01T09:00:00Z',
      );
      now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.single.id), (WorkLogOrigin.sync, 's2'));

      // Same day: the later write wins (file at 09:00, row at 08:00).
      await syncRow(
        message(asOf: '2026-11-30', entries: [entry('s3', '2026-11-30')]),
        '2026-11-30T08:00:00Z',
      );
      expect((await book.currentWorkLog()).origin, WorkLogOrigin.file);
      // Same day, same time: the synced row.
      await syncRow(
        message(asOf: '2026-11-30', entries: [entry('s4', '2026-11-30')]),
        '2026-11-30T09:00:00Z',
      );
      now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.single.id), (WorkLogOrigin.sync, 's4'));

      // A synced row from a newer Sachiva is not used: the last row Vidya
      // could read stays (s4, a tie with the file, so it still wins).
      await syncRow('{"v": 3}', '2026-12-02T09:00:00Z');
      now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.single.id, now.unreadVersion), (WorkLogOrigin.sync, 's4', 3));
      // A newer file wins over that kept row.
      await file(message(asOf: '2026-12-01', entries: [entry('f2', '2026-12-01')]));
      await book.readWorkLogFile();
      now = await book.currentWorkLog();
      expect((now.origin, now.log.entries.single.id, now.unreadVersion), (WorkLogOrigin.file, 'f2', 3));
    });

    test('a newer synced version keeps the last row Vidya could read, and notes the version', () async {
      await syncRow('{"v": 3}', '2026-11-29T09:00:00Z');
      var now = await book.currentWorkLog();
      expect((now.origin, now.unreadVersion), (WorkLogOrigin.none, 3));
      await syncRow(fixture, '2026-11-30T09:00:00Z');
      expect((await book.currentWorkLog()).log.entries, hasLength(12));
      await syncRow('{"v": 2}', '2026-12-01T09:00:00Z');
      now = await book.currentWorkLog();
      expect(
        (now.origin, now.log.entries.length, now.updated, now.unreadVersion),
        (WorkLogOrigin.sync, 12, '2026-11-30T09:00:00Z', 2),
      );
    });

    test('nothing changes a course by itself', () async {
      await syncRow(fixture, '2026-11-30T09:00:00Z');
      final before = (
        await book.db.select(book.db.learnCourses).get(),
        await book.db.select(book.db.learnTopics).get(),
        await book.db.select(book.db.prefs).get(),
      );
      final now = (await book.refreshWorkLog()).now;
      final open = await book.openSuggestions(now.log, catalogue, today: today);
      expect(open, hasLength(3));
      await book.frameworkView('none');
      expect(await book.db.select(book.db.learnCourses).get(), before.$1);
      expect(await book.db.select(book.db.learnTopics).get(), before.$2);
      expect(await book.db.select(book.db.prefs).get(), before.$3);
    });

    test('Add makes "From my work" once; Not now waits 30 days; Never is for good', () async {
      await syncRow(fixture, '2026-11-30T09:00:00Z');
      final log = (await book.currentWorkLog()).log;
      var open = await book.openSuggestions(log, catalogue, today: today);
      final gap = open.firstWhere((s) => s.id == 'gap:competency:accuracy');
      final r = await book.addSuggestion(gap, today: today);
      expect(r.newCourse, isTrue);
      expect(r.topics, gap.topics.length);
      final made = await (book.db.select(
        book.db.learnCourses,
      )..where((c) => c.id.equals(r.courseId))).getSingle();
      expect(made.title, 'From my work');
      final topics = await (book.db.select(
        book.db.learnTopics,
      )..where((t) => t.courseId.equals(made.id))).get();
      expect(topics.map((t) => t.title), gap.topics.map((t) => t.title));

      // Added: not offered again. The next suggestion with no course of its
      // own now proposes the same "From my work" course.
      open = await book.openSuggestions(log, catalogue, today: today);
      expect(open.map((s) => s.id), isNot(contains('gap:competency:accuracy')));
      final slots = open.firstWhere((s) => s.id == 'deepen:cancellation_slots');
      expect(slots.courseId, made.id);

      await book.snoozeSuggestion(slots.id, today: today);
      expect(
        (await book.openSuggestions(log, catalogue, today: addDays(today, 29))).map((s) => s.id),
        isNot(contains(slots.id)),
      );
      expect(
        (await book.openSuggestions(log, catalogue, today: addDays(today, 30))).map((s) => s.id),
        contains(slots.id),
      );

      await book.neverSuggestion('deepen:chasing', today: today);
      expect(
        (await book.openSuggestions(log, catalogue, today: '2030-01-01')).map((s) => s.id),
        isNot(contains('deepen:chasing')),
      );
      // Choices are synced prefs, one per suggestion.
      final states = await book.suggestionStates();
      expect(states.keys.toSet(), {'gap:competency:accuracy', 'deepen:cancellation_slots', 'deepen:chasing'});
      expect(states['deepen:cancellation_slots']!.until, addDays(today, 30));
    });

    test('Add to a course the learner picks; topics it has are not added twice', () async {
      await syncRow(fixture, '2026-11-30T09:00:00Z');
      final mine = await book.addCourse('Clinic admin', today: today);
      await book.addTopic(mine, 'RTT rules and validation');
      final log = (await book.currentWorkLog()).log;
      final slots = (await book.openSuggestions(
        log,
        catalogue,
        today: today,
      )).firstWhere((s) => s.id == 'deepen:cancellation_slots');
      final r = await book.addSuggestion(slots, courseId: mine, today: today);
      expect((r.courseId, r.newCourse), (mine, false));
      final titles = (await (book.db.select(
        book.db.learnTopics,
      )..where((t) => t.courseId.equals(mine))).get()).map((t) => t.title).toList();
      expect(titles.where((t) => t == 'RTT rules and validation'), hasLength(1));
      expect(titles, hasLength(3));
    });

    test('work-log entries are framework evidence next to stories; negated ones never count', () async {
      await book.importCurriculum(
        parseCurriculum(
          jsonEncode({
            'format': 'vidya-curriculum',
            'version': 3,
            'program': {'title': 'Band 4 admin'},
            'criteria': [
              {'id': 'c1', 'text': 'Communicates clearly', 'essential': true},
            ],
            'framework': {
              'id': 'admin-ksf',
              'name': 'Admin KSF (made up)',
              'standards': [
                {
                  'id': 'communication',
                  'title': 'Communication',
                  'criteria': ['c1'],
                },
                {'id': 'IK-1', 'title': 'Information processing'},
                {'id': 'values', 'title': 'Values'},
              ],
            },
            'courses': [
              {
                'title': 'Admin basics',
                'topics': [
                  {
                    'title': 'Letters',
                    'criteria': ['c1'],
                  },
                ],
              },
            ],
          }),
        ),
        today: today,
      );
      final pid = (await book.db.select(book.db.learnPrograms).getSingle()).id;
      await syncRow(
        message(
          entries: [
            entry('w1', '2026-11-02', competencies: ['communication'], text: 'Rang the made-up supplier'),
            entry('w2', '2026-11-03', ksf: ['ik1'], negated: true, text: 'Could not update the record'),
            entry('w3', '2026-11-04', competencies: ['values'], negated: true),
          ],
        ),
        '2026-11-30T09:00:00Z',
      );
      final v = (await book.frameworkView(pid))!;
      final by = {for (final s in v.standards) s.standard.id: s};
      expect(by['communication']!.work.map((e) => e.id), ['w1']);
      expect(by['communication']!.isGap, isFalse);
      expect(by['IK-1']!.work, isEmpty);
      expect(by['IK-1']!.gapReasons, [GapReason.noEvidence]);
      expect(by['values']!.work, isEmpty);

      // A self-rating still never covers a criterion, work evidence or not.
      final f = v.framework;
      await book.rateStandard(pid, f, f.standards.first, stage: v.stage, rating: 4, today: today);
      final r = await book.readiness(pid, today: today);
      final fromFramework = r.rows.single.evidence.where((e) => e.kind == EvidenceKind.framework);
      expect(fromFramework.single.weight, EvidenceWeight.unchecked);
    });
  });
}
