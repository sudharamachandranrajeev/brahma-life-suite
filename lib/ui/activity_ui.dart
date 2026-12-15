import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import 'common.dart';

/// Every step in the activity log, newest first.
final activityProvider = FutureProvider<List<ActivityStep>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.activity();
});

const activityIcons = <ActivityKind, IconData>{
  ActivityKind.search: Icons.search,
  ActivityKind.openPage: Icons.open_in_browser,
  ActivityKind.fill: Icons.edit_note,
  ActivityKind.submitSeen: Icons.task_alt,
  ActivityKind.mailMatched: Icons.mark_email_read_outlined,
  ActivityKind.followUp: Icons.forward_to_inbox_outlined,
  ActivityKind.practice: Icons.record_voice_over_outlined,
  ActivityKind.feedback: Icons.rate_review_outlined,
  ActivityKind.callLogged: Icons.call_outlined,
  ActivityKind.updateCheck: Icons.system_update_outlined,
  ActivityKind.sectionStep: Icons.checklist,
  ActivityKind.profileInterview: Icons.quiz_outlined,
  ActivityKind.jobMarked: Icons.do_not_disturb_on_outlined,
  ActivityKind.other: Icons.circle_outlined,
};

/// The label for an application in the journal: "Title at Employer".
String applicationLabel(JobApplication a) => a.company.isEmpty ? a.title : '${a.title} at ${a.company}';

/// Adds a step for a finished user action and asks, in one line, how it
/// went. The question can be ignored: it goes away by itself.
Future<void> logFinishedStep(
  BuildContext context,
  WidgetRef ref,
  ActivityKind kind,
  String title, {
  String detail = '',
  String? applicationId,
  String question = 'How did that go?',
}) async {
  final id = await ref.mutate(
    (s) => s.book.addStep(kind, title, detail: detail, applicationId: applicationId),
  );
  if (context.mounted) askFeedback(context, id, question: question);
}

