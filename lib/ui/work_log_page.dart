/// "From your work": suggestions from Sachiva's work log (activity-log plan
/// L8), as a card on Home and a page of their own, and the log's top
/// milestones read-only. The rules live in domain/work_log.dart: Vidya only
/// suggests; every change waits for a tap on Add.
library;

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../domain/work_log.dart';
import 'common.dart';
import 'zen.dart';

/// The bundled topic ideas, read once.
final workTopicCatalogueProvider = FutureProvider<WorkTopicCatalogue>(
  (ref) async => WorkTopicCatalogue.parse(await rootBundle.loadString(WorkTopicCatalogue.asset)),
);

/// The work log in use, after reading the picked file again if its bytes
/// changed. Re-read after every write and every sync that brings changes,
/// and when Vidya comes back to the front (see VidyaHome).
final workLogProvider = FutureProvider<({WorkLogFileRead file, WorkLogNow now})>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.refreshWorkLog();
});

/// The suggestions waiting for a tap today.
final workSuggestionsProvider = FutureProvider<List<WorkSuggestion>>((ref) async {
  final log = (await ref.watch(workLogProvider.future)).now.log;
  final cat = await ref.watch(workTopicCatalogueProvider.future);
  return ref.watch(sessionProvider).book.openSuggestions(log, cat, today: ref.watch(todayProvider));
});

Future<void> openWorkLog(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkLogPage()));

/// Where the topics go, in words.
String _target(WorkSuggestion s) {
  final n = s.topics.length;
  final topics = '$n ${n == 1 ? 'topic' : 'topics'}';
  return s.newCourse
      ? 'Adds $topics to a new course, "${s.courseTitle}"'
      : 'Adds $topics to "${s.courseTitle}"';
}

