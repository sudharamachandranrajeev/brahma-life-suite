// "Help me" everywhere (profile interview plan, Release 2): the same
// five-part help as the profile interview's "I can't answer this" on every
// warning, gap and stuck point (job fit, eligibility, interview practice
// feedback, form answers and advert criteria), with tailoring by employer
// style and by the advert; the advert's criteria mapped to the person's own
// evidence; and weak-spot coaching in the honest feedback format. The text
// is built in and works offline; the AI only adds ideas from the person's
// own evidence, and checks their own view of a weak spot, when it is set up.
import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/evidence.dart' show keywords;
import '../domain/interview_book.dart';
import '../domain/interview_help.dart';
import '../domain/profile_interview.dart';
import 'common.dart';
import 'kit/kit.dart';
import 'profile_interview_page.dart'
    show
        evidenceLinesProvider,
        interviewAnswersProvider,
        interviewLibraryProvider,
        interviewSettingsProvider,
        openProfileInterview;

/// The employer style last picked ('' to guess it from the job).
final interviewStyleProvider = FutureProvider<String>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.interviewStyle();
});

/// Everything the person has said that can back an answer: kept lines,
/// interview answers and stories, each with how sure it is.
final ownEvidenceProvider = FutureProvider<List<OwnEvidence>>((ref) async {
  final lines = await ref.watch(evidenceLinesProvider.future);
  final answers = await ref.watch(interviewAnswersProvider.future);
  final stories = await ref.watch(storiesProvider.future);
  return ownEvidence(lines: lines, answers: answers.values, stories: stories);
});

/// The part of [ownEvidenceProvider] that may be sent to an AI: without
/// the answers about gaps, a change of field and qualifications, and
/// without the stories' situations (see [ownEvidence]).
final aiEvidenceProvider = FutureProvider<List<OwnEvidence>>((ref) async {
  final lines = await ref.watch(evidenceLinesProvider.future);
  final answers = await ref.watch(interviewAnswersProvider.future);
  final stories = await ref.watch(storiesProvider.future);
  return ownEvidence(lines: lines, answers: answers.values, stories: stories, forAi: true);
});

/// The person's own views of their weak spots.
final weakSpotViewsProvider = FutureProvider<Map<String, WeakSpotView>>((ref) async {
  ref.watch(revisionProvider);
  final library = await ref.watch(interviewLibraryProvider.future);
  return ref.watch(sessionProvider).book.weakSpotViews(library.weakSpots.map((w) => w.id));
});

/// Something offered in the help: the person's own evidence, a built-in
/// draft (Suggested) or an AI idea (Suggested). [source] is where it came
/// from (line, answer, story, cv, worklog, library, ai), [link] its link.
typedef HelpPick = ({String text, EvidenceTag tag, String source, String link});

Status tagStatus(EvidenceTag t) => switch (t) {
  EvidenceTag.said => Status.good,
  EvidenceTag.estimated => Status.warning,
  EvidenceTag.suggested => Status.info,
};

/// The five-part help sheet: what it asks, why it matters, how to answer,
/// where to find it, drafts and the person's own evidence to start from,
/// how to tailor it for the employer and the advert, ideas from the AI,
/// the hard rules, and where the advice comes from.
///
/// [chips] lays the starts out as the profile interview does: one tap
/// adds a start to the answer. Otherwise each start is a row with its tag,
/// and "Use this" when [onPick] is given. Suggested text has no copy
/// button: it is not used anywhere until the person confirms it.
class HelpMeSheet extends ConsumerStatefulWidget {
  const HelpMeSheet({
    super.key,
    required this.library,
    required this.help,
    required this.asks,
    this.title = 'Help me with this',
    this.detail = '',
    this.keyPrefix = 'help',
    this.style = 'nhs',
    this.saveStyle = false,
    this.picks = const [],
    this.chips = false,
    this.onPick,
    this.askIdeas,
    this.ideasNote = '',
    this.advert = const [],
    this.rules = const [],
    this.actions = const [],
    this.footnote = '',
  });