/// "How did that go?" with five stars, under the page. A star keeps the
/// rating; then "Add a note" offers a line of text. Ignoring it skips it.
void askFeedback(BuildContext context, String stepId, {String question = 'How did that go?'}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  Future<void> keep(int rating, [String note = '']) async {
    await container.read(sessionProvider).book.attachFeedback(stepId, rating: rating, note: note);
    container.read(revisionProvider.notifier).bump();
    container.read(syncProvider.notifier).soon();
  }

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      key: const ValueKey('activity.feedback'),
      duration: const Duration(seconds: 10),
      content: Row(
        children: [
          Expanded(child: Text(question)),
          for (var n = 1; n <= 5; n++)
            IconButton(
              key: ValueKey('activity.feedback.$n'),
              tooltip: '$n of 5',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.star_border),
              color: Theme.of(context).colorScheme.inversePrimary,
              onPressed: () async {
                messenger.hideCurrentSnackBar();
                await keep(n);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Kept: $n of 5.'),
                    action: SnackBarAction(
                      label: 'Add a note',
                      onPressed: () {
                        if (context.mounted) _noteDialog(context, n, (note) => keep(n, note));
                      },
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    ),
  );
}

Future<void> _noteDialog(BuildContext context, int rating, Future<void> Function(String note) save) {
  final note = TextEditingController();
  return showFormDialog(
    context,
    title: 'How it went ($rating of 5)',
    fields: (_) => [
      Field(
        note,
        'Note',
        lines: 2,
        autofocus: true,
        hint: 'What helped, or what to do differently next time',
      ),
    ],
    onSave: () async {
      await save(note.text);
      return null;
    },
  );
}

/// Rates a step from the timeline or the journal, with a note.
Future<void> rateStep(BuildContext context, WidgetRef ref, ActivityStep s) {
  var rating = s.feedbackRating ?? 3;
  final note = TextEditingController(text: s.feedbackNote);
  return showFormDialog(
    context,
    title: 'How did it go?',
    fields: (setState) => [
      Text(s.title),
      const SizedBox(height: 12),
      Wrap(
        spacing: 4,
        children: [
          for (var n = 1; n <= 5; n++)
            ChoiceChip(
              label: Text('$n'),
              selected: rating == n,
              onSelected: (_) => setState(() => rating = n),
            ),
        ],
      ),
      const SizedBox(height: 4),
      const Text('1 is badly, 5 is very well.'),
      const SizedBox(height: 12),
      Field(note, 'Note', lines: 2),
    ],
    onSave: () async {
      await ref.mutate((x) => x.book.attachFeedback(s.id, rating: rating, note: note.text));
      return null;
    },
  );
}

/// "Log a call": who, when, what came of it and the next step, which can
/// become a to-do. [applicationId] links it to an application; without
/// one, [applications] (id to label) lets the person pick one.
Future<void> logCallDialog(
  BuildContext context,
  WidgetRef ref, {
  String? applicationId,
  Map<String, String> applications = const {},
}) {
  final who = TextEditingController();
  final outcome = TextEditingController();
  final next = TextEditingController();
  var date = today();
  final time = TextEditingController(text: DateTime.now().toIso8601String().substring(11, 16));
  var todo = false;
  var app = applicationId ?? '';
  return showFormDialog(
    context,
    title: 'Log a call',
    fields: (setState) => [
      Field(who, 'Who', autofocus: true, hint: 'Name and role, for example the recruiter'),
      DateField(value: date, label: 'When', onChanged: (v) => setState(() => date = v)),
      const SizedBox(height: 12),
      Field(time, 'Time', hint: '14:30'),
      if (applicationId == null && applications.isNotEmpty)
        Choice<String>(
          label: 'Application',
          value: app,
          options: {'': 'None', ...applications},
          onChanged: (v) => setState(() => app = v),
        ),
      Field(outcome, 'Outcome', lines: 2, hint: 'What was said or agreed'),
      Field(next, 'Next step', hint: 'Send my references by Friday'),
      CheckboxListTile(
        key: const ValueKey('call.todo'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Add the next step to my to-do list'),
        value: todo,
        onChanged: (v) => setState(() => todo = v ?? false),
      ),
    ],
    onSave: () async {
      if (who.text.trim().isEmpty) return 'Say who the call was with, so you can find it later.';
      final t = time.text.trim();
      if (t.isNotEmpty && !RegExp(r'^\d{1,2}:\d{2}$').hasMatch(t)) return 'Write the time as 14:30.';
      if (todo && next.text.trim().isEmpty) return 'Write the next step to add it as a to-do.';
      await ref.mutate(
        (s) => s.book.logCall(
          who: who.text,
          when: '${date}T${t.isEmpty ? '09:00' : t.padLeft(5, '0')}',
          outcome: outcome.text,
          nextStep: next.text,
          applicationId: app.isEmpty ? null : app,
          addTodo: todo,
          today: today(),
        ),
      );
      return null;
    },
    action: 'Log it',
  );
}

/// One step as a list row: what, when and how it went; tap to rate it.
class ActivityTile extends ConsumerWidget {
  const ActivityTile(this.step, {super.key, this.application});
  final ActivityStep step;

  /// The application's label, in the journal.
  final String? application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = ActivityKind.of(step.kind);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(activityIcons[kind]),
      title: Text(step.title),
      subtitle: Text(
        [
          [
            kind.label,
            niceDateTime(step.at),
            if (step.feedbackRating != null) '${step.feedbackRating} of 5',
            ?application,
          ].join(' · '),
          if (step.detail.isNotEmpty) step.detail,
          if (step.feedbackNote.isNotEmpty) step.feedbackNote,
        ].join('\n'),
      ),
      trailing: IconButton(
        tooltip: 'How did it go?',
        icon: Icon(step.feedbackRating == null ? Icons.star_border : Icons.star),
        onPressed: () => rateStep(context, ref, step),
      ),
    );
  }
}

/// The steps of one application, newest first, with "Log a call".
class ActivitySection extends ConsumerWidget {
  const ActivitySection(this.applicationId, {super.key});
  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final steps = [
      for (final s in ref.watch(activityProvider).value ?? const <ActivityStep>[])
        if (s.applicationId == applicationId) s,
    ];
    return SectionCard(
      title: 'Steps you took',
      trailing: TextButton.icon(
        key: const ValueKey('activity.logCall'),
        onPressed: () => logCallDialog(context, ref, applicationId: applicationId),
        icon: const Icon(Icons.call_outlined, size: 18),
        label: const Text('Log a call'),
      ),
      child: steps.isEmpty
          ? const Text(
              'No steps yet. Udyoga adds one when you change the stage, chase it up or open the job site from '
              'here, and you can log a call. Rating each step later shows what works for you.',
            )
          : Column(children: [for (final s in steps) ActivityTile(s)]),
    );
  }
}

