import 'dart:async';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/page_tools.dart';
import '../app/providers.dart';
import '../db/database.dart';
import '../domain/activity.dart';
import '../domain/answer_pack.dart';
import '../domain/employer_notes.dart';
import '../domain/form_fill.dart';
import '../domain/insights.dart';
import '../domain/json.dart';
import '../domain/linkedin.dart' show LinkedInTool;
import '../domain/pipeline.dart';
import '../domain/recipes.dart';
import '../domain/research_mode.dart';
import 'sections_ui.dart' show proposeSectionFrom;
import 'common.dart';
import 'employer_notes_ui.dart';
import 'form_fill_ui.dart';
import 'kit/kit.dart';
import 'jobs_page.dart';
import 'linkedin_page.dart' show openLinkedInTool;
import 'page_reader_sheet.dart';
import 'research_ui.dart';
import 'site_browser.dart';

/// Opens [url] inside Udyoga. With [applicationId] it is the application's
/// page: the candidate's answers sit beside the site, ready to copy or to
/// fill, and they mark it sent when they have pressed submit there.
/// Without, it is a site to browse, and the job on screen can be saved.
Future<void> openSite(
  BuildContext context, {
  required String url,
  required String title,
  String? applicationId,
}) => Navigator.of(context).push(
  MaterialPageRoute(
    builder: (_) => SitePage(url: url, title: title, applicationId: applicationId),
  ),
);

/// The most pages open at once. Each costs memory: a web view each on a
/// phone, a window each on a computer.
const maxTabs = 6;

/// Local setting: the page an application's form was last on, so the next
/// visit opens there.
String applicationPageKey(String applicationId) => 'udyoga.apply.page.$applicationId';

/// One open page.
class _Tab {
  _Tab(this.browser, {required this.url, required this.title, this.applicationId});
  final SiteBrowser browser;
  String url, title;

  /// The application this page is for, if any.
  String? applicationId;
  Widget? embedded;
  var opened = false;

  /// Applications whose confirmation page this tab has already handled:
  /// each is noted and offered once per tab.
  final confirmed = <String>{};
  final capturer = ResearchCapturer();
  final watcher = ScrollWatcher();
  var researchLogged = false;
  var ticks = 0;
}

class SitePage extends ConsumerStatefulWidget {
  const SitePage({super.key, required this.url, required this.title, this.applicationId});
  final String url, title;
  final String? applicationId;

  /// How often the open page is looked at (scroll position for research
  /// mode, confirmation text for applications). Reading only.
  static var lookEvery = const Duration(milliseconds: 1500);

  @override
  ConsumerState<SitePage> createState() => _SitePageState();
}

class _SitePageState extends ConsumerState<SitePage> {
  final _tabs = <_Tab>[];
  var _active = 0;
  var _showSite = true;
  var _noBrowser = false;
  Timer? _looker;
  var _looking = false;

