import 'dart:convert';
import 'dart:typed_data';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/check_in_reminder.dart';
import '../app/providers.dart';
import '../db/database.dart';
import '../domain/companion.dart';
import '../domain/companion_book.dart';
import '../domain/evidence.dart';
import '../domain/json.dart';
import '../domain/vidya_link.dart';
import '../domain/work_log.dart';
import 'common.dart';
import 'story_editor.dart';

/// The candidate's coach: the daily check-in, questions that keep the
/// profile true, interview readiness from the story bank, and the documents
/// Udyoga reads.
class CoachPage extends ConsumerWidget {
  const CoachPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = today();
    final journal = ref.watch(journalProvider).value ?? const <CheckIn>[];
    final todays = journal.where((c) => c.day == day).firstOrNull;
    final questions = (ref.watch(questionsProvider).value ?? const <ProfileQuestion>[])
        .where((q) => q.status == 'open')
        .toList();
    final pending = (ref.watch(questionsProvider).value ?? const <ProfileQuestion>[])
        .where((q) => q.status == 'answered' && !q.applied)
        .length;
    final stories = ref.watch(storiesProvider).value ?? const <Story>[];
    return PageScaffold(
      title: 'Coach',
      banner: 'page.coach',
      children: [
        _CheckInCard(todays, key: ValueKey(todays?.id)),
        SectionCard(
          title: 'Confirm your profile',
          trailing: pending == 0
              ? null
              : FilledButton.tonalIcon(
                  icon: const Icon(Icons.how_to_reg_outlined),
                  label: Text('Update profile ($pending)'),
                  onPressed: () => _apply(context, ref),
                ),
          child: questions.isEmpty
              ? const Text(
                  'Nothing to confirm. Questions appear here when your documents disagree with each other or with '
                  'your profile.',
                )
              : Column(children: [for (final q in questions) ProfileQuestionTile(q, key: ValueKey(q.id))]),
        ),
        _Readiness(stories),
        EvidenceCoverage(stories),
        _StoryBank(stories),
        const _WorkLogCard(),
        const _Documents(),
        const _VidyaCard(),
        if (journal.any((c) => c.entry.isNotEmpty))
          SectionCard(
            title: 'Past check-ins',
            child: Column(
              children: [
                for (final c in journal.where((c) => c.entry.isNotEmpty).take(14))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.prompt),
                    subtitle: Text(
                      '${niceDate(c.day)}: ${c.entry}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static Future<void> _apply(BuildContext context, WidgetRef ref) async {
    final n = await runAi(
      context,
      title: 'Updating your profile',
      task: (_) async {
        final r = await (await companionOf(ref)).applyAnswers();
        ref.changed();
        return r;
      },
    );
    if (n != null && context.mounted) {
      showMessage(context, n == 0 ? 'Add an AI key in Settings first.' : 'Profile updated with $n answers.');
    }
  }
}

/// Today's question and the answer box.
class _CheckInCard extends ConsumerStatefulWidget {
  const _CheckInCard(this.checkIn, {super.key});
  final CheckIn? checkIn;

  @override
  ConsumerState<_CheckInCard> createState() => _CheckInCardState();
}

class _CheckInCardState extends ConsumerState<_CheckInCard> {
  late final answer = TextEditingController(text: widget.checkIn?.entry ?? '');
  var busy = false;

  @override
  void dispose() {
    answer.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => busy = true);
    try {
      await (await companionOf(ref)).today(today(), at: nowLocal());
      ref.changed();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save(CheckIn c) async {
    if (answer.text.trim().isEmpty) return;
    final digest = await runAi(
      context,
      title: 'Saving your check-in',
      status: 'Looking for stories and wins in your answer…',
      task: (_) async {
        final d = await (await companionOf(ref)).answer(c, answer.text, today: today(), at: nowLocal());
        ref.changed();
        ref.syncReminders().ignore();
        return d ?? const CheckInDigest();
      },
    );
    if (digest == null || !mounted) return;
    showMessage(
      context,
      digest.isEmpty
          ? 'Saved. Thank you.'
          : 'Saved: ${digest.stories.length} stories, ${digest.achievements.length} wins, '
                '${digest.skills.length} skills added for you to check.',
    );
    await ref.askForReminderOnce();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkIn;
    final settings = ref.watch(checkInSettingsProvider).value;
    final digest = c == null || c.digest.isEmpty ? null : CheckInDigest.fromJson(decodeObject(c.digest));
    final nudge = captureNudgeDue(
      ref.watch(storiesProvider).value ?? const [],
      wins: ref.watch(growthProvider).value ?? const [],
      today: today(),
    );
    final log = ref.watch(workLogProvider).value?.log;
    final logged = log == null ? const <WorkLogEntry>[] : loggedOn(log, today());
    final fromSachiva = logged.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Logged in Sachiva today', style: Theme.of(context).textTheme.labelLarge),
                for (final e in logged) Text('• ${e.text}'),
              ],
            ),
          );
    return SectionCard(
      title: "Today's check-in",
      trailing: settings == null ? null : Text('Every day at ${settings.time}'),
      child: c == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?fromSachiva,
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wb_twilight_outlined),
                    label: Text(logged.isEmpty ? 'How was your day?' : 'Anything the log leaves out?'),
                    onPressed: busy ? null : _start,
                  ),
                ),
                if (nudge)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: CaptureStoryNudge(onTap: () => captureHandled(context, ref)),
                  ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?fromSachiva,
                Text(c.prompt, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Field(
                  answer,
                  'Your answer',
                  lines: 4,
                  helper: 'A few sentences is plenty. Leave out patient and customer names.',
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => _save(c),
                    child: Text(c.entry.isEmpty ? 'Save' : 'Save changes'),
                  ),
                ),
                if (digest != null && digest.summary.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(digest.summary, style: Theme.of(context).textTheme.bodySmall),
                ],
                if (nudge) CaptureStoryNudge(onTap: () => captureHandled(context, ref)),
              ],
            ),
    );
  }
}