  final InterviewLibrary library;
  final LibraryQuestion help;
  final String asks, title, detail, keyPrefix, style, ideasNote, footnote;
  final List<HelpPick> picks;
  final bool chips;

  /// Whether a style picked here is kept as the default. Only where there
  /// is no job: a job's own style is guessed from it each time.
  final bool saveStyle;
  final void Function(HelpPick pick)? onPick;

  /// Asks the AI for ideas from the person's own evidence; null when the
  /// AI is off or not set up.
  final Future<List<String>> Function()? askIdeas;

  /// The advert's criteria that this point is about.
  final List<AdvertCriterion> advert;
  final List<RedLine> rules;
  final List<Widget> actions;

  @override
  ConsumerState<HelpMeSheet> createState() => _HelpMeSheetState();
}

class _HelpMeSheetState extends ConsumerState<HelpMeSheet> {
  late var _style = widget.style;
  List<String>? _ideas;
  var _asking = false;
  String? _error;

  Future<void> _askIdeas() async {
    setState(() {
      _asking = true;
      _error = null;
    });
    try {
      final ideas = await widget.askIdeas!();
      if (mounted) setState(() => _ideas = ideas);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  Future<void> _pickStyle(String id) async {
    setState(() => _style = id);
    if (widget.saveStyle) await ref.mutate((s) => s.book.setInterviewStyle(id));
  }

  Widget _row(HelpPick p) {
    final pick = widget.onPick;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusPill(p.tag.label, status: tagStatus(p.tag)),
          const SizedBox(width: 8),
          // Suggested text is not selectable: it is not copied anywhere
          // until the person confirms it.
          Expanded(child: p.tag == EvidenceTag.suggested ? Text(p.text) : SelectableText(p.text)),
          if (pick != null)
            TextButton(onPressed: () => pick(p), child: const Text('Use this'))
          else if (p.tag != EvidenceTag.suggested)
            IconButton(
              tooltip: 'Copy',
              onPressed: () => copyText(context, p.text),
              icon: const Icon(Icons.copy_outlined, size: 18),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.help;
    final lib = widget.library;
    final theme = Theme.of(context);
    Widget section(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
    final styles = <String>{
      for (final id in [...employerStyleIds, ...lib.styles.keys])
        if (lib.styles.containsKey(id) && q.tailoring.containsKey(id)) id,
    }.toList();
    final style = styles.contains(_style) ? _style : styles.firstOrNull;
    final guide = style == null ? null : lib.styleGuides[style];
    final own = [
      for (final p in widget.picks)
        if (p.source != 'library') p,
    ];
    final drafts = [
      for (final p in widget.picks)
        if (p.source == 'library') p,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      // Not a lazy list: the help is short, and every part is there to find.
      builder: (context, scroll) => SingleChildScrollView(
        key: ValueKey('${widget.keyPrefix}.helpSheet'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            section(
              'What it asks',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SelectableText(widget.asks),
                  if (widget.detail.isNotEmpty) ...[const SizedBox(height: 4), SelectableText(widget.detail)],
                ],
              ),
            ),
            section('Why it matters', Text(q.why)),
            section('How to answer', Text(q.how)),
            section(
              'Where to find it',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final w in q.where) Text('• $w')],
              ),
            ),
            if (widget.chips && widget.picks.isNotEmpty)
              section(
                'If true for you, pick one',
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in widget.picks)
                      ActionChip(label: Text(p.text), onPressed: () => widget.onPick?.call(p)),
                  ],
                ),
              ),
            if (!widget.chips && own.isNotEmpty)
              section(
                'From your own records',
                Column(
                  key: ValueKey('${widget.keyPrefix}.own'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final p in own) _row(p)],
                ),
              ),
            if (!widget.chips && drafts.isNotEmpty)
              section(
                'Draft answers to start from',
                Column(
                  key: ValueKey('${widget.keyPrefix}.drafts'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Fill in the [brackets] with what is true for you. A draft stays Suggested, and goes on '
                      'no CV or form, until you confirm it.',
                    ),
                    const SizedBox(height: 8),
                    for (final p in drafts) _row(p),
                  ],
                ),
              ),
            if (style != null)
              section(
                'How to tailor it',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final id in styles)
                          ChoiceChip(
                            key: ValueKey('${widget.keyPrefix}.style.$id'),
                            label: Text(lib.styles[id] ?? id),
                            selected: id == style,
                            onSelected: (_) => _pickStyle(id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${lib.styles[style] ?? style}: ${q.tailoring[style]}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (guide != null && guide.checklist.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text('A strong application for this kind of employer:'),
                      for (final c in guide.checklist) Text('• $c'),
                    ],
                    if (widget.advert.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text('This advert asks for:'),
                      for (final c in widget.advert)
                        Text('• ${c.text} (${c.essential ? 'essential' : 'desirable'})'),
                    ],
                    const SizedBox(height: 6),
                    for (final id in styles)
                      if (id != style)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('${lib.styles[id] ?? id}: ${q.tailoring[id]}'),
                        ),
                  ],
                ),
              ),
            if (widget.askIdeas != null)
              section(
                'Ideas from your own records',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.ideasNote.isNotEmpty
                          ? widget.ideasNote
                          : 'The AI suggests starts from your own records only. Each is marked Suggested until '
                                'you confirm it is true.',
                    ),
                    const SizedBox(height: 8),
                    if (_ideas == null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: ValueKey('${widget.keyPrefix}.ideas'),
                          onPressed: _asking ? null : _askIdeas,
                          icon: _asking
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.lightbulb_outline),
                          label: Text(_asking ? 'Asking the AI…' : 'Suggest from my records'),
                        ),
                      )
                    else if (_ideas!.isEmpty)
                      const Text('Nothing in your records fits this yet. Try "Where to find it" above.')
                    else if (widget.chips)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final i in _ideas!)
                            ActionChip(
                              avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
                              label: Text('Suggested: $i'),
                              onPressed: () => widget.onPick?.call((
                                text: i,
                                tag: EvidenceTag.suggested,
                                source: 'ai',
                                link: 'ai:ideas',
                              )),
                            ),
                        ],
                      )
                    else
                      for (final i in _ideas!)
                        _row((text: i, tag: EvidenceTag.suggested, source: 'ai', link: 'ai:ideas')),
                    if (_error != null) ...[
                      const SizedBox(height: 4),
                      Text('The AI could not help just now: $_error. Everything else here works without it.'),
                    ],
                  ],
                ),
              ),
            if (widget.rules.isNotEmpty)
              section(
                'Rules Udyoga keeps here',
                Column(
                  key: ValueKey('${widget.keyPrefix}.rules'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final r in widget.rules) Text('• ${r.rule}. ${r.detail}')],
                ),
              ),
            section(
              'Where this advice comes from',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (q.framework.isNotEmpty) Text(q.framework),
                  Text('Evidence: ${q.evidence.label}.', key: ValueKey('${widget.keyPrefix}.evidence')),
                  for (final s in q.sources) _SourceLink(s),
                  if (guide != null) ...[
                    const SizedBox(height: 4),
                    Text('The tailoring (${lib.styles[style] ?? style}) draws on ${guide.framework}.'),
                    Text(
                      'Evidence for this tailoring: ${guide.evidence.label}.',
                      key: ValueKey('${widget.keyPrefix}.styleEvidence'),
                    ),
                    for (final s in guide.sources) _SourceLink(s),
                  ],
                ],
              ),
            ),
            if (widget.actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: widget.actions),
            if (widget.footnote.isNotEmpty) ...[const SizedBox(height: 4), Text(widget.footnote)],
          ],
        ),
      ),
    );
  }
}

