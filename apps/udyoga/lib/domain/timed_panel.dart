/// The timed panel: a set number of questions with a fixed time each, as a
/// spoken round. The questions come from a role profile's person
/// specification, then from what the story bank covers, then from the
/// common questions; nothing here needs an AI.
library;

import 'package:interview_engine/interview_engine.dart' show RoleProfile, questionsFromProfile, criteriaOf;

import '../db/database.dart';
import 'common_questions.dart';
import 'companion.dart' show competencyNames;
import 'companion_book.dart';
import 'insights.dart';

/// How many questions, and how many minutes each, a timed panel can have.
const timedPanelCounts = {3: '3 questions', 5: '5 questions', 8: '8 questions', 10: '10 questions'};
const timedPanelMinutes = {1: '1 minute', 2: '2 minutes', 3: '3 minutes', 4: '4 minutes', 5: '5 minutes'};
const timedPanelDefaultCount = 5;
const timedPanelDefaultMinutes = 3;

/// A panel question for each competency, asked when a story covers it.
const _competencyQuestions = <String, String>{
  'prioritising': 'Tell us about a time you had more work than time. How did you decide what came first?',
  'accuracy': 'Tell us about a time you found or prevented a mistake in a record. What did you do?',
  'communication': 'Tell us about a time you had to explain something difficult. How did you make sure you were understood?',
  'teamwork': 'Describe a time you worked with others to get something done. What was your part?',
  'problem_solving': 'Tell us about a problem you solved at work. What did you try, and what happened?',
  'improvement': 'Tell us about something you improved at work. What did you change, and what came of it?',
  'service':
      'Tell us about a time you helped a patient, customer or service user who needed something extra.',
  'confidentiality': 'Tell us about a time you had to protect confidential information. What did you do?',
  'systems': 'Tell us about a system you learned quickly. How did you learn it, and how do you use it now?',
  'supporting': 'Tell us about a time you trained or supported a colleague. What did you do?',
  'pressure': 'Tell us about a time you worked under real pressure. How did you stay on top of it?',
  'values': 'Tell us about a time you did the right thing when it was not the easy thing.',
};

/// True for a question that shows its own countdown in the spoken round.
bool hasCountdown(PracticeQuestion q) => q.j['countdown'] == true;

/// The question's fixed time, or null.
Duration? countdownOf(PracticeQuestion q) => switch (q.j['seconds']) {
  final int s when hasCountdown(q) && s > 0 => Duration(seconds: s),
  _ => null,
};

/// Up to [count] questions of [minutes] each (both kept within the limits
/// above): the criteria [profile] asks about at interview, essentials
/// first; then a question for each competency the live [stories] cover,
/// the best covered first, naming a story that fits; then the common
/// questions (so fewer than [count] only when all of those run out). Each
/// carries its fixed time, so the round's own timing and the countdown
/// agree.
List<PracticeQuestion> timedPanelQuestions({
  RoleProfile? profile,
  List<Story> stories = const [],
  int count = timedPanelDefaultCount,
  int minutes = timedPanelDefaultMinutes,
}) {
  final n = count.clamp(1, 10), seconds = minutes.clamp(1, 5) * 60;
  final picked = <PracticeQuestion>[
    if (profile != null)
      for (final q in questionsFromProfile(profile, max: n))
        if (criteriaOf(q).isNotEmpty) q,
  ];

  // Competencies by how many stories cover them, most first.
  final byCompetency = <String, List<Story>>{};
  for (final s in stories) {
    if (s.deleted) continue;
    for (final c in CompanionBook.competenciesOf(s)) {
      byCompetency.putIfAbsent(c, () => []).add(s);
    }
  }
  final covered = byCompetency.keys.where(_competencyQuestions.containsKey).toList()
    ..sort((a, b) => byCompetency[b]!.length.compareTo(byCompetency[a]!.length));
  for (final c in covered) {
    if (picked.length >= n) break;
    final example = byCompetency[c]!.firstWhere((s) => s.confirmed, orElse: () => byCompetency[c]!.first);
    picked.add(
      PracticeQuestion({
        'question': _competencyQuestions[c],
        'category': 'Behavioural',
        'why': '${competencyNames[c]}. From your story bank, "${example.title}" fits.',
        'lookFor': const ['One specific example', 'What you yourself did', 'What came of it'],
      }),
    );
  }
  for (final q in commonQuestions) {
    if (picked.length >= n) break;
    if (q.question.startsWith('Do you have any questions')) continue;
    picked.add(q);
  }
  return [
    for (final q in picked.take(n))
      PracticeQuestion({...q.j, 'seconds': seconds, 'fixedTime': true, 'countdown': true}),
  ];
}
