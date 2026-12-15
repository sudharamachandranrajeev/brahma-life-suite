import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/career_file.dart';
import 'package:udyoga/domain/json.dart';
import 'package:udyoga/domain/search_plans.dart';
import 'package:udyoga/domain/todos.dart';
import 'package:udyoga/domain/visa_clock.dart';
import 'package:udyoga/domain/work_rights.dart';

import 'support.dart';

const today = '2026-11-19';

/// A made-up career file, shaped like the one a candidate keeps.
Map<String, Object?> fixture({List<Map<String, Object?>>? todos}) => {
  'targets': {
    'roles': ['Clinical Informatics Nurse'],
    'keywords': ['EPR'],
    'places': ['Exampletown'],
    'radiusMiles': 20,
    'countries': ['GB'],
    'salaryFloor': 36000,
    'needsSponsorship': false,
  },
  'checkIn': {'time': '19:00'},
  'rightToWork': [
    {
      'country': 'GB',
      'status': 'Example partner visa',
      'until': '2028-03-31',
      'partnerRouteToSettlement': true,
    },
  ],
  'passport': {'country': 'IN', 'confirmed': true},
  'todos':
      todos ??
      [
        {
          'id': 'licence',
          'title': 'Renew the professional licence',
          'notes': 'Online form',
          'due': '2026-12-01',
        },
        {'id': 'cv', 'title': 'Update the CV', 'notes': '', 'due': ''},
      ],
  'watchEmployers': [
    {'id': 'example', 'name': 'Example Health Trust'},
  ],
};

