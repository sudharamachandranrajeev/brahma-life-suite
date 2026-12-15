import 'dart:isolate';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/session.dart' show AppSession;
import '../db/database.dart';
import '../domain/documents.dart' show hashOf, maxDocumentBytes;
import '../domain/json.dart';
import '../domain/sections.dart';
import 'activity_ui.dart' show askFeedback, applicationLabel;
import 'common.dart';
import 'kit/kit.dart';

/// Every section in use (not the templates), oldest first.
final sectionsProvider = FutureProvider<List<SectionRow>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.sections();
});

/// Every section item, for the sections and Today.
final sectionItemsProvider = FutureProvider<List<SectionItemRow>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.allSectionItems();
});

/// The templates to start from, built-in first.
final sectionTemplatesProvider = FutureProvider<List<({String id, String name, String why, bool builtIn})>>((
  ref,
) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.sectionTemplates();
});

const _kindIcons = <SectionItemKind, IconData>{
  SectionItemKind.text: Icons.notes,
  SectionItemKind.date: Icons.event_outlined,
  SectionItemKind.choice: Icons.radio_button_checked,
  SectionItemKind.file: Icons.attach_file,
  SectionItemKind.checklist: Icons.checklist,
};

/// What sections are for, said wherever there are none yet.
const sectionsHelp =
    'A section is your own list for an application: the checks before you start, the tasks of an assessment '
    'centre, the documents an employer asked for. Each item can be a note, a date, a choice, a file or a '
    'checklist, with a due date that shows on Today. Start from a template, or open the employer\'s page in '
    'Udyoga and press Make a section from this page.';

/// Asks how to start a section, then opens it: blank, from a template, or
/// from pasted text. [applicationId] links it to an application.
Future<void> addSection(BuildContext context, WidgetRef ref, {String? applicationId}) async {
  final how = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.library_add_check_outlined),
            title: const Text('From a template'),
            subtitle: const Text('Pre-employment checks, assessment centre tasks, or one you saved.'),
            onTap: () => Navigator.pop(context, 'template'),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste),
            title: const Text('From text I paste'),
            subtitle: const Text('An e-mail or letter with a list of tasks. Udyoga drafts the items.'),
            onTap: () => Navigator.pop(context, 'paste'),
          ),
          ListTile(
            leading: const Icon(Icons.add_box_outlined),
            title: const Text('Blank'),
            subtitle: const Text('Name it and add your own items.'),
            onTap: () => Navigator.pop(context, 'blank'),
          ),
        ],
      ),
    ),
  );
  if (how == null || !context.mounted) return;
  switch (how) {
    case 'template':
      return _fromTemplate(context, ref, applicationId: applicationId);
    case 'paste':
      return _fromPaste(context, ref, applicationId: applicationId);
    default:
      final title = TextEditingController();
      String? id;
      await showFormDialog(
        context,
        title: 'New section',
        fields: (_) => [Field(title, 'Name', autofocus: true, hint: 'Documents to send')],
        onSave: () async {
          if (title.text.trim().isEmpty) return 'Give it a name, so you can find it later.';
          id = await ref.mutate(
            (s) => s.book.createSection(SectionDraft(title: title.text), applicationId: applicationId),
          );
          return null;
        },
        action: 'Create',
      );
      if (id != null && context.mounted) await openSection(context, id!);
  }
}