class _SourceLink extends StatelessWidget {
  const _SourceLink(this.source);
  final HelpSource source;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
    onPressed: () => openLink(context, source.url),
    child: Text(source.title),
  );
}

/// The advert's criteria that [asks] is about.
List<AdvertCriterion> relatedCriteria(String asks, List<AdvertCriterion> criteria) {
  final want = keywords(asks);
  return [
    for (final c in criteria)
      if (keywords(c.text).intersection(want).isNotEmpty) c,
  ].take(4).toList();
}

/// Opens the help for [point]. [onUse] puts a picked start where the
/// person is writing (a form answer); without it, starts can be read and
/// the person's own confirmed lines copied.
Future<void> openHelpMe(
  BuildContext context,
  WidgetRef ref,
  HelpPoint point, {
  void Function(HelpPick pick)? onUse,
}) async {
  final library = await ref.read(interviewLibraryProvider.future);
  final help = library.helpById(point.helpId);
  if (help == null || !context.mounted) return;
  final own = await ref.read(ownEvidenceProvider.future);
  final forAi = await ref.read(aiEvidenceProvider.future);
  final saved = await ref.read(interviewStyleProvider.future);
  final profile = await ref.read(profileProvider.future);
  final advisor = ref.read(advisorProvider).value;
  final aiOn = advisor != null && (ref.read(interviewSettingsProvider).value?.ai ?? true);
  final criteria = point.advert.isEmpty ? const <AdvertCriterion>[] : advertCriteria(point.advert);
  final about = '${point.asks} ${point.detail}';
  final sent = [for (final e in matchEvidence(about, forAi)) withoutContacts(e.text, profile: profile)];
  // A job's style is guessed from it; the one picked is the default only
  // where there is no job.
  final hasJob = '${point.jobTitle}${point.employer}${point.advert}'.trim().isNotEmpty;
  final fromAdvert = point.helpId == 'help.advert.criterion';
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => HelpMeSheet(
      library: library,
      help: help,
      asks: point.asks,
      detail: point.detail,
      style: point.style.isEmpty && !hasJob && saved.isNotEmpty ? saved : point.guessedStyle,
      saveStyle: !hasJob,
      picks: [
        for (final e in helpDrafts(help, about, own)) (text: e.text, tag: e.tag, source: e.source, link: ''),
      ],
      advert: relatedCriteria(about, criteria),
      rules: helpRules[point.helpId] ?? const [],
      onPick: onUse == null
          ? null
          : (p) {
              Navigator.of(sheet).pop();
              onUse(p);
            },
      ideasNote:
          'The AI is sent this point, the job title and employer, and your own records that fit it, with '
          'your name, e-mail addresses, phone numbers and links taken out. Your answers about gaps, a '
          'change of field and qualifications, and what your stories say about other people, are never '
          'sent. An idea that adds something your records do not say is left out; the rest are Suggested '
          'until you confirm them.',
      askIdeas: !aiOn
          ? null
          : () async => checkedIdeas(
              await advisor.interviewIdeas(
                question: fromAdvert
                    ? 'Evidence for the criterion in the advert below'
                    : withoutContacts(about, profile: profile),
                advert: fromAdvert ? [withoutContacts(about, profile: profile)] : const [],
                jobTitle: point.jobTitle,
                employer: point.employer,
                evidence: sent,
              ),
              sent,
            ),
      footnote: 'This help is built in and works without the AI.',
    ),
  );
}