/// Asks which course the topics go to (the proposed one first), then adds
/// them. Nothing is added on Cancel.
Future<void> addSuggestionDialog(BuildContext context, WidgetRef ref, WorkSuggestion s) async {
  const make = '';
  final courses = [
    for (final c in await ref.read(coursesProvider.future))
      if (!c.deleted && c.status != 'done' && c.status != 'dropped') c,
  ];
  if (!context.mounted) return;
  final options = <String, String>{
    ?s.courseId: s.courseTitle,
    make: s.newCourse ? 'New course: ${s.courseTitle}' : 'New course: From my work',
    for (final c in courses)
      if (c.id != s.courseId) c.id: c.title,
  };
  var pick = s.courseId ?? make;
  await showFormDialog(
    context,
    title: 'Add to a course',
    action: 'Add',
    fields: (setState) => [
      Text(s.title, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      for (final t in s.topics) Text('• ${t.title} (${minutesText(t.minutes)})'),
      const SizedBox(height: 12),
      Choice<String>(
        key: const Key('worklog-add-course'),
        label: 'Course',
        value: pick,
        options: options,
        onChanged: (v) => setState(() => pick = v),
      ),
      Text(
        'Topics the course already has are not added twice.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted(context)),
      ),
    ],
    onSave: () async {
      final target = pick == make ? null : pick;
      final chosen = target == null && !s.newCourse
          ? WorkSuggestion(
              id: s.id,
              kind: s.kind,
              title: s.title,
              why: s.why,
              topics: s.topics,
              courseId: null,
              courseTitle: WorkTopicCatalogue.defaultNewCourse,
            )
          : s;
      final r = await ref.mutate((x) => x.book.addSuggestion(chosen, courseId: target, today: today()));
      if (context.mounted) {
        final title = target == null ? chosen.courseTitle : options[target]!;
        notify(
          context,
          '${r.topics} ${r.topics == 1 ? 'topic' : 'topics'} added to "$title".',
          status: KitStatus.good,
        );
      }
      return null;
    },
  );
}

/// One suggestion with its reason and the three choices.
class SuggestionTile extends ConsumerWidget {
  const SuggestionTile(this.s, {super.key, this.showTopics = true});
  final WorkSuggestion s;
  final bool showTopics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Column(
      key: Key('worklog-suggestion-${s.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              s.kind == SuggestionKind.gap ? Icons.travel_explore : Icons.trending_up,
              size: 20,
              color: muted(context),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(s.title, style: t.titleMedium)),
          ],
        ),
        const SizedBox(height: 4),
        Text(s.why, style: t.bodyMedium),
        if (showTopics) ...[
          const SizedBox(height: 4),
          for (final x in s.topics) Text('• ${x.title}', style: t.bodyMedium),
        ],
        const SizedBox(height: 2),
        Text(_target(s), style: t.bodySmall?.copyWith(color: muted(context))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.icon(
              key: Key('worklog-add-${s.id}'),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
              onPressed: () => addSuggestionDialog(context, ref, s),
            ),
            TextButton(
              key: Key('worklog-later-${s.id}'),
              onPressed: () async {
                await ref.mutate((x) => x.book.snoozeSuggestion(s.id, today: today()), report: false);
                if (context.mounted) notify(context, 'Put off for $snoozeDays days.');
              },
              child: const Text('Not now'),
            ),
            TextButton(
              key: Key('worklog-never-${s.id}'),
              onPressed: () async {
                await ref.mutate((x) => x.book.neverSuggestion(s.id, today: today()), report: false);
                if (context.mounted) notify(context, 'Not suggested again.');
              },
              child: const Text('Never'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Home's card: the first suggestion and a way to the rest. Nothing shows
/// when there is no log or nothing to suggest.
class FromYourWorkCard extends ConsumerWidget {
  const FromYourWorkCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(workSuggestionsProvider).value ?? const <WorkSuggestion>[];
    if (list.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      key: const Key('worklog-home'),
      title: 'From your work',
      trailing: TextButton(
        key: const Key('worklog-see-all'),
        onPressed: () => openWorkLog(context),
        child: Text(list.length == 1 ? 'Open' : 'See all ${list.length}'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ideas from your Sachiva work log. Nothing is added until you tap Add.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted(context)),
          ),
          const SizedBox(height: 8),
          SuggestionTile(list.first, showTopics: false),
        ],
      ),
    );
  }
}

/// Where the log came from, in words.
String workLogSource(WorkLogNow now) {
  final from = switch (now.origin) {
    WorkLogOrigin.none => '',
    WorkLogOrigin.file => 'the file on this device',
    WorkLogOrigin.sync => 'sync',
  };
  return [
    if (from.isNotEmpty) 'Read from $from',
    if (isValidIsoDate(now.log.asOf)) 'built for ${niceDate(now.log.asOf)}',
    if (now.log.entries.isNotEmpty) '${now.log.entries.length} entries',
  ].join(' · ');
}

/// Every suggestion, the log's top milestones (read-only) and where the
/// log came from.
class WorkLogPage extends ConsumerWidget {
  const WorkLogPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Backdrop(
    child: Scaffold(
      appBar: AppBar(
        title: const Text('From your work'),
        actions: [
          IconButton(
            tooltip: 'Read the work log again',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(workLogProvider),
          ),
        ],
      ),
      body: AsyncView(
        ref.watch(workLogProvider),
        onRetry: () => ref.invalidate(workLogProvider),
        builder: (r) => _Body(r.now),
      ),
    ),
  );
}

class _Body extends ConsumerWidget {
  const _Body(this.now);
  final WorkLogNow now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final list = ref.watch(workSuggestionsProvider).value ?? const <WorkSuggestion>[];
    final milestones = topMilestones(now.log);
    final none = now.origin == WorkLogOrigin.none;
    return ListView(
      key: const Key('worklog-list'),
      padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  none
                      ? 'No work log yet. In Sachiva, share your log with Udyoga and Vidya; then pick the file '
                            'in Settings, or sync both apps with the same account.'
                      : '${workLogSource(now)}. Vidya only suggests: each idea waits for Add, and Not now puts '
                            'it off for $snoozeDays days.',
                  style: t.bodyMedium?.copyWith(color: muted(context)),
                ),
                if (now.unreadVersion > WorkLog.current)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'A newer Sachiva shared a log this Vidya cannot read yet (version ${now.unreadVersion}). '
                      'Update Vidya to read it; the last one it could read is shown.',
                      key: const Key('worklog-newer'),
                      style: t.bodyMedium?.copyWith(color: StatusColors.warning),
                    ),
                  ),
                const SizedBox(height: 12),
                if (!none)
                  SectionCard(
                    title: 'Suggestions',
                    child: list.isEmpty
                        ? Text(
                            'Nothing to suggest right now.',
                            style: t.bodyMedium?.copyWith(color: muted(context)),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (i, s) in list.indexed) ...[
                                if (i > 0) const Divider(height: 24),
                                SuggestionTile(s),
                              ],
                            ],
                          ),
                  ),
                if (milestones.isNotEmpty)
                  SectionCard(
                    key: const Key('worklog-milestones'),
                    title: 'Milestones in Sachiva',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Shown as Sachiva keeps them. They stay Sachiva\'s: Vidya\'s achievements are for study.',
                          style: t.bodySmall?.copyWith(color: muted(context)),
                        ),
                        for (final a in milestones)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.flag_outlined, color: clay),
                            title: Text(a.title),
                            subtitle: isValidIsoDate(a.day) ? Text(niceDate(a.day)) : null,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
