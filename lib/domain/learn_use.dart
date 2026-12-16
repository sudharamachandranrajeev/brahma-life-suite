/// Using what Udyoga learned about employers (plan L3): practice questions
/// from an employer's own pages, its tips and tests beside an application,
/// a reminder when its stated wait has passed, and study topics for the
/// tests employers in the person's applications use.
///
/// All of it is built by rules on the device from the employer notes (see
/// learn_browsing.dart). The AI is optional: where it writes interview
/// questions for a job, the employer's items go with them as what the
/// employer says. Only the employer's own pages count here; reviews and
/// reports are not the employer speaking.
library;

import 'package:brahma_core/brahma_core.dart' show addDays, niceDate;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'book.dart';
import 'employer_notes.dart';
import 'employers.dart';
import 'insights.dart' show PracticeQuestion;
import 'learn_browsing.dart';
import 'pipeline.dart';
import 'todos.dart';

/// Whether [n] is the employer speaking: a note from an ordinary web page,
/// not a review, inspection, news or social page.
bool fromEmployer(EmployerNote n) => n.sourceUrl.isNotEmpty && sourceKindOf(n.sourceUrl) == 'Web page';

/// "TPP's pages"; "Example Health Systems' pages".
String pagesOf(String employer) {
  final e = employer.trim().isEmpty ? 'The employer' : employer.trim();
  return e.endsWith('s') ? "$e' pages" : "$e's pages";
}

/// The category every employer question carries.
String fromPagesLabel(String employer) => 'From ${pagesOf(employer)}';

PracticeQuestion _question(
  String employer,
  EmployerNote source, {
  required String question,
  required String why,
  required List<String> lookFor,
  String difficulty = 'standard',
}) => PracticeQuestion({
  'question': question,
  'category': fromPagesLabel(employer),
  'why': why,
  'lookFor': lookFor,
  'difficulty': difficulty,
  'source': source.sourceUrl,
  'sourceTitle': source.sourceTitle,
});

/// What an employer question's source link is, or ''.
String questionSource(PracticeQuestion q) => q.j['source'] is String ? q.j['source'] as String : '';

/// Interview formats as questions to practise.
const _formatQuestions = <String, (String, String, List<String>)>{
  'Competency based': (
    'Tell us about a time you had to learn something new quickly to do your job.',
    'A competency question: one real example, told in the STAR shape (situation, task, action, result).',
    ['One real situation, set out briefly', 'What you yourself did', 'The result, and what you learned'],
  ),
  'Strengths based': (
    'What kind of work gives you energy, and what do you find draining?',
    'A strengths question: what you enjoy and do well, said honestly and quickly.',
    ['Something you really enjoy, with an example', 'How it fits this role', 'A short, natural answer'],
  ),
  'Panel': (
    'Introduce yourself to the panel in under two minutes, and say why you applied.',
    'A panel looks for a clear, confident start that links your experience to the role.',
    ['Two or three points that match the role', 'Why this employer', 'Eye contact with each panel member'],
  ),
  'Phone': (
    'In one minute: why do you want to work for {employer}?',
    'A phone screen checks your motivation and that you can explain yourself without being seen.',
    ['One clear reason about the employer', 'One about the role', 'Short sentences that are easy to hear'],
  ),
  'Video': (
    'In one minute: why do you want to work for {employer}?',
    'A video interview checks your motivation and how you come across on screen.',
    ['One clear reason about the employer', 'One about the role', 'Look at the camera, not the screen'],
  ),
  'Face-to-face': (
    'Walk us through why you want to join {employer} and what you would bring.',
    'A face-to-face interview opens with your motivation and what you offer.',
    ['What you know about the employer', 'What you would bring', 'An example that proves it'],
  ),
  'Technical': (
    'Talk us through how you would solve a problem typical of this role, step by step.',
    'A technical interview checks how you think through a real problem, not only the answer.',
    ['Questions you would ask first', 'Each step and why', 'How you would check the result'],
  ),
};

