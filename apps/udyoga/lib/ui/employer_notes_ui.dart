import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import '../domain/employer_notes.dart';
import 'common.dart';
import 'company_profile_page.dart';
import 'site_browser.dart';

/// The employer brief's items for one employer, newest first.
final employerNotesProvider = FutureProvider.family<List<EmployerNote>, String>((ref, employer) {
  ref.watch(revisionProvider);
  return ref.watch(sessionProvider).book.employerNotes(employer: employer);
});

/// "Employer brief": what the employer says about itself, what staff and
/// candidates say, and red flags, each with its source and date. Shown on a
/// job before its tailored CV.
class EmployerNotesCard extends ConsumerWidget {
  const EmployerNotesCard(this.employer, {super.key, this.jobId});
  final String employer;
  final String? jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(employerNotesProvider(employer)).value ?? const <EmployerNote>[];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final kinds = [
      for (final k in NoteKind.values)
        if (notes.any((n) => n.kind == k.name)) k,
    ];
    return SectionCard(
      title: 'Employer brief',
      trailing: TextButton(
        key: const ValueKey('brief.read'),
        onPressed: () => readEmployerPage(context, ref, employer: employer, jobId: jobId),
        child: const Text('Read their page'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notes.isEmpty)
            Text(
              'Nothing yet about $employer. Read it before tailoring: their values and the words they use belong '
              'in your answers. Press Read their page for their values or careers page, or open a CQC report, '
              'news, board papers or reviews in Udyoga\'s browser and press Add to employer brief. Each item '
              'keeps its link and date.',
              style: muted,
            ),
          for (final k in kinds) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(k.label, style: Theme.of(context).textTheme.titleSmall),
            ),
            for (final n in notes.where((n) => n.kind == k.name).take(k == NoteKind.capture ? 3 : 8))
              _NoteTile(n),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('brief.profile'),
                onPressed: () => openCompanyProfile(context, employer),
                icon: const Icon(Icons.domain_outlined),
                label: const Text('Company profile'),
              ),
              TextButton(
                key: const ValueKey('brief.companies'),
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => const CompaniesPage())),
                child: const Text('Companies'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoteTile extends ConsumerWidget {
  const _NoteTile(this.n);
  final EmployerNote n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = Uri.tryParse(n.sourceUrl)?.host ?? '';
    final date = n.sourceDate.isNotEmpty
        ? 'dated ${niceDate(n.sourceDate)}'
        : 'seen ${n.seen.length >= 10 ? niceDate(n.seen.substring(0, 10)) : n.seen}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(n.body, maxLines: n.kind == NoteKind.capture.name ? 4 : 3, overflow: TextOverflow.ellipsis),
      subtitle: Text('${sourceKindOf(n.sourceUrl)} · $host · $date'),
      onTap: n.sourceUrl.isEmpty ? null : () => openLink(context, n.sourceUrl),
      trailing: IconButton(
        key: ValueKey('brief.delete.${n.id}'),
        icon: const Icon(Icons.delete_outline),
        tooltip: n.kind == NoteKind.capture.name ? 'Delete this research note' : 'Delete this item',
        onPressed: () => ref.mutate((s) => s.book.deleteEmployerNote(n.id)),
      ),
    );
  }
}

/// Asks for the employer's own page (values, careers, about us), reads it
/// and keeps what the brief needs. When it cannot be reached, a problem
/// report is queued, without the employer's name or the page's path.
Future<void> readEmployerPage(
  BuildContext context,
  WidgetRef ref, {
  required String employer,
  String? jobId,
}) async {
  final url = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('$employer\'s own page'),
      content: SizedBox(
        width: 460,
        child: TextField(
          key: const ValueKey('brief.url'),
          controller: url,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Web address',
            hintText: 'https://www.example.com/our-values',
            helperText:
                'Their values, careers or about-us page. Reviews, LinkedIn and Facebook: open them in '
                'Udyoga\'s browser instead.',
            helperMaxLines: 3,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Read it')),
      ],
    ),
  );
  final address = url.text.trim();
  if (go != true || address.isEmpty || !context.mounted) return;
  final book = ref.read(sessionProvider).book;
  try {
    final page = await fetchBriefPage(address);
    final items = briefItemsFromPage(url: address, text: page.text);
    if (!context.mounted) return;
    await _keep(
      context,
      ref,
      employer: employer,
      url: address,
      title: page.title,
      text: page.text,
      items: items,
      jobId: jobId,
    );
  } on Object catch (e) {
    if (e is! BriefSourceException || !e.message.startsWith('Udyoga reads')) {
      await book.reportProblem(
        'employerBrief',
        'An employer brief source could not be reached',
        e,
        personal: [employer],
      );
    }
    if (context.mounted) {
      showMessage(
        context,
        'Could not read that page: $e. Udyoga has noted the problem, without your details. Open the page in '
        'Udyoga\'s browser and press Add to employer brief instead.',
      );
    }
  }
}

/// "Add to employer brief": reads the page open in [browser] (any page the
/// person chose to open, reviews included) and keeps what the brief needs.
Future<void> addPageToBrief(
  BuildContext context,
  WidgetRef ref,
  SiteBrowser browser, {
  String employer = '',
  String? jobId,
  String? applicationId,
}) async {
  final p = await browser.page().catchError((_) => null);
  if (!context.mounted) return;
  if (p == null || p.text.isEmpty) {
    return showMessage(context, 'Wait for the page to finish loading, then try again.');
  }
  final name = TextEditingController(text: employer);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Add to employer brief'),
      content: TextField(
        key: const ValueKey('brief.employer'),
        controller: name,
        autofocus: employer.isEmpty,
        decoration: const InputDecoration(labelText: 'Which employer is this page about?'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add')),
      ],
    ),
  );
  final who = name.text.trim();
  if (ok != true || who.isEmpty || !context.mounted) return;
  await _keep(
    context,
    ref,
    employer: who,
    url: p.url,
    title: p.title,
    text: p.text,
    items: briefItemsFromPage(url: p.url, text: p.text),
    jobId: jobId,
    applicationId: applicationId,
  );
}

Future<void> _keep(
  BuildContext context,
  WidgetRef ref, {
  required String employer,
  required String url,
  required String title,
  required String text,
  required List<NoteDraft> items,
  String? jobId,
  String? applicationId,
}) async {
  if (items.isEmpty) {
    return showMessage(
      context,
      'Nothing about values, reviews or red flags on this page. Try their "Our values" or "About us" page, a CQC '
      'report, or a reviews page.',
    );
  }
  final added = await ref.mutate((s) async {
    final n = await s.book.keepEmployerNotes(
      employer: employer,
      items: items,
      url: url,
      title: title,
      sourceDate: pageDate(text),
      jobId: jobId,
      applicationId: applicationId,
    );
    if (n > 0) {
      await s.book.addStep(
        ActivityKind.other,
        'Added a ${sourceKindOf(url).toLowerCase()} to the brief on $employer',
        url: url,
        applicationId: applicationId,
      );
    }
    return n;
  });
  if (!context.mounted) return;
  showMessage(
    context,
    added == 0
        ? 'Everything on this page is already in the brief on $employer.'
        : 'Kept $added ${added == 1 ? 'item' : 'items'} for $employer, each with this page\'s link and date.',
  );
}