void main() {
  late CareerBook book;
  late Directory folder;
  setUp(() async {
    book = CareerBook(await Store.open(memoryDatabase()));
    await book.saveProfile(sampleProfile);
    folder = await Directory.systemTemp.createTemp('udyoga-career-file');
    addTearDown(() => folder.delete(recursive: true));
  });

  Future<void> write(Map<String, Object?> json) async {
    final f = File('${folder.path}/settings/udyoga.json');
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(json));
  }

  group('the career file', () {
    test('applies targets, rights and to-dos', () async {
      await write(fixture());
      final r = await CareerFile(book).applyFrom([folder.path], today: today);
      expect(r, isNotNull);
      expect((r!.profile, r.rights, r.todos), (true, true, 2));

      final p = await book.profile();
      expect(p.targets.roles, ['Clinical Informatics Nurse']);
      expect(p.targets.locations, ['Exampletown']);
      expect(p.targets.salaryMin, 36000);
      expect(
        p.targets.workModes,
        sampleProfile.targets.workModes,
        reason: 'what the file does not say is kept',
      );
      expect(p.rights.passports, ['IN']);
      final rtw = p.rights.rightToWork.single;
      expect((rtw.country, rtw.status, rtw.until), ('GB', 'Example partner visa', '2028-03-31'));
      expect(rtw.notes, 'partner route to settlement: yes');

      final todos = await book.todos();
      expect(todos.map((t) => t.title), ['Renew the professional licence', 'Update the CV']);
      expect(todos.first.target, '2026-12-01');
      expect(todos.last.target, isNull);
      expect(todos.first.why, 'Online form');
    });

    test('an unchanged file is not applied twice', () async {
      await write(fixture());
      await CareerFile(book).applyFrom([folder.path], today: today);
      // The user edits a target in the app; the same file leaves it alone.
      final p = await book.profile();
      await book.saveProfile(p.copyWith(targets: p.targets.copyWith(roles: ['Digital Nurse'])));
      expect(await CareerFile(book).applyFrom([folder.path], today: today), isNull);
      expect((await book.profile()).targets.roles, ['Digital Nurse']);
    });

    test('a passport not confirmed is left out', () async {
      await write({
        ...fixture(),
        'passport': {'country': 'IN', 'confirmed': false},
      });
      await CareerFile(book).applyFrom([folder.path], today: today);
      expect((await book.workRights()).passports, isEmpty);
    });

    test('checkIn.time sets the check-in time on this device', () async {
      await write(fixture());
      final r = await CareerFile(book).applyFrom([folder.path], today: today);
      expect(r!.checkIn, isTrue);
      expect((await book.checkInSettings()).time, '19:00');

      // The same time again changes nothing; the reminder setting is kept.
      await book.setCheckInSettings(remind: false);
      final again = await CareerFile(book).apply(
        CareerFileSettings.fromJson({
          'checkIn': {'time': '19:00'},
        }),
        today: today,
      );
      expect(again.checkIn, isFalse);
      expect(await book.checkInSettings(), (time: '19:00', remind: false));
    });

    test('a check-in time must be a real HH:MM time', () {
      String? time(Object? t) => CareerFileSettings.fromJson({
        'checkIn': {'time': t},
      }).checkInTime;
      expect(time('7:05'), '07:05');
      expect(time(' 18:30 '), '18:30');
      expect(time('23:59'), '23:59');
      for (final bad in ['24:00', '18:60', '1830', '18:3', 'six', '', null, 1830]) {
        expect(time(bad), isNull, reason: '$bad');
      }
      expect(CareerFileSettings.fromJson(const {}).checkInTime, isNull);
    });

    test('keys Udyoga does not use are listed, at the top and under targets', () async {
      await write({
        ...fixture(),
        'priorities': ['Near home first'],
        r'$schema': 'https://example.com/schema.json',
        '_comment': 'notes for me',
        'targets': {
          ...obj(fixture()['targets']),
          'objective': 'Band 4 admin',
          '_note': 'ignored as a comment',
        },
      });
      final r = await CareerFile(book).applyFrom([folder.path], today: today);
      // needsSponsorship belongs on a search plan, not under targets.
      expect(r!.unknownKeys, ['priorities', 'targets.needsSponsorship', 'targets.objective']);
      expect(
        r.unknownLine,
        "Udyoga doesn't use these in your career file, so check them: priorities; "
        'targets.needsSponsorship; targets.objective.',
      );
      // Kept on this device, so Settings can name them.
      expect(await CareerFile.unknownKeysApplied(book), r.unknownKeys);

      // A file Udyoga reads in full lists nothing, and clears the old list.
      await write({
        'targets': {
          'roles': ['Clinical Informatics Nurse'],
          'plans': [
            {'id': 'near', 'name': 'Near home', 'priority': 'immediate'},
          ],
        },
        'keyDates': [],
        'checkIn': {'time': '19:00'},
      });
      final clean = await CareerFile(book).applyFrom([folder.path], today: today);
      expect(clean!.unknownKeys, isEmpty);
      expect(clean.unknownLine, '');
      expect(await CareerFile.unknownKeysApplied(book), isEmpty);
    });

    test('a plan\'s unknown keys and a priority other than immediate or backup are listed', () async {
      await write({
        'targets': {
          'plans': [
            {'id': 'near', 'name': 'Near home', 'priority': 'high', 'rank': 1, '_note': 'a comment'},
            {'id': 'far', 'priority': 'Backup'},
          ],
        },
      });
      final r = await CareerFile(book).applyFrom([folder.path], today: today);
      expect(r!.unknownKeys, [
        'targets.plans[Near home].rank',
        'targets.plans[Near home].priority "high" (read as backup: use immediate or backup)',
      ]);
      expect(r.unknownLine, contains('targets.plans[Near home].rank'));
      expect(await CareerFile.unknownKeysApplied(book), r.unknownKeys);
      // Read as backup, as the message says.
      expect((await book.searchPlans()).firstWhere((p) => p.id == 'near').priority, PlanPriority.backup);
    });

    test('an unchanged file applied by an older version still gets its unknown keys listed', () async {
      await write({
        ...fixture(),
        'priorities': ['Near home first'],
      });
      await CareerFile(book).applyFrom([folder.path], today: today);
      // As an older version left it: applied, but no list kept.
      await book.db.customStatement('DELETE FROM local_settings WHERE key = ?', [
        LocalKeys.careerFileUnknown,
      ]);
      expect(await CareerFile.unknownKeysApplied(book), isEmpty);
      final again = await CareerFile(book).applyFrom([folder.path], today: today);
      expect(again, isNull, reason: 'the file did not change, so nothing is applied again');
      expect(await CareerFile.unknownKeysApplied(book), contains('priorities'));
    });

    test('no file, no change; a broken file throws', () async {
      expect(await CareerFile(book).applyFrom([folder.path], today: today), isNull);
      final f = File('${folder.path}/settings/udyoga.json');
      await f.parent.create(recursive: true);
      await f.writeAsString('{not json');
      expect(() => CareerFile(book).applyFrom([folder.path], today: today), throwsFormatException);
    });
  });

  group('to-dos from the file', () {
    test('are imported once by id; done ones stay done; deleted ones stay deleted', () async {
      await write(fixture());
      await CareerFile(book).applyFrom([folder.path], today: today);
      final licence = (await book.todos()).firstWhere((t) => t.title.startsWith('Renew'));
      await book.setTodoDone(licence, true, today: today);
      final cv = (await book.todos()).firstWhere((t) => t.title == 'Update the CV');
      await book.remove(book.db.careerGrowth, cv.id);

      // The file changes elsewhere (a new to-do), so it is applied again.
      await write(
        fixture(
          todos: [
            {
              'id': 'licence',
              'title': 'Renew the professional licence',
              'notes': 'Online form',
              'due': '2026-12-01',
            },
            {'id': 'cv', 'title': 'Update the CV', 'notes': '', 'due': ''},
            {'id': 'course', 'title': 'Book a course', 'due': '2027-01-15'},
          ],
        ),
      );
      final r = await CareerFile(book).applyFrom([folder.path], today: today);
      expect(r!.todos, 1);
      final todos = await book.todos();
      expect(todos.map((t) => (t.title, t.status)), [
        ('Book a course', 'planned'),
        ('Renew the professional licence', 'done'),
      ]);
    });

    test("a to-do's text changes only when the file's version changes", () async {
      await book.importTodos(const [SeedTodo(id: 'a', title: 'First', due: '2026-12-01')], today: today);
      final t = (await book.todos()).single;
      await book.saveTodo(id: t.id, title: 'First, my words', due: '2026-12-05', today: today);
      // The same seed again leaves the user's edit.
      expect(
        await book.importTodos(const [SeedTodo(id: 'a', title: 'First', due: '2026-12-01')], today: today),
        0,
      );
      expect((await book.todos()).single.title, 'First, my words');
      // A new version in the file wins, but keeps whether it is done.
      await book.setTodoDone((await book.todos()).single, true, today: today);
      await book.importTodos(const [
        SeedTodo(id: 'a', title: 'First, moved', due: '2027-01-01'),
      ], today: today);
      final after = (await book.todos()).single;
      expect((after.title, after.target, after.status), ('First, moved', '2027-01-01', 'done'));
    });
  });

  group('to-dos', () {
    test('open first, soonest due first, undated last, then done', () async {
      await book.saveTodo(title: 'Undated', today: today);
      await book.saveTodo(title: 'Later', due: '2027-02-01', today: today);
      await book.saveTodo(title: 'Overdue', due: '2026-11-01', today: today);
      final done = await book.saveTodo(title: 'Finished', due: '2026-10-01', today: today);
      await book.setTodoDone((await book.todos()).firstWhere((t) => t.id == done), true, today: today);
      expect((await book.todos()).map((t) => t.title), ['Overdue', 'Later', 'Undated', 'Finished']);
    });

    test('ticking done and undone', () async {
      final id = await book.saveTodo(title: 'Call back', today: today);
      var t = (await book.todos()).single;
      await book.setTodoDone(t, true, today: today);
      t = (await book.todos()).single;
      expect((t.id, t.status, t.done, t.progress), (id, 'done', today, 100));
      await book.setTodoDone(t, false, today: today);
      t = (await book.todos()).single;
      expect(t.status, 'planned');
      expect(t.done, isNull);
    });

    test('dates must be real days', () {
      expect(isDay('2028-02-29'), isTrue);
      expect(isDay('2027-02-29'), isFalse);
      expect(isDay('2027-13-01'), isFalse);
      expect(isDay('1 March 2027'), isFalse);
    });

    test('are kept out of the learning plan', () async {
      await book.saveTodo(title: 'A task', today: today);
      expect(await book.notes(), isEmpty);
    });
  });

  group('the visa clock', () {
    const right = RightToWork(country: 'GB', status: 'Example visa', until: '2028-03-31');

    test('reminders fall 18, 12, 6 and 3 months before the end', () {
      final c = const VisaClock(right, today: today);
      expect(c.milestones.map((m) => (m.months, m.date)), [
        (18, '2026-09-30'),
        (12, '2027-03-31'),
        (6, '2027-09-30'),
        (3, '2027-12-31'),
      ]);
      expect(c.current!.months, 18);
      expect(c.next!.months, 12);
      expect(c.label, '1 year 4 months left');
    });

    test('the last weeks count in days, and an end in the past says so', () {
      expect(const VisaClock(right, today: '2028-03-01').label, '31 days left');
      expect(const VisaClock(right, today: '2028-03-31').label, '1 day left');
      expect(const VisaClock(right, today: '2028-04-01').label, 'Ended 2028-03-31');
      expect(const VisaClock(right, today: '2028-04-01').current, isNull);
    });

    test('only rights that end get a clock', () {
      const rights = WorkRights(
        rightToWork: [
          RightToWork(country: 'IE', until: '2027-06-30'),
          RightToWork(country: 'GB', status: 'Settled'),
          right,
        ],
      );
      expect(visaClocks(rights, today: today).map((c) => c.right.country), ['IE', 'GB']);
    });
  });
}