Future<void> _fromTemplate(BuildContext context, WidgetRef ref, {String? applicationId}) async {
  final templates = await ref.read(sectionTemplatesProvider.future);
  if (!context.mounted) return;
  final picked = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Start from a template'),
      children: [
        for (final t in templates)
          SimpleDialogOption(
            key: ValueKey('template.${t.id}'),
            onPressed: () => Navigator.pop(context, t.id),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(t.builtIn ? Icons.library_books_outlined : Icons.bookmark_outline),
              title: Text(t.name),
              subtitle: Text(t.why.isEmpty ? 'Your template' : t.why),
              // Your own templates can be renamed or deleted; the built-in ones stay.
              trailing: t.builtIn
                  ? null
                  : PopupMenuButton<String>(
                      key: ValueKey('template.menu.${t.id}'),
                      tooltip: 'Rename or delete',
                      onSelected: (v) => Navigator.pop(context, '$v:${t.id}'),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
            ),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  if (picked.startsWith('rename:') || picked.startsWith('delete:')) {
    final id = picked.substring(7);
    final t = templates.firstWhere((t) => t.id == id);
    if (picked.startsWith('rename:')) {
      final name = TextEditingController(text: t.name);
      await showFormDialog(
        context,
        title: 'Rename template',
        fields: (_) => [Field(name, 'Template name', autofocus: true)],
        onSave: () async {
          if (name.text.trim().isEmpty) return 'Give the template a name.';
          await ref.mutate((s) => s.book.renameTemplate(id, name.text));
          return null;
        },
      );
    } else if (await confirm(
      context,
      title: 'Delete the template "${t.name}"?',
      message: 'Sections you started from it stay.',
      action: 'Delete',
      destructive: true,
    )) {
      await ref.mutate((s) => s.book.deleteSection(id));
    }
    // Back to the list, as it is now.
    if (context.mounted) return _fromTemplate(context, ref, applicationId: applicationId);
    return;
  }
  final id = await ref.mutate((s) => s.book.startFromTemplate(picked, applicationId: applicationId));
  if (context.mounted) await openSection(context, id);
}

Future<void> _fromPaste(BuildContext context, WidgetRef ref, {String? applicationId}) async {
  final text = TextEditingController();
  String? pasted;
  await showFormDialog(
    context,
    title: 'Make a section from text',
    fields: (_) => [
      const Text(
        'Paste the e-mail, letter or page with the tasks. Udyoga looks for lists under headings such as '
        '"Pre-employment checks", "Next steps" or "Documents required", and for numbered or ticked lines.',
      ),
      const SizedBox(height: 12),
      Field(text, 'Text', lines: 6, autofocus: true),
    ],
    onSave: () async {
      if (text.text.trim().isEmpty) return 'Paste the text first.';
      pasted = text.text;
      return null;
    },
    action: 'Find the tasks',
  );
  if (pasted == null || !context.mounted) return;
  await proposeSectionFrom(context, ref, text: pasted!, applicationId: applicationId);
}

/// "Udyoga proposes, you confirm": drafts a section from [text] (a page or
/// pasted text) and opens the draft to edit and save. When there is no
/// task list, says so and offers a blank section.
Future<void> proposeSectionFrom(
  BuildContext context,
  WidgetRef ref, {
  required String text,
  String title = '',
  String? url,
  String? applicationId,
}) async {
  final draft = proposeSection(text, pageTitle: title, url: url, today: today());
  if (draft == null) {
    final blank = await confirm(
      context,
      title: 'No task list found',
      message:
          'Udyoga looks for lists under headings such as "Next steps" or "Documents required", and for '
          'numbered or ticked lines. This page has none it can read. You can start a blank section and add '
          'the items yourself.',
      action: 'Start a blank section',
    );
    if (blank && context.mounted) await addSection(context, ref, applicationId: applicationId);
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SectionDraftPage(draft: draft, applicationId: applicationId, pageText: text),
    ),
  );
}

Future<void> openSection(BuildContext context, String id) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SectionPage(id)));

/// The sections of one application, on its page.
class ApplicationSections extends ConsumerWidget {
  const ApplicationSections(this.applicationId, {super.key});
  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = [
      for (final s in ref.watch(sectionsProvider).value ?? const <SectionRow>[])
        if (s.applicationId == applicationId) s,
    ];
    final items = ref.watch(sectionItemsProvider).value ?? const <SectionItemRow>[];
    return SectionCard(
      title: 'Your sections',
      trailing: TextButton.icon(
        key: const ValueKey('sections.add'),
        onPressed: () => addSection(context, ref, applicationId: applicationId),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add a section'),
      ),
      child: sections.isEmpty
          ? const Text(sectionsHelp)
          : Column(children: [for (final s in sections) SectionTile(s, items: items)]),
    );
  }
}

