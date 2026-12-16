/// Patterns across companies (plan L4): the hiring stages, tests,
/// interview formats and values most common among the employers Udyoga
/// has learned about, the person's results by kind of process, and plain
/// suggestions. Pure functions over the employer notes and applications;
/// only the employers' own pages count (see learn_use.dart, fromEmployer).
library;

import '../db/database.dart';
import 'employer_notes.dart';
import 'learn_browsing.dart';
import 'learn_use.dart';
import 'pipeline.dart';

/// The words Udyoga uses for each hiring stage.
const stageLabels = {
  'apply': 'Apply',
  'screen': 'Screening or shortlisting',
  'test': 'Test or assessment',
  'interview': 'Interview',
  'decision': 'Decision',
  'checks': 'Checks before starting',
};

/// One employer that has something, with the page that says it.
typedef PatternSource = ({String employer, String url});

/// Something several employers have: a stage, test, format or value.
class PatternCount {
  const PatternCount(this.label, this.sources);
  final String label;

  /// Each employer once, with the page that says it.
  final List<PatternSource> sources;
  int get employers => sources.length;
}

/// The person's applications to employers with one kind of process.
class OutcomeGroup {
  const OutcomeGroup({
    required this.label,
    this.applications = 0,
    this.waiting = 0,
    this.interviews = 0,
    this.offers = 0,
    this.noLuck = 0,
  });
  final String label;
  final int applications;

  /// Sent and not heard from yet.
  final int waiting;

  /// Reached interview (or the waiting list) and no further yet.
  final int interviews;

  /// An offer, checks or accepted.
  final int offers;

  /// Rejected or no reply.
  final int noLuck;

  /// Reached interview or further.
  int get interviewed => interviews + offers;

  /// "4 applications: 1 offer, 1 interview, 1 not taken further, 1 waiting".
  String get summary {
    String n(int x, String one, [String? many]) => '$x ${x == 1 ? one : many ?? '${one}s'}';
    return '${n(applications, 'application')}: ${[if (offers > 0) n(offers, 'offer'), if (interviews > 0) n(interviews, 'interview'), if (noLuck > 0) '$noLuck not taken further', if (waiting > 0) '$waiting waiting'].join(', ')}';
  }
}

/// What the Patterns card shows.
class CompanyPatterns {
  const CompanyPatterns({
    this.employers = 0,
    this.stages = const [],
    this.tests = const [],
    this.formats = const [],
    this.values = const [],
    this.outcomes = const [],
    this.suggestions = const [],
  });

  /// Employers with notes from their own pages.
  final int employers;
  final List<PatternCount> stages, tests, formats, values;

  /// Only groups with at least [minGroup] applications.
  final List<OutcomeGroup> outcomes;
  final List<String> suggestions;

  bool get isEmpty => stages.isEmpty && tests.isEmpty && formats.isEmpty && values.isEmpty;

  /// The fewest applications a group needs before its results are shown.
  static const minGroup = 3;
}

/// What one employer's own pages say, boiled down.
class _Employer {
  _Employer(this.name);
  final String name;
  final stages = <String, String>{}, tests = <String, String>{};
  final formats = <String, String>{}, values = <String, String>{};
}

List<PatternCount> _ranked(List<_Employer> all, Map<String, String> Function(_Employer) of, {int most = 6}) {
  final by = <String, List<PatternSource>>{};
  for (final e in all) {
    for (final x in of(e).entries) {
      (by[x.key] ??= []).add((employer: e.name, url: x.value));
    }
  }
  final out = [for (final x in by.entries) PatternCount(x.key, x.value)]
    ..sort(
      (a, b) => b.employers != a.employers ? b.employers.compareTo(a.employers) : a.label.compareTo(b.label),
    );
  return out.take(most).toList();
}

/// Where [a] stands, for the outcome groups; null while it is not sent yet
/// or was withdrawn.
String? _standing(JobApplication a) => switch (Stage.of(a.stage)) {
  Stage.preparing || Stage.withdrawn => null,
  Stage.applied || Stage.screening => 'waiting',
  Stage.interview || Stage.waitingList => 'interview',
  Stage.offer || Stage.checks || Stage.accepted => 'offer',
  Stage.rejected || Stage.noReply => 'noLuck',
};