  _Tab? get _tab => _tabs.isEmpty ? null : _tabs[_active.clamp(0, _tabs.length - 1)];
  bool get _applying => _tab?.applicationId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _openTab(widget.url, widget.title, applicationId: widget.applicationId, resume: true),
    );
  }

  @override
  void dispose() {
    _looker?.cancel();
    for (final t in _tabs) {
      t.browser.onClosed = null;
      t.browser.close();
    }
    super.dispose();
  }

  Future<void> _openTab(String url, String title, {String? applicationId, bool resume = false}) async {
    if (url.isEmpty) return;
    if (_tabs.length >= maxTabs) {
      return showMessage(
        context,
        '$maxTabs pages are open, the most Udyoga keeps so your device stays quick. Close one to open another.',
      );
    }
    final b = ref.read(siteBrowserProvider)();
    if (b == null) {
      setState(() => _noBrowser = true);
      await openLink(context, url);
      return;
    }
    var address = url;
    if (resume && applicationId != null) {
      final last = await ref.read(sessionProvider).db.localSetting(applicationPageKey(applicationId)) ?? '';
      if (last.startsWith('http')) address = last;
    }
    final tab = _Tab(b, url: address, title: title, applicationId: applicationId);
    b.onClosed = () {
      if (mounted && _tabs.contains(tab)) _closeTab(tab);
    };
    if (!mounted) return;
    setState(() {
      _tabs.add(tab);
      _active = _tabs.length - 1;
    });
    try {
      final w = await b.open(address, title: title);
      if (!mounted) return;
      setState(() {
        tab.embedded = w;
        tab.opened = true;
      });
      if (address != url) showMessage(context, 'Opened where you left off on this application.');
      if (applicationId != null) {
        await ref.mutate(
          (s) => s.book.addStep(
            ActivityKind.openPage,
            'Opened the job site',
            url: address,
            applicationId: applicationId,
          ),
        );
      }
      _looker ??= Timer.periodic(SitePage.lookEvery, (_) => _look());
    } on Object catch (e) {
      // No web view on this device (Linux needs WebKitGTK 4.1): the system
      // browser still works, without page copies.
      if (!mounted) return;
      setState(() {
        _tabs.remove(tab);
        _active = _tabs.isEmpty ? 0 : _tabs.length - 1;
        if (_tabs.isEmpty) _noBrowser = true;
      });
      await ref.read(sessionProvider).book.reportProblem('browser', 'The in-app browser did not open', e);
      if (!mounted) return;
      showMessage(context, 'Opening it in your browser instead ($e).');
      await openLink(context, address);
    }
  }

  Future<void> _closeTab(_Tab t) async {
    t.browser.onClosed = null;
    await t.browser.close();
    if (!mounted) return;
    setState(() {
      final i = _tabs.indexOf(t);
      _tabs.remove(t);
      if (_active >= i && _active > 0) _active--;
    });
    if (_tabs.isEmpty && mounted) Navigator.of(context).maybePop();
  }

  Future<void> _switchTo(int i) async {
    setState(() {
      _active = i;
      _showSite = true;
    });
    await _tabs[i].browser.focus();
  }

  Future<void> _newTab() async {
    final address = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open another page'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('tabs.address'),
                controller: address,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Web address', hintText: 'https://'),
                onSubmitted: (v) => Navigator.pop(context, v),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: const Text('LinkedIn'),
                    onPressed: () => Navigator.pop(context, 'https://www.linkedin.com/feed/'),
                  ),
                  ActionChip(
                    label: const Text('Facebook'),
                    onPressed: () => Navigator.pop(context, 'https://www.facebook.com/'),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, address.text), child: const Text('Open')),
        ],
      ),
    );
    var u = url?.trim() ?? '';
    if (u.isEmpty || !mounted) return;
    if (!u.startsWith('http')) u = 'https://$u';
    final host = Uri.tryParse(u)?.host ?? u;
    await _openTab(u, host.replaceFirst(RegExp(r'^www\.'), ''));
  }

  Future<void> _link(_Tab t) async {
    final apps = (ref.read(applicationsProvider).value ?? const <JobApplication>[])
        .where((a) => Stage.of(a.stage).open)
        .toList();
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Which application is this page for?'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(context, ''), child: const Text('None')),
          for (final a in apps)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, a.id),
              child: Text(a.company.isEmpty ? a.title : '${a.title}, ${a.company}'),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => t.applicationId = picked.isEmpty ? null : picked);
  }

  /// Looks at the open page: where it is (kept per application), a new
  /// screen for research mode, a confirmation page for an application.
  /// Reads only; never scrolls, clicks or loads anything.
  Future<void> _look() async {
    final t = _tab;
    if (_looking || t == null || !t.opened || !mounted) return;
    _looking = true;
    try {
      final at = decodeScroll(await t.browser.read(scrollProbeScript));
      if (at == null || !mounted) return;
      // The web view's own address wins over what the page's script says.
      final url = trustedPageUrl(await t.browser.currentUrl(), at.url);
      if (url.isEmpty || !mounted) return;
      final moved = url != t.url;
      if (moved) {
        t.url = url;
        final app = t.applicationId;
        if (app != null && !isSocialSite(url)) {
          await ref.read(sessionProvider).db.setLocalSetting(applicationPageKey(app), url);
        }
      }
      final research = ref.read(researchModeProvider).value ?? false;
      if (researchActiveOn(url, on: research) && t.watcher.settled(url, at.y)) await _capture(t);
      t.ticks++;
      final app = t.applicationId;
      if (app != null && !t.confirmed.contains(app) && !isSocialSite(url) && (moved || t.ticks % 3 == 0)) {
        await _checkSubmitted(t);
      }
    } on Object {
      // A page between loads cannot be read; the next look tries again.
    } finally {
      _looking = false;
    }
  }

  List<String> _knownEmployers() => {
    for (final a in ref.read(applicationsProvider).value ?? const <JobApplication>[])
      if (a.company.isNotEmpty) a.company,
    ...?ref.read(watchedEmployersProvider).value?.map((w) => w.name),
  }.toList();

  String? _jobAt(String url) {
    String bare(String u) => u.split(RegExp(r'[?#]')).first.replaceFirst(RegExp(r'/$'), '');
    final here = bare(url);
    return (ref.read(jobsProvider).value ?? const <Job>[])
        .where((j) => j.url.isNotEmpty && bare(j.url) == here)
        .firstOrNull
        ?.id;
  }

  /// The text on screen, with the address the web view itself reports;
  /// null when the page cannot be read or is not on an http(s) address.
  Future<ScreenText?> _screen(_Tab t) async {
    final screen = ScreenText.decode(await t.browser.read(visibleTextScript));
    if (screen == null) return null;
    final url = trustedPageUrl(await t.browser.currentUrl(), screen.url);
    return url.isEmpty
        ? null
        : ScreenText(url: url, title: screen.title, lines: screen.lines, alts: screen.alts);
  }

  /// Research mode: keeps what is new on the screen the person stopped at.
  Future<void> _capture(_Tab t) async {
    final screen = await _screen(t);
    if (screen == null || !mounted || !isSocialSite(screen.url)) return;
    final wasFull = t.capturer.full;
    final text = t.capturer.offer(screen);
    if (text == null) {
      if (t.capturer.full && !wasFull && mounted) {
        showMessage(context, 'Research mode kept $researchCapCap screens on this visit, the most it keeps.');
      }
      return;
    }
    final employer = guessEmployer(screen, _knownEmployers());
    await ref.mutate((s) async {
      await s.book.keepEmployerNotes(
        employer: employer,
        items: [NoteDraft(NoteKind.capture, text)],
        url: screen.url,
        title: screen.title,
        jobId: _jobAt(screen.url),
        applicationId: t.applicationId,
      );
      if (!t.researchLogged) {
        t.researchLogged = true;
        await s.book.addStep(
          ActivityKind.other,
          'Research mode on ${sourceKindOf(screen.url)}',
          detail: 'Screens you scrolled to are kept as research notes.',
          url: 'https://${Uri.tryParse(screen.url)?.host ?? ''}/',
          applicationId: t.applicationId,
        );
      }
    });
    if (mounted) setState(() {});
  }

  /// When the page reads like the portal's confirmation, logs it, keeps
  /// the answers filled through Udyoga with the application, and offers to
  /// move it to Applied.
  Future<void> _checkSubmitted(_Tab t) async {
    final appId = t.applicationId;
    if (appId == null || t.confirmed.contains(appId)) return;
    final page = await t.browser.page();
    if (page == null || !mounted) return;
    final url = safeWebUrl(page.url);
    final seen = submissionSeen(page.title, page.text);
    // Once per tab and application: a confirmation page seen again (a
    // reload, the next look) is not noted or offered twice.
    if (seen == null || url.isEmpty || !t.confirmed.add(appId)) return;
    final p = (url: url, title: capText(page.title, maxLabel), text: page.text);
    final session = ref.read(sessionProvider);
    final a = await session.book.application(appId);
    final filled = await filledAnswers(session.db, appId);
    await ref.mutate((s) async {
      await s.book.addStep(
        ActivityKind.submitSeen,
        p.title.isEmpty ? 'Confirmation page' : p.title,
        detail: [
          'The page said: "${seen.phrase}"',
          if (seen.reference.isNotEmpty) 'Reference: ${seen.reference}',
        ].join('\n'),
        url: p.url,
        applicationId: appId,
      );
      if (filled.isNotEmpty) {
        await s.book.archive(
          applicationId: appId,
          jobId: a.jobId,
          kind: 'submitted',
          at: nowLocal(),
          title: p.title.isEmpty ? 'Answers filled through Udyoga' : p.title,
          url: p.url,
          content: filledAnswersText(filled),
        );
        await s.db.setLocalSetting(filledAnswersKey(appId), '');
      }
      if (a.reference.isEmpty && seen.reference.isNotEmpty) {
        await s.book.save(s.db.jobApplications, a.copyWith(reference: seen.reference), a.id);
      }
    });
    if (!mounted || Stage.of(a.stage).index >= Stage.applied.index) return;
    final move = await confirm(
      context,
      title: 'Application sent?',
      message:
          'This page says "${seen.phrase}"${seen.reference.isEmpty ? '' : ' with reference ${seen.reference}'}. '
          '${filled.isEmpty ? '' : 'The answers you filled through Udyoga are kept with the application. '}'
          'Move it to Applied? Udyoga then starts the follow-up clock.',
      action: 'Move to Applied',
    );
    if (!move || !mounted) return;
    await ref.mutate((s) => s.book.moveTo(appId, Stage.applied, date: today()));
    if (mounted) showMessage(context, 'Moved to Applied. Udyoga will remind you to follow up.');
  }

  Future<({String url, String title, String text})?> _page() async {
    final p = await _tab?.browser.page();
    final url = safeWebUrl(p?.url);
    if (p == null || p.text.isEmpty || url.isEmpty) {
      if (mounted) showMessage(context, 'Open the page in Udyoga first.');
      return null;
    }
    return (url: url, title: capText(p.title, maxLabel), text: p.text);
  }

  /// "Udyoga proposes, you confirm": drafts a section from the task list
  /// on this page (pre-employment checks, next steps, documents required).
  Future<void> _proposeSection() async {
    final p = await _page();
    if (p == null || !mounted) return;
    await proposeSectionFrom(
      context,
      ref,
      text: p.text,
      title: p.title,
      url: p.url,
      applicationId: _tab?.applicationId,
    );
  }

  Future<void> _keepCopy() async {
    final p = await _page();
    final app = _tab?.applicationId;
    if (p == null || app == null || !mounted) return;
    final a = await ref.read(sessionProvider).book.application(app);
    await ref.mutate(
      (s) => s.book.archive(
        applicationId: a.id,
        jobId: a.jobId,
        kind: 'advert',
        at: nowLocal(),
        title: p.title,
        url: p.url,
        content: p.text,
      ),
    );
    if (mounted) showMessage(context, 'A copy of this page is kept with the application.');
  }

  Future<void> _saveJob() async {
    final p = await _page();
    if (p == null || !mounted) return;
    try {
      // Without an AI the page title stands in for the job title
      // ("Ward Clerk | HSC Jobs" gives "Ward Clerk").
      final posting = await readPosting(
        ref,
        url: p.url,
        text: p.text,
        title: p.title.split(RegExp(r'\s[|–-]\s')).first.trim(),
      );
      if (!mounted) return;
      if (posting == null || posting.title.isEmpty) {
        showMessage(context, 'No job advert on this page. Open the job first.');
        return;
      }
      final id = await saveAdvert(ref, posting);
      if (!mounted) return;
      showMessage(
        context,
        id == null ? 'This job is already saved.' : 'Saved to your jobs: ${posting.title}',
      );
    } on Object catch (e) {
      if (mounted) showMessage(context, 'Could not save it: $e');
    }
  }

  /// "Read this page" on LinkedIn or Facebook: keeps the text on screen as
  /// a research note, logs it, then offers the fit check (through saving
  /// the job) or AI help.
  Future<void> _readSocial(_Tab t) async {
    final screen = await _screen(t).catchError((_) => null);
    if (!mounted) return;
    if (screen == null || screen.lines.isEmpty) {
      return showMessage(
        context,
        'Nothing on screen to read yet. Wait for the page to load, then try again.',
      );
    }
    final text = [...screen.lines, for (final a in screen.alts) 'Picture: $a'].join('\n');
    final employer = guessEmployer(screen, _knownEmployers());
    await ref.mutate((s) async {
      await s.book.keepEmployerNotes(
        employer: employer,
        items: [NoteDraft(NoteKind.capture, text)],
        url: screen.url,
        title: screen.title,
        jobId: _jobAt(screen.url),
        applicationId: t.applicationId,
      );
      await s.book.addStep(
        ActivityKind.openPage,
        'Read a ${sourceKindOf(screen.url)} page${screen.title.isEmpty ? '' : ': ${screen.title}'}',
        url: screen.url,
        applicationId: t.applicationId,
      );
    });
    if (!mounted) return;
    final next = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kept as a research note'),
        content: Text(
          'The text on your screen is kept${employer.isEmpty ? '' : ' with the brief on $employer'}. What next?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
          TextButton(
            onPressed: () => Navigator.pop(context, 'ai'),
            child: const Text('Ask the AI to help reply'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'job'),
            child: const Text('Save the job, check my fit'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (next == 'job') return readOpenPage(context, ref, t.browser);
    if (next == 'ai') {
      await openLinkedInTool(
        context,
        ref,
        LinkedInTool.comment,
        prefill: {'posts': text.length > 3000 ? text.substring(0, 3000) : text},
      );
    }
  }

  Future<void> _sent(List<PackSection> pack) async {
    final app = _tab?.applicationId;
    if (app == null) return;
    final ok = await confirm(
      context,
      title: 'Mark as sent?',
      message:
          'Only once you have pressed submit on the site. Udyoga starts the follow-up clock '
          'and keeps a copy of these answers.',
      action: 'It is sent',
    );
    if (!ok || !mounted) return;
    await ref.mutate((s) => s.book.markSent(app, today: today(), sent: packText(pack)));
    if (!mounted) return;
    showMessage(context, 'Marked as sent. Udyoga will remind you to follow up.');
    Navigator.of(context).pop();
  }

  Widget _tabStrip() {
    final scheme = Theme.of(context).colorScheme;
    // The tabs scroll; the buttons beside them stay in view.
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  for (final (i, t) in _tabs.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        key: ValueKey('tabs.tab.$i'),
                        selected: i == _active,
                        showCheckmark: false,
                        avatar: Icon(t.applicationId == null ? Icons.public : Icons.link, size: 18),
                        label: Text(t.title.length > 24 ? '${t.title.substring(0, 23)}…' : t.title),
                        tooltip: t.applicationId == null ? t.title : '${t.title} (linked to an application)',
                        onPressed: () => _switchTo(i),
                        onDeleted: () => _closeTab(t),
                        deleteButtonTooltipMessage: 'Close this page',
                        selectedColor: scheme.secondaryContainer,
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('tabs.new'),
            icon: const Icon(Icons.add),
            tooltip: 'Open another page (${_tabs.length} of $maxTabs)',
            onPressed: _newTab,
          ),
          if (_tab != null)
            IconButton(
              icon: const Icon(Icons.link),
              tooltip: 'Link this page to an application',
              onPressed: () => _link(_tab!),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _tab;
    final opened = t?.opened ?? false;
    final social = t != null && isSocialSite(t.url);
    final research = researchActiveOn(t?.url ?? '', on: ref.watch(researchModeProvider).value ?? false);
    final answers = _applying ? _Answers(applicationId: t!.applicationId!, onSent: _sent) : null;
    final company = t?.applicationId == null
        ? ''
        : (ref.watch(applicationsProvider).value ?? const <JobApplication>[])
                  .where((a) => a.id == t!.applicationId)
                  .firstOrNull
                  ?.company ??
              '';
    final actions = [
      if (_applying)
        IconButton(
          icon: const Icon(Icons.inventory_2_outlined),
          tooltip: 'Keep a copy of this page',
          onPressed: opened ? _keepCopy : null,
        )
      else if (!social)
        IconButton(
          icon: const Icon(Icons.bookmark_add_outlined),
          tooltip: 'Save this job',
          onPressed: opened ? _saveJob : null,
        ),
      IconButton(
        key: const ValueKey('site.read'),
        icon: const Icon(Icons.document_scanner_outlined),
        tooltip: 'Read this page',
        onPressed: opened ? () => social ? _readSocial(t) : readOpenPage(context, ref, t!.browser) : null,
      ),
      if (!social)
        IconButton(
          key: const ValueKey('site.fill'),
          icon: const Icon(Icons.auto_fix_high),
          tooltip: 'Fill from my answers',
          onPressed: opened
              ? () => fillFromAnswers(context, ref, t!.browser, applicationId: t.applicationId)
              : null,
        ),
      if (ref.watch(recipesProvider).value?.ofMode(RecipeMode.assistFill).isNotEmpty ?? false)
        IconButton(
          icon: const Icon(Icons.edit_note),
          tooltip: 'Fill a text box',
          onPressed: opened ? () => fillOnPage(context, ref, t!.browser) : null,
        ),
      IconButton(
        key: const ValueKey('site.brief'),
        icon: const Icon(Icons.fact_check_outlined),
        tooltip: 'Add to employer brief',
        onPressed: opened
            ? () =>
                  addPageToBrief(context, ref, t!.browser, employer: company, applicationId: t.applicationId)
            : null,
      ),
      if (!social)
        IconButton(
          key: const ValueKey('site.section'),
          icon: const Icon(Icons.playlist_add_check),
          tooltip: 'Make a section from this page',
          onPressed: opened ? _proposeSection : null,
        ),
      IconButton(
        icon: const Icon(Icons.open_in_browser),
        tooltip: 'Open in my browser',
        onPressed: t == null ? null : () => openLink(context, t.url),
      ),
    ];
    final researchNote = research
        ? StatusLabel(
            Status.info,
            'Research mode is on: ${t!.capturer.kept} of $researchCapCap screens kept on this visit. You scroll; '
            'Udyoga only reads what is on your screen. Text in pictures is not read here, only their descriptions.',
          )
        : null;

    // Android: the sites in the page, the answers a tab away.
    if (_tabs.any((t) => t.embedded != null)) {
      return Scaffold(
        appBar: AppBar(
          title: Text(t?.title ?? widget.title, overflow: TextOverflow.ellipsis),
          actions: actions,
          bottom: answers == null
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('Site'), icon: Icon(Icons.public)),
                        ButtonSegment(
                          value: false,
                          label: Text('Your answers'),
                          icon: Icon(Icons.assignment),
                        ),
                      ],
                      selected: {_showSite},
                      onSelectionChanged: (v) => setState(() => _showSite = v.first),
                    ),
                  ),
                ),
        ),
        body: Column(
          children: [
            _tabStrip(),
            ?researchNote,
            Expanded(
              child: IndexedStack(
                index: _showSite || answers == null ? _active : _tabs.length,
                children: [for (final t in _tabs) t.embedded ?? const SizedBox.shrink(), ?answers],
              ),
            ),
          ],
        ),
      );
    }

    // Computers: each page in its own window, the answers here.
    return PageScaffold(
      title: t?.title ?? widget.title,
      actions: actions,
      children: [
        if (!_noBrowser) _tabStrip(),
        ?researchNote,
        SectionCard(
          title: _noBrowser ? 'Opened in your browser' : 'Each page opens in its own window',
          child: Text(
            [
              if (_applying)
                'Sign in and open the form there. Press Fill from my answers (the wand) to fill what Udyoga knows, '
                    'check every box, and press submit on the site yourself. Udyoga notices the confirmation page.'
              else if (social)
                'Sign in there, and do all the scrolling and clicking yourself. Press Read this page to keep what '
                    'is on screen.'
              else
                'Search there. When a job you like is on screen, save it to Udyoga with the bookmark button.',
              'The tabs above switch between windows; each window shares one sign-in. Google sign-in does not '
                  'work inside apps: use the site\'s own e-mail sign-in, or Open in my browser. Captchas stay for '
                  'you to do. On Linux the in-app browser is the least reliable.',
            ].join(' '),
          ),
        ),
        ?answers,
      ],
    );
  }
}