/// Role facts that point to a competency, and the question to practise.
final _roleQuestions = <(RegExp, String, String, List<String>)>[
  (
    RegExp(r'implement|roll(ing)? out|go[- ]live|deploy', caseSensitive: false),
    'Tell us about a time you helped people take up a new system or way of working. How did you explain the change?',
    'The role is about putting new systems in: how you lead people through change.',
    ['A real change you helped with', 'How you explained it and handled worries', 'What was different after'],
  ),
  (
    RegExp(r'data migration|migrat', caseSensitive: false),
    'How would you make sure data moved from an old system to a new one is complete and safe?',
    'The role involves moving data: care, checks and knowing when to stop and ask.',
    ['Checks before, during and after', 'How you would spot and report a problem', 'Keeping records safe'],
  ),
  (
    RegExp(r'\btravel', caseSensitive: false),
    'This role involves travel. How would you organise your work and stay effective while away?',
    'The role involves travel: planning, reliability and working without a team around you.',
    ['How you plan ahead', 'How you keep in touch with the team', 'An example of working on your own'],
  ),
  (
    RegExp(r'clinic|clinician|patient', caseSensitive: false),
    'How would you explain a change to busy clinical staff who are short of time?',
    'The role works with clinical teams: clear, brief and respectful communication.',
    ['Keep it short and practical', 'Say what changes for them and why', 'How you would follow up'],
  ),
  (
    RegExp(r'communicat', caseSensitive: false),
    'Give an example of explaining something complicated to someone without your background.',
    'The employer asks for good communication.',
    ['A real example', 'How you made it simple', 'How you checked they understood'],
  ),
  (
    RegExp(r'keen to learn|no experience|willing(ness)? to learn|eager to learn', caseSensitive: false),
    'Tell us about something you taught yourself recently. How did you go about it?',
    'The employer wants people keen to learn: show how you learn on your own.',
    ['What you learned and why', 'How you went about it', 'How you used it'],
  ),
  (
    RegExp(r'\btrain(ing)? (staff|users|others|people)|deliver(ing)? training', caseSensitive: false),
    'Tell us about a time you trained or taught others.',
    'The role involves training others: planning, patience and checking understanding.',
    ['Who you trained and on what', 'How you made it stick', 'How you knew it worked'],
  ),
  (
    RegExp(r'\b(customers?|clients?)\b', caseSensitive: false),
    'Tell us about a time you handled a difficult customer or client.',
    'The role faces customers or clients: calm, fair and focused on a fix.',
    ['What the problem was', 'What you did and said', 'How it ended'],
  ),
];

/// "Logic and reasoning" as it reads in a sentence ("logic and reasoning").
String testInSentence(String test) => test.startsWith('In-tray') ? test : test.toLowerCase();

