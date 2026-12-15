// The profile interview (lib/domain/profile_interview.dart): one question
// on one card, five to a sitting, with help for every stuck point, three
// wordings to choose from and the evidence ledger. Reached from Profile
// (the Profile interview card) and Today (the next question).
import 'dart:async';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:interview_engine/interview_engine.dart' show AnswerCapture, AnswerListener, InterviewerVoice;

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import '../domain/profile_interview.dart';
import '../domain/work_log.dart';
import 'activity_ui.dart';
import 'common.dart';
import 'kit/kit.dart';
import 'spoken_round_page.dart' show spokenEnginesProvider;

/// The built-in question library; tests override it.
final interviewLibraryProvider = FutureProvider<InterviewLibrary>(
  (ref) async => InterviewLibrary.parse(await rootBundle.loadString(InterviewLibrary.assetPath)),
);

/// The interview's answers by id, re-read after every write.
final interviewAnswersProvider = FutureProvider<Map<String, InterviewAnswerRow>>((ref) async {
  ref.watch(revisionProvider);
  return {for (final a in await ref.watch(sessionProvider).book.interviewAnswers()) a.id: a};
});

/// The evidence ledger, newest first.
final evidenceLinesProvider = FutureProvider<List<EvidenceLineRow>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.evidenceLines();
});

/// The AI switch and the person's edits to the help.
final interviewSettingsProvider = FutureProvider<({bool ai, Map<String, HelpEdit> help})>((ref) async {
  ref.watch(revisionProvider);
  final book = ref.watch(sessionProvider).book;
  return (ai: await book.interviewAi(), help: await book.helpEdits());
});

/// Every question in order (see [interviewQueue]).
final interviewQueueProvider = FutureProvider<List<InterviewItem>>((ref) async {
  final library = await ref.watch(interviewLibraryProvider.future);
  final profile = await ref.watch(profileProvider.future);
  final old = await ref.watch(questionsProvider.future);
  final log = ref.watch(workLogProvider).value?.log;
  final answers = await ref.watch(interviewAnswersProvider.future);
  return interviewQueue(
    library,
    profile: profile,
    oldQuestions: old,
    workLog: log?.entries ?? const [],
    workLogBullets: log == null ? const [] : [for (final b in cvBullets(log)) b.text],
    month: today().substring(0, 7),
    knownSubjects: {for (final a in answers.values) a.subject},
  );
});

/// The next question to ask, or null when there is none (or the library
/// has not loaded).
final nextInterviewQuestionProvider = Provider<InterviewItem?>((ref) {
  final queue = ref.watch(interviewQueueProvider).value;
  final answers = ref.watch(interviewAnswersProvider).value;
  if (queue == null || answers == null) return null;
  return nextQuestions(queue, answers, n: 1).firstOrNull;
});

Status _tagStatus(EvidenceTag t) => switch (t) {
  EvidenceTag.said => Status.good,
  EvidenceTag.estimated => Status.warning,
  EvidenceTag.suggested => Status.info,
};

/// Answered and total questions in each layer, as one line each.
class _LayerProgress extends ConsumerWidget {
  const _LayerProgress();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(interviewQueueProvider).value ?? const [];
    final answers = ref.watch(interviewAnswersProvider).value ?? const {};
    final progress = layerProgress(queue, answers);
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (final l in InterviewLayer.values)
          if (progress[l]!.total > 0)
            SizedBox(
              width: 220,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l.label}: ${progress[l]!.answered} of ${progress[l]!.total} answered'
                    '${progress[l]!.later == 0 ? '' : ', ${progress[l]!.later} for later'}',
                    key: ValueKey('interview.progress.${l.name}'),
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(value: progress[l]!.answered / progress[l]!.total),
                ],
              ),
            ),
      ],
    );
  }
}

/// The Profile page's way in: progress and the button.
class ProfileInterviewCard extends ConsumerWidget {
  const ProfileInterviewCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(evidenceLinesProvider).value ?? const [];
    return SectionCard(
      title: 'Profile interview',
      hint: 'page.profileInterview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Udyoga asks about your jobs one question at a time, five at a sitting, and helps when you are '
            'stuck. Your answers become honest lines for your CV and applications.',
          ),
          const SizedBox(height: 12),
          const _LayerProgress(),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(lines.length == 1 ? '1 evidence line kept.' : '${lines.length} evidence lines kept.'),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('profile.interview'),
              onPressed: () => openProfileInterview(context),
              icon: const Icon(Icons.quiz_outlined),
              label: const Text('Profile interview'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's card: the next question, when there is one.
class InterviewTodayCard extends ConsumerWidget {
  const InterviewTodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = ref.watch(nextInterviewQuestionProvider);
    if (next == null) return const SizedBox.shrink();
    return SectionCard(
      title: 'Profile interview',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Next question: ${next.text}', key: const ValueKey('today.interview')),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => openProfileInterview(context), child: const Text('Answer it')),
          ),
        ],
      ),
    );
  }
}