/// The "Help me" button for a stuck point.
class HelpMeButton extends ConsumerWidget {
  const HelpMeButton(this.point, {super.key, this.onUse, this.label = 'Help me'});
  final HelpPoint point;

  /// Puts a picked start where the person is writing; its source is 'ai'
  /// for an AI idea.
  final void Function(HelpPick pick)? onUse;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    key: ValueKey('helpMe.${point.helpId}.${point.asks.hashCode}'),
    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
    onPressed: () => openHelpMe(context, ref, point, onUse: onUse),
    icon: const Icon(Icons.support_outlined, size: 18),
    label: Text(label),
  );
}

// ---- The advert mapped to the person's evidence ----

/// The criteria the job's advert sets: from a role profile saved for this
/// job (checked by the person), else read from the advert on the device.
final advertCriteriaProvider = FutureProvider.family<({List<AdvertCriterion> criteria, String from}), Job>((
  ref,
  job,
) async {
  final roles = await ref.watch(roleProfilesProvider.future);
  final role = roles.where((r) => r.jobId == job.id && !r.deleted).firstOrNull;
  if (role != null) {
    final c = criteriaOfRole(InterviewBook.roleProfileOf(role));
    if (c.isNotEmpty) return (criteria: c, from: 'role');
  }
  return (criteria: advertCriteria(job.description), from: 'advert');
});