/// The weekly two-minute prompt (plan C3, in place of B5's monthly one):
/// nothing was captured in the last 7 days, so the check-in asks what you
/// handled. The tile goes once a win is saved, so the page opens the
/// capture from its own context, not the tile's.
class CaptureStoryNudge extends StatelessWidget {
  const CaptureStoryNudge({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: const ValueKey('capture-story-nudge'),
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.auto_stories_outlined),
    title: const Text(handledTitle),
    subtitle: const Text(handledLine),
    onTap: onTap,
  );
}

/// One question about the profile: pick a choice, type an answer or skip.
/// Shown on the Coach page and, for the first open ones, on Today.
class ProfileQuestionTile extends ConsumerWidget {
  const ProfileQuestionTile(this.q, {super.key});
  final ProfileQuestion q;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choices = decodeList(q.choices).whereType<String>().toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(q.question, style: Theme.of(context).textTheme.titleSmall),
          if (q.why.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(q.why, style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in choices) ActionChip(label: Text(c), onPressed: () => _answer(ref, c)),
              ActionChip(
                avatar: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Type an answer'),
                onPressed: () => _type(context, ref),
              ),
              TextButton(
                onPressed: () => ref.mutate((s) => s.book.dismissQuestion(q, today: today())),
                child: const Text('Not relevant'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _answer(WidgetRef ref, String answer) =>
      ref.mutate((s) => s.book.answerQuestion(q, answer, today: today()));

  Future<void> _type(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController();
    await showFormDialog(
      context,
      title: q.topic,
      fields: (_) => [
        Text(q.question),
        const SizedBox(height: 12),
        Field(c, 'Answer', autofocus: true, lines: 2),
      ],
      onSave: () async {
        if (c.text.trim().isEmpty) return 'Type your answer, or press Cancel.';
        await _answer(ref, c.text);
        return null;
      },
    );
  }
}

/// How ready the candidate is to answer each competency at interview, and
/// how that has changed over the last 30 days (from the daily snapshots).
class _Readiness extends ConsumerWidget {
  const _Readiness(this.stories);
  final List<Story> stories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = readiness(CompanionBook.tally(stories));
    final history = ref.watch(readinessHistoryProvider).value ?? const {};
    final trend = readinessTrend(history, ready, day: today());
    String change(int n) => n > 0 ? '+$n' : '$n';
    final overall = overallReadiness(ready);
    final was = trend == null ? null : overallReadiness(history[trend.since]!);
    return SectionCard(
      title: 'Interview readiness',
      hint: 'coach.readiness',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (was) {
            null => 'Overall $overall% ready. Your trend shows here from tomorrow.',
            final w when w == overall => 'Overall $overall% ready, the same as on ${niceDate(trend!.since)}.',
            final w =>
              'Overall $overall% ready, ${overall > w ? 'up' : 'down'} ${(overall - w).abs()} '
                  'since ${niceDate(trend!.since)}.',
          }, style: Theme.of(context).textTheme.bodySmall),
          for (final e in ready.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(flex: 3, child: Text(competencyNames[e.key]!)),
                  Expanded(
                    flex: 2,
                    child: Semantics(
                      label: '${competencyNames[e.key]} ${e.value}% ready',
                      child: LinearProgressIndicator(value: e.value / 100, minHeight: 8),
                    ),
                  ),
                  SizedBox(width: 48, child: Text('${e.value}%', textAlign: TextAlign.end)),
                  if (trend != null)
                    SizedBox(
                      width: 44,
                      child: Semantics(
                        label: '${change(trend.change[e.key] ?? 0)} since ${niceDate(trend.since)}',
                        child: Text(
                          change(trend.change[e.key] ?? 0),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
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

/// The candidate's stories: check each one, edit it, or remove it.
class _StoryBank extends ConsumerWidget {
  const _StoryBank(this.stories);
  final List<Story> stories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uses = ref.watch(storyUsesProvider).value ?? const <StoryUse>[];
    final day = today();
    return SectionCard(
      title: 'Your stories',
      trailing: IconButton(
        icon: const Icon(Icons.add),
        tooltip: 'Capture a story',
        onPressed: () => editStory(context, ref, null),
      ),
      child: stories.isEmpty
          ? const Text(
              'Stories come from your check-ins and documents. Each one is an answer ready for interview.',
            )
          : Column(
              children: [
                for (final s in stories)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      s.confirmed ? Icons.verified_outlined : Icons.pending_outlined,
                      semanticLabel: s.confirmed ? 'Checked' : 'Draft',
                    ),
                    title: Text(s.title),
                    subtitle: Text(
                      [
                        CompanionBook.competenciesOf(s).map((c) => competencyNames[c]).join(', '),
                        if ((s.happened ?? '').isNotEmpty) niceDate(s.happened!),
                        if (tagsOf(s).isNotEmpty) '${tagsOf(s).length} standards',
                        if (s.source == 'practice') 'From practice',
                        if (s.source == sachivaSource)
                          (importedOf(s)?.gone ?? false)
                              ? 'From Sachiva, no longer in Sachiva'
                              : 'From Sachiva',
                        if (!s.confirmed && (importedOf(s)?.questions.length ?? 0) > 0)
                          '${importedOf(s)!.questions.length} to answer',
                        if (decodeList(s.criteria).isNotEmpty)
                          'Evidenced: ${strs(decodeList(s.criteria)).join('; ')}',
                        if (usedInLines(uses, s.id) case final u when u.isNotEmpty) 'Used in: ${u.first}',
                        if (needsRefresh(s, today: day)) 'Over a year old: refresh the details',
                        if (!s.confirmed) 'Draft: check it is true as written',
                      ].where((t) => t.isNotEmpty).join(' · '),
                    ),
                    onTap: () => editStory(context, ref, s),
                  ),
              ],
            ),
    );
  }
}

/// Coverage of one framework (or a role's person specification): each item
/// with no story, some evidence, or two or more confirmed stories. A gap
/// opens a new story already tagged with it.
class EvidenceCoverage extends ConsumerStatefulWidget {
  const EvidenceCoverage(this.stories, {super.key});
  final List<Story> stories;

  @override
  ConsumerState<EvidenceCoverage> createState() => _EvidenceCoverageState();
}

class _EvidenceCoverageState extends ConsumerState<EvidenceCoverage> {
  String _framework = nhsValuesFramework.id;

  @override
  Widget build(BuildContext context) {
    final roles = roleFrameworks(ref.watch(roleProfilesProvider).value ?? const []);
    final all = [...evidenceFrameworks, competencyFramework, ...roles];
    final f = all.where((x) => x.id == _framework).firstOrNull ?? all.first;
    final muted = Theme.of(context).textTheme.bodySmall;
    final rows = coverageOf(f, widget.stories);
    final ready = rows.where((r) => r.level == CoverageLevel.ready).length;
    return SectionCard(
      title: 'Evidence coverage',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Choice<String>(
            key: ValueKey('coverage-${f.id}'),
            label: 'Framework',
            value: f.id,
            options: {for (final x in all) x.id: x.name},
            onChanged: (v) => setState(() => _framework = v),
          ),
          if (f.about.isNotEmpty) Text(f.about, style: muted),
          if (f.note.isNotEmpty) Text(f.note, style: muted),
          Text('$ready of ${rows.length} ready. Tap a gap to add a story for it.', style: muted),
          const SizedBox(height: 4),
          for (final r in rows)
            ListTile(
              key: ValueKey('coverage-item-${r.item.id}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(switch (r.level) {
                CoverageLevel.none => Icons.radio_button_unchecked,
                CoverageLevel.some => Icons.timelapse_outlined,
                CoverageLevel.ready => Icons.check_circle_outline,
              }, semanticLabel: r.level.label),
              title: Text(r.item.title),
              subtitle: Text([if (r.item.area.isNotEmpty) r.item.area, r.summary].join(' · ')),
              trailing: r.level == CoverageLevel.ready ? null : const Icon(Icons.add),
              onTap: r.level == CoverageLevel.ready
                  ? null
                  : () => editStory(
                      context,
                      ref,
                      null,
                      tags: f.id == competencyFramework.id ? const [] : [StoryTag(f.id, r.item.id)],
                      competencies: f.id == competencyFramework.id ? [r.item.id] : const [],
                    ),
            ),
        ],
      ),
    );
  }
}

/// Sachiva's work log: where it comes from, CV lines from its totals and
/// its best milestones. Nothing is added to the profile by itself.
class _WorkLogCard extends ConsumerWidget {
  const _WorkLogCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(workLogProvider).value;
    final profile = ref.watch(profileProvider).value;
    final have = {for (final a in profile?.achievements ?? const <String>[]) a.toLowerCase().trim()};
    final log = now?.log ?? const WorkLog();
    final bullets = cvBullets(log);
    final milestones = topAchievements(log);
    final drafts = (ref.watch(storiesProvider).value ?? const <Story>[])
        .where((s) => s.source == sachivaSource && !s.confirmed)
        .length;
    final theme = Theme.of(context);

    Widget line(String text) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(text),
      trailing: Wrap(
        children: [
          IconButton(
            icon: const Icon(Icons.content_copy),
            tooltip: 'Copy',
            onPressed: () => copyText(context, text),
          ),
          have.contains(text.toLowerCase())
              ? const IconButton(icon: Icon(Icons.check), tooltip: 'On your profile', onPressed: null)
              : IconButton(
                  icon: const Icon(Icons.playlist_add),
                  tooltip: 'Add to my profile',
                  onPressed: () async {
                    final added = await ref.mutate((s) => s.book.addAchievement(text));
                    if (context.mounted) {
                      showMessage(
                        context,
                        added ? 'Added to your achievements.' : 'Already on your profile.',
                      );
                    }
                  },
                ),
        ],
      ),
    );

    return SectionCard(
      title: 'From your Sachiva work log',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (now?.origin) {
            WorkLogOrigin.file => 'From the file you picked, as of ${niceDate(log.asOf)}.',
            WorkLogOrigin.sync => 'From Sachiva through sync, as of ${niceDate(log.asOf)}.',
            _ =>
              'In Sachiva, share your work log with Udyoga, then pick the file sachiva-work-log.json here. When '
                  'both apps sync with the same account, it arrives by itself. Its interview stories come into '
                  'your story bank as drafts to check.',
          }),
          if ((now?.unreadVersion ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Sachiva sent a newer kind of work log (version ${now!.unreadVersion}). Update Udyoga to read it; '
                'until then the last one it could read is used.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (drafts > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$drafts ${drafts == 1 ? 'story' : 'stories'} from Sachiva to check in Your stories. They count '
                'for readiness once you check them.',
              ),
            ),
          if (bullets.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('CV lines from your totals', style: theme.textTheme.titleSmall),
            for (final b in bullets) line(b.text),
          ],
          if (milestones.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Milestones', style: theme.textTheme.titleSmall),
            for (final a in milestones) line(a.title),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                icon: const Icon(Icons.file_open_outlined),
                label: const Text("Read Sachiva's work log"),
                onPressed: () => _pick(context, ref),
              ),
              if (now?.origin == WorkLogOrigin.file)
                OutlinedButton.icon(
                  icon: const Icon(Icons.link_off),
                  label: const Text('Stop reading the file'),
                  onPressed: () => ref.mutate((s) => s.book.setWorkLogPath(null)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: "Sachiva's work log (sachiva-work-log.json)",
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null) return;
    final r = await ref.mutate((s) async {
      await s.book.setWorkLogPath(path);
      return s.book.refreshWorkLog(today: today());
    });
    if (!context.mounted) return;
    showMessage(context, switch (r.file) {
      WorkLogFileRead.read =>
        'Read. ${r.stories.added} new ${r.stories.added == 1 ? 'story' : 'stories'} to check, '
            '${r.stories.updated} updated.',
      WorkLogFileRead.newerVersion => 'This work log is from a newer Sachiva. Update Udyoga to read it.',
      WorkLogFileRead.missing => 'Could not open that file.',
      _ => 'That file is not a Sachiva work log.',
    });
  }
}

/// Folders on this device that Udyoga reads, and what it found in them.
class _Documents extends ConsumerWidget {
  const _Documents();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(documentFoldersProvider).value ?? const <String>[];
    final docs = ref.watch(documentsProvider).value ?? const <CareerDocument>[];
    final onStart = ref.watch(documentScanProvider);
    final readNew = ref.watch(readNewDocumentsProvider).value ?? false;
    return SectionCard(
      title: 'Your documents',
      hint: 'coach.folders',
      trailing: folders.isEmpty
          ? null
          : FilledButton.tonalIcon(
              icon: const Icon(Icons.manage_search),
              label: const Text('Read now'),
              onPressed: () => _scan(context, ref, folders),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final f in folders)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_outlined),
              title: Text(f),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Stop reading this folder',
                onPressed: () => ref.mutate((s) => s.book.setDocumentFolders([...folders]..remove(f))),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Add a folder'),
              onPressed: () async {
                final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Folder with your documents');
                if (dir == null || folders.contains(dir)) return;
                await ref.mutate((s) => s.book.setDocumentFolders([...folders, dir]));
                if (context.mounted) await _scan(context, ref, [...folders, dir]);
              },
            ),
          ),
          if (folders.isNotEmpty) ...[
            Text(
              onStart.isEmpty ? 'Udyoga looks through these folders once a day when it starts.' : onStart,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: readNew,
              onChanged: (v) => ref.mutate((s) => s.book.setReadNewDocuments(v)),
              title: const Text('Read new documents automatically'),
              subtitle: const Text(
                'New files in your folders are then sent to your AI to read when Udyoga starts.',
              ),
            ),
          ],
          if (docs.isNotEmpty) const Divider(),
          for (final d in docs)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: d.use,
              onChanged: (v) => ref.mutate((s) => s.book.setDocumentUse(d, v)),
              title: Text(d.name),
              subtitle: Text(
                d.analysed == null
                    ? 'Not read yet'
                    : '${documentKinds[d.kind] ?? d.kind}${d.summary.isEmpty ? '' : ': ${d.summary}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  static Future<void> _scan(BuildContext context, WidgetRef ref, List<String> folders) async {
    final r = await runAi(
      context,
      title: 'Reading your documents',
      status: 'Looking through your folders…',
      task: (progress) async {
        final report = await (await companionOf(ref)).scan(folders, today: today(), onProgress: progress);
        ref.read(documentScanProvider.notifier).readNow();
        ref.changed();
        return report;
      },
    );
    if (r != null && context.mounted) showMessage(context, r.summary);
  }
}