/// A section as a row: its title and how much is done.
class SectionTile extends StatelessWidget {
  const SectionTile(this.section, {super.key, required this.items, this.application});
  final SectionRow section;
  final List<SectionItemRow> items;
  final String? application;

  @override
  Widget build(BuildContext context) {
    final mine = items.where((i) => i.sectionId == section.id).toList();
    final done = mine.where((i) => i.done).length;
    final suggested = mine.where((i) => i.suggested).length;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.checklist),
      title: Text(section.title),
      subtitle: Text(
        [
          mine.isEmpty ? 'No items yet' : '$done of ${mine.length} done',
          if (suggested > 0) '$suggested suggested, to check',
          ?application,
        ].join(' · '),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openSection(context, section.id),
    );
  }
}

/// Every section, standalone ones first, with Add a section.
class SectionsPage extends ConsumerWidget {
  const SectionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = ref.watch(sectionsProvider).value ?? const <SectionRow>[];
    final items = ref.watch(sectionItemsProvider).value ?? const <SectionItemRow>[];
    final apps = {
      for (final a in ref.watch(applicationsProvider).value ?? const <JobApplication>[])
        a.id: applicationLabel(a),
    };
    return PageScaffold(
      title: 'Sections',
      fab: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => addSection(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add a section'),
      ),
      children: [
        if (sections.isEmpty)
          EmptyState(
            icon: Icons.checklist,
            title: 'No sections yet',
            message:
                '$sectionsHelp A section made here stands alone; one made on an application page belongs '
                'to that application.',
          )
        else
          SectionCard(
            title: '${sections.length} section${sections.length == 1 ? '' : 's'}',
            child: Column(
              children: [
                for (final s in [
                  ...sections.where((s) => s.applicationId == null),
                  ...sections.where((s) => s.applicationId != null),
                ])
                  SectionTile(
                    s,
                    items: items,
                    application: s.applicationId == null ? 'Standalone' : apps[s.applicationId],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One section: its items to fill in and tick, with Add an item, Save as a
/// template and Delete.
class SectionPage extends ConsumerWidget {
  const SectionPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(sectionsProvider);
    final s = all.value?.where((s) => s.id == id).firstOrNull;
    if (s == null) {
      return Scaffold(
        appBar: AppBar(),
        body: all.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const Gone(icon: Icons.checklist, title: 'This section was deleted'),
      );
    }
    final items = [
      for (final i in ref.watch(sectionItemsProvider).value ?? const <SectionItemRow>[])
        if (i.sectionId == id) i,
    ]..sort((a, b) => a.position.compareTo(b.position));
    final done = items.where((i) => i.done).length;
    return PageScaffold(
      title: s.title,
      actions: [
        IconButton(
          tooltip: 'Rename',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _rename(context, ref, s),
        ),
        IconButton(
          key: const ValueKey('section.template'),
          tooltip: 'Save as a template',
          icon: const Icon(Icons.bookmark_add_outlined),
          onPressed: () => _saveTemplate(context, ref, s),
        ),
        IconButton(
          tooltip: 'Delete this section',
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            final ok = await confirm(
              context,
              title: 'Delete "${s.title}"?',
              message: 'Its items go too, on every device. The journal keeps the steps you logged.',
              action: 'Delete',
              destructive: true,
            );
            if (!ok || !context.mounted) return;
            await ref.mutate((x) => x.book.deleteSection(id));
            if (context.mounted) Navigator.of(context).maybePop();
          },
        ),
      ],
      fab: FloatingActionButton.extended(
        key: const ValueKey('section.addItem'),
        heroTag: null,
        onPressed: () => itemDialog(context, ref, sectionId: id),
        icon: const Icon(Icons.add),
        label: const Text('Add an item'),
      ),
      children: [
        if (items.isEmpty)
          const EmptyState(
            icon: Icons.checklist,
            title: 'No items yet',
            message:
                'Add each thing to do or keep: a note, a date, a choice, a file or a checklist. A due date puts '
                'the item on Today when it is near, so nothing is missed. Press Add an item to start.',
          )
        else
          SectionCard(
            title: '$done of ${items.length} done',
            child: Column(
              children: [for (final i in items) SectionItemTile(i, key: ValueKey('item.${i.id}'))],
            ),
          ),
      ],
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, SectionRow s) {
    final title = TextEditingController(text: s.title);
    return showFormDialog(
      context,
      title: 'Rename section',
      fields: (_) => [Field(title, 'Name', autofocus: true)],
      onSave: () async {
        if (title.text.trim().isEmpty) return 'Give it a name.';
        await ref.mutate((x) => x.book.renameSection(s.id, title.text));
        return null;
      },
    );
  }

  Future<void> _saveTemplate(BuildContext context, WidgetRef ref, SectionRow s) async {
    final name = TextEditingController(text: s.title);
    final saved = await showFormDialog(
      context,
      title: 'Save as a template',
      fields: (_) => [
        const Text(
          'A template keeps the items without what you filled in, so you can start the same list for your '
          'next application.',
        ),
        const SizedBox(height: 12),
        Field(name, 'Template name', autofocus: true),
      ],
      onSave: () async {
        if (name.text.trim().isEmpty) return 'Give the template a name.';
        await ref.mutate((x) => x.book.saveAsTemplate(s.id, name.text));
        return null;
      },
    );
    if (saved && context.mounted) {
      showMessage(context, 'Saved. Choose it under Add a section > From a template.');
    }
  }
}

/// Adds an item to [sectionId], or edits [item]: its kind (with what each
/// is for), title, options or steps, and due date.
Future<void> itemDialog(
  BuildContext context,
  WidgetRef ref, {
  required String sectionId,
  SectionItemRow? item,
}) {
  var kind = item == null ? SectionItemKind.text : SectionItemKind.of(item.kind);
  final title = TextEditingController(text: item?.title ?? '');
  final help = TextEditingController(text: item?.help ?? '');
  final options = TextEditingController(text: item == null ? '' : strs(decodeList(item.options)).join('\n'));
  final steps = TextEditingController(
    text: item == null ? '' : ChecklistEntry.listOf(item.checklist).map((e) => e.title).join('\n'),
  );
  String? due = item?.due;
  return showFormDialog(
    context,
    title: item == null ? 'Add an item' : 'Edit item',
    fields: (setState) => [
      Choice<SectionItemKind>(
        key: const ValueKey('item.kind'),
        label: 'Kind',
        value: kind,
        options: {for (final k in SectionItemKind.values) k: k.label},
        onChanged: (v) => setState(() => kind = v),
      ),
      Text('${kind.whatFor} ${kind.why}'),
      const SizedBox(height: 12),
      Field(title, 'Title', autofocus: item == null, hint: 'Send two references'),
      if (kind == SectionItemKind.choice)
        Field(options, 'Answers to choose from', lines: 3, helper: 'One per line.'),
      if (kind == SectionItemKind.checklist) Field(steps, 'Steps', lines: 3, helper: 'One per line.'),
      Field(help, 'What it is for (optional)', lines: 2),
      Row(
        children: [
          Expanded(
            child: due == null
                ? const Text('No due date.')
                : DateField(value: due!, label: 'Due', onChanged: (v) => setState(() => due = v)),
          ),
          TextButton(
            onPressed: () => setState(() => due = due == null ? today() : null),
            child: Text(due == null ? 'Add a due date' : 'No due date'),
          ),
        ],
      ),
    ],
    onSave: () async {
      if (title.text.trim().isEmpty) return 'Give the item a title.';
      final opts = linesIn(options);
      if (kind == SectionItemKind.choice && opts.length < 2) {
        return 'Write at least two answers to choose from.';
      }
      final old = item == null ? const <ChecklistEntry>[] : ChecklistEntry.listOf(item.checklist);
      final d = ItemDraft(
        title.text,
        kind: kind,
        help: help.text,
        options: kind == SectionItemKind.choice ? opts : const [],
        checklist: kind == SectionItemKind.checklist
            ? [
                for (final t in linesIn(steps))
                  ChecklistEntry(t, done: old.where((e) => e.title == t).firstOrNull?.done ?? false),
              ]
            : const [],
        due: due,
      );
      await ref.mutate(
        (s) => item == null ? s.book.addSectionItem(sectionId, d) : s.book.editSectionItem(item.id, d),
      );
      return null;
    },
  );
}

/// A file item's value for [file]: its name, fingerprint and size. A file
/// over 15 MB is refused before it is read; the fingerprint is worked out
/// off the screen's thread.
Future<String> fileValue(PlatformFile file) async {
  final size = file.lengthSync() ?? await file.length();
  if (size != null && size > maxDocumentBytes) throw const FormatException('it is over 15 MB.');
  final bytes = await file.readAsBytes();
  if (bytes.length > maxDocumentBytes) throw const FormatException('it is over 15 MB.');
  final hash = await Isolate.run(() => hashOf(bytes));
  return SectionFile(name: file.name, hash: hash, size: bytes.length).encode();
}

/// One item: what it is for, its value to fill in, its due date and done.
class SectionItemTile extends ConsumerWidget {
  const SectionItemTile(this.item, {super.key});
  final SectionItemRow item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = SectionItemKind.of(item.kind);
    final now = today();
    final theme = Theme.of(context);
    Future<void> logged(Future<String?> Function(AppSession s) write) async {
      final step = await ref.mutate((s) => write(s));
      if (step != null && context.mounted) askFeedback(context, step);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                key: ValueKey('item.done.${item.id}'),
                value: item.done,
                onChanged: (v) => logged((s) => s.book.setSectionItemDone(item.id, v ?? false)),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(_kindIcons[kind], size: 18, color: theme.colorScheme.primary),
                        const SizedBox(width: 6),
                        Expanded(child: Text(item.title, style: theme.textTheme.titleSmall)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.help.isEmpty ? kind.whatFor : item.help,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (item.suggested) const StatusPill('Suggested', status: Status.info),
                        if (item.due != null)
                          StatusPill(
                            item.done
                                ? 'Was due ${niceDate(item.due!)}'
                                : 'Due ${relativeDay(item.due!, now)}',
                            status: item.done || item.due!.compareTo(now) > 0 ? null : Status.warning,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) async {
                  switch (v) {
                    case 'edit':
                      await itemDialog(context, ref, sectionId: item.sectionId, item: item);
                    case 'confirm':
                      await ref.mutate((s) => s.book.confirmSectionItem(item.id));
                    case 'help':
                      await showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text('${kind.label}: ${item.title}'),
                          content: Text(
                            [
                              if (item.help.isNotEmpty) item.help,
                              kind.whatFor,
                              kind.why,
                              kind.next,
                            ].join('\n\n'),
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                          ],
                        ),
                      );
                    case 'delete':
                      await ref.mutate((s) => s.book.deleteSectionItem(item.id));
                  }
                },
                itemBuilder: (_) => [
                  if (item.suggested)
                    const PopupMenuItem(value: 'confirm', child: Text('Keep this suggestion')),
                  const PopupMenuItem(value: 'help', child: Text('What is this for?')),
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(left: 48), child: _value(context, ref, kind, logged)),
        ],
      ),
    );
  }

  Widget _value(
    BuildContext context,
    WidgetRef ref,
    SectionItemKind kind,
    Future<void> Function(Future<String?> Function(AppSession s) write) logged,
  ) {
    switch (kind) {
      case SectionItemKind.text:
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('item.fill.${item.id}'),
            icon: const Icon(Icons.edit_note, size: 18),
            label: Text(
              item.value.isEmpty ? 'Write a note' : item.value,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: () async {
              final c = TextEditingController(text: item.value);
              String? value;
              await showFormDialog(
                context,
                title: item.title,
                fields: (_) => [Field(c, 'Note', lines: 3, autofocus: true)],
                onSave: () async {
                  value = c.text;
                  return null;
                },
              );
              if (value != null) await logged((s) => s.book.fillSectionItem(item.id, value!));
            },
          ),
        );
      case SectionItemKind.date:
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('item.fill.${item.id}'),
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text(item.value.isEmpty ? 'Pick the date' : niceDate(item.value)),
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.tryParse(item.value) ?? now,
                firstDate: DateTime(now.year - 5),
                lastDate: DateTime(now.year + 5),
              );
              if (picked == null) return;
              await logged((s) => s.book.fillSectionItem(item.id, picked.toIso8601String().substring(0, 10)));
            },
          ),
        );
      case SectionItemKind.choice:
        final options = strs(decodeList(item.options));
        return Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final o in options)
              ChoiceChip(
                label: Text(o),
                selected: item.value == o,
                onSelected: (on) => logged((s) => s.book.fillSectionItem(item.id, on ? o : '')),
              ),
          ],
        );
      case SectionItemKind.file:
        final f = SectionFile.of(item.value);
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('item.fill.${item.id}'),
            icon: const Icon(Icons.attach_file, size: 18),
            label: Text(
              f == null ? 'Choose a file' : '${f.name} (kept on this device; choose again to change)',
            ),
            onPressed: () async {
              final List<PlatformFile> files;
              try {
                files = await FilePicker.pickFiles(dialogTitle: item.title);
              } catch (e) {
                if (context.mounted) showError(context, e);
                return;
              }
              if (files.isEmpty) return;
              final file = files.first;
              try {
                final value = await fileValue(file);
                await logged((s) => s.book.fillSectionItem(item.id, value));
              } catch (e) {
                if (context.mounted) {
                  showError(
                    context,
                    '${file.name}: ${e is FormatException ? e.message : 'could not read it.'}',
                  );
                }
              }
            },
          ),
        );
      case SectionItemKind.checklist:
        final list = ChecklistEntry.listOf(item.checklist);
        if (list.isEmpty) return const Text('No steps yet. Edit the item to add them.');
        return Column(
          children: [
            for (final (n, e) in list.indexed)
              CheckboxListTile(
                key: ValueKey('item.step.${item.id}.$n'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(e.title),
                value: e.done,
                onChanged: (v) => logged((s) => s.book.tickChecklist(item.id, n, v ?? false)),
              ),
          ],
        );
    }
  }
}