/// "What this advert asks for": each essential and desirable criterion
/// with the person's own written evidence under it, the ones with none
/// flagged, help on each, and a statement draft with one heading per
/// criterion. Shortlisters score only what is written.
class AdvertMapCard extends ConsumerWidget {
  const AdvertMapCard(this.job, {super.key});
  final Job job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = ref.watch(advertCriteriaProvider(job)).value;
    final own = ref.watch(ownEvidenceProvider).value;
    if (found == null || own == null || found.criteria.isEmpty) return const SizedBox.shrink();
    final map = mapAdvert(found.criteria, own);
    final unmet = unmetEssentials(map);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final t = Theme.of(context).textTheme;
    return SectionCard(
      key: const ValueKey('job.advertMap'),
      title: 'What this advert asks for',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Shortlisters score only what is written, one criterion at a time. Here is each criterion '
            '${found.from == 'role' ? 'from the role profile you checked' : 'Udyoga read from the advert'}, '
            'with your own evidence that fits it.',
          ),
          const SizedBox(height: 8),
          if (unmet.isNotEmpty)
            StatusLabel(
              Status.serious,
              unmet.length == 1
                  ? '1 essential criterion has no written evidence yet.'
                  : '${unmet.length} essential criteria have no written evidence yet.',
            ),
          const SizedBox(height: 8),
          for (final m in map)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill(
                        m.criterion.essential ? 'Essential' : 'Desirable',
                        status: m.criterion.essential ? Status.warning : Status.info,
                      ),
                      Text(m.criterion.text, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  for (final e in m.usable)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 2),
                      child: Text('${e.tag.label}: ${e.text}'),
                    ),
                  if (m.usable.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 2),
                      child: Text(
                        m.status.label,
                        style: t.bodySmall?.copyWith(
                          color: m.criterion.essential ? Status.serious.color : muted,
                        ),
                      ),
                    ),
                  for (final e in m.suggested)
                    if (m.usable.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 12, top: 2),
                        child: Text('Suggested: ${e.text}', style: TextStyle(color: muted)),
                      ),
                  if (m.status != CriterionStatus.written)
                    HelpMeButton(
                      HelpPoint(
                        'help.advert.criterion',
                        asks: m.criterion.text,
                        detail: m.criterion.essential ? 'Essential criterion.' : 'Desirable criterion.',
                        jobTitle: job.title,
                        employer: job.company,
                        advert: job.description,
                      ),
                    ),
                ],
              ),
            ),
          if (unmet.isNotEmpty)
            Text(
              '${RedLine.unmetEssential.rule}. ${RedLine.unmetEssential.detail}',
              key: const ValueKey('job.advertMap.rule'),
              style: t.bodySmall?.copyWith(color: muted),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('job.advertMap.copy'),
                onPressed: () => copyText(
                  context,
                  statementDraft(map),
                  what: 'Copied: one heading per criterion, with only your confirmed evidence under it.',
                ),
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Copy a statement outline'),
              ),
              TextButton(
                onPressed: () => openProfileInterview(context),
                child: const Text('Answer more in the profile interview'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---- Weak spots ----

/// The weak spots Udyoga can see in the person's own records.
final weakSpotsProvider = FutureProvider<List<WeakSpotFound>>((ref) async {
  final library = await ref.watch(interviewLibraryProvider.future);
  final profile = await ref.watch(profileProvider.future);
  final answers = await ref.watch(interviewAnswersProvider.future);
  final lines = await ref.watch(evidenceLinesProvider.future);
  return detectWeakSpots(
    library: library,
    profile: profile,
    answers: answers.values,
    lines: lines,
    today: today(),
  );
});

/// The profile interview's weak-spot coaching: the weak spots Udyoga sees,
/// and any other the person picks, each opening the honest feedback.
class WeakSpotsCard extends ConsumerWidget {
  const WeakSpotsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(interviewLibraryProvider).value;
    final found = ref.watch(weakSpotsProvider).value;
    final views = ref.watch(weakSpotViewsProvider).value ?? const {};
    if (library == null || found == null || library.weakSpots.isEmpty) return const SizedBox.shrink();
    final seen = {for (final f in found) f.id};
    return SectionCard(
      key: const ValueKey('interview.weakSpots'),
      title: 'Weak spots and how to tell them',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Honest feedback on your application, never on you: the weak spot, how a panel is likely to '
            'read it, an honest way to tell it, one thing to do, and why you can reach the standard. Then '
            'your own view.',
          ),
          const SizedBox(height: 8),
          if (found.isEmpty) const Text('Udyoga sees no weak spots in your records just now.'),
          for (final f in found)
            if (library.weakSpot(f.id) case final w?)
              ListTile(
                key: ValueKey('interview.weakSpot.${w.id}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(views.containsKey(w.id) ? Icons.check_circle_outline : Icons.flag_outlined),
                title: Text(w.title),
                subtitle: Text(f.about),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openWeakSpot(context, ref, w, about: f.about),
              ),
          const Subhead('Something else you are worried about'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in library.weakSpots)
                if (!seen.contains(w.id))
                  ActionChip(
                    key: ValueKey('interview.weakSpot.pick.${w.id}'),
                    label: Text(w.title),
                    onPressed: () => openWeakSpot(context, ref, w),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> openWeakSpot(BuildContext context, WidgetRef ref, WeakSpotGuide w, {String about = ''}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WeakSpotSheet(w, about: about),
    );

/// The honest feedback on one weak spot, then the person's own view, kept
/// unless it crosses a hard rule, with an optional AI check of it for
/// truthfulness and realism against their evidence.
class WeakSpotSheet extends ConsumerStatefulWidget {
  const WeakSpotSheet(this.spot, {super.key, this.about = ''});
  final WeakSpotGuide spot;
  final String about;

  @override
  ConsumerState<WeakSpotSheet> createState() => _WeakSpotSheetState();
}

class _WeakSpotSheetState extends ConsumerState<WeakSpotSheet> {
  final _view = TextEditingController();
  var _loaded = false;
  List<RedLine> _declined = const [];
  List<RedLine> _checks = const [];
  ({List<String> truth, List<String> realism})? _ai;
  var _asking = false;
  var _saved = false;
  String? _error;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  Future<String> _evidence() async {
    final own = await ref.read(ownEvidenceProvider.future);
    final profile = await ref.read(profileProvider.future);
    return [
      for (final e in own)
        if (e.tag != EvidenceTag.suggested) e.text,
      // What the profile says (jobs and their dates, qualifications, the
      // right to work) backs a view that names them, and so does what
      // Udyoga itself said about this weak spot; nothing here is sent
      // anywhere.
      if (widget.about.isNotEmpty) widget.about,
      for (final x in profile.experience) '${x.title} ${x.organisation} ${x.start} ${x.end}',
      for (final ed in profile.education) '${ed.qualification} ${ed.institution} ${ed.year}',
      ...profile.certifications,
      ...profile.rights.passports,
      for (final r in profile.rights.rightToWork) '${r.country} ${r.status} ${r.until ?? ''} ${r.notes}',
    ].join('\n');
  }

  Future<void> _keep() async {
    final view = _view.text.trim();
    if (view.isEmpty) return;
    final evidence = await _evidence();
    final declined = await ref.mutate(
      (s) => s.book.saveWeakSpotView(widget.spot.id, view, evidence: evidence),
    );
    if (!mounted) return;
    setState(() {
      _declined = declined;
      _saved = declined.isEmpty;
      _checks = declined.isEmpty ? narrativeChecks(view, evidence) : const [];
    });
  }

  Future<void> _check() async {
    final advisor = ref.read(advisorProvider).value;
    final view = _view.text.trim();
    if (advisor == null || view.isEmpty) return;
    setState(() {
      _asking = true;
      _error = null;
    });
    try {
      final profile = await ref.read(profileProvider.future);
      final own = await ref.read(aiEvidenceProvider.future);
      final r = await advisor.weakSpotCheck(
        weakSpot: widget.spot.title,
        view: withoutContacts(view, profile: profile),
        evidence: [
          for (final e in matchEvidence('${widget.spot.title} $view', own, limit: 8))
            if (e.tag != EvidenceTag.suggested) withoutContacts(e.text, profile: profile),
        ],
      );
      if (mounted) setState(() => _ai = r);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.spot;
    final theme = Theme.of(context);
    final views = ref.watch(weakSpotViewsProvider).value;
    if (!_loaded && views != null) {
      _loaded = true;
      _view.text = views[w.id]?.view ?? '';
    }
    final settings = ref.watch(interviewSettingsProvider).value;
    final aiOn = ref.watch(advisorProvider).value != null && (settings?.ai ?? true);
    Widget section(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (context, scroll) => SingleChildScrollView(
        key: const ValueKey('weakSpot.sheet'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(w.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            section('The weak spot', Text([w.spot, if (widget.about.isNotEmpty) widget.about].join(' '))),
            section('How a panel is likely to read it', Text(w.panel)),
            section(
              'An honest way to tell it',
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusPill(EvidenceTag.suggested.label, status: Status.info),
                  const SizedBox(width: 8),
                  Expanded(child: Text(w.alternative)),
                ],
              ),
            ),
            section('One thing to do', Text(w.action)),
            section('You can reach this standard', Text(w.reach)),
            section(
              'Where this advice comes from',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Evidence: ${w.evidence.label}.', key: const ValueKey('weakSpot.evidence')),
                  for (final s in w.sources) _SourceLink(s),
                ],
              ),
            ),
            if (helpRules[w.id] case final rules? when rules.isNotEmpty)
              section(
                'Rules Udyoga keeps here',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final r in rules) Text('• ${r.rule}. ${r.detail}')],
                ),
              ),
            section(
              'Your own view',
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'How would you explain it? Your view is kept for you and synced. It is yours: Udyoga only '
                    'declines one that would make your history untrue.',
                  ),
                  const SizedBox(height: 8),
                  Field(_view, 'My view', lines: 4),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('weakSpot.keep'),
                        onPressed: _keep,
                        child: const Text('Keep my view'),
                      ),
                      if (aiOn)
                        OutlinedButton.icon(
                          key: const ValueKey('weakSpot.check'),
                          onPressed: _asking ? null : _check,
                          icon: const Icon(Icons.fact_check_outlined),
                          label: Text(_asking ? 'Asking the AI…' : 'Check it with the AI'),
                        ),
                    ],
                  ),
                  if (aiOn)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'The check sends your view and the records of yours that fit it, with your name, '
                        'e-mail addresses, phone numbers and links taken out. It never rewrites your view.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  if (_saved) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Kept.')),
                  for (final r in _declined)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: KeyedSubtree(
                        key: ValueKey('weakSpot.declined.${r.name}'),
                        child: StatusLabel(
                          Status.serious,
                          'Udyoga did not keep this: ${r.rule}. ${r.detail}',
                        ),
                      ),
                    ),
                  for (final r in _checks)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: StatusLabel(Status.warning, 'Check this before you use it: ${r.rule}.'),
                    ),
                  if (_ai case final ai?) ...[
                    if (ai.truth.isEmpty && ai.realism.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('The AI found nothing your evidence does not back.'),
                      ),
                    for (final n in ai.truth)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('Your evidence does not show: $n'),
                      ),
                    for (final n in ai.realism)
                      Padding(padding: const EdgeInsets.only(top: 6), child: Text('A panel may doubt: $n')),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('The AI could not check it just now: $_error. Your view is kept as it is.'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