/// Practice questions built by rules from what [employer]'s own pages say
/// ([notes]): the interview format they describe, "Tell us how you show
/// (a value)" for each value they name, the role's facts as competency
/// questions, and a practice question for each test type. Each carries
/// "From (the employer)'s pages" and its source link. At most [most].
List<PracticeQuestion> employerPracticeQuestions(String employer, List<EmployerNote> notes, {int most = 12}) {
  final own = [
    for (final n in notes)
      if (fromEmployer(n)) n,
  ];
  final name = employer.trim();
  List<EmployerNote> of(Set<NoteKind> kinds) => [
    for (final n in own)
      if (kinds.contains(NoteKind.of(n.kind))) n,
  ];
  final out = <PracticeQuestion>[];
  final seen = <String>{};
  void add(PracticeQuestion q) {
    if (seen.add(q.question.toLowerCase())) out.add(q);
  }

  // The interview format they describe.
  for (final n in of({NoteKind.interview, NoteKind.hiring})) {
    for (final f in interviewFormatsIn(n.body)) {
      final q = _formatQuestions[f];
      if (q == null) continue;
      add(
        _question(
          name,
          n,
          question: q.$1.replaceAll('{employer}', name),
          why: '${q.$2} ${saidBy(n)}: "${_short(n.body)}"',
          lookFor: q.$3,
        ),
      );
    }
  }
  // Their values.
  final values = <String, EmployerNote>{};
  for (final n in of({NoteKind.value, NoteKind.word})) {
    for (final v in valuesIn(n.body)) {
      values.putIfAbsent(v, () => n);
    }
  }
  for (final e in values.entries.take(4)) {
    add(
      _question(
        name,
        e.value,
        question: 'Tell us how you show ${e.key} in your work.',
        why: '${pagesOf(name)} name ${e.key} as something they value. Panels often ask about each value.',
        lookFor: [
          'One real example where you showed ${e.key}',
          'What you did and why it mattered',
          'What changed for the people you worked with',
        ],
      ),
    );
  }
  // Role facts as competency questions.
  for (final n in of({NoteKind.role, NoteKind.tip})) {
    for (final r in _roleQuestions) {
      if (n.body.length > 600 || !r.$1.hasMatch(n.body)) continue;
      add(
        _question(name, n, question: r.$2, why: '${r.$3} ${saidBy(n)}: "${_short(n.body)}"', lookFor: r.$4),
      );
    }
  }
  // Their tests.
  final samples = [
    for (final n in of({NoteKind.tests}))
      if (n.body.startsWith('Sample question: ')) n,
  ];
  for (final t in employerTests(own)) {
    final sample = samples.firstOrNull;
    add(
      _question(
        name,
        t.note,
        question: sample != null
            ? 'Practise a ${testInSentence(t.test)} question: ${sample.body.substring('Sample question: '.length)}'
            : 'Practise a ${testInSentence(t.test)} question before the real test. Time yourself.',
        why:
            '${saidBy(t.note)} it uses a ${testInSentence(t.test)} test. Practice makes the real one less of a '
            'surprise.',
        lookFor: ['Read the question twice', 'Work it out step by step', 'Say how you got your answer'],
      ),
    );
  }
  return out.take(most).toList();
}

String _short(String s) {
  final one = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return one.length > 160 ? '${one.substring(0, 159)}…' : one;
}

/// The value words [text] names, in [valueWords] order.
List<String> valuesIn(String text) {
  if (text.length > 2000) return const [];
  final lower = text.toLowerCase();
  return [
    for (final w in valueWords)
      if (RegExp('\\b${RegExp.escape(w)}\\b').hasMatch(lower)) w,
  ];
}

/// The test types the employer's own pages ([notes]) name, each with the
/// first note that names it.
List<({String test, EmployerNote note})> employerTests(List<EmployerNote> notes) {
  final found = <String, EmployerNote>{};
  for (final n in notes) {
    if (!fromEmployer(n) || n.body.length > 4000) continue;
    if (!const {'tests', 'hiring'}.contains(n.kind)) continue;
    for (final t in testTypesIn(n.body)) {
      found.putIfAbsent(t, () => n);
    }
  }
  return [for (final e in found.entries) (test: e.key, note: e.value)];
}

/// Lines for an AI prompt: what [employer]'s own pages say, each marked as
/// the employer's claim with its kind and link. At most [most] lines.
List<String> employerSays(String employer, List<EmployerNote> notes, {int most = 25}) {
  const kinds = {'hiring', 'tests', 'interview', 'value', 'word', 'tip', 'role'};
  return [
    for (final n in notes)
      if (fromEmployer(n) && kinds.contains(n.kind))
        '${employer.trim()} says (${NoteKind.of(n.kind).label.toLowerCase()}): '
            '${n.body.replaceAll(RegExp(r'\s+'), ' ').trim()} [${n.sourceUrl}]',
  ].take(most).toList();
}

/// An employer's tip or test, shown beside an application.
typedef EmployerTip = ({String text, String url, String kind});