/// The plan as sent, and what Vidya reports, re-read after every write
/// and every sync that brings changes.
final _vidyaBridgeProvider = FutureProvider<(VidyaBridge, ({int learning, int skills}))>((ref) async {
  ref.watch(revisionProvider);
  final book = ref.watch(sessionProvider).book;
  final bridge = await book.vidyaBridge();
  return (bridge, await book.vidyaNew(bridge.done));
});

/// The link with Vidya: what to learn and rehearse goes out as a study
/// plan; what was finished there comes back.
class _VidyaCard extends ConsumerWidget {
  const _VidyaCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(_vidyaBridgeProvider).value;
    final bridge = link?.$1;
    final fresh = link?.$2;
    return SectionCard(
      title: 'Learn and rehearse in Vidya',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'A study plan for Vidya from what you still need: a story for each competency, the gaps in your job '
            'assessments and your planned learning. Your stories become review cards. When Udyoga and Vidya sync '
            'with the same account, Send to Vidya puts it there and what you finish comes back here. Without '
            'sync, save or copy the plan and use Import a study plan in Vidya.',
          ),
          if (bridge?.sent case final sent?) ...[
            const SizedBox(height: 8),
            Text(
              'Sent to Vidya ${niceDate(sent.substring(0, 10))}. '
              '${bridge!.added ? 'Vidya has added it.' : 'Vidya adds it when you open Vidya and accept it.'}',
            ),
          ],
          if (fresh != null && fresh.learning + fresh.skills > 0) ...[
            const SizedBox(height: 8),
            Text(
              'From Vidya: ${fresh.learning} finished, ${fresh.skills} new skill${fresh.skills == 1 ? '' : 's'} '
              'not on your profile yet.',
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.download_done),
                label: const Text('Add to my profile'),
                onPressed: () async {
                  final r = await ref.mutate((s) => s.book.importVidya(bridge!.done, today: today()));
                  if (context.mounted) {
                    showMessage(
                      context,
                      '${r.learning} finished on Growth, ${r.skills} skills added to your profile.',
                    );
                  }
                },
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.send),
                label: Text(bridge?.sent == null ? 'Send to Vidya' : 'Send again'),
                onPressed: () async {
                  await ref.mutate((s) => s.book.sendToVidya(now: DateTime.now().toUtc().toIso8601String()));
                  if (!context.mounted) return;
                  showMessage(
                    context,
                    ref.read(syncProvider).phase == SyncPhase.signedOut
                        ? 'Kept for Vidya. It goes there once both apps sync with your account; until then, save '
                              'or copy the plan.'
                        : 'Sent. Vidya offers to add it the next time it opens.',
                  );
                },
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.save_alt),
                label: const Text('Save plan'),
                onPressed: () async {
                  final plan = await ref.read(sessionProvider).book.vidyaPlanNow();
                  if (!context.mounted) return;
                  await saveBytes(
                    context,
                    'udyoga-plan-${today()}.json',
                    Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(plan))),
                    mime: 'application/json',
                  );
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.content_copy),
                label: const Text('Copy plan'),
                onPressed: () async {
                  final plan = await ref.read(sessionProvider).book.vidyaPlanNow();
                  if (!context.mounted) return;
                  await copyText(context, jsonEncode(plan), what: 'Plan copied. Paste it into Vidya.');
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste what I finished'),
                onPressed: () => _import(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final text = TextEditingController();
    String? done;
    await showFormDialog(
      context,
      title: 'What you finished in Vidya',
      action: 'Import',
      fields: (_) => [
        const Text('In Vidya, open Portfolio and copy it as Markdown, then paste it here.'),
        Field(text, 'Vidya portfolio', lines: 8, autofocus: true),
      ],
      onSave: () async {
        final parsed = parseVidyaPortfolio(text.text);
        if (parsed.learning.isEmpty && parsed.skills.isEmpty) {
          return 'No finished learning or rated skills found. Paste the whole portfolio.';
        }
        final r = await ref.mutate((s) => s.book.importVidya(parsed, today: today()));
        done = '${r.learning} finished on Growth, ${r.skills} skills added to your profile.';
        return null;
      },
    );
    if (done != null && context.mounted) showMessage(context, done!);
  }
}