/// The draft Udyoga proposed: the person edits each item, removes what does
/// not belong, may ask the AI to improve it, and saves.
class SectionDraftPage extends ConsumerStatefulWidget {
  const SectionDraftPage({super.key, required this.draft, this.applicationId, this.pageText = ''});
  final SectionDraft draft;
  final String? applicationId;
  final String pageText;

  @override
  ConsumerState<SectionDraftPage> createState() => _SectionDraftPageState();
}

class _SectionDraftPageState extends ConsumerState<SectionDraftPage> {
  late final title = TextEditingController(text: widget.draft.title);
  late var items = [...widget.draft.items];
  late var origin = widget.draft.origin;

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasAi = ref.watch(advisorProvider).value != null;
    return PageScaffold(
      title: 'Check the proposed section',
      fab: FloatingActionButton.extended(
        key: const ValueKey('draft.save'),
        heroTag: null,
        onPressed: items.isEmpty ? null : _save,
        icon: const Icon(Icons.check),
        label: const Text('Save section'),
      ),
      children: [
        SectionCard(
          title: 'Udyoga proposes, you confirm',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Udyoga found ${items.length} item${items.length == 1 ? '' : 's'} on the page. Check each one: '
                'change its title or kind, remove what does not belong, then press Save section. Nothing is '
                'kept until you save.',
              ),
              const SizedBox(height: 12),
              Field(title, 'Section name'),
              if (hasAi)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('draft.ai'),
                    onPressed: _improve,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Improve with AI'),
                  ),
                ),
            ],
          ),
        ),
        SectionCard(
          title: 'Items',
          child: Column(
            children: [
              for (final (n, d) in items.indexed)
                ListTile(
                  key: ValueKey('draft.item.$n'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_kindIcons[d.kind]),
                  title: Text(d.title),
                  subtitle: Text(
                    [
                      d.kind.label,
                      if (d.due != null) 'due ${niceDate(d.due!)}',
                      if (d.options.isNotEmpty) d.options.join(' / '),
                      if (d.checklist.isNotEmpty) '${d.checklist.length} steps',
                      if (d.suggested) 'Suggested by the AI',
                    ].join(' · '),
                  ),
                  onTap: () => _edit(n),
                  trailing: IconButton(
                    key: ValueKey('draft.remove.$n'),
                    tooltip: 'Remove',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => items = [...items]..removeAt(n)),
                  ),
                ),
              if (items.isEmpty) const Text('Every item is removed. Go back to keep nothing.'),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _edit(int n) {
    final d = items[n];
    final t = TextEditingController(text: d.title);
    var kind = d.kind;
    return showFormDialog(
      context,
      title: 'Edit item',
      fields: (setState) => [
        Field(t, 'Title', autofocus: true),
        Choice<SectionItemKind>(
          label: 'Kind',
          value: kind,
          options: {for (final k in SectionItemKind.values) k: k.label},
          onChanged: (v) => setState(() => kind = v),
        ),
        Text(kind.whatFor),
      ],
      onSave: () async {
        if (t.text.trim().isEmpty) return 'Give the item a title, or remove it.';
        setState(() => items = [...items]..[n] = d.copyWith(title: t.text.trim(), kind: kind));
        return null;
      },
    );
  }

  Future<void> _improve() async {
    final ok = await confirm(
      context,
      title: 'Send this to your AI?',
      message:
          'Udyoga sends the ${widget.pageText.isEmpty ? 'draft' : 'page or pasted text, and the draft,'} to the '
          'AI service you set up. Nothing from your profile or CV is sent. The AI\'s items stay marked '
          'Suggested until you keep each one.',
      action: 'Send',
    );
    if (!ok || !mounted) return;
    final r = await runAi(
      context,
      title: 'Improve with AI',
      task: (_) async {
        final advisor = await requireAdvisor(ref);
        return advisor.improveSection(
          title: title.text,
          items: [
            for (final d in items) '- ${d.title} (${d.kind.name}${d.due == null ? '' : ', due ${d.due}'})',
          ].join('\n'),
          page: widget.pageText,
        );
      },
    );
    if (r == null || !mounted) return;
    final better = aiItems(r);
    if (better.isEmpty) return showMessage(context, 'The AI gave no items back. Your draft is unchanged.');
    setState(() {
      items = better;
      origin = 'ai';
      if (str(r['title']).trim().isNotEmpty) title.text = str(r['title']).trim();
    });
    showMessage(context, 'The AI\'s items are marked Suggested until you keep each one.');
  }

  Future<void> _save() async {
    final id = await ref.mutate(
      (s) => s.book.createSection(
        widget.draft.copyWith(title: title.text, items: items, origin: origin),
        applicationId: widget.applicationId,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SectionPage(id)));
  }
}

/// A section item due, on Today.
class SectionDueTile extends StatelessWidget {
  const SectionDueTile(this.due, {super.key});
  final DueSectionItem due;

  @override
  Widget build(BuildContext context) {
    final now = today();
    final d = due.item.due!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(_kindIcons[SectionItemKind.of(due.item.kind)]),
      title: Text(due.item.title),
      subtitle: Text('${due.section.title} · due ${niceDate(d)} (${relativeDay(d, now)})'),
      onTap: () => openSection(context, due.section.id),
    );
  }
}