/// What [employer]'s own pages tell applicants: its tips ("Make sure you
/// include all relevant grades"), then the tests it names. Each with its
/// source link. At most [most].
List<EmployerTip> applicationTips(String employer, List<EmployerNote> notes, {int most = 8}) {
  final own = [
    for (final n in notes.reversed)
      if (fromEmployer(n)) n,
  ];
  final out = <EmployerTip>[
    for (final n in own)
      if (n.kind == NoteKind.tip.name) (text: n.body, url: n.sourceUrl, kind: 'tip'),
  ];
  for (final t in employerTests(own)) {
    out.add((text: 'It uses a ${testInSentence(t.test)} test.', url: t.note.sourceUrl, kind: 'test'));
  }
  final seen = <String>{};
  return [
    for (final t in out)
      if (seen.add(t.text.toLowerCase())) t,
  ].take(most).toList();
}

// ---------------------------------------------------------------------------
// The follow-up reminder.

final _hearWords = RegExp(
  r'\b(hear|heard|contact(ed)?|respond|response|reply|replies|get back|let you know|shortlist\w*|processing|'
  r'review(ed)?|acknowledge\w*)\b',
  caseSensitive: false,
);
final _laterStage = RegExp(
  r'\b(interview|tests?|assessments?|decision|results?|offer|start date|references?|checks)\b',
  caseSensitive: false,
);

/// The wait [notes] (one employer's) state between sending an application
/// and hearing back, in days, with the note that says it; null when they
/// state none. A numbered route's step after "Apply" counts ("Processing:
/// you will be contacted within 2 weeks"), and a sentence about hearing
/// back after applying. A wait for test results, an interview or a
/// decision does not.
({int days, EmployerNote note})? waitAfterApplying(List<EmployerNote> notes) {
  for (final n in notes) {
    if (!fromEmployer(n) || n.kind != NoteKind.hiring.name) continue;
    final steps = [
      for (final l in n.body.split('\n'))
        if (RegExp(r'^\d+\. ').hasMatch(l)) l.replaceFirst(RegExp(r'^\d+\. '), ''),
    ];
    final applyAt = steps.indexWhere((s) => hiringStagesIn(s).contains('apply'));
    if (applyAt >= 0) {
      for (final s in steps.skip(applyAt).take(2)) {
        final stages = hiringStagesIn(s).toSet()..removeAll(const ['apply', 'screen']);
        if (stages.isNotEmpty) break;
        if (statedWaitDays(s) case final d? when d > 0) return (days: d, note: n);
      }
      continue;
    }
    if (steps.isEmpty &&
        n.body.length <= 300 &&
        _hearWords.hasMatch(n.body) &&
        !_laterStage.hasMatch(n.body)) {
      if (statedWaitDays(n.body) case final d? when d > 0) return (days: d, note: n);
    }
  }
  return null;
}

/// "2 weeks", "1 week", "10 days", "1 month".
String waitInWords(int days) {
  String n(int x, String unit) => '$x ${x == 1 ? unit : '${unit}s'}';
  if (days % 30 == 0) return n(days ~/ 30, 'month');
  if (days % 7 == 0) return n(days ~/ 7, 'week');
  return n(days, 'day');
}

/// The to-do's row id for [applicationId]'s reminder: fixed, so it is made
/// once, on any device, and never brought back once deleted.
String waitTodoId(String applicationId) => 'todo.wait.$applicationId';

/// Whether [a] is due its reminder on [today]: still at Applied (the
/// status has not moved on) and [days] since it got there.
bool waitDue(JobApplication a, int days, String today) {
  if (a.deleted || Stage.of(a.stage) != Stage.applied) return false;
  final since = a.updated.length >= 10 ? a.updated.substring(0, 10) : a.updated;
  if (since.length != 10) return false;
  return addDays(since, days).compareTo(today) <= 0;
}

