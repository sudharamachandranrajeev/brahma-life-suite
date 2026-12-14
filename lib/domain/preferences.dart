import 'book.dart';
import 'profile.dart';

/// One question of the preferences interview. The built-in questions need no
/// AI: each says which part of the job targets the answer changes ([apply]).
class PrefQuestion {
  const PrefQuestion({
    required this.id,
    required this.topic,
    required this.question,
    required this.why,
    required this.apply,
    this.choices = const [],
    this.hint = '',
  });
  final String id, topic, question, why, hint;

  /// Answers to pick from; empty when the answer is typed.
  final List<String> choices;

  /// The targets with [answer] written in.
  final Targets Function(Targets t, String answer) apply;
}

/// A line of the targets' notes that starts with [label]: replaced when it
/// is there, added when not, removed when [value] is empty.
String withNoteLine(String notes, String label, String value) {
  final lines = [
    for (final l in notes.split('\n'))
      if (l.trim().isNotEmpty && !l.startsWith('$label:')) l.trim(),
  ];
  if (value.trim().isNotEmpty) lines.add('$label: ${value.trim()}');
  return lines.join('\n');
}

/// Phrases added to the "never show" list when the answer is days only.
const nightWords = ['night shift', 'nights', 'night duty'];

List<String> _lines(String s) => [
  for (final l in s.split(RegExp(r'[\n;]')))
    if (l.trim().isNotEmpty) l.trim(),
];

int? _number(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), ''));

/// The interview, most useful first. Answers change what Udyoga searches
/// for and how jobs are scored, the same fields as Profile > What you are
/// looking for.
final prefQuestions = <PrefQuestion>[
  PrefQuestion(
    id: 'roles',
    topic: 'Roles',
    question: 'Which job titles do you want Udyoga to look for?',
    why: 'These are the searches the job sites are asked for, and what jobs are scored against.',
    hint: 'One per line, or separated by ;',
    apply: (t, a) => t.copyWith(roles: _lines(a)),
  ),
  PrefQuestion(
    id: 'places',
    topic: 'Places',
    question: 'Where do you want to work, and how far will you travel?',
    why: 'Each place is searched on its own, with the miles around it.',
    hint: 'One per line: town | miles | towns you could commute to',
    apply: (t, a) {
      final areas = [for (final l in a.split('\n')) ?HomeArea.parse(l)];
      return t.copyWith(areas: areas, locations: [for (final x in areas) x.place]);
    },
  ),
  PrefQuestion(
    id: 'workModes',
    topic: 'Where the work is done',
    question: 'On site, hybrid or remote?',
    why: 'Jobs of other kinds are ranked lower.',
    choices: ['On site', 'Hybrid', 'Remote', 'Any of them'],
    apply: (t, a) => t.copyWith(
      workModes: switch (a) {
        'On site' => ['onsite'],
        'Hybrid' => ['hybrid'],
        'Remote' => ['remote'],
        _ => const [],
      },
    ),
  ),
  PrefQuestion(
    id: 'salary',
    topic: 'Pay',
    question: 'What is the lowest yearly pay you would take?',
    why: 'Jobs that state less are scored lower.',
    choices: ['No minimum', '£25,000', '£30,000', '£35,000', '£40,000'],
    hint: 'A number of pounds a year, or pick one',
    apply: (t, a) {
      final n = a == 'No minimum' ? null : _number(a);
      if (n == null || n <= 0) return t.copyWith(clearSalary: true);
      return t.copyWith(salaryMin: n, salaryCurrency: t.salaryCurrency.isEmpty ? 'GBP' : null);
    },
  ),
  PrefQuestion(
    id: 'hours',
    topic: 'Hours',
    question: 'Full time or part time?',
    why: 'Written in your notes, which the AI reads when it scores a job.',
    choices: ['Full time', 'Part time', 'Either'],
    apply: (t, a) => t.copyWith(notes: withNoteLine(t.notes, 'Hours', a == 'Either' ? '' : a)),
  ),
  PrefQuestion(
    id: 'shifts',
    topic: 'Shifts',
    question: 'Which shifts can you work?',
    why: 'Days only hides jobs that say night shift or nights.',
    choices: ['Days only', 'Days and evenings', 'Any, nights and weekends too'],
    apply: (t, a) {
      final keep = [
        for (final e in t.exclusions)
          if (!nightWords.contains(e.toLowerCase())) e,
      ];
      return t.copyWith(
        exclusions: a == 'Days only' ? [...keep, ...nightWords] : keep,
        notes: withNoteLine(t.notes, 'Shifts', a),
      );
    },
  ),
  PrefQuestion(
    id: 'avoid',
    topic: 'Never show',
    question: 'Is there a word, employer or agency you never want to see?',
    why: 'Jobs whose title or employer says it are hidden. Say "none" to clear your own words.',
    hint: 'One per line, or separated by ;',
    apply: (t, a) {
      final keepNight = [
        for (final e in t.exclusions)
          if (nightWords.contains(e.toLowerCase())) e,
      ];
      final words = a.trim().toLowerCase() == 'none' ? <String>[] : _lines(a);
      return t.copyWith(exclusions: [...keepNight, ...words]);
    },
  ),
  PrefQuestion(
    id: 'notice',
    topic: 'Start date',
    question: 'How soon could you start?',
    why: 'Written in your notes for applications and for the AI.',
    choices: ['Straight away', 'One month', 'Two months', 'Three months'],
    hint: 'Or type, for example "after 1 March"',
    apply: (t, a) => t.copyWith(notes: withNoteLine(t.notes, 'Notice', a)),
  ),
];

