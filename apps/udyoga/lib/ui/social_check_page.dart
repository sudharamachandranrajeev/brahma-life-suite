import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../app/page_tools.dart';
import '../app/providers.dart';
import '../domain/json.dart';
import '../domain/licence_watch.dart';
import '../domain/social_advert.dart';
import '../domain/sponsors.dart';
import 'common.dart';
import 'kit/kit.dart';
import 'page_reader_sheet.dart' show mlKitConsent;

/// The social advert check (sponsorship plan S5): a care job advert from
/// Facebook, Instagram, TikTok, Telegram or WhatsApp, shared to Udyoga or
/// pasted here, checked against the registers. Udyoga never opens the post
/// itself; a link is kept as a link.
class SocialCheckPage extends ConsumerStatefulWidget {
  const SocialCheckPage({super.key, this.text = '', this.images = const [], this.lead});

  /// Words shared or pasted in.
  final String text;

  /// Screenshots shared in (paths on this device).
  final List<String> images;

  /// A saved lead to check again.
  final SocialLead? lead;

  @override
  ConsumerState<SocialCheckPage> createState() => _SocialCheckPageState();
}

class _SocialCheckPageState extends ConsumerState<SocialCheckPage> {
  late final text = TextEditingController(text: widget.lead?.text ?? widget.text);
  final employer = TextEditingController();
  var url = '';
  var image = '';
  AdvertCheck? check;
  SocialLead? saved;
  var busy = false;