/// The patterns across the employers in [notes] (any number of employers;
/// only their own pages count) and the person's [applications].
CompanyPatterns companyPatterns({
  required List<EmployerNote> notes,
  required List<JobApplication> applications,
}) {
  final byKey = <String, _Employer>{};
  // Oldest first, so each pattern cites the first page that said it.
  final ordered = [...notes]..sort((a, b) => a.seen.compareTo(b.seen));
  for (final n in ordered) {
    if (!fromEmployer(n) || n.employerKey.isEmpty || n.employer.trim().isEmpty) continue;
    final e = byKey[n.employerKey] ??= _Employer(n.employer.trim());
    final kind = NoteKind.of(n.kind);
    if (kind == NoteKind.hiring) {
      for (final line in n.body.split('\n')) {
        for (final s in hiringStagesIn(line)) {
          e.stages.putIfAbsent(stageLabels[s]!, () => n.sourceUrl);
        }
      }
    }
    if (kind == NoteKind.hiring || kind == NoteKind.tests) {
      for (final t in testTypesIn(n.body.length > 4000 ? '' : n.body)) {
        e.tests.putIfAbsent(t, () => n.sourceUrl);
      }
    }
    if (kind == NoteKind.interview) {
      for (final f in interviewFormatsIn(n.body)) {
        e.formats.putIfAbsent(f, () => n.sourceUrl);
      }
    }
    if (kind == NoteKind.value || kind == NoteKind.word) {
      for (final v in valuesIn(n.body)) {
        e.values.putIfAbsent(v, () => n.sourceUrl);
      }
    }
  }
  final all = byKey.values.toList();
  final stages = _ranked(all, (e) => e.stages);
  final tests = _ranked(all, (e) => e.tests);
  final formats = _ranked(all, (e) => e.formats);
  final values = _ranked(all, (e) => e.values);

  // The person's results, grouped by the kind of process the employer has.
  final sent = [
    for (final a in applications)
      if (!a.deleted && _standing(a) != null && byKey[employerKeyOf(a.company)] != null) a,
  ];
  final groups = <String, List<JobApplication>>{};
  for (final a in sent) {
    final e = byKey[employerKeyOf(a.company)]!;
    (groups[e.tests.isEmpty ? 'Without a test' : 'With a test'] ??= []).add(a);
    for (final f in e.formats.keys) {
      (groups['$f interview'] ??= []).add(a);
    }
  }
  OutcomeGroup group(String label, List<JobApplication> apps) {
    int count(String s) => apps.where((a) => _standing(a) == s).length;
    return OutcomeGroup(
      label: label,
      applications: apps.length,
      waiting: count('waiting'),
      interviews: count('interview'),
      offers: count('offer'),
      noLuck: count('noLuck'),
    );
  }

  final outcomes = [
    for (final g in groups.entries)
      if (g.value.length >= CompanyPatterns.minGroup) group(g.key, g.value),
  ]..sort((a, b) => b.applications.compareTo(a.applications));

  // Suggestions, about the employers the person applied to.
  final applied = {
    for (final a in applications)
      if (!a.deleted && byKey[employerKeyOf(a.company)] != null) employerKeyOf(a.company),
  };
  final suggestions = <String>[];
  if (applied.length >= 2) {
    final of = applied.length;
    for (final t in tests) {
      final n = t.sources.where((s) => applied.contains(employerKeyOf(s.employer))).length;
      if (n < 2) continue;
      suggestions.add(
        '$n of $of employers you applied to say they use a ${testInSentence(t.label)} test. Vidya has a topic for '
        'it: press Send to Vidya on Coach.',
      );
    }
    for (final f in formats) {
      final n = f.sources.where((s) => applied.contains(employerKeyOf(s.employer))).length;
      if (n < 2) continue;
      suggestions.add(
        '$n of $of employers you applied to describe ${_formatWords(f.label)} interviews. Open a company profile '
        'and press Practise these aloud.',
      );
    }
  }
  final withTest = outcomes.where((o) => o.label == 'With a test').firstOrNull;
  final without = outcomes.where((o) => o.label == 'Without a test').firstOrNull;
  if (withTest != null && without != null) {
    final a = withTest.interviewed / withTest.applications, b = without.interviewed / without.applications;
    if (a < b) {
      suggestions.add(
        'You reached interview in ${withTest.interviewed} of ${withTest.applications} applications with a test, '
        'and ${without.interviewed} of ${without.applications} without. Practising tests may help.',
      );
    }
  }
  return CompanyPatterns(
    employers: all.length,
    stages: stages,
    tests: tests,
    formats: formats,
    values: values,
    outcomes: outcomes,
    suggestions: suggestions.take(5).toList(),
  );
}

String _formatWords(String f) => switch (f) {
  'Face-to-face' => 'face-to-face',
  'Competency based' => 'competency-based',
  'Values based' => 'values-based',
  'Strengths based' => 'strengths-based',
  final other => other.toLowerCase(),
};