void openProfileInterview(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ProfileInterviewPage()));

enum _Stage { ask, followUp, wordings, done }

class ProfileInterviewPage extends ConsumerStatefulWidget {
  const ProfileInterviewPage({super.key});

  @override
  ConsumerState<ProfileInterviewPage> createState() => _ProfileInterviewPageState();
}

class _ProfileInterviewPageState extends ConsumerState<ProfileInterviewPage> {
  List<InterviewItem>? _sitting;
  var _at = 0;
  var _stage = _Stage.ask;
  var _answered = 0, _later = 0, _skipped = 0;

  final _answer = TextEditingController();
  final _followUp = TextEditingController();
  final _line = TextEditingController();

  /// Ticked when the answer has an estimate in it ("Work out a number").
  var _estimate = false;

  /// The same for the follow-up being answered.
  var _followEstimate = false;

  /// While a save is running: its buttons are off, so a second press does
  /// not save twice.
  var _busy = false;

  /// Where a pick-from start came from (cv, worklog, ai), with its link.
  var _source = 'you';
  var _sourceLink = '';

  String? _answerId;
  var _followUps = <String>[];
  var _fAt = 0;
  final _followAnswers = <String>[];
  ({List<String> followUps, Wordings wordings, String check})? _ai;
  var _declined = <String, List<RedLine>>{};
  Wordings _wordings = const Wordings();
  var _version = 'plain';
  var _confirmed = false;

  AnswerCapture? _capture;
  StreamSubscription<Object?>? _hearingSub;
  (InterviewerVoice, AnswerListener)? _speech;
  var _hearing = '';

  @override
  void initState() {
    super.initState();
    // Answers already given to Confirm your profile join the interview once.
    unawaited(ref.mutate((s) => s.book.mergeOldAnswers()));
  }

  @override
  void dispose() {
    _stopListening();
    _answer.dispose();
    _followUp.dispose();
    _line.dispose();
    super.dispose();
  }

  Future<void> _closeSpeech() async {
    final s = _speech;
    _speech = null;
    await s?.$2.close();
    await s?.$1.close();
  }

  /// Stops the microphone without keeping what it heard, so speech never
  /// lands in the next question.
  void _stopListening() {
    final c = _capture;
    _capture = null;
    final sub = _hearingSub;
    _hearingSub = null;
    _hearing = '';
    if (c == null && sub == null && _speech == null) return;
    unawaited(() async {
      await sub?.cancel();
      await c?.cancel();
      await _closeSpeech();
    }());
  }