  @override
  void initState() {
    super.initState();
    saved = widget.lead;
    url = widget.lead?.url ?? _firstLink(widget.text);
    image = widget.lead?.imageFile ?? '';
    employer.text = widget.lead?.employer ?? '';
    if (widget.images.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _readImage(widget.images.first).ignore());
    } else if (text.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check().ignore());
    }
  }

  @override
  void dispose() {
    text.dispose();
    employer.dispose();
    super.dispose();
  }

  static String _firstLink(String s) => RegExp(r'https?://\S+').firstMatch(s)?[0] ?? '';

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final s = data?.text?.trim() ?? '';
    if (s.isEmpty) {
      if (mounted) showMessage(context, 'Nothing to paste.');
      return;
    }
    setState(() {
      text.text = text.text.trim().isEmpty ? s : '${text.text.trim()}\n$s';
      if (url.isEmpty) url = _firstLink(s);
    });
  }

  Future<void> _pickImage() async {
    final r = await FilePicker.pickFiles(type: FileType.image, dialogTitle: 'Screenshot of the advert');
    final path = r.firstOrNull?.path;
    if (path != null) await _readImage(path);
  }

  /// Keeps a copy of the screenshot as evidence and reads its words.
  Future<void> _readImage(String path) async {
    setState(() => busy = true);
    try {
      final bytes = await File(path).readAsBytes();
      final dir = Directory(
        [(await getApplicationSupportDirectory()).path, 'social-evidence'].join(Platform.pathSeparator),
      );
      await dir.create(recursive: true);
      final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')).toLowerCase() : '.png';
      final copy = File(
        [dir.path, 'social-${DateTime.now().microsecondsSinceEpoch}$ext'].join(Platform.pathSeparator),
      );
      await copy.writeAsBytes(bytes);
      image = copy.path;
      final ocr = await ref.read(ocrProvider.future);
      if (!mounted) return;
      if (ocr == null) {
        showMessage(context, 'No text reader on this device: type or paste the advert\'s words.');
        return;
      }
      if (ocr is MlKitOcr && !await mlKitConsent(context, ref)) return;
      final words = (await ocr.read(bytes)).trim();
      if (!mounted) return;
      setState(() => text.text = text.text.trim().isEmpty ? words : '${text.text.trim()}\n$words');
      if (words.isNotEmpty) await _check();
    } on Object catch (e) {
      if (mounted) showMessage(context, 'Could not read the screenshot: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _check() async {
    final words = text.text.trim();
    if (words.isEmpty) return;
    setState(() => busy = true);
    try {
      final book = ref.read(sessionProvider).book;
      final register = await ref.read(sponsorRegisterProvider.future);
      final rules = await ref.read(sponsorRulesProvider.future);
      final notices = await ref.read(licenceNoticesProvider.future).catchError((_) => <LicenceNotice>[]);
      final l = await lookupAdvert(
        words,
        employer: employer.text,
        register: register,
        cqc: await ref.read(cqcStoreProvider.future).catchError((_) => null),
        companiesHouse: await ref.read(companiesHouseProvider.future).catchError((_) => null),
        removed: {
          for (final n in notices)
            if (n.change == 'removed') sponsorKey(n.employer): n.on,
        },
        savedHashes: {...await book.socialLeadHashes()}..remove(saved == null ? '' : advertHash(saved!.text)),
      );
      final c = checkAdvert(words, l: l, hourFloor: rules.hourlyFloorOn(today())?.amount, today: today());
      if (!mounted) return;
      setState(() {
        check = c;
        if (employer.text.trim().isEmpty) employer.text = l.employer;
      });
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    final c = check;
    final words = text.text.trim();
    if (words.isEmpty && image.isEmpty) return;
    final lead = await ref.mutate(
      (s) => s.book.saveSocialLead(
        SocialLead(
          id: saved?.id ?? '',
          status: saved?.status ?? 'new',
          notes: saved?.notes ?? '',
          created: saved?.created ?? '',
          platform: platformOf(url),
          url: url,
          text: words,
          imageFile: image,
          employer: employer.text.trim(),
          verdict: c?.verdict.name ?? '',
          evidence: c == null ? '' : jsonEncode({...c.toJson(), ...?_helper()}),
        ),
      ),
    );
    if (!mounted) return;
    setState(() => saved = lead);
    showMessage(context, 'Saved to social leads, with the advert as evidence.');
  }

  Map<String, Object?>? _helper() {
    final h = saved?.helperView ?? const {};
    return h.isEmpty ? null : {'helper': h};
  }

  @override
  Widget build(BuildContext context) {
    final c = check;
    return Scaffold(
      appBar: AppBar(title: const Text('Check a social media advert')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Paste the advert\'s words or a link, or add a screenshot. Udyoga checks the employer against the '
            'sponsor register, CQC and, with your key, Companies House. It never opens Facebook, Instagram, '
            'TikTok or Telegram itself.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('social-text'),
            controller: text,
            minLines: 4,
            maxLines: 12,
            decoration: const InputDecoration(labelText: 'Advert text or link', border: OutlineInputBorder()),
            onChanged: (s) {
              if (url.isEmpty) url = _firstLink(s);
            },
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('social-employer'),
            controller: employer,
            decoration: const InputDecoration(
              labelText: 'Employer (if the advert names one)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: const Text('Paste'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : _pickImage,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Add screenshot'),
              ),
              FilledButton.icon(
                key: const Key('social-check'),
                onPressed: busy ? null : _check,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Check'),
              ),
            ],
          ),
          if (image.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Screenshot kept as evidence.', style: Theme.of(context).textTheme.bodySmall),
          ],
          if (c != null || image.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  key: const Key('social-save'),
                  onPressed: busy ? null : _save,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(saved == null ? 'Save as a social lead' : 'Update the saved lead'),
                ),
              ),
            ),
          if (busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
          if (c != null) ...[const SizedBox(height: 16), AdvertCheckView(c), const SizedBox(height: 8)],
          if (saved?.helperView.isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            Text(
              'The helper app said: ${str(saved!.helperView['verdict'])}'
              '${strs(saved!.helperView['signs']).isEmpty ? '' : ' (${strs(saved!.helperView['signs']).join('; ')})'}',
            ),
          ],
        ],
      ),
    );
  }
}

