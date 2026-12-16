// The site page's own browser chrome (address bar, toolbar, side panel)
// and "Apply for this job" opening the job's site inside Udyoga.

import 'dart:async';
import 'dart:convert';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:udyoga/db/database.dart';
import 'package:udyoga/domain/activity.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/question_inventory.dart';
import 'package:udyoga/domain/research_mode.dart';
import 'package:udyoga/ui/applications_page.dart' show ApplicationPage;
import 'package:udyoga/ui/job_page.dart';
import 'package:udyoga/ui/site_browser.dart';
import 'package:udyoga/ui/site_page.dart';

import 'app_harness.dart';
import 'support.dart';

void main() {
  const jobUrl = 'https://jobs.example.org/vacancy/77';

  /// A saved job closing in ten days; returns its id.
  Future<String> seedJob(CareerBook b) async {
    await b.saveProfile(sampleProfile);
    final ids = await b.importPostings(
      [samplePosting(url: jobUrl, closing: addDays(today(), 10))],
      sampleProfile,
      today: today(),
    );
    return ids.single;
  }

  Future<void> openPage(WidgetTester tester, {String url = jobUrl, String? applicationId}) async {
    unawaited(
      openSite(
        tester.element(find.byType(Scaffold).first),
        url: url,
        title: 'Example Jobs',
        applicationId: applicationId,
      ),
    );
  }

  testWidgets('the page sits inside Udyoga with an address bar, labelled tools and More', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();

    expect(find.byKey(const ValueKey('fake.page')), findsOneWidget);
    expect(find.text('Each page opens in its own window'), findsNothing);
    expect(find.text('This page opens in its own window'), findsNothing);
    // The address the web view reports, not the one asked for.
    h.browser.siteState.value = h.browser.siteState.value.copyWith(
      url: 'https://jobs.example.org/vacancy/77?step=2',
      loading: true,
    );
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('site.address'))).data,
      'https://jobs.example.org/vacancy/77?step=2',
    );
    expect(find.byKey(const ValueKey('site.loading')), findsOneWidget);
    expect(find.byTooltip('Copy the address'), findsOneWidget);

    // Back and forward only when there is somewhere to go.
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('site.back'))).onPressed, isNull);
    h.browser.siteState.value = h.browser.siteState.value.copyWith(loading: false, canGoBack: true);
    await tester.pump();
    expect(find.byKey(const ValueKey('site.loading')), findsNothing);
    await h.tap(find.byKey(const ValueKey('site.back')));
    await h.tap(find.byKey(const ValueKey('site.reload')));
    expect((h.browser.backs, h.browser.forwards, h.browser.reloads), (1, 0, 1));

    for (final label in [
      'Save job',
      'Fill from my answers',
      'Make a section',
      'Answers',
      'Open in my browser',
      'Report a problem',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final tip in ['Save this job', 'Make a section from this page', 'Report a problem with this page']) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    await h.tap(find.byKey(const ValueKey('site.more')));
    expect(find.text('Read this page'), findsOneWidget);
    expect(find.text('Add to employer brief'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The known limits, so a stuck page has a way forward.
    await h.tap(find.byKey(const ValueKey('site.limits')));
    final limits = find.byKey(const ValueKey('site.limits.dialog'));
    expect(limits, findsOneWidget);
    for (final part in ['Google sign-in', 'Captchas', 'Linux has the weakest browser support']) {
      expect(
        find.descendant(of: limits, matching: find.textContaining(part)),
        findsOneWidget,
        reason: part,
      );
    }
    await h.tapText('Close');
    expect(limits, findsNothing);
  });

  testWidgets('on Linux the page has a window of its own and a short note says so', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    h.browser.embed = false;
    await openPage(tester);
    await h.settle();
    expect(find.text('This page opens in its own window'), findsOneWidget);
    // Its window has its own back and forward.
    expect(find.byKey(const ValueKey('site.back')), findsNothing);
    expect(find.byKey(const ValueKey('site.address')), findsOneWidget);
  });

  testWidgets('Report a problem queues a report without the address', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();
    await h.tap(find.byTooltip('Report a problem with this page'));
    await h.tap(find.byKey(const ValueKey('report.1')));
    late List<ProblemReport> reports;
    await tester.runAsync(() async => reports = await h.book.problemReports());
    expect(reports.single.kind, 'browser');
    expect(reports.single.what, 'Site page: Fill from my answers missed or mixed up boxes');
    expect(reports.single.what, isNot(contains('example.org')));
  });

  testWidgets('the side panel shows the job, its status, answers to copy and sections', (tester) async {
    final h = AppHarness(tester)..desktop();
    late String appId;
    late FormQuestion q;
    await h.open(
      seed: (b) async {
        final id = await seedJob(b);
        appId = await b.applyFor(await b.job(id), today: today());
        q = await b.noteQuestion(question: 'Why do you want this role?', host: 'jobs.example.org');
        final answer = await b.saveFormAnswer(
          groupId: q.groupId,
          length: 'short',
          body: 'I enjoy safe, tidy records.',
        );
        await b.approveFormAnswer(answer);
      },
    );
    await h.run();
    await openPage(tester, applicationId: appId);
    await h.settle();

    final panel = find.byKey(const ValueKey('site.panel'));
    expect(panel, findsOneWidget);
    Finder inPanel(Finder f) => find.descendant(of: panel, matching: f);
    expect(inPanel(find.text('Clinical Informatics Nurse')), findsOneWidget);
    expect(inPanel(find.text('Example Health Trust')), findsOneWidget);
    expect(inPanel(find.textContaining('Closes ')), findsOneWidget);
    expect(inPanel(find.text('Your sections')), findsOneWidget);
    expect(inPanel(find.text('Why do you want this role?')), findsOneWidget);
    expect(inPanel(find.text('I enjoy safe, tidy records.')), findsOneWidget);
    await h.tap(find.byKey(ValueKey('panel.copy.${q.groupId}')));
    expect(find.textContaining('Answer copied'), findsOneWidget);

    // The status changes from the panel.
    await h.tap(find.byKey(const ValueKey('panel.stage')));
    await h.tap(find.text('Applied').last);
    late JobApplication a;
    await tester.runAsync(() async => a = await h.book.application(appId));
    expect(a.stage, 'applied');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the side panel hides, and stays hidden on this device', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();
    final panel = find.byKey(const ValueKey('site.panel'));
    // Not linked: it offers to link the page to an application.
    expect(find.byKey(const ValueKey('panel.link')), findsOneWidget);
    // Beside the page on a wide window.
    expect(
      tester.getTopLeft(panel).dx,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('fake.page'))).dx),
    );
    await h.tap(find.byKey(const ValueKey('panel.hide')));
    expect(panel, findsNothing);
    String? stored;
    await tester.runAsync(() async => stored = await h.session.db.localSetting(sitePanelKey));
    expect(stored, 'closed');

    // Opened again, the page remembers.
    await tester.pageBack();
    await h.settle();
    await openPage(tester);
    await h.settle();
    expect(panel, findsNothing);
    await h.tap(find.byTooltip('Show your answers beside the page'));
    expect(panel, findsOneWidget);
  });

  testWidgets('on a phone the side panel sits below the page', (tester) async {
    final h = AppHarness(tester)..phone();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();
    final page = tester.getRect(find.byKey(const ValueKey('fake.page')));
    final panel = tester.getRect(find.byKey(const ValueKey('site.panel')));
    expect(panel.top, greaterThanOrEqualTo(page.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Apply for this job opens the site in Udyoga and starts the application', (tester) async {
    final h = AppHarness(tester)..desktop();
    late String id;
    await h.open(seed: (b) async => id = await seedJob(b));
    await h.run(home: JobPage(id));
    await h.tapText('Apply for this job');
    await h.settle();
    expect(h.browser.opened, [jobUrl]);
    expect(find.byKey(const ValueKey('site.panel')), findsOneWidget);

    late List<JobApplication> apps;
    late List<ActivityStep> steps;
    await tester.runAsync(() async {
      apps = await h.book.db.select(h.book.db.jobApplications).get();
      steps = await h.book.activity(kind: ActivityKind.openPage);
    });
    expect(apps.single.stage, 'preparing');
    expect(steps.single.title, 'Opened the job site');
    expect(steps.single.applicationId, apps.single.id);

    // The confirmation page asks whether it was sent.
    const done = 'https://jobs.example.org/vacancy/77/done';
    h.browser
      ..current = (url: done, title: 'Application received', text: 'Thank you for your application.')
      ..reads[scrollProbeScript] = jsonEncode({'url': done, 'y': 0});
    await tester.pump(SitePage.lookEvery);
    await h.settle();
    expect(find.text('Application sent?'), findsOneWidget);
    await h.tapText('Move to Applied');
    late JobApplication a;
    await tester.runAsync(() async => a = await h.book.application(apps.single.id));
    expect(a.stage, 'applied');
  });

  testWidgets('Already applied? keeps the old two choices and opens no site when sent', (tester) async {
    final h = AppHarness(tester)..desktop();
    late String id;
    await h.open(seed: (b) async => id = await seedJob(b));
    await h.run(home: JobPage(id));
    await h.tap(find.byKey(const Key('job-already-applied')));
    expect(find.text('Already applied?'), findsWidgets);
    expect(find.text('I am preparing it'), findsOneWidget);
    await h.tapText('I have sent my application');
    await h.settle();
    expect(h.browser.opened, isEmpty);
    late List<JobApplication> apps;
    await tester.runAsync(() async => apps = await h.book.db.select(h.book.db.jobApplications).get());
    expect(apps.single.stage, 'applied');
  });

  testWidgets('a double press on Apply for this job opens one site page', (tester) async {
    final h = AppHarness(tester)..desktop();
    late String id;
    await h.open(seed: (b) async => id = await seedJob(b));
    await h.run(home: JobPage(id));
    await tester.tap(find.text('Apply for this job'));
    await tester.tap(find.text('Apply for this job'));
    await h.settle();
    expect(h.browser.opened, [jobUrl]);
    expect(find.byType(SitePage), findsOneWidget);
    expect(find.byType(ApplicationPage, skipOffstage: false), findsOneWidget);
  });

  testWidgets('a job whose address is not a web page is refused, not opened inside Udyoga', (tester) async {
    final h = AppHarness(tester)..desktop();
    late String id;
    await h.open(
      seed: (b) async {
        id = await seedJob(b);
        await b.db.customStatement("UPDATE job_listings SET url = 'file:///C:/jobs/advert.html'");
      },
    );
    await h.run(home: JobPage(id));
    await h.tapText('Apply for this job');
    await h.settle();
    expect(h.browser.opened, isEmpty);
    expect(find.textContaining('Udyoga opens only web addresses'), findsOneWidget);
    // The empty site page closes, leaving the application.
    expect(find.byType(SitePage), findsNothing);
    expect(find.byType(ApplicationPage), findsOneWidget);
  });

  testWidgets('a page closed while it is still opening is freed and nothing is noted', (tester) async {
    final h = AppHarness(tester)..desktop();
    late String appId;
    await h.open(seed: (b) async => appId = await b.applyFor(await b.job(await seedJob(b)), today: today()));
    await h.run();
    await openPage(tester);
    await h.settle();
    // A second page, slow to start, closed before it has.
    h.browser.gate = Completer<void>();
    await h.tap(find.byKey(const ValueKey('tabs.new')));
    await tester.enterText(find.byKey(const ValueKey('tabs.address')), 'jobs.example.org/2');
    await h.tapText('Open');
    await h.tap(
      find.descendant(
        of: find.byKey(const ValueKey('tabs.tab.1')),
        matching: find.byTooltip('Close this page'),
      ),
    );
    expect(h.browser.closed, 1);
    h.browser.gate!.complete();
    await h.settle();
    expect(h.browser.closed, 2);
    expect(find.byKey(const ValueKey('tabs.tab.1')), findsNothing);
    expect(tester.takeException(), isNull);

    // The only page, for an application, closed while it starts: the site
    // page goes and no "Opened the job site" step is noted.
    await tester.pageBack();
    await h.settle();
    h.browser.gate = Completer<void>();
    await openPage(tester, applicationId: appId);
    await h.settle();
    await h.tap(find.byTooltip('Close this page'));
    h.browser.gate!.complete();
    await h.settle();
    expect(find.byType(SitePage), findsNothing);
    late List<ActivityStep> steps;
    await tester.runAsync(() async => steps = await h.book.activity(kind: ActivityKind.openPage));
    expect(steps, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page behind another tab is paused, and resumed when shown', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();
    await h.tap(find.byKey(const ValueKey('tabs.new')));
    await tester.enterText(find.byKey(const ValueKey('tabs.address')), 'jobs.example.org/2');
    await h.tapText('Open');
    expect((h.browser.suspends, h.browser.resumes), (1, 0));
    await h.tap(find.byKey(const ValueKey('tabs.tab.0')));
    expect((h.browser.suspends, h.browser.resumes), (2, 1));
    // Closing the page on show brings the one behind it back.
    await h.tap(
      find.descendant(
        of: find.byKey(const ValueKey('tabs.tab.0')),
        matching: find.byTooltip('Close this page'),
      ),
    );
    expect((h.browser.suspends, h.browser.resumes), (2, 2));
  });

  testWidgets('the lock shows only what the web view says about the connection', (tester) async {
    final h = AppHarness(tester)..desktop();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();
    expect(find.byTooltip('The address of this page'), findsOneWidget);
    h.browser.siteState.value = h.browser.siteState.value.copyWith(secure: true);
    await tester.pump();
    expect(find.byTooltip('The connection to this site is secure'), findsOneWidget);
    h.browser.siteState.value = h.browser.siteState.value.copyWith(secure: false);
    await tester.pump();
    expect(find.byTooltip('The connection to this site is not secure'), findsOneWidget);
  });

  testWidgets('on a phone the panel makes way for the keyboard and for a short window', (tester) async {
    final h = AppHarness(tester)..phone();
    await h.open();
    await h.run();
    await openPage(tester);
    await h.settle();
    final panel = find.byKey(const ValueKey('site.panel'));
    expect(panel, findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(panel, findsNothing);
    expect(find.byKey(const ValueKey('fake.page')), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pump();
    expect(panel, findsOneWidget);

    // A short window (a phone on its side): the page keeps the space.
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    expect(panel, findsNothing);
    expect(find.byKey(const ValueKey('fake.page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('a fresh site state has nothing to go back to and no word on security', () {
    const s = SiteState();
    expect((s.url, s.loading, s.canGoBack, s.canGoForward, s.secure), ('', false, false, false, null));
    expect(s.copyWith(canGoBack: true).canGoBack, isTrue);
  });

  test('a new address or load forgets the old page security state', () {
    const s = SiteState(url: 'https://jobs.example.com/a', secure: true);
    expect(s.copyWith(title: 'A').secure, isTrue);
    expect(s.copyWith(url: 'https://other.example.com/', resetSecure: true).secure, isNull);
    expect(s.copyWith(loading: true, resetSecure: true).secure, isNull);
    expect(s.copyWith(secure: null, resetSecure: true).secure, isNull);
  });

  test('the web view security report reads as secure only when it says so', () {
    expect(securityFrom('{"securityState":"secure","explanations":[]}'), isTrue);
    expect(securityFrom('{"securityState":"insecure"}'), isFalse);
    expect(securityFrom('{"securityState":"neutral"}'), isFalse);
    expect(securityFrom('not json'), isNull);
    expect(securityFrom('{}'), isNull);
  });

  test('the wheel scrolls the page by script: the box under the pointer, else the page', () {
    final js = wheelScrollScript(const Offset(400, 300), const Offset(0, 60) * wheelPixels);
    expect(js, contains('elementFromPoint'));
    expect(js, contains('scrollBy(dx, dy)'));
    expect(js, endsWith('(400.0, 300.0, 0.0, 100.0)'));
    // A bad number never reaches the page as script.
    expect(wheelScrollScript(const Offset(double.nan, 1), Offset.zero), endsWith('(0, 1.0, 0.0, 0.0)'));
  });
}
