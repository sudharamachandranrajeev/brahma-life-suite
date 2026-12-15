/// Capturing and editing a story (plan A4): the STAR fields, when it
/// happened, the competencies and the framework standards it shows, and
/// where it has been used.
library;

import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/companion.dart';
import '../domain/companion_book.dart';
import '../domain/evidence.dart';
import '../domain/work_log.dart';
import 'common.dart';

/// Opens the story [s] to edit, or a new one when null. A new story can
/// start with [tags] and [competencies] already chosen, e.g. from a gap in
/// a coverage map, and with [happened] in place of today (e.g. this month,
/// yyyy-MM). A story made from a win (plan C3) also starts with its
/// [title] and [situation], and records the win as its [source] and
/// [sourceId] so the win shows it became a story. Returns true when it was
/// saved.
Future<bool> editStory(
  BuildContext context,
  WidgetRef ref,
  Story? s, {
  List<StoryTag> tags = const [],
  List<String> competencies = const [],
  String? happened,
  String? title,
  String? situation,
  String source = 'manual',
  String? sourceId,
}) async {
  final day = today();
  final titleField = TextEditingController(text: s?.title ?? title ?? '');
  final happenedField = TextEditingController(text: s == null ? happened ?? day : (s.happened ?? ''));
  final situationField = TextEditingController(text: s?.situation ?? situation ?? '');
  final task = TextEditingController(text: s?.task ?? '');
  final action = TextEditingController(text: s?.action ?? '');
  final result = TextEditingController(text: s?.result ?? '');
  final chosen = {...?(s == null ? null : CompanionBook.competenciesOf(s)), ...competencies};
  final tagged = {...?(s == null ? null : tagsOf(s)), ...tags};
  final roles = roleFrameworks(ref.read(roleProfilesProvider).value ?? const []);
  final used = s == null
      ? const <String>[]
      : usedInLines(ref.read(storyUsesProvider).value ?? const [], s.id);
  final frameworks = [...evidenceFrameworks, ...roles];
  return showFormDialog(
    context,
    title: s == null ? 'Capture a story' : 'Story',
    action: s == null || !s.confirmed ? 'Save as checked' : 'Save',
    fields: (setState) => [
      if (s != null && (importedOf(s)?.questions ?? const <String>[]).isNotEmpty) ...[
        Text('Sachiva asks', style: Theme.of(context).textTheme.labelLarge),
        for (final q in importedOf(s)!.questions) Text('• $q'),
        const SizedBox(height: 8),
      ],
      if (s != null && s.source == sachivaSource && !s.confirmed)
        const Text(
          'A draft from your Sachiva work log. Where it says "we", say what you did yourself. Saving marks it '
          'checked, and only then does it count for readiness.',
        ),
      Field(titleField, 'Title', autofocus: s == null),
      Field(
        happenedField,
        'When it happened',
        hint: 'yyyy-mm-dd or yyyy-mm',
        helper: 'Capture it while it is fresh: the details fade within weeks.',
      ),
      if (s != null && needsRefresh(s.copyWith(happened: Value(happenedField.text.trim())), today: day))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              const Icon(Icons.history_outlined, size: 18),
              const SizedBox(width: 6),
              const Expanded(child: Text(refreshHint)),
            ],
          ),
        ),
      Field(situationField, 'Situation', lines: 2),
      Field(task, 'Task', lines: 2),
      Field(action, 'What you did', lines: 3),
      Field(result, 'Result', lines: 2, helper: 'Figures only if you are sure of them.'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final e in competencyNames.entries)
            FilterChip(
              label: Text(e.value),
              selected: chosen.contains(e.key),
              onSelected: (v) => setState(() => v ? chosen.add(e.key) : chosen.remove(e.key)),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text('Standards it shows', style: Theme.of(context).textTheme.titleSmall),
      ...tagPicker(frameworks, tagged, setState),
      if (used.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('Used in', style: Theme.of(context).textTheme.titleSmall),
        for (final l in used) Text(l),
      ],
      if (s != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove this story'),
            onPressed: () async {
              await ref.mutate((x) => x.book.remove(x.db.careerStories, s.id));
              if (context.mounted) Navigator.pop(context, false);
            },
          ),
        ),
    ],
    onSave: () async {
      if (titleField.text.trim().isEmpty || action.text.trim().isEmpty) {
        return 'A title and what you did, please.';
      }
      final when = happenedField.text.trim();
      if (when.isNotEmpty && !validStoryDate(when)) return 'Write the date as yyyy-mm-dd or yyyy-mm.';
      if (when.compareTo(day) > 0) return 'The date it happened is in the future.';
      final fields = (
        title: titleField.text.trim(),
        situation: situationField.text.trim(),
        task: task.text.trim(),
        action: action.text.trim(),
        result: result.text.trim(),
        competencies: jsonEncode(chosen.toList()),
        tags: encodeTags(tagged),
        happened: when.isEmpty ? null : when,
      );
      if (s == null) {
        final id = newId();
        await ref.mutate(
          (x) => x.book.save(
            x.db.careerStories,
            CareerStoriesCompanion.insert(
              id: id,
              title: fields.title,
              situation: Value(fields.situation),
              task: Value(fields.task),
              action: Value(fields.action),
              result: Value(fields.result),
              competencies: Value(fields.competencies),
              tags: Value(fields.tags),
              happened: Value(fields.happened),
              source: Value(source),
              sourceId: Value(sourceId),
              confirmed: const Value(true),
              added: day,
            ),
            id,
          ),
        );
      } else {
        await ref.mutate(
          (x) => x.book.saveStory(
            s.copyWith(
              title: fields.title,
              situation: fields.situation,
              task: fields.task,
              action: fields.action,
              result: fields.result,
              competencies: fields.competencies,
              tags: fields.tags,
              happened: Value(fields.happened),
              confirmed: true,
            ),
          ),
        );
      }
      return null;
    },
  );
}