Status _statusOf(AdvertVerdict v) => switch (v) {
  AdvertVerdict.doNotPay || AdvertVerdict.highRisk => Status.serious,
  AdvertVerdict.checkFirst || AdvertVerdict.couldNotVerify => Status.warning,
  AdvertVerdict.checksOut => Status.good,
};

/// A check's verdict, signs with their evidence and sources, what was not
/// checked, and where to turn.
class AdvertCheckView extends StatelessWidget {
  const AdvertCheckView(this.check, {super.key});
  final AdvertCheck check;

  @override
  Widget build(BuildContext context) {
    final c = check;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionCard(
          title: c.verdict.heading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(c.verdict.band, status: _statusOf(c.verdict)),
              const SizedBox(height: 8),
              Text(c.summary),
            ],
          ),
        ),
        if (c.signs.isNotEmpty)
          SectionCard(
            title: 'What we found',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final s in c.signs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.label, style: t.titleSmall),
                        if (s.evidence.isNotEmpty) Text('"${s.evidence}"', style: t.bodySmall),
                        if (s.source.url.isEmpty)
                          Text('Source: ${s.source.name}', style: t.bodySmall)
                        else
                          InkWell(
                            onTap: () => openLink(context, s.source.url),
                            child: Text(
                              'Source: ${s.source.name}',
                              style: t.bodySmall?.copyWith(decoration: TextDecoration.underline),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        SectionCard(title: 'What this check cannot tell you', child: Text(c.notChecked.join('\n'))),
        SectionCard(
          title: 'Where to turn',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in c.nextSteps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.phone.isEmpty ? s.title : '${s.title}: ${s.phone}', style: t.titleSmall),
                      Text(s.body, style: t.bodySmall),
                      if (s.url.isNotEmpty)
                        TextButton(
                          onPressed: () => openLink(context, s.url),
                          child: const Text('Open website'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The saved social leads and searches.
class SocialLeadsPage extends ConsumerWidget {
  const SocialLeadsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leads = ref.watch(socialLeadsProvider);
    final searches = ref.watch(socialSearchesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Social media adverts'),
        actions: [
          IconButton(
            key: const Key('social-new'),
            tooltip: 'Check an advert',
            icon: const Icon(Icons.add),
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SocialCheckPage())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionCard(
            title: 'Searches',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('These open in your browser. Udyoga does not read the results.'),
                for (final s in searches.value ?? const <SocialSearch>[])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.name),
                    subtitle: Text(s.query, maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => openLink(context, s.url),
                  ),
                TextButton.icon(
                  key: const Key('social-search-add'),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a search'),
                  onPressed: () => _addSearch(context, ref, searches.value ?? const []),
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'Saved adverts',
            child: switch (leads.value) {
              null => const LinearProgressIndicator(),
              [] => const Text('No saved adverts yet. Share one to Udyoga, or tap + to paste one.'),
              final list => Column(
                children: [
                  for (final l in list)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.employer.isNotEmpty ? l.employer : 'Advert on ${l.platform}'),
                      subtitle: Text(
                        l.text.isEmpty ? 'Screenshot not read yet' : l.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: l.verdictBand == null
                          ? null
                          : StatusPill(l.verdictBand!.band, status: _statusOf(l.verdictBand!)),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(builder: (_) => SocialCheckPage(lead: l)),
                      ),
                    ),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }

  Future<void> _addSearch(BuildContext context, WidgetRef ref, List<SocialSearch> have) async {
    final book = ref.read(sessionProvider).book;
    final profile = await book.profile();
    final suggested = suggestedSocialSearches(profile.targets.roles, profile.targets.locations);
    final name = TextEditingController(text: suggested.first.name);
    final query = TextEditingController(text: suggested.first.query);
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add a social search'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              controller: query,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Search'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || query.text.trim().isEmpty) return;
    await ref.mutate(
      (s) => s.book.setSocialSearches([...have, SocialSearch(name.text.trim(), query.text.trim())]),
    );
  }
}