  /// Runs [action] once at a time; its buttons are off meanwhile.
  Future<void> _once(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InterviewItem? get _item {
    final s = _sitting;
    return s == null || _at >= s.length ? null : s[_at];
  }

  LibraryQuestion _help(InterviewItem item) =>
      item.question.withEdits(ref.read(interviewSettingsProvider).value?.help[item.questionId]);

  bool get _useAi =>
      ref.read(advisorProvider).value != null && (ref.read(interviewSettingsProvider).value?.ai ?? true);

  void _startSitting(List<InterviewItem> queue, Map<String, InterviewAnswerRow> answers) {
    _sitting = nextQuestions(queue, answers);
    _at = 0;
    _answered = _later = _skipped = 0;
    _stage = _sitting!.isEmpty ? _Stage.done : _Stage.ask;
    _resetQuestion();
  }

  void _resetQuestion() {
    _stopListening();
    _answer.clear();
    _followUp.clear();
    _line.clear();
    _estimate = false;
    _followEstimate = false;
    _source = 'you';
    _sourceLink = '';
    _answerId = null;
    _followUps = [];
    _fAt = 0;
    _followAnswers.clear();
    _ai = null;
    _declined = {};
    _wordings = const Wordings();
    _version = 'plain';
    _confirmed = false;
  }

  Future<void> _next() async {
    final s = _sitting!;
    if (_at + 1 < s.length) {
      setState(() {
        _at++;
        _stage = _Stage.ask;
        _resetQuestion();
      });
      return;
    }
    setState(() => _stage = _Stage.done);
    if (_answered + _later + _skipped > 0) {
      final summary = sittingSummary(answered: _answered, later: _later, skipped: _skipped);
      await logFinishedStep(
        context,
        ref,
        ActivityKind.profileInterview,
        summary.title,
        detail: summary.detail,
        question: 'How was that sitting?',
      );
    }
  }

  // ---- Answering ----

  /// Adds [text] to the answer. Once any part came from the AI, the answer
  /// stays the AI's (Suggested) whatever is added after it.
  void _use(String text, {String source = 'you', String link = ''}) {
    final now = _answer.text.trim();
    _answer.text = now.isEmpty ? text : '$now $text';
    _answer.selection = TextSelection.collapsed(offset: _answer.text.length);
    if (source != 'you' && _source != 'ai') {
      _source = source;
      _sourceLink = link;
    }
    setState(() {});
  }

  Future<void> _save(InterviewItem item) => _once(() => _saveNow(item));

  Future<void> _saveNow(InterviewItem item) async {
    _stopListening();
    final text = _answer.text.trim();
    if (text.isEmpty) {
      showMessage(context, 'Write or say an answer first, or press "I can\'t answer this" for help.');
      return;
    }
    final tag = _source == 'ai'
        ? EvidenceTag.suggested
        : _estimate
        ? EvidenceTag.estimated
        : EvidenceTag.said;
    final id = await ref.mutate(
      (s) => s.book.saveInterviewAnswer(item, text, tag: tag, source: _source, sourceLink: _sourceLink),
    );
    _answerId = id;
    _answered++;
    final builtIn = followUpsFor(_help(item), text);
    var followUps = builtIn;
    if (_useAi && item.question.isStory && mounted) {
      _ai = await _assist(item, text, const []);
      followUps = [
        ...builtIn,
        for (final f in _ai?.followUps ?? const <String>[])
          if (!builtIn.contains(f)) f,
      ].take(maxFollowUps).toList();
    }
    if (!mounted) return;
    setState(() {
      _followUps = item.question.isStory ? followUps : const [];
      _fAt = 0;
      _stage = _followUps.isEmpty ? _Stage.wordings : _Stage.followUp;
    });
    if (_stage == _Stage.wordings) await _showWordings(item);
  }

  Future<({List<String> followUps, Wordings wordings, String check})?> _assist(
    InterviewItem item,
    String answer,
    List<String> followUpAnswers,
  ) async {
    final advisor = ref.read(advisorProvider).value;
    if (advisor == null || !mounted) return null;
    return runAi(
      context,
      title: 'Profile interview',
      status: 'Asking the AI for wordings…',
      task: (_) => advisor.interviewAssist(
        question: item.text,
        answer: answer,
        followUpAnswers: followUpAnswers,
        jobTitle: item.job?.title ?? '',
        employer: item.job?.organisation ?? '',
      ),
    );
  }

  Future<void> _answerFollowUp(InterviewItem item, {required bool skip}) =>
      _once(() => _answerFollowUpNow(item, skip: skip));

  Future<void> _answerFollowUpNow(InterviewItem item, {required bool skip}) async {
    final text = _followUp.text.trim();
    final estimated = _followEstimate;
    if (!skip && text.isNotEmpty) {
      _followAnswers.add(text);
      await ref.mutate(
        (s) =>
            s.book.addInterviewFollowUp(_answerId!, _followUps[_fAt], text, item: item, estimated: estimated),
      );
    }
    // A worked-out figure in a follow-up makes the answer an estimate too.
    if (estimated && !skip && text.isNotEmpty) _estimate = true;
    _followUp.clear();
    _followEstimate = false;
    if (_fAt + 1 < _followUps.length) {
      setState(() => _fAt++);
      return;
    }
    if (_useAi && _followAnswers.isNotEmpty) {
      _ai = await _assist(item, _answer.text.trim(), _followAnswers);
    }
    if (!mounted) return;
    setState(() => _stage = _Stage.wordings);
    await _showWordings(item);
  }

  Future<void> _showWordings(InterviewItem item) async {
    final a = await ref.read(sessionProvider).book.interviewAnswer(_answerId!);
    if (a == null || !mounted) return;
    var w = wordingsOf(a);
    final ai = _ai;
    if (ai != null) {
      final source = [a.answer, ...followUpAnswers(a)].join(' ');
      final checked = checkedAiWordings(source, ai.wordings, w);
      w = checked.wordings;
      _declined = checked.declined;
      await ref.mutate((s) => s.book.setAiWordings(a.id, w));
    }
    if (!mounted) return;
    setState(() {
      _wordings = w;
      _version = 'plain';
      _line.text = w.plain;
    });
  }

  /// Whether the chosen line is the AI's own wording (not declined).
  bool get _lineFromAi => _wordings.origin == 'ai' && !_declined.containsKey(_version);

  Future<void> _keep(InterviewItem item) => _once(() => _keepNow(item));

  Future<void> _keepNow(InterviewItem item) async {
    final body = _line.text.trim();
    if (body.isEmpty) return;
    await ref.mutate(
      (s) => s.book.keepEvidenceLine(
        _answerId!,
        version: _version,
        body: body,
        fromAi: _lineFromAi,
        confirmed: _confirmed,
        kind: item.question.kind,
      ),
    );
    if (mounted) showMessage(context, 'Kept in your evidence.');
    await _next();
  }

  Future<void> _skip() => _once(() async {
    _stopListening();
    final item = _item!;
    await ref.mutate((s) => s.book.skipInterviewQuestion(item));
    _skipped++;
    await _next();
  });

  Future<void> _doLater(InterviewItem item) => _once(() async {
    _stopListening();
    final now = today();
    await ref.mutate((s) => s.book.interviewLater(item, today: now, due: addDays(now, 7)));
    _later++;
    if (mounted) showMessage(context, 'Saved to your to-dos for a week from now, with where to look.');
    await _next();
  });

  // ---- Voice ----

  Future<void> _speak(InterviewItem item) async {
    if (_capture != null) {
      final c = _capture!;
      final sub = _hearingSub;
      setState(() {
        _capture = null;
        _hearingSub = null;
      });
      unawaited(sub?.cancel());
      try {
        final heard = (await c.finish()).transcript.trim();
        if (heard.isNotEmpty) _use(heard);
      } on Object catch (e) {
        if (mounted) showError(context, e);
      } finally {
        await _closeSpeech();
        if (mounted) setState(() => _hearing = '');
      }
      return;
    }
    try {
      final engines = await ref.read(spokenEnginesProvider.future);
      final missing = await engines.missing();
      if (!mounted) return;
      if (missing.isNotEmpty) {
        showMessage(
          context,
          'Speaking needs the speech models on this device. Download them once on the Interview page: '
          'under Answer aloud, press Common questions, aloud. Typing works now.',
        );
        return;
      }
      _speech = await engines.open([item.text]);
      final capture = await _speech!.$2.listen();
      if (!mounted) {
        await capture.cancel();
        return;
      }
      setState(() => _capture = capture);
      _hearingSub = capture.status.listen((s) {
        if (mounted) setState(() => _hearing = [...s.heard, s.partial].where((t) => t.isNotEmpty).join(' '));
      });
    } on Object catch (e) {
      await _closeSpeech();
      if (mounted) showError(context, e);
    }
  }

  // ---- Estimates ----

  /// Works out a low yearly figure and adds it to the answer, or to the
  /// follow-up answer when [followUp], marked as the person's estimate.
  Future<void> _workOutNumber({bool followUp = false}) async {
    final count = TextEditingController();
    final days = TextEditingController(text: '5');
    var period = EstimatePeriod.day;
    Estimate? estimate;
    void update() {
      final n = int.tryParse(count.text.trim());
      final d = int.tryParse(days.text.trim()) ?? 5;
      estimate = n == null || n <= 0 ? null : Estimate(n, period, daysPerWeek: d);
    }

    await showFormDialog(
      context,
      title: 'Work out a number',
      action: 'Use this figure',
      fields: (setState) => [
        const Text(
          'Think of a quiet time, not a busy one. Udyoga works out a low yearly figure you could explain, '
          'and marks it as your estimate.',
        ),
        const SizedBox(height: 12),
        SegmentedButton<EstimatePeriod>(
          segments: [
            for (final p in EstimatePeriod.values) ButtonSegment(value: p, label: Text('In ${p.label}')),
          ],
          selected: {period},
          onSelectionChanged: (s) => setState(() {
            period = s.first;
            update();
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: count,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: 'How many in a quiet ${period.name}?'),
          onChanged: (_) => setState(update),
        ),
        if (period == EstimatePeriod.day)
          TextField(
            controller: days,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Days a week you did it'),
            onChanged: (_) => setState(update),
          ),
        const SizedBox(height: 12),
        if (estimate case final e?) ...[
          Text(
            e.phrase,
            key: const ValueKey('estimate.phrase'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(e.working),
        ],
      ],
      onSave: () async {
        final e = estimate;
        if (e == null) return 'Enter how many, as a whole number.';
        if (followUp) {
          final now = _followUp.text.trim();
          _followUp.text = now.isEmpty ? e.phrase : '$now ${e.phrase}';
          setState(() => _followEstimate = true);
        } else {
          _use(e.phrase);
          setState(() => _estimate = true);
        }
        return null;
      },
    );
  }

  // ---- Help ----

  Future<void> _openHelp(InterviewItem item) async {
    final q = _help(item);
    final styles = (await ref.read(interviewLibraryProvider.future)).styles;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => _HelpSheet(
        item: item,
        help: q,
        styles: styles,
        useAi: _useAi,
        onPick: (text, source) {
          Navigator.of(sheet).pop();
          _use(text, source: source.source, link: source.link);
        },
        onLater: () {
          Navigator.of(sheet).pop();
          unawaited(_doLater(item));
        },
        onEdit: () async {
          Navigator.of(sheet).pop();
          await _editHelp(item, q);
        },
      ),
    );
  }

  Future<void> _editHelp(InterviewItem item, LibraryQuestion q) async {
    final why = TextEditingController(text: q.why);
    final how = TextEditingController(text: q.how);
    final where = TextEditingController(text: q.where.join('\n'));
    await showFormDialog(
      context,
      title: 'Edit this help',
      fields: (_) => [
        const Text(
          'Your wording is kept for you and synced. The sources and evidence strength stay as they are.',
        ),
        Field(why, 'Why it matters', lines: 3),
        Field(how, 'How to answer', lines: 4),
        Field(where, 'Where to find it (one place a line)', lines: 4),
      ],
      onSave: () async {
        await ref.mutate(
          // Keyed by the question asked: an old Confirm your profile
          // question has its own help, not the shared merged entry's.
          (s) => s.book.saveHelpEdit(item.questionId, (
            why: why.text.trim(),
            how: how.text.trim(),
            where: [
              for (final l in where.text.split('\n'))
                if (l.trim().isNotEmpty) l.trim(),
            ],
          )),
        );
        return null;
      },
    );
  }

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(interviewQueueProvider);
    final answers = ref.watch(interviewAnswersProvider);
    final hasAdvisor = ref.watch(advisorProvider).value != null;
    final settings = ref.watch(interviewSettingsProvider).value;
    return PageScaffold(
      title: 'Profile interview',
      banner: 'page.profileInterview',
      children: [
        AsyncView(
          queue,
          builder: (q) => AsyncView(
            answers,
            builder: (a) {
              if (_sitting == null) _startSitting(q, a);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _LayerProgress(),
                  const SizedBox(height: 8),
                  if (hasAdvisor)
                    SwitchListTile(
                      key: const ValueKey('interview.ai'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Use the AI for follow-ups, wordings and ideas'),
                      subtitle: const Text(
                        'When on, the AI service you chose in Settings, under AI, is sent the question, your '
                        'answer and follow-up answers, and the job title and employer. For ideas, it is also '
                        'sent your other answers about that same job. Nothing else from your profile. It only '
                        'rewords what you say, and its ideas stay Suggested until you confirm them.',
                      ),
                      value: settings?.ai ?? true,
                      onChanged: (on) => ref.mutate((s) => s.book.setInterviewAi(on)),
                    ),
                  const SizedBox(height: 8),
                  _body(context, q, a),
                ],
              );
            },
          ),
        ),
        const _EvidenceLedger(),
      ],
    );
  }

  Widget _body(BuildContext context, List<InterviewItem> queue, Map<String, InterviewAnswerRow> answers) {
    final item = _item;
    if (_stage == _Stage.done || item == null) {
      final more = nextQuestions(queue, answers).isNotEmpty;
      return SectionCard(
        title: _answered + _later + _skipped == 0 ? 'Nothing to ask' : 'Sitting done',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _answered + _later + _skipped == 0
                  ? 'You have answered every question for now. A new monthly question comes each month.'
                  : 'Thank you. $_answered answered'
                        '${_later == 0 ? '' : ', $_later saved for later'}'
                        '${_skipped == 0 ? '' : ', $_skipped skipped'}. Your progress is saved.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                if (more)
                  FilledButton(
                    onPressed: () => setState(() => _startSitting(queue, answers)),
                    child: const Text('Another 5 questions'),
                  ),
                OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Close')),
              ],
            ),
          ],
        ),
      );
    }
    final q = _help(item);
    final title = 'Question ${_at + 1} of ${_sitting!.length}';
    return switch (_stage) {
      _Stage.ask => _askCard(context, item, q, title),
      _Stage.followUp => _followUpCard(context, item, title),
      _ => _wordingsCard(context, item, title),
    };
  }

  Widget _askCard(BuildContext context, InterviewItem item, LibraryQuestion q, String title) {
    final starts = [...item.prefill, for (final o in q.options) (text: o, source: 'you', link: '')];
    return SectionCard(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StatusPill(item.layer.label, status: Status.info),
              if (item.subjectLabel.isNotEmpty && item.old == null)
                StatusPill(item.subjectLabel, status: Status.info),
              if (item.old != null) const StatusPill('From Confirm your profile', status: Status.warning),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.text,
            key: const ValueKey('interview.question'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(q.why),
          const SizedBox(height: 12),
          Field(
            _answer,
            'Your answer',
            lines: 5,
            helper: 'In your own words. Rough is fine; you can edit later.',
          ),
          if (_capture != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _hearing.isEmpty ? 'Listening… press Stop when you have finished.' : 'Heard: $_hearing',
              ),
            ),
          if (q.isStory)
            CheckboxListTile(
              key: const ValueKey('interview.estimate'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _estimate,
              onChanged: (v) => setState(() => _estimate = v ?? false),
              title: const Text('This includes an estimate'),
              subtitle: const Text(
                'It will be marked "You estimated". Say "about" and be ready to explain it.',
              ),
            ),
          if (starts.isNotEmpty) ...[
            const Subhead('If true for you, start with one'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in starts.take(8))
                  ActionChip(
                    avatar: Icon(switch (s.source) {
                      'cv' => Icons.description_outlined,
                      'worklog' => Icons.event_note_outlined,
                      _ => Icons.add,
                    }, size: 18),
                    label: Text(s.text),
                    onPressed: () => _use(s.text, source: s.source, link: s.link),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('interview.save'),
                onPressed: _busy ? null : () => _save(item),
                child: const Text('Save answer'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('interview.speak'),
                onPressed: () => _speak(item),
                icon: Icon(_capture == null ? Icons.mic_none : Icons.stop),
                label: Text(_capture == null ? 'Speak' : 'Stop'),
              ),
              if (q.isStory)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _workOutNumber,
                  icon: const Icon(Icons.calculate_outlined),
                  label: const Text('Work out a number'),
                ),
              OutlinedButton.icon(
                key: const ValueKey('interview.help'),
                onPressed: () => _openHelp(item),
                icon: const Icon(Icons.help_outline),
                label: const Text('I can\'t answer this'),
              ),
              TextButton(onPressed: _busy ? null : _skip, child: const Text('Skip for now')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _followUpCard(BuildContext context, InterviewItem item, String title) => SectionCard(
    title: '$title: a quick follow-up',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Follow-up ${_fAt + 1} of ${_followUps.length}. Skip it if it does not apply.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Text(
          _followUps[_fAt],
          key: const ValueKey('interview.followUp'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Field(_followUp, 'Your follow-up answer', lines: 3),
        CheckboxListTile(
          key: const ValueKey('interview.followUpEstimate'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _followEstimate,
          onChanged: (v) => setState(() => _followEstimate = v ?? false),
          title: const Text('This includes an estimate'),
          subtitle: const Text('It will be marked "You estimated". Say "about" and be ready to explain it.'),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              key: const ValueKey('interview.followUpAdd'),
              onPressed: _busy ? null : () => _answerFollowUp(item, skip: false),
              child: const Text('Add this'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('interview.followUpNumber'),
              onPressed: _busy ? null : () => _workOutNumber(followUp: true),
              icon: const Icon(Icons.calculate_outlined),
              label: const Text('Work out a number'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _answerFollowUp(item, skip: true),
              child: const Text('Skip this one'),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _wordingsCard(BuildContext context, InterviewItem item, String title) {
    final tag = _lineFromAi
        ? EvidenceTag.suggested
        : _source == 'ai'
        ? EvidenceTag.suggested
        : _estimate
        ? EvidenceTag.estimated
        : EvidenceTag.said;
    final strength = strengthOf(_line.text, kind: item.question.kind);
    final declined = _declined[_version];
    return SectionCard(
      title: '$title: choose your wording',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _wordings.origin == 'ai'
                ? 'Three wordings from the AI, checked against what you said. Pick one and edit it.'
                : 'Three wordings of your own words. Pick one and edit it.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final v in wordingVersions.entries)
                ChoiceChip(
                  key: ValueKey('interview.version.${v.key}'),
                  label: Text(v.value),
                  selected: _version == v.key,
                  onSelected: (_) => setState(() {
                    _version = v.key;
                    _line.text = _wordings.of(v.key);
                    _confirmed = false;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Field(_line, 'Your line', lines: 4),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StatusPill(tag.label, status: _tagStatus(tag)),
              StatusPill(strength.label, status: Status.info),
            ],
          ),
          const SizedBox(height: 4),
          Text(strength.tip),
          const SizedBox(height: 4),
          Text(
            'A panel may ask: ${defendQuestion(_line.text, strength)}',
            key: const ValueKey('interview.defend'),
          ),
          if (declined != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Udyoga did not use the AI\'s wording here. ${[for (final r in declined) '${r.rule}: ${r.detail}'].join(' ')}',
                key: const ValueKey('interview.declined'),
              ),
            ),
          if ((_ai?.check ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('The AI notes: ${_ai!.check}'),
          ],
          if (tag == EvidenceTag.suggested)
            CheckboxListTile(
              key: const ValueKey('interview.confirm'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _confirmed,
              onChanged: (v) => setState(() => _confirmed = v ?? false),
              title: const Text('This is true as written'),
              subtitle: Text(RedLine.unconfirmedSuggestion.detail),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('interview.keep'),
                onPressed: _busy ? null : () => _keep(item),
                child: const Text('Keep this line'),
              ),
              TextButton(onPressed: _busy ? null : _next, child: const Text('Next question')),
            ],
          ),
        ],
      ),
    );
  }
}

/// "I can't answer this": what it asks, why, how, where to look, how to
/// tailor it, starts to pick from, ideas from the person's own records,
/// the sources, and do it later.
class _HelpSheet extends ConsumerStatefulWidget {
  const _HelpSheet({
    required this.item,
    required this.help,
    required this.styles,
    required this.useAi,
    required this.onPick,
    required this.onLater,
    required this.onEdit,
  });

  final InterviewItem item;
  final LibraryQuestion help;
  final Map<String, String> styles;
  final bool useAi;
  final void Function(String text, InterviewOption source) onPick;
  final VoidCallback onLater;
  final Future<void> Function() onEdit;

  @override
  ConsumerState<_HelpSheet> createState() => _HelpSheetState();
}

class _HelpSheetState extends ConsumerState<_HelpSheet> {
  List<String>? _ideas;
  var _asking = false;
  String? _error;

  Future<void> _askIdeas() async {
    final advisor = ref.read(advisorProvider).value;
    if (advisor == null) return;
    setState(() {
      _asking = true;
      _error = null;
    });
    try {
      final item = widget.item;
      final answers = (ref.read(interviewAnswersProvider).value ?? const {}).values;
      final ideas = await advisor.interviewIdeas(
        question: item.text,
        jobTitle: item.job?.title ?? '',
        employer: item.job?.organisation ?? '',
        // Only earlier answers about this same job, never the rest (gaps,
        // qualifications, other jobs), and this question's own starts.
        evidence: [
          if (item.job != null && item.subject.isNotEmpty)
            for (final a in answers)
              if (a.subject == item.subject && !a.deleted && a.answer.isNotEmpty) a.answer,
          for (final p in item.prefill) p.text,
        ].take(12).toList(),
      );
      if (mounted) setState(() => _ideas = ideas);
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.help;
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
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      // Not a lazy list: the help is short, and every part is there to find.
      builder: (context, scroll) => SingleChildScrollView(
        key: const ValueKey('interview.helpSheet'),
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Help with this question', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            section('What it asks', Text(widget.item.text)),
            section('Why it matters', Text(q.why)),
            section('How to answer', Text(q.how)),
            section(
              'Where to find it',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final w in q.where) Text('• $w')],
              ),
            ),
            if (q.tailoring.isNotEmpty)
              section(
                'How to tailor it',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final t in q.tailoring.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('${widget.styles[t.key] ?? t.key}: ${t.value}'),
                      ),
                  ],
                ),
              ),
            if (q.options.isNotEmpty || widget.item.prefill.isNotEmpty)
              section(
                'If true for you, pick one',
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in widget.item.prefill)
                      ActionChip(label: Text(p.text), onPressed: () => widget.onPick(p.text, p)),
                    for (final o in q.options)
                      ActionChip(
                        label: Text(o),
                        onPressed: () => widget.onPick(o, (text: o, source: 'you', link: '')),
                      ),
                  ],
                ),
              ),
            if (widget.useAi)
              section(
                'Ideas from your own records',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'The AI suggests starts from your profile and earlier answers only. Each is marked '
                      'Suggested until you confirm it is true.',
                    ),
                    const SizedBox(height: 8),
                    if (_ideas == null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const ValueKey('interview.ideas'),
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
                      const Text(
                        'Nothing in your records fits this question yet. Try "Where to find it" above.',
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final i in _ideas!)
                            ActionChip(
                              avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
                              label: Text('Suggested: $i'),
                              onPressed: () => widget.onPick(i, (text: i, source: 'ai', link: 'ai:ideas')),
                            ),
                        ],
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 4),
                      Text('The AI could not help just now: $_error. Everything else here works without it.'),
                    ],
                  ],
                ),
              ),
            section(
              'Where this advice comes from',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(q.framework),
                  Text('Evidence: ${q.evidence.label}.', key: const ValueKey('interview.evidence')),
                  for (final s in q.sources)
                    TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                      onPressed: () => openLink(context, s.url),
                      child: Text(s.title),
                    ),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('interview.later'),
                  onPressed: widget.onLater,
                  icon: const Icon(Icons.schedule),
                  label: const Text('Do it later'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit this help'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text('"Do it later" adds a to-do for a week from now that says where to look.'),
          ],
        ),
      ),
    );
  }
}

