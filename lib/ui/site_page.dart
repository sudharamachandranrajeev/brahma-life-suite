import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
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
import '../domain/learn_browsing.dart';
import '../domain/learn_use.dart' show LearnUseBook;
import '../domain/linkedin.dart' show LinkedInTool;
import '../domain/pipeline.dart';
import '../domain/question_inventory.dart' show QuestionGroup;
import '../domain/recipes.dart';
import '../domain/research_mode.dart';
import 'sections_ui.dart' show ApplicationSections, proposeSectionFrom;
import 'answers_page.dart' show questionGroupsProvider;
import 'common.dart';
import 'employer_notes_ui.dart';
import 'form_fill_ui.dart';
import 'kit/kit.dart';
import 'jobs_page.dart';
import 'learn_ui.dart';
import 'learn_use_ui.dart' show EmployerTipsCard;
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

/// The most pages open at once. Each costs memory: a web view each (a
/// window each on Linux).
const maxTabs = 6;

/// Local setting: whether the side panel beside the page is open on this
/// device ('open' or 'closed'; open when not set).
const sitePanelKey = 'udyoga.site.panel';

/// The narrowest window that has the side panel beside the page; narrower
/// ones show it below.
const sidePanelBesideFrom = 900.0;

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

  /// Rebuilds the page when the address bar's state changes.
  VoidCallback? onState;

  /// Applications whose confirmation page this tab has already handled:
  /// each is noted and offered once per tab.
  final confirmed = <String>{};
  final capturer = ResearchCapturer();
  final watcher = ScrollWatcher();

  /// The page as Udyoga draws it, for reading the text in its pictures
  /// (research mode). Read in memory only, never kept.
  final shot = GlobalKey();
  var researchLogged = false;
  var ticks = 0;

  /// Learning from employer pages: where it has got to on [learn]'s page,
  /// that page's text as last read (a scroll that loads nothing new is not
  /// read again), and a page still loading, read again at the next look.
  LearnProgress? learn;
  var learnHash = 0;
  String? learnRetry;
  var learnTries = 0;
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
  var _panel = true;

  /// The person has shown or hidden the panel on this visit, so the stored
  /// choice, read after the page opens, does not undo it.
  var _panelTouched = false;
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
    ref.read(sessionProvider).db.localSetting(sitePanelKey).then((v) {
      if (mounted && !_panelTouched && v == 'closed') setState(() => _panel = false);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _looker?.cancel();
    for (final t in _tabs) {
      _forget(t);
      t.browser.close();
    }
    super.dispose();
  }

  /// Stops listening to [t]'s browser.
  void _forget(_Tab t) {
    t.browser.onClosed = null;
    if (t.onState case final f?) t.browser.state?.removeListener(f);
    t.onState = null;
  }

  Future<void> _togglePanel() async {
    setState(() {
      _panel = !_panel;
      _panelTouched = true;
    });
    await ref.read(sessionProvider).db.setLocalSetting(sitePanelKey, _panel ? 'open' : 'closed');
  }

  Future<void> _openTab(String url, String title, {String? applicationId, bool resume = false}) async {
    if (url.isEmpty) return;
    // Only http and https open inside Udyoga; anything else goes to the
    // system's link check, which refuses what is not a web address. With
    // no page open, the empty page closes.
    if (safeWebUrl(url).isEmpty) {
      await openLink(context, url);
      if (mounted && _tabs.isEmpty) await Navigator.of(context).maybePop();
      return;
    }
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
      if (safeWebUrl(last).isNotEmpty) address = last;
    }
    final tab = _Tab(b, url: address, title: title, applicationId: applicationId);
    b.onClosed = () {
      if (mounted && _tabs.contains(tab)) _closeTab(tab);
    };
    tab.onState = () {
      if (mounted && _tabs.contains(tab)) setState(() {});
    };
    b.state?.addListener(tab.onState!);
    if (!mounted) return;
    final before = _tab;
    setState(() {
      _tabs.add(tab);
      _active = _tabs.length - 1;
    });
    unawaited(before?.browser.suspend());
    try {
      final w = await b.open(address, title: title);
      if (!mounted || !_tabs.contains(tab)) {
        // Closed while it opened: free it, and note nothing.
        unawaited(b.close());
        return;
      }
      if (_tab != tab) unawaited(b.suspend());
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
      if (!mounted || !_tabs.contains(tab)) return;
      _forget(tab);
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

  /// Closes [t] and frees its web view: off the screen first (a frame
  /// drawn without it), so nothing draws a view that is gone.
  Future<void> _closeTab(_Tab t) async {
    if (!_tabs.contains(t)) return;
    _forget(t);
    if (mounted) {
      setState(() {
        final i = _tabs.indexOf(t);
        _tabs.remove(t);
        if (_active >= i && _active > 0) _active--;
      });
      await WidgetsBinding.instance.endOfFrame;
    }
    await t.browser.close();
    if (!mounted) return;
    if (_tabs.isEmpty) {
      await Navigator.of(context).maybePop();
    } else {
      await _tab?.browser.resume();
    }
  }

  Future<void> _switchTo(int i) async {
    final before = _tab;
    setState(() => _active = i);
    final now = _tabs[i];
    if (before != null && before != now) await before.browser.suspend();
    await now.browser.resume();
    await now.browser.focus();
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
      if (researchActiveOn(url, on: research)) {
        if (t.watcher.settled(url, at.y)) await _capture(t);
      } else if (!isSocialSite(url) && (ref.read(learnBrowsingProvider).value ?? true)) {
        // Called first, so it sees every look; a page that was still
        // loading is read again at the next look.
        if (t.watcher.settled(url, at.y) || t.learnRetry == url) await _learn(t, url);
      }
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

  /// Learns from the employer page the person stopped on (see
  /// domain/learn_browsing.dart): reads what the page has loaded, keeps
  /// what an applicant needs, and shows how far it has got. The first read
  /// of a page shows each stage; a scroll that loads more adds to it
  /// quietly. Turning the setting off, or leaving the page, stops it before
  /// anything is kept. Reads only; never scrolls, clicks or loads anything.
  Future<void> _learn(_Tab t, String url) async {
    final session = ref.read(sessionProvider);
    Future<bool> still() async =>
        mounted && t.url == url && learnBrowsingOn(await session.db.localSetting(learnBrowsingKey));
    if (!await still()) return;
    final apps = ref.read(applicationsProvider).value ?? const <JobApplication>[];
    final jobs = ref.read(jobsProvider).value ?? const <Job>[];
    final jobId = _jobAt(url);
    // Only applications and jobs the person acted on vouch for a site; a
    // listing a feed brought in never does (see trustAnchors).
    final known = trustAnchors(applications: apps, jobs: jobs);
    final why = learnWhy(
      url,
      linked: t.applicationId != null || jobId != null,
      knownUrls: [for (final k in known) k.url],
    );
    if (why == null) return;
    if (t.learnRetry != url) t.learnTries = 0;
    final fresh = t.learn?.url != url;
    void show(LearnProgress p) {
      if (!mounted) return;
      setState(() => t.learn = p);
    }

    if (fresh) show(LearnProgress(stage: LearnStage.reading, url: url));
    final read = LearnPage.decode(await t.browser.read(learnPageScript));
    if (!await still()) return;
    if (read == null || read.loading || read.text.trim().length < 40) {
      // Still loading: read again at the next look, a few times.
      t.learnRetry = ++t.learnTries <= 5 ? url : null;
      if (t.learnRetry == null && fresh && mounted) setState(() => t.learn = null);
      return;
    }
    t.learnRetry = null;
    // The web view's own address, not the one the page's script reports.
    final page = LearnPage(
      url: url,
      title: read.title,
      text: read.text,
      ld: read.ld,
      siteName: read.siteName,
      links: read.links,
    );
    final hash = page.text.hashCode;
    if (!fresh && hash == t.learnHash) return;
    t.learnHash = hash;
    final app = apps.where((a) => a.id == t.applicationId).firstOrNull;
    final job = jobs.where((j) => j.id == jobId).firstOrNull;
    final acted = job != null && actedOn(job);
    final company = [
      app?.company ?? '',
      if (acted) job.company,
      companyOnSameSite(url, known),
    ].firstWhere((c) => c.trim().isNotEmpty, orElse: () => '');
    final lines = page.text.split('\n').where((l) => l.trim().isNotEmpty).take(40).toList();
    final employer = learnEmployerName(
      url: url,
      company: company,
      // A feed's listing names its employer, but only as a claim.
      listed: acted ? '' : job?.company ?? '',
      markup: page.markupEmployer,
      guessed: guessEmployer(ScreenText(url: url, title: page.title, lines: lines), _knownEmployers()),
      labelled: employerLabelIn(page.text),
      siteName: page.siteName,
      linked: app != null || acted,
      known: known,
      existing: [..._knownEmployers(), ...await session.book.notedEmployers()],
    );
    if (!await still()) return;
    if (employer.isEmpty) return show(LearnProgress(stage: LearnStage.unclear, url: url));
    final found = <NoteDraft>[];
    var p = LearnProgress(stage: LearnStage.reading, url: url, employer: employer);
    for (final area in LearnArea.values) {
      if (fresh) {
        show(p = p.copyWith(stage: LearnStage.looking, area: area));
        // Lets the bar show this step before the next.
        await Future<void>.delayed(Duration.zero);
      }
      if (!await still()) {
        if (mounted && t.learn?.url == url && t.learn!.busy) setState(() => t.learn = null);
        return;
      }
      found.addAll(learnArea(area, page));
    }
    final items = tidyItems(found);
    final added = items.isEmpty
        ? 0
        : await ref.mutate(
            (s) => s.book.keepEmployerNotes(
              employer: employer,
              items: items,
              url: url,
              title: page.title,
              sourceDate: pageDate(page.text),
              jobId: jobId,
              applicationId: t.applicationId,
            ),
          );
    // A watched employer with no careers page yet gets the one its notes
    // came from, when its own applications or saved jobs are on that site.
    if (added > 0 && mounted) {
      final own = [
        for (final k in known)
          if (resemblesEmployer(k.company, employer)) k.url,
      ];
      if (own.isNotEmpty && (await session.book.giveWatchCareersPage(employer, linkedUrls: own)).isNotEmpty) {
        if (mounted) ref.changed();
      }
    }
    final coverage = await session.book.employerCoverage(employer);
    if (!mounted || t.url != url) return;
    show(
      LearnProgress(
        stage: LearnStage.done,
        url: url,
        employer: employer,
        added: added + (fresh ? 0 : t.learn?.added ?? 0),
        coverage: coverage,
        suggestions: gapLinks(page, coverage),
      ),
    );
  }

  /// The learning bar for [t]'s page, or null when there is none.
  Widget? _learnBar(_Tab? t, {required bool on}) {
    final p = t?.learn;
    if (t == null || p == null || !on || p.url != t.url) return null;
    return LearnStatusBar(
      p,
      onTap: switch (p.stage) {
        LearnStage.done => () => showLearnedFromPage(
          context,
          p,
          onOpen: (url, title) => _openTab(url, title),
        ),
        LearnStage.unclear => () => _link(t),
        _ => null,
      },
    );
  }

  /// The text on screen, with the address the web view itself reports;
  /// null when the page cannot be read or is not on an http(s) address.
  Future<ScreenText?> _screen(_Tab t) async {
    final screen = ScreenText.decode(await t.browser.read(visibleTextScript));
    if (screen == null) return null;
    final url = trustedPageUrl(await t.browser.currentUrl(), screen.url);
    return url.isEmpty
        ? null
        : ScreenText(
            url: url,
            title: screen.title,
            lines: screen.lines,
            alts: screen.alts,
            pics: screen.pics,
          );
  }

  /// Research mode: the text in the large pictures on [screen], read by the
  /// device's text reader from the page as Udyoga draws it. Empty when
  /// there are none, the person turned it off, there is no text reader (or
  /// ML Kit has not been agreed to), or the device cannot draw the page
  /// into a picture. The picture stays in memory and is dropped here.
  Future<List<String>> _pictureText(_Tab t, ScreenText screen) async {
    final db = ref.read(sessionProvider).db;
    // At most twice the screen's size in pixels: enough to read, not more.
    final ratio = math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
    return readPictureText(
      screen,
      on: () async => await db.localSetting(researchOcrKey) != 'off',
      engine: () async {
        final ocr = await ref.read(ocrProvider.future);
        // ML Kit only once the person agreed to it (for Read this page).
        if (ocr is MlKitOcr && await db.localSetting(mlKitConsentKey) != 'yes') return null;
        return ocr;
      },
      capture: () async {
        final boundary = t.shot.currentContext?.findRenderObject();
        if (boundary is! RenderRepaintBoundary || !boundary.hasSize) return null;
        final image = await boundary.toImage(pixelRatio: ratio);
        try {
          final rgba = await image.toByteData();
          if (rgba == null || looksBlank(rgba.buffer.asUint8List())) return null;
          return (await image.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      },
    );
  }

  /// Research mode: keeps what is new on the screen the person stopped at.
  Future<void> _capture(_Tab t) async {
    final screen = await _screen(t);
    if (screen == null || !mounted || !isSocialSite(screen.url)) return;
    final wasFull = t.capturer.full;
    final pictures = t.capturer.full ? const <String>[] : await _pictureText(t, screen);
    if (!mounted) return;
    final text = t.capturer.offer(screen, pictures: pictures);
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

  /// "Report a problem": what went wrong, queued for the developer with
  /// technical facts only (not the address, the page or the person's
  /// details).
  Future<void> _reportProblem() async {
    const choices = [
      'The page does not load or look right',
      'Fill from my answers missed or mixed up boxes',
      'The confirmation page was not noticed',
      'Something else',
    ];
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Report a problem with this page'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              'Udyoga notes what went wrong for a fix, without the address, the page or your details.',
            ),
          ),
          for (final (i, c) in choices.indexed)
            SimpleDialogOption(
              key: ValueKey('report.$i'),
              onPressed: () => Navigator.pop(context, c),
              child: Text(c),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    await ref.mutate((s) => s.book.reportProblem('browser', 'Site page: $picked', null));
    if (mounted) showMessage(context, 'Noted for a fix. Thank you.');
  }

  /// The address the web view itself is on, else the one Udyoga last saw.
  String _address(_Tab t) {
    final native = t.browser.state?.value.url ?? '';
    return native.isEmpty ? t.url : native;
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

  /// Back, forward and reload (when the page is inside Udyoga), the page's
  /// real address to read and copy, and a loading bar.
  Widget _addressBar(_Tab t) {
    final scheme = Theme.of(context).colorScheme;
    final s = t.browser.state?.value;
    // Only the address the web view reports (empty until it has), so the
    // bar never shows where a page was asked for rather than where it is.
    final url = s == null ? t.url : s.url;
    final secure = s?.secure;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 8, 4),
          child: Row(
            children: [
              if (s != null) ...[
                IconButton(
                  key: const ValueKey('site.back'),
                  tooltip: 'Back a page',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: s.canGoBack ? t.browser.back : null,
                ),
                IconButton(
                  key: const ValueKey('site.forward'),
                  tooltip: 'Forward a page',
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: s.canGoForward ? t.browser.forward : null,
                ),
                IconButton(
                  key: const ValueKey('site.reload'),
                  tooltip: 'Reload this page',
                  icon: const Icon(Icons.refresh),
                  onPressed: t.opened ? t.browser.reload : null,
                ),
              ] else
                const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.only(left: 14, right: 2),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      // The web view's own verdict on the connection
                      // (Windows); a plain globe where it gives none.
                      Tooltip(
                        message: switch (secure) {
                          true => 'The connection to this site is secure',
                          false => 'The connection to this site is not secure',
                          null => 'The address of this page',
                        },
                        child: Icon(
                          switch (secure) {
                            true => Icons.lock_outline,
                            false => Icons.no_encryption_outlined,
                            null => Icons.public,
                          },
                          key: const ValueKey('site.security'),
                          size: 18,
                          color: secure == false ? scheme.error : scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: 'The address of this page (read only)',
                          child: Text(
                            url,
                            key: const ValueKey('site.address'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('site.copyAddress'),
                        tooltip: 'Copy the address',
                        icon: const Icon(Icons.copy, size: 18),
                        onPressed: url.isEmpty ? null : () => copyText(context, url, what: 'Address copied.'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 3,
          child: (s?.loading ?? false) ? const LinearProgressIndicator(key: ValueKey('site.loading')) : null,
        ),
      ],
    );
  }

  Widget _tool(String key, IconData icon, String label, String tip, VoidCallback? onPressed) => Tooltip(
    message: tip,
    child: TextButton.icon(
      key: ValueKey(key),
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(label),
    ),
  );

  /// The labelled tools for the page, and the less used ones under More.
  Widget _toolbar(_Tab? t, {required bool opened, required bool social, required String company}) {
    final browser = t?.browser;
    final ready = opened && browser != null;
    final recipes = ref.watch(recipesProvider).value?.ofMode(RecipeMode.assistFill).isNotEmpty ?? false;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  if (_applying)
                    _tool(
                      'site.keep',
                      Icons.inventory_2_outlined,
                      'Keep a copy',
                      'Keep a copy of this page',
                      ready ? _keepCopy : null,
                    )
                  else if (!social)
                    _tool(
                      'site.save',
                      Icons.bookmark_add_outlined,
                      'Save job',
                      'Save this job',
                      ready ? _saveJob : null,
                    ),
                  if (social)
                    _tool(
                      'site.read',
                      Icons.document_scanner_outlined,
                      'Read this page',
                      'Read this page',
                      ready ? () => _readSocial(t!) : null,
                    )
                  else ...[
                    _tool(
                      'site.fill',
                      Icons.auto_fix_high,
                      'Fill from my answers',
                      'Fill from my answers',
                      ready
                          ? () => fillFromAnswers(context, ref, browser, applicationId: t!.applicationId)
                          : null,
                    ),
                    _tool(
                      'site.section',
                      Icons.playlist_add_check,
                      'Make a section',
                      'Make a section from this page',
                      ready ? _proposeSection : null,
                    ),
                  ],
                  _tool(
                    'site.answers',
                    _panel ? Icons.view_sidebar : Icons.view_sidebar_outlined,
                    'Answers',
                    _panel ? 'Hide your answers' : 'Show your answers beside the page',
                    _togglePanel,
                  ),
                  _tool(
                    'site.open',
                    Icons.open_in_browser,
                    'Open in my browser',
                    'Open in my browser',
                    t == null ? null : () => openLink(context, _address(t)),
                  ),
                  _tool(
                    'site.report',
                    Icons.flag_outlined,
                    'Report a problem',
                    'Report a problem with this page',
                    _reportProblem,
                  ),
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('site.more'),
            tooltip: 'More tools',
            enabled: ready,
            icon: const Icon(Icons.more_vert),
            onSelected: (v) => switch (v) {
              'read' => readOpenPage(context, ref, browser!),
              'text' => fillOnPage(context, ref, browser!),
              'brief' => addPageToBrief(
                context,
                ref,
                browser!,
                employer: company,
                applicationId: t?.applicationId,
              ),
              'limits' => showSiteLimits(context),
              _ => null,
            },
            itemBuilder: (_) => [
              if (!social)
                const PopupMenuItem(
                  value: 'read',
                  key: ValueKey('site.read'),
                  child: ListTile(
                    leading: Icon(Icons.document_scanner_outlined),
                    title: Text('Read this page'),
                  ),
                ),
              if (recipes)
                const PopupMenuItem(
                  value: 'text',
                  child: ListTile(leading: Icon(Icons.edit_note), title: Text('Fill a text box')),
                ),
              const PopupMenuItem(
                value: 'brief',
                key: ValueKey('site.brief'),
                child: ListTile(
                  leading: Icon(Icons.fact_check_outlined),
                  title: Text('Add to employer brief'),
                ),
              ),
              const PopupMenuItem(
                value: 'limits',
                key: ValueKey('site.limits'),
                child: ListTile(leading: Icon(Icons.help_outline), title: Text("What doesn't work here")),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The pages: each inside Udyoga where the device can, else a note.
  Widget _pageArea() {
    if (_noBrowser) {
      return const _PageNote(
        title: 'Opened in your browser',
        text:
            'This device has no in-app browser, so the page opened in your own browser. Your answers are '
            'here to copy.',
      );
    }
    if (_tabs.isEmpty) return const Center(child: CircularProgressIndicator());
    return IndexedStack(
      index: _active.clamp(0, _tabs.length - 1),
      sizing: StackFit.expand,
      children: [
        for (final t in _tabs)
          KeyedSubtree(
            key: ObjectKey(t),
            child:
                (t.embedded == null ? null : RepaintBoundary(key: t.shot, child: t.embedded)) ??
                (t.opened
                    // Linux: the page has a window of its own.
                    ? const _PageNote(
                        title: 'This page opens in its own window',
                        text:
                            'The tabs above switch between windows, and every window shares one sign-in. '
                            'Google sign-in does not work inside apps: use the site\'s own e-mail sign-in, or '
                            'Open in my browser.',
                      )
                    : const Center(child: CircularProgressIndicator())),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _tab;
    final opened = t?.opened ?? false;
    final social = t != null && isSocialSite(t.url);
    final research = researchActiveOn(t?.url ?? '', on: ref.watch(researchModeProvider).value ?? false);
    final company = t?.applicationId == null
        ? ''
        : (ref.watch(applicationsProvider).value ?? const <JobApplication>[])
                  .where((a) => a.id == t!.applicationId)
                  .firstOrNull
                  ?.company ??
              '';
    final researchNote = research
        ? StatusLabel(
            Status.info,
            'Research mode is on: ${t!.capturer.kept} of $researchCapCap screens kept on this visit. You scroll; '
            'Udyoga only reads what is on your screen. Text in pictures is not read here, only their descriptions.',
          )
        : null;
    final panel = _SidePanel(
      applicationId: t?.applicationId,
      onSent: _sent,
      onLink: t == null ? null : () => _link(t),
      onHide: _togglePanel,
    );
    return Scaffold(
      appBar: AppBar(title: Text(t?.title ?? widget.title, overflow: TextOverflow.ellipsis)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_noBrowser) _tabStrip(),
          if (t != null && !_noBrowser) _addressBar(t),
          _toolbar(t, opened: opened, social: social, company: company),
          const Divider(height: 1),
          ?researchNote,
          ?_learnBar(t, on: ref.watch(learnBrowsingProvider).value ?? true),
          // Measured here, below the bars, so the panel's share is of the
          // space the page and panel really have.
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final page = _pageArea();
                if (box.maxWidth >= sidePanelBesideFrom) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: page),
                      if (_panel) ...[const VerticalDivider(width: 1), SizedBox(width: 380, child: panel)],
                    ],
                  );
                }
                // A phone: the panel below the page, out of the way while
                // the keyboard is up (typing into the page) or the space is
                // too short for both.
                final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
                final below = _panel && !keyboard && box.maxHeight >= 320;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: page),
                    if (below) ...[
                      const Divider(height: 1),
                      SizedBox(height: box.maxHeight * 0.4, child: panel),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A short note where a page would be.
class _PageNote extends StatelessWidget {
  const _PageNote({required this.title, required this.text});
  final String title, text;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: SectionCard(title: title, child: Text(text)),
  );
}

/// Beside the page (below it on a narrow window): the job, where the
/// application stands, the application's sections, answers to copy and the
/// answer pack.
class _SidePanel extends ConsumerWidget {
  const _SidePanel({
    required this.applicationId,
    required this.onSent,
    required this.onLink,
    required this.onHide,
  });
  final String? applicationId;
  final Future<void> Function(List<PackSection>) onSent;
  final VoidCallback? onLink;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final id = applicationId;
    final a = id == null
        ? null
        : (ref.watch(applicationsProvider).value ?? const <JobApplication>[])
              .where((a) => a.id == id)
              .firstOrNull;
    return Material(
      key: const ValueKey('site.panel'),
      color: scheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    id == null ? 'Your answers' : 'Your application',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const ValueKey('panel.hide'),
                  tooltip: 'Hide the side panel',
                  icon: const Icon(Icons.close),
                  onPressed: onHide,
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (id == null)
                    SectionCard(
                      title: 'Not linked to an application',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Link this page to an application to see its status, sections and your details here. '
                            'Udyoga then notices the confirmation page when you submit.',
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            key: const ValueKey('panel.link'),
                            onPressed: onLink,
                            icon: const Icon(Icons.link),
                            label: const Text('Link to an application'),
                          ),
                        ],
                      ),
                    )
                  else if (a == null)
                    const SkeletonCards(count: 1)
                  else ...[
                    _JobCard(a, onSent: onSent),
                    // The employer's tips and tests, while filling in its form.
                    EmployerTipsCard(a.company),
                    ApplicationSections(a.id),
                  ],
                  const _CopyAnswers(),
                  if (a != null) _Answers(a),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The job being applied for, its closing date, and the application's
/// status, which can be changed here.
class _JobCard extends ConsumerWidget {
  const _JobCard(this.a, {required this.onSent});
  final JobApplication a;
  final Future<void> Function(List<PackSection>) onSent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final job = a.jobId == null
        ? null
        : (ref.watch(jobsProvider).value ?? const <Job>[]).where((j) => j.id == a.jobId).firstOrNull;
    final closing = job?.closing;
    final now = today();
    final stage = Stage.of(a.stage);
    final pack = _packOf(ref, a);
    final sent = stage.index >= Stage.applied.index;
    return SectionCard(
      title: 'The job',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(a.title, key: const ValueKey('panel.title'), style: Theme.of(context).textTheme.titleMedium),
          if (a.company.isNotEmpty) Text(a.company, style: TextStyle(color: muted)),
          if (closing != null) ...[
            const SizedBox(height: 6),
            StatusLabel(
              closing.compareTo(addDays(now, 7)) <= 0 ? Status.serious : Status.info,
              'Closes ${niceDate(closing)} (${relativeDay(closing, now)})',
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Status'),
              const SizedBox(width: 12),
              Expanded(
                child: Tooltip(
                  message: 'Change where this application stands',
                  child: DropdownButton<Stage>(
                    key: const ValueKey('panel.stage'),
                    isExpanded: true,
                    value: stage,
                    items: [for (final s in Stage.values) DropdownMenuItem(value: s, child: Text(s.label))],
                    onChanged: (s) async {
                      if (s == null || s == stage) return;
                      await ref.mutate((x) => x.book.moveTo(a.id, s, date: today()));
                      if (context.mounted) showMessage(context, 'Moved to ${s.label}.');
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('panel.sent'),
            onPressed: sent || pack == null ? null : () => onSent(pack),
            icon: const Icon(Icons.send),
            label: Text(
              sent ? 'Sent ${a.applied == null ? '' : niceDate(a.applied!)}' : 'I have submitted it',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Sign in on the site, fill the form (Fill from my answers helps) and press submit there yourself. '
            'Udyoga notices the confirmation page.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

/// The approved answers from the question inventory, each ready to copy.
class _CopyAnswers extends ConsumerWidget {
  const _CopyAnswers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final ready = [
      for (final g in ref.watch(questionGroupsProvider).value ?? const <QuestionGroup>[])
        if (g.answers.where((a) => a.status == 'approved' && a.master).firstOrNull ??
                g.answers.where((a) => a.status == 'approved').firstOrNull
            case final answer?)
          (group: g, answer: answer),
    ];
    return SectionCard(
      title: 'Answers to copy',
      child: ready.isEmpty
          ? Text(
              'No approved answers yet. The questions forms ask are kept under Answers; approve an answer '
              'there and it shows here, ready to copy.',
              style: TextStyle(color: muted),
            )
          : Column(
              children: [
                for (final r in ready)
                  ListTile(
                    key: ValueKey('panel.answer.${r.group.id}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(r.group.first.question, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(r.answer.body, maxLines: 3, overflow: TextOverflow.ellipsis),
                    trailing: IconButton(
                      key: ValueKey('panel.copy.${r.group.id}'),
                      tooltip: 'Copy this answer',
                      icon: const Icon(Icons.copy),
                      onPressed: () =>
                          copyText(context, r.answer.body, what: 'Answer copied. Paste it into the form.'),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The answer pack for [a], or null while the profile loads.
List<PackSection>? _packOf(WidgetRef ref, JobApplication a) {
  final p = ref.watch(profileProvider).value;
  if (p == null) return null;
  final cv = applicationCv(ref.watch(resumesProvider).value ?? const <Resume>[], a);
  final statement = cv == null ? '' : TailorNotes(decodeObject(cv.tailoring)).coverLetter;
  final referees = (ref.watch(leadsProvider).value ?? const <Lead>[])
      .where((l) => l.kind == 'referee')
      .toList();
  return answerPack(p, statement: statement, referees: referees);
}

/// The answer pack for an application, section by section, to copy.
class _Answers extends ConsumerWidget {
  const _Answers(this.a);
  final JobApplication a;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pack = _packOf(ref, a);
    if (pack == null) return const SkeletonCards(count: 2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
      ],
    );
  }
}

/// "What doesn't work here": the known limits of the in-app browser, so a
/// stuck page has a way forward.
Future<void> showSiteLimits(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const ValueKey('site.limits.dialog'),
    title: const Text("What doesn't work here"),
    content: const SingleChildScrollView(
      child: Text(
        '• Google sign-in: Google blocks it inside apps. Use the site\'s own e-mail sign-in, or Open in my '
        'browser.\n\n'
        '• Captchas and "Are you a robot?" checks: solve them yourself on the page. If one keeps coming back, '
        'use Open in my browser.\n\n'
        '• Linux has the weakest browser support: each page opens in a window of its own, and some tools may not '
        'work there. Copy your answers from the panel, or use Open in my browser.\n\n'
        '• Udyoga never presses Send or Submit, and keeps no passwords or pictures of pages. Your sign-ins stay '
        'in the browser part of the app, as in any browser.\n\n'
        'Something else broken? Use Report a problem.',
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  ),
);
