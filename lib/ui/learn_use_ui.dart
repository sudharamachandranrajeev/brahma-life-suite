import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/insights.dart' show PracticeQuestion;
import '../domain/learn_use.dart';
import 'common.dart';
import 'employer_notes_ui.dart' show employerNotesProvider;
import 'spoken_round_page.dart' show openSpokenRound;

/// The host of [url] for a source line ("careers.example.com"), or ''.
String sourceHost(String url) => Uri.tryParse(url)?.host ?? '';

/// A source line under an item: its site, tappable to open the page.
class SourceLink extends StatelessWidget {
  const SourceLink(this.url, {super.key, this.prefix = ''});
  final String url, prefix;

  @override
  Widget build(BuildContext context) {
    final host = sourceHost(url);
    if (host.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => openLink(context, url),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          '$prefix$host',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: scheme.primary, decoration: TextDecoration.underline),
        ),
      ),
    );
  }
}

/// Starts a spoken round of [questions] for [employer]. Needs no AI.
Future<void> practiseEmployer(
  BuildContext context,
  WidgetRef ref,
  String employer,
  List<PracticeQuestion> questions, {
  String? jobId,
}) async {
  if (questions.isEmpty) return;
  final id = await ref.mutate(
    (s) => s.book.startPractice(
      role: 'Practice for $employer',
      mode: 'competency',
      jobId: jobId,
      questions: questions,
      at: nowLocal(),
    ),
  );
  if (context.mounted) await openSpokenRound(context, id);
}

/// "Practise for (the employer)": interview questions built by rules from the
/// employer's own pages, each with where it came from, and Practise these
/// aloud. Nothing when the pages give none.
class EmployerPracticeCard extends ConsumerWidget {
  const EmployerPracticeCard(this.employer, this.notes, {super.key});
  final String employer;
  final List<EmployerNote> notes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions = employerPracticeQuestions(employer, notes);
    if (questions.isEmpty) return const SizedBox.shrink();
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SectionCard(
      title: 'Practise for $employer',
      hint: 'company.practice',
      child: Column(
        key: const ValueKey('company.practice'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Questions made from what ${pagesOf(employer)} say: their interview format, values, the role and '
            'their tests. Udyoga made them on this device; no AI is needed.',
            style: muted,
          ),
          const SizedBox(height: 8),
          for (final (i, q) in questions.indexed)
            Padding(
              key: ValueKey('company.practice.$i'),
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q.question, style: Theme.of(context).textTheme.titleSmall),
                  Text(q.why, style: muted),
                  SourceLink(questionSource(q), prefix: '${q.category} · '),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const ValueKey('company.practise'),
              onPressed: () => practiseEmployer(context, ref, employer, questions),
              icon: const Icon(Icons.mic_none),
              label: const Text('Practise these aloud'),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Tips from (the employer)": what the employer's own pages ask applicants
/// to do or bring, and the tests they name, each with its link. Shown
/// beside an application; nothing when Udyoga knows none.
class EmployerTipsCard extends ConsumerWidget {
  const EmployerTipsCard(this.employer, {super.key});
  final String employer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = employer.trim();
    if (name.isEmpty) return const SizedBox.shrink();
    final notes = ref.watch(employerNotesProvider(name)).value ?? const <EmployerNote>[];
    final tips = applicationTips(name, notes);
    if (tips.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: 'Tips from $name',
      hint: 'application.tips',
      child: Column(
        key: const ValueKey('application.tips'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final t in tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(t.kind == 'test' ? Icons.quiz_outlined : Icons.lightbulb_outline, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text('$name says: ${t.text}'), SourceLink(t.url)],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