/// Every line kept, with how sure it is and what it may be used for.
class _EvidenceLedger extends ConsumerWidget {
  const _EvidenceLedger();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(evidenceLinesProvider).value ?? const [];
    if (lines.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: 'Your evidence',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Lines you kept. Only lines you said, estimated or confirmed can go on your profile, a CV or a form.',
          ),
          for (final l in lines) _LedgerLine(l, key: ValueKey('ledger.${l.id}')),
        ],
      ),
    );
  }
}

class _LedgerLine extends ConsumerWidget {
  const _LedgerLine(this.line, {super.key});
  final EvidenceLineRow line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tag = EvidenceTag.of(line.tag);
    final strength = LineStrength.of(line.strength);
    final blocked = exportBlock(line);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(line.body),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StatusPill(tag.label, status: _tagStatus(tag)),
              StatusPill(strength.label, status: Status.info),
              if (line.used == 'profile') const StatusPill('On your profile', status: Status.good),
            ],
          ),
          Wrap(
            spacing: 4,
            children: [
              if (blocked != null)
                TextButton(
                  onPressed: () => ref.mutate((s) => s.book.confirmEvidenceLine(line.id)),
                  child: const Text('Confirm it is true'),
                )
              else if (line.used != 'profile')
                TextButton(
                  onPressed: () async {
                    final block = await ref.mutate((s) => s.book.addLineToProfile(line.id));
                    if (context.mounted) {
                      showMessage(context, block == null ? 'Added to your profile.' : block.rule);
                    }
                  },
                  child: const Text('Add to my profile'),
                ),
              TextButton(
                onPressed: () async {
                  final profile = await ref.read(profileProvider.future);
                  if (context.mounted) {
                    await copyText(
                      context,
                      colleagueMessage(line.body, organisation: profile.currentEmployer),
                      what: 'Message copied. Send it to a colleague who knows your work.',
                    );
                  }
                },
                child: const Text('Ask a colleague to confirm'),
              ),
              TextButton(
                onPressed: () => ref.mutate((s) => s.book.deleteEvidenceLine(line.id)),
                child: const Text('Delete'),
              ),
            ],
          ),
          if (blocked != null)
            Text('${blocked.rule}. ${blocked.detail}', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