/// A question answered, and when ("2026-12-14").
typedef PrefAnswer = ({String answer, String on});

/// How long an answer stands before Udyoga asks again.
const prefStaleDays = 120;

/// The next question to ask: one never answered, else the one answered
/// longest ago when it is past [prefStaleDays]; null when all are fresh.
PrefQuestion? nextPrefQuestion(Map<String, PrefAnswer> answers, String today) {
  for (final q in prefQuestions) {
    if (!answers.containsKey(q.id)) return q;
  }
  PrefQuestion? oldest;
  for (final q in prefQuestions) {
    final on = answers[q.id]!.on;
    if (_daysBetween(on, today) >= prefStaleDays &&
        (oldest == null || on.compareTo(answers[oldest.id]!.on) < 0)) {
      oldest = q;
    }
  }
  return oldest;
}

int _daysBetween(String from, String to) {
  final a = DateTime.tryParse(from), b = DateTime.tryParse(to);
  return a == null || b == null ? 0 : b.difference(a).inDays;
}

/// What an answer changed, in words, for the page to show.
List<String> targetChanges(Targets a, Targets b) => [
  if (a.roles.join('|') != b.roles.join('|')) 'Roles: ${b.roles.join(', ').ifEmptyUse('none')}',
  if (a.homeAreas.map((x) => x.line).join('|') != b.homeAreas.map((x) => x.line).join('|'))
    'Places: ${b.homeAreas.map((x) => x.line).join('; ').ifEmptyUse('anywhere')}',
  if (a.workModes.join('|') != b.workModes.join('|')) 'Work: ${b.workModes.join(', ').ifEmptyUse('any')}',
  if (a.salaryMin != b.salaryMin) 'Minimum pay: ${b.salaryMin ?? 'none'}',
  if (a.exclusions.join('|') != b.exclusions.join('|'))
    'Never show: ${b.exclusions.join(', ').ifEmptyUse('nothing')}',
  if (a.notes != b.notes) 'Notes updated',
];

extension on String {
  String ifEmptyUse(String other) => isEmpty ? other : this;
}

/// Preferences kept on the book: the interview's answers, synced with the
/// rest of the data so every device knows what was asked.
extension PreferencesBook on CareerBook {
  static const answersKey = 'udyoga.preferences.answers';
  static const aiKey = 'udyoga.preferences.ai';

  Future<Map<String, PrefAnswer>> prefAnswers() async {
    final raw = await pref<Map<String, Object?>>(answersKey, const {});
    return {
      for (final e in raw.entries)
        if (e.value is Map)
          e.key: (answer: '${(e.value as Map)['answer'] ?? ''}', on: '${(e.value as Map)['on'] ?? ''}'),
    };
  }

  /// Whether the AI may add follow-up questions (off by default).
  Future<bool> prefAi() => pref<bool>(aiKey, false);

  Future<void> setPrefAi(bool on) => setPref(aiKey, on);

  /// Writes [answer] to [q] into the profile's targets, records it, and
  /// rescores the jobs (see [CareerBook.saveProfile]). Returns what changed.
  Future<List<String>> answerPref(PrefQuestion q, String answer, {required String today}) async {
    final stored = CandidateProfile.fromJson(await pref<Map<String, Object?>>(PrefKeys.profile, const {}));
    final next = q.apply(stored.targets, answer.trim());
    final changes = targetChanges(stored.targets, next);
    await saveProfile(stored.copyWith(targets: next));
    final all = await prefAnswers();
    await setPref(answersKey, {
      for (final e in {...all, q.id: (answer: answer.trim(), on: today)}.entries)
        e.key: {'answer': e.value.answer, 'on': e.value.on},
    });
    return changes;
  }
}