extension LearnUseBook on CareerBook {
  /// Adds a to-do for each application still at Applied whose employer
  /// said how long it takes to hear back, once that long has passed:
  /// "TPP said you would hear within 2 weeks. Check your email or contact
  /// them." Each application gets it once; one the person deleted or
  /// ticked stays as they left it. Returns how many it added.
  Future<int> addWaitReminders({required String today}) async {
    final apps = await (db.select(
      db.jobApplications,
    )..where((a) => a.deleted.not() & a.stage.equals(Stage.applied.id))).get();
    var added = 0;
    final waits = <String, ({int days, EmployerNote note})?>{};
    for (final a in apps) {
      final company = a.company.trim();
      if (company.isEmpty) continue;
      final id = waitTodoId(a.id);
      final made = await (db.select(db.careerGrowth)..where((g) => g.id.equals(id))).getSingleOrNull();
      if (made != null) continue;
      final key = employerKeyOf(company);
      final wait = waits.containsKey(key)
          ? waits[key]
          : waits[key] = waitAfterApplying(await employerNotes(employer: company));
      if (wait == null || !waitDue(a, wait.days, today)) continue;
      await saveTodo(
        id: id,
        title:
            '$company said you would hear within ${waitInWords(wait.days)}. Check your email or contact them.',
        notes: [
          'For ${a.title}, sent ${niceDate(a.updated.substring(0, 10))}.',
          '${saidBy(wait.note)}: "${_short(wait.note.body)}"',
          'Source: ${wait.note.sourceUrl}',
        ].join('\n'),
        due: today,
        today: today,
      );
      added++;
    }
    return added;
  }

  /// The tests named on the pages of employers in the person's
  /// applications, for Vidya: each test once, with those employers and the
  /// first page that names it.
  Future<List<EmployerTestTopic>> employerTestTopics() async {
    final apps = await (db.select(db.jobApplications)..where((a) => a.deleted.not())).get();
    final byTest = <String, ({List<String> employers, String url})>{};
    final done = <String>{};
    for (final a in apps) {
      final company = a.company.trim();
      if (company.isEmpty || !done.add(employerKeyOf(company))) continue;
      for (final t in employerTests(await employerNotes(employer: company))) {
        final known = byTest[t.test];
        if (known == null) {
          byTest[t.test] = (employers: [company], url: t.note.sourceUrl);
        } else {
          known.employers.add(company);
        }
      }
    }
    return [for (final e in byTest.entries) (test: e.key, employers: e.value.employers, url: e.value.url)];
  }

  /// Gives the watched employer matching [employer] the careers site its
  /// notes came from ([careersAddressOf]), when it has no web link yet.
  /// Only a site the employer's own applications or acted-on jobs are on
  /// counts ([linkedUrls], see trustAnchors). Returns the address added,
  /// or ''.
  Future<String> giveWatchCareersPage(String employer, {required Iterable<String> linkedUrls}) async {
    final w = (await watchedEmployers()).where((e) => e.matches(employer)).firstOrNull;
    if (w == null || w.urls.isNotEmpty) return '';
    final site = careersAddressOf(await employerNotes(employer: employer), linkedUrls: linkedUrls);
    // The daily check never fetches review or social sites.
    if (site.isEmpty || isReviewSite(site) || isSocialSite(site)) return '';
    await saveWatchedEmployer(
      WatchedEmployer(
        id: w.id,
        name: w.name,
        aliases: w.aliases,
        why: w.why,
        sources: [...w.sources, site],
        keywords: w.keywords,
        seed: w.seed,
      ),
    );
    return site;
  }
}

/// A test employers in the person's applications use, for a Vidya topic.
typedef EmployerTestTopic = ({String test, List<String> employers, String url});

/// The Vidya topic title for [t]: "Practise logic and reasoning tests
/// (asked by TPP)".
String testTopicTitle(EmployerTestTopic t) {
  final what = switch (t.test) {
    'Presentation' => 'Practise giving a presentation',
    'Assessment centre' => 'Prepare for an assessment centre',
    'In-tray exercise' => 'Practise an in-tray exercise',
    'Personality questionnaire' => 'Prepare for a personality questionnaire',
    'Language test' => 'Practise for an English language test',
    'Psychometric test' => 'Practise psychometric tests',
    'Aptitude test' => 'Practise aptitude tests',
    final other => 'Practise ${testInSentence(other)} tests',
  };
  final who = t.employers.length <= 3
      ? t.employers.join(', ')
      : '${t.employers.take(3).join(', ')} and ${t.employers.length - 3} more';
  return '$what (asked by $who)';
}
