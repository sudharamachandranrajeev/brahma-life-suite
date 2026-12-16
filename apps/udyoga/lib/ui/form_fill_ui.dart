import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import '../domain/answer_pack.dart';
import '../domain/book.dart';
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

/// The site a page is on, as shown to people ("jobs.example.com").
String siteOf(String url) => (Uri.tryParse(url)?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');

/// Why the preview starts with every row unticked, or '' when the page is
/// on the application's own site. [applicationUrl] is null when the tab
/// is not linked to an application.
String fillSiteWarning(String pageUrl, String? applicationUrl) {
  final here = siteOf(pageUrl);
  if (applicationUrl == null) {
    return 'This page is not linked to one of your applications, so Udyoga cannot check it is the right site. '
        'Check the address above is the employer\'s or job site\'s own, then tick what to fill.';
  }
  final there = siteOf(applicationUrl);
  if (there.isEmpty) {
    return 'The application has no job address saved, so Udyoga cannot check this is the right site. '
        'Check the address above is the employer\'s or job site\'s own, then tick what to fill.';
  }
  if (there == here) return '';
  return 'This page is on $here, but the job you are applying for is on $there. Some employers use another '
      'site for applications; others are copies made to collect details. Only tick boxes if you trust $here.';
}

/// "Fill from my answers": reads the form's boxes on the page open in
/// [browser], matches them to the person's approved data, shows the
/// preview, and fills only the ticked rows, only on the same site. Never
/// presses submit. Questions go into the inventory only once Fill is
/// pressed (or one is drafted).
Future<void> fillFromAnswers(
  BuildContext context,
  WidgetRef ref,
  SiteBrowser browser, {
  String? applicationId,
}) async {
  final session = ref.read(sessionProvider);
  final book = session.book;
  ({String url, String origin, String title, List<FormBox> boxes}) form;
  String url;
  try {
    form = decodeBoxes(await browser.read(listFieldsScript));
    url = trustedPageUrl(await browser.currentUrl(), form.url);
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
  final origin = originOf(url);
  if (origin.isEmpty) {
    return showMessage(context, 'Udyoga cannot tell which site this page is on, so it fills nothing here.');
  }
  if (form.boxes.isEmpty) {
    // Which site it was stays out of the report: it can say where the person applies.
    await book.reportProblem('browser', 'A form was not understood: no boxes found', null);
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
  final warning = fillSiteWarning(url, a?.url);
  if (warning.isNotEmpty) {
    for (final r in plan.rows) {
      r.include = false;
    }
  }
  final host = Uri.parse(url).host;
  // Keeps a question the form asks in the inventory, with where it was
  // seen and its limit.
  Future<FormQuestion> keep(CareerBook b, FormBox box) {
    final limit = limitOf('${box.label} ${box.nearby}');
    return b.noteQuestion(
      question: box.question,
      host: host,
      employer: a?.company ?? '',
      jobId: a?.jobId,
      applicationId: applicationId,
      wordLimit: limit.words,
      charLimit: limit.chars ?? (box.maxLength > 0 ? box.maxLength : null),
    );
  }

  if (!context.mounted) return;
  final chosen = await Navigator.of(context).push<List<FillRow>>(
    MaterialPageRoute(
      builder: (_) => FillPreviewPage(
        site: siteOf(url),
        warning: warning,
        rows: plan.rows,
        unmatched: plan.unmatched,
        cv: cv,
        onDraft: (context, box) async {
          final q = await ref.mutate((s) => keep(s.book, box));
          final g = (await book.questionGroups()).where((g) => g.id == q.groupId).firstOrNull;
          if (g != null && context.mounted) await openDraftAnswer(context, ref, g);
        },
      ),
    ),
  );
  if (chosen == null || chosen.isEmpty || !context.mounted) return;
  final reply = await browser.fillBoxes([
    for (final r in chosen) (selector: r.box.selector, value: r.value),
  ], origin: origin);
  if (!context.mounted) return;
  if (fillPageChanged(reply)) {
    return showMessage(
      context,
      'The page is no longer on ${siteOf(url)}, so nothing was filled. Open the form again and press '
      'Fill from my answers again.',
    );
  }
  final ok = filledSelectors(reply);
  final done = chosen.where((r) => ok.contains(r.box.selector)).toList();
  await ref.mutate((s) async {
    // The log keeps which boxes were filled, never what went in them.
    await s.book.addStep(
      ActivityKind.fill,
      'Filled ${done.length} ${done.length == 1 ? 'box' : 'boxes'} from my answers',
      detail: done.map((r) => r.label).join('\n'),
      url: url,
      applicationId: applicationId,
    );
    for (final b in plan.unmatched) {
      await keep(s.book, b);
    }
    for (final r in done.where((r) => r.answer != null)) {
      final q = await keep(s.book, r.box);
      await s.book.recordAnswerUse(
        answerId: r.answer!.answerId,
        questionId: q.id,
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

/// The preview: the site, each box, what would go in it and where it
/// comes from, ticked unless it should not be (or none ticked when
/// [warning] says the site may not be the right one); nothing is typed
/// until Fill is pressed.
class FillPreviewPage extends StatefulWidget {
  const FillPreviewPage({
    super.key,
    required this.site,
    required this.rows,
    this.warning = '',
    this.unmatched = const [],
    this.cv,
    this.onDraft,
  });

  /// The site the form is on, shown first.
  final String site;
  final String warning;
  final List<FillRow> rows;

  /// Questions with no answer yet; they go into the inventory when Fill is
  /// pressed, or when one is drafted.
  final List<FormBox> unmatched;

  /// The application's CV, for the file boxes.
  final Resume? cv;
  final Future<void> Function(BuildContext context, FormBox box)? onDraft;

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
        SectionCard(
          title: 'Site: ${widget.site}',
          child: widget.warning.isEmpty
              ? Text('Udyoga fills boxes only while the page is still on ${widget.site}.', style: muted)
              : StatusLabel(Status.warning, widget.warning),
        ),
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
                  'Fill them on the page yourself. When you press Fill, they are added to your Answers, so next '
                  'time Udyoga can fill them. Or draft an answer now.',
                  style: muted,
                ),
                for (final b in widget.unmatched)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(b.question, maxLines: 3, overflow: TextOverflow.ellipsis),
                    trailing: widget.onDraft == null
                        ? null
                        : TextButton(
                            onPressed: () => widget.onDraft!(context, b),
                            child: const Text('Draft an answer'),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