/// The framework tag picker (plan A4): one folding row of chips per
/// framework, open where something is already chosen. Edits [tagged].
List<Widget> tagPicker(List<EvidenceFramework> frameworks, Set<StoryTag> tagged, StateSetter setState) => [
  for (final f in frameworks)
    ExpansionTile(
      key: ValueKey('tags-${f.id}'),
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: tagged.any((t) => t.framework == f.id),
      title: Text(f.name),
      subtitle: Text(
        [
          if (f.note.isNotEmpty) f.note,
          '${tagged.where((t) => t.framework == f.id).length} chosen',
        ].join(' · '),
      ),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final i in f.items)
              FilterChip(
                label: Text(i.title),
                selected: tagged.contains(StoryTag(f.id, i.id)),
                onSelected: (v) => setState(
                  () => v ? tagged.add(StoryTag(f.id, i.id)) : tagged.remove(StoryTag(f.id, i.id)),
                ),
              ),
          ],
        ),
      ],
    ),
];

/// The weekly two-minute capture (plan C3): one line on what you handled,
/// the day (today unless changed) and any framework tags. It is saved as a
/// win on the Growth page, where it can become a STAR story later.
/// Returns true when it was saved.
Future<bool> captureHandled(BuildContext context, WidgetRef ref) {
  final day = today();
  final line = TextEditingController();
  final when = TextEditingController(text: day);
  final tagged = <StoryTag>{};
  final frameworks = [
    ...evidenceFrameworks,
    ...roleFrameworks(ref.read(roleProfilesProvider).value ?? const []),
  ];
  return showFormDialog(
    context,
    title: 'What you handled',
    fields: (setState) => [
      Field(
        line,
        'One line',
        autofocus: true,
        hint: 'Calmed a family waiting on a delayed discharge',
        helper: 'Small counts: a problem sorted, a person helped, a job done well.',
      ),
      Field(when, 'When', hint: 'yyyy-mm-dd'),
      Text('Standards it shows (optional)', style: Theme.of(context).textTheme.titleSmall),
      ...tagPicker(frameworks, tagged, setState),
    ],
    onSave: () async {
      final text = line.text.trim();
      if (text.isEmpty) return 'One line on what you handled, please.';
      final d = when.text.trim();
      if (!isValidIsoDate(d)) return 'Write the date as yyyy-mm-dd.';
      if (d.compareTo(day) > 0) return 'The date is in the future.';
      await ref.mutate(
        (x) => x.book.saveNote(kind: 'win', title: text, added: day, happened: d, tags: encodeTags(tagged)),
      );
      return null;
    },
  );
}

/// Opens a STAR story draft made from the win [w] (plan C3), linked back to
/// it. When the win already became a story, opens that story instead.
Future<bool> storyFromWinEditor(BuildContext context, WidgetRef ref, GrowthItem w) {
  final made = storyFromWin(ref.read(storiesProvider).value ?? const [], w);
  if (made != null) return editStory(context, ref, made);
  final d = storyDraftFromWin(w);
  return editStory(
    context,
    ref,
    null,
    title: d.title,
    situation: d.situation,
    happened: d.happened,
    tags: d.tags,
    source: winStorySource,
    sourceId: w.id,
  );
}

/// The story as plain text, ready to paste into a form.
String storyText(Story s) => [
  if (s.situation.isNotEmpty) s.situation,
  if (s.task.isNotEmpty) s.task,
  s.action,
  if (s.result.isNotEmpty) s.result,
].join(' ');