/// The answer pack for an application, section by section.
class _Answers extends ConsumerWidget {
  const _Answers({required this.applicationId, required this.onSent});
  final String applicationId;
  final Future<void> Function(List<PackSection>) onSent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).value;
    final a = (ref.watch(applicationsProvider).value ?? const <JobApplication>[])
        .where((a) => a.id == applicationId)
        .firstOrNull;
    if (p == null || a == null) return const SkeletonCards(count: 2);
    final cv = applicationCv(ref.watch(resumesProvider).value ?? const <Resume>[], a);
    final statement = cv == null ? '' : TailorNotes(decodeObject(cv.tailoring)).coverLetter;
    final referees = (ref.watch(leadsProvider).value ?? const <Lead>[])
        .where((l) => l.kind == 'referee')
        .toList();
    final pack = answerPack(p, statement: statement, referees: referees);
    final sent = Stage.of(a.stage).index >= Stage.applied.index;
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      children: [
        for (final s in pack)
          SectionCard(
            title: s.title,
            trailing: s.ready
                ? IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'Copy ${s.title.toLowerCase()}',
                    onPressed: () => copyText(context, s.text, what: '${s.title} copied.'),
                  )
                : const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: StatusPill('To fill in', status: Status.warning),
                  ),
            child: s.ready
                ? SelectableText(s.text)
                : Text(s.missing, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton.icon(
            onPressed: sent ? null : () => onSent(pack),
            icon: const Icon(Icons.send),
            label: Text(
              sent ? 'Sent ${a.applied == null ? '' : niceDate(a.applied!)}' : 'I have submitted it',
            ),
          ),
        ),
      ],
    );
  }
}