/// The case-study journal: every step, filtered by kind and application,
/// exported as Markdown.
class JournalPage extends ConsumerStatefulWidget {
  const JournalPage({super.key});

  @override
  ConsumerState<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends ConsumerState<JournalPage> {
  ActivityKind? kind;
  String? application;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(activityProvider);
    final apps = {
      for (final a in ref.watch(applicationsProvider).value ?? const <JobApplication>[])
        a.id: applicationLabel(a),
    };
    final steps = [
      for (final s in all.value ?? const <ActivityStep>[])
        if ((kind == null || s.kind == kind!.name) && (application == null || s.applicationId == application))
          s,
    ];
    final filtered = kind != null || application != null;
    return PageScaffold(
      title: 'Journal',
      actions: [
        IconButton(
          key: const ValueKey('journal.export'),
          tooltip: 'Export',
          icon: const Icon(Icons.ios_share),
          onPressed: steps.isEmpty ? null : () => _export(steps, apps),
        ),
      ],
      fab: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => logCallDialog(context, ref, applications: apps),
        icon: const Icon(Icons.call_outlined),
        label: const Text('Log a call'),
      ),
      children: [
        SectionCard(
          title: 'Show',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Choice<String>(
                key: const ValueKey('journal.kind'),
                label: 'Kind of step',
                value: kind?.name ?? '',
                options: {'': 'Every kind', for (final k in ActivityKind.values) k.name: k.label},
                onChanged: (v) => setState(() => kind = v.isEmpty ? null : ActivityKind.of(v)),
              ),
              Choice<String>(
                key: const ValueKey('journal.application'),
                label: 'Application',
                value: application ?? '',
                options: {'': 'Every application', ...apps},
                onChanged: (v) => setState(() => application = v.isEmpty ? null : v),
              ),
            ],
          ),
        ),
        if (all.isLoading && all.value == null)
          const Center(child: CircularProgressIndicator())
        else if (steps.isEmpty)
          EmptyState(
            icon: Icons.menu_book_outlined,
            title: filtered ? 'No steps match' : 'Your journal is empty',
            message: filtered
                ? 'Nothing logged fits these choices. Choose Every kind and Every application to see all steps.'
                : 'Each step of your job search lands here: stage changes, follow-ups, practice rounds and '
                      'calls. Rating them shows what works for you, and Export saves the journal to share '
                      'or review. Start by logging a call, or move an application to its next stage.',
          )
        else
          SectionCard(
            title: '${steps.length} step${steps.length == 1 ? '' : 's'}',
            child: Column(
              children: [
                for (final s in steps)
                  ActivityTile(s, application: s.applicationId == null ? null : apps[s.applicationId]),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _export(List<ActivityStep> steps, Map<String, String> apps) => shareBytes(
    context,
    'udyoga-journal-${today()}.md',
    Uint8List.fromList(
      utf8.encode(
        journalMarkdown(
          steps,
          applications: apps,
          filter: [
            if (kind != null) 'Kind: ${kind!.label}',
            if (application != null) 'Application: ${apps[application] ?? ''}',
          ].join('. '),
        ),
      ),
    ),
    mime: 'text/markdown',
  );
}
