import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import '../domain/answer_pack.dart';
import '../domain/form_fill.dart';
import '../domain/insights.dart';
import '../domain/json.dart';
import '../domain/pdf.dart';
import '../domain/question_inventory.dart';
import '../domain/resume.dart';
import 'answers_page.dart';
import 'common.dart';
import 'site_browser.dart';

/// Local setting: the answers filled through Udyoga for an application, kept
/// until the portal shows its confirmation page, then copied into the
/// application's record.
String filledAnswersKey(String applicationId) => 'udyoga.apply.filled.$applicationId';

/// The answers filled for [applicationId] so far.
Future<List<({String label, String value})>> filledAnswers(AppDatabase db, String applicationId) async {
  final raw = await db.localSetting(filledAnswersKey(applicationId)) ?? '';
  return [
    for (final e in decodeList(raw))
      if (e is Map) (label: str(e['label']), value: str(e['value'])),
  ];
}

/// The CV and statement made for an application, when there is one.
Resume? applicationCv(List<Resume> cvs, JobApplication a) =>
    cvs.where((r) => r.id == a.resumeId).firstOrNull ??
    cvs.where((r) => a.jobId != null && r.jobId == a.jobId).firstOrNull;

/// "Fill from my answers": reads the form's boxes on the page open in
/// [browser], matches them to the person's approved data, shows the
/// preview, and fills only the ticked rows. Never presses submit.
Future<void> fillFromAnswers(
  BuildContext context,
  WidgetRef ref,
  SiteBrowser browser, {
  String? applicationId,
}) async {
  final session = ref.read(sessionProvider);
  final book = session.book;
  ({String url, String title, List<FormBox> boxes}) form;
  try {
    form = decodeBoxes(await browser.read(listFieldsScript));
  } on Object catch (e) {
    await book.reportProblem('browser', 'Could not list the boxes of a form', e);
    if (context.mounted) {
      showMessage(
        context,
        'Could not read the form: $e. Udyoga has noted the problem for a fix. Wait for the page to finish '
        'loading, then try again; until then, copy from Your answers.',
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (form.boxes.isEmpty) {
    final host = Uri.tryParse(form.url)?.host ?? '';
    await book.reportProblem(
      'browser',
      'A form was not understood: no boxes found',
      host.isEmpty ? null : host,
    );
    if (!context.mounted) return;
    return showMessage(
      context,
      'Udyoga sees no boxes to fill on this page. Open the form page itself. Some portals put the form in a '
      'frame from another site, which Udyoga cannot read: copy from Your answers instead. Udyoga has noted it.',
    );
  }
  final p = await ref.read(profileProvider.future);
  final apps = await ref.read(applicationsProvider.future);
  final a = applicationId == null ? null : apps.where((x) => x.id == applicationId).firstOrNull;
  final cvs = await ref.read(resumesProvider.future);
  final cv = a == null ? null : applicationCv(cvs, a);
  final statement = cv == null ? '' : TailorNotes(decodeObject(cv.tailoring)).coverLetter;
  final referees = (await ref.read(leadsProvider.future)).where((l) => l.kind == 'referee').toList();
  final data = FillData.of(
    p,
    statement: statement,
    pack: answerPack(p, statement: statement, referees: referees),
    hasCv: cv != null,
    hasCoverLetter: statement.isNotEmpty,
  );
  final groups = await book.questionGroups();
  final records = await book.wordingRecords();
  SavedAnswer? answerFor(FormBox b) {
    final limit = limitOf('${b.label} ${b.nearby}');
    final g = closestGroup(groups, b.question);
    if (g == null) return null;
    final w = pickWording(
      g,
      words: limit.words,
      chars: limit.chars ?? (b.maxLength > 0 ? b.maxLength : null),
      records: records,
    );
    return w == null
        ? null
        : SavedAnswer(answerId: w.id, questionId: g.first.id, text: w.body, length: w.length);
  }

  final plan = matchBoxes(form.boxes, data, answerFor: answerFor);
  // Each question the form asks that has no profile field goes into the
  // inventory, with where it was seen and its limit.
  final host = Uri.tryParse(form.url)?.host ?? '';
  final questionIds = <String, String>{};
  final newQuestions = <FormQuestion>[];
  await ref.mutate((s) async {
    for (final b in [...plan.unmatched, for (final r in plan.rows.where((r) => r.answer != null)) r.box]) {
      final limit = limitOf('${b.label} ${b.nearby}');
      final q = await s.book.noteQuestion(
        question: b.question,
        host: host,
        employer: a?.company ?? '',
        jobId: a?.jobId,
        applicationId: applicationId,
        wordLimit: limit.words,
        charLimit: limit.chars ?? (b.maxLength > 0 ? b.maxLength : null),
      );
      questionIds[b.selector] = q.id;
      if (plan.unmatched.contains(b)) newQuestions.add(q);
    }
  });
  if (!context.mounted) return;
  final chosen = await Navigator.of(context).push<List<FillRow>>(
    MaterialPageRoute(
      builder: (_) => FillPreviewPage(rows: plan.rows, unmatched: newQuestions, cv: cv),
    ),
  );
  if (chosen == null || chosen.isEmpty || !context.mounted) return;
  final reply = await browser.fillBoxes([for (final r in chosen) (selector: r.box.selector, value: r.value)]);
  final ok = filledSelectors(reply);
  final done = chosen.where((r) => ok.contains(r.box.selector)).toList();
  await ref.mutate((s) async {
    // The log keeps which boxes were filled, never what went in them.
    await s.book.addStep(
      ActivityKind.fill,
      'Filled ${done.length} ${done.length == 1 ? 'box' : 'boxes'} from my answers',
      detail: done.map((r) => r.label).join('\n'),
      url: form.url,
      applicationId: applicationId,
    );
    for (final r in done.where((r) => r.answer != null)) {
      await s.book.recordAnswerUse(
        answerId: r.answer!.answerId,
        questionId: questionIds[r.box.selector] ?? r.answer!.questionId,
        applicationId: applicationId,
      );
    }
    if (applicationId != null && done.isNotEmpty) {
      final kept = await filledAnswers(s.db, applicationId);
      await s.db.setLocalSetting(
        filledAnswersKey(applicationId),
        jsonEncode([
          for (final f in kept) {'label': f.label, 'value': f.value},
          for (final r in done) {'label': r.label, 'value': r.value},
        ]),
      );
    }
  });
  if (!context.mounted) return;
  showMessage(
    context,
    done.length == chosen.length
        ? 'Filled ${done.length} ${done.length == 1 ? 'box' : 'boxes'}. Check each one on the page, then press the '
              'site\'s own submit button yourself. Udyoga never submits.'
        : 'Filled ${done.length} of ${chosen.length}. The others changed on the page; fill those yourself.',
  );
}

/// The preview: each box, what would go in it and where it comes from,
/// ticked unless it should not be; nothing is typed until Fill is pressed.
class FillPreviewPage extends StatefulWidget {
  const FillPreviewPage({super.key, required this.rows, this.unmatched = const [], this.cv});
  final List<FillRow> rows;

  /// Questions with no answer yet, already added to the inventory.
  final List<FormQuestion> unmatched;

  /// The application's CV, for the file boxes.
  final Resume? cv;

  @override
  State<FillPreviewPage> createState() => _FillPreviewPageState();
}

class _FillPreviewPageState extends State<FillPreviewPage> {
  List<FillRow> get _ticked => [
    for (final r in widget.rows)
      if (r.include && !r.slot.isFile) r,
  ];

  Future<void> _saveFile(FillRow r) async {
    final cv = widget.cv;
    if (cv == null) return;
    if (r.slot == FillSlot.cvFile) {
      await saveBytes(
        context,
        'CV.pdf',
        ResumeDoc.fromJson(decodeObject(cv.content)).toPdf(),
        mime: 'application/pdf',
      );
    } else {
      final letter = TailorNotes(decodeObject(cv.tailoring)).coverLetter;
      await saveBytes(
        context,
        'Cover letter.pdf',
        textPdf([
          for (final para in letter.split(RegExp(r'\n\s*\n')))
            (text: para.trim(), size: 11.0, bold: false, before: 8.0, bullet: false),
        ]),
        mime: 'application/pdf',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final n = _ticked.length;
    return PageScaffold(
      title: 'Check before filling',
      banner:
          'Nothing is typed until you press Fill. Untick anything you do not want filled. Udyoga never presses '
          'the site\'s submit button and never reads or fills passwords: you check the page and submit it yourself.',
      actions: [
        TextButton.icon(
          key: const ValueKey('fill.go'),
          onPressed: n == 0 ? null : () => Navigator.of(context).pop(_ticked),
          icon: const Icon(Icons.edit_note),
          label: Text('Fill $n'),
        ),
      ],
      children: [
        if (widget.rows.isEmpty)
          SectionCard(
            title: 'Nothing to fill from your answers',
            child: Text(
              'None of the boxes on this page asks for something Udyoga has. Add your details to your profile, '
              'tailor a CV for this job, or approve answers on the Answers page, then try again.',
              style: muted,
            ),
          ),
        if (widget.rows.isNotEmpty)
          SectionCard(
            title: 'What goes where',
            child: Column(
              children: [
                for (final (i, r) in widget.rows.indexed)
                  if (r.slot.isFile)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.upload_file),
                      title: Text(r.label),
                      subtitle: Text('${r.value}. ${r.note}'),
                      trailing: widget.cv == null
                          ? null
                          : TextButton(onPressed: () => _saveFile(r), child: const Text('Save the file')),
                    )
                  else
                    CheckboxListTile(
                      key: ValueKey('fill.row.$i'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: r.include,
                      onChanged: (v) => setState(() => r.include = v ?? false),
                      title: Text(r.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.value, maxLines: 3, overflow: TextOverflow.ellipsis),
                          Text(r.source, style: muted),
                          if (r.note.isNotEmpty)
                            Text(r.note, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        if (widget.unmatched.isNotEmpty)
          SectionCard(
            title: 'No answer yet for these',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'They are added to your Answers. Fill them on the page yourself now, or draft an answer: next '
                  'time Udyoga can fill it.',
                  style: muted,
                ),
                for (final q in widget.unmatched)
                  Consumer(
                    builder: (context, ref, _) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(q.question, maxLines: 3, overflow: TextOverflow.ellipsis),
                      subtitle: q.wordLimit == null && q.charLimit == null
                          ? null
                          : Text(
                              'Limit: ${[if (q.wordLimit != null) '${q.wordLimit} words', if (q.charLimit != null) '${q.charLimit} characters'].join(', ')}',
                            ),
                      trailing: TextButton(
                        onPressed: () async {
                          final g = (await ref.read(sessionProvider).book.questionGroups())
                              .where((g) => g.id == q.groupId)
                              .firstOrNull;
                          if (g != null && context.mounted) await openDraftAnswer(context, ref, g);
                        },
                        child: const Text('Draft an answer'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
