import 'dart:async';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart' hide Release, UpdateException, checksumsName, updaterProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:udyoga/domain/book.dart';
import 'package:udyoga/domain/employer_notes.dart';

import 'support.dart';

Future<List<InternetAddress>> public(String _) async => [InternetAddress('203.0.113.10')];

void main() {
  test('values, their words, a rating fact and red flags come from an employer page', () {
    final items = briefItemsFromPage(
      url: 'https://www.example.com/about',
      text:
          'About us\nOur values\nCompassion in everything\nRespect for all\n'
          'We put compassion first. Respect and compassion guide us.\n'
          'Our overall rating is Good.\nThe service was placed in special measures in 2024.',
    );
    expect(
      items.where((i) => i.kind == NoteKind.value).map((i) => i.body),
      contains('Compassion in everything'),
    );
    expect(items.firstWhere((i) => i.kind == NoteKind.word).body, contains('compassion'));
    expect(items.where((i) => i.kind == NoteKind.fact), hasLength(1));
    expect(items.where((i) => i.kind == NoteKind.redFlag).single.body, contains('special measures'));
  });

  test('review pages give staff or candidate items', () {
    final staff = briefItemsFromPage(
      url: 'https://www.glassdoor.co.uk/Reviews/Sample-Trust',
      text: 'Pros\nSupportive team and good training\nCons\nShort-staffed most weekends here',
    );
    expect(staff.where((i) => i.kind == NoteKind.staff), hasLength(2));
    expect(staff.where((i) => i.kind == NoteKind.redFlag), hasLength(1));
    final cands = briefItemsFromPage(
      url: 'https://www.glassdoor.co.uk/Interview/Sample-Trust',
      text: 'Interview\nTwo-person panel, values questions first',
    );
    expect(cands.single.kind, NoteKind.candidate);
  });

  test('a page\'s date and kind are read', () {
    expect(pageDate('Date of inspection: 4 March 2026'), '2026-03-04');
    expect(pageDate('Last updated 2026-11-30'), '2026-11-30');
    expect(pageDate('Published 7/10/2025'), '2025-10-07');
    expect(pageDate('No date here'), '');
    expect(sourceKindOf('https://www.cqc.org.uk/location/1-000'), 'Inspection report');
    expect(sourceKindOf('https://uk.indeed.com/cmp/Sample-Trust/reviews'), 'Reviews');
    expect(sourceKindOf('https://www.linkedin.com/company/sample'), 'LinkedIn');
    expect(sourceKindOf('https://www.example.com/careers'), 'Web page');
    expect(sourceKindOf('https://www.example.com/news/1'), 'News');
    expect(isSocialSite('https://notlinkedin.com/'), isFalse);
    expect(isReviewSite('https://www.glassdoor.com/Reviews/x'), isTrue);
    expect(isReviewSite('https://uk.indeed.com/jobs?q=clerk'), isFalse);
  });

  test('Udyoga fetches an employer\'s own page but never reviews or social sites', () async {
    var asked = 0;
    final client = MockClient((r) async {
      asked++;
      expect(r.url.scheme, 'https');
      return http.Response(
        '<html><head><title>Our values</title><script>x()</script></head>'
        '<body><nav>Menu</nav><p>We value kindness.</p></body></html>',
        200,
      );
    });
    final page = await fetchBriefPage('www.example.com/values', lookup: public, connect: (_, _) => client);
    expect(page.title, 'Our values');
    expect(page.text, 'We value kindness.');
    for (final url in [
      'https://www.glassdoor.co.uk/Reviews/x',
      'https://www.linkedin.com/company/x',
      'https://m.facebook.com/x',
      'http://www.example.com/values',
      'ftp://www.example.com/values',
      'not a link',
    ]) {
      await expectLater(
        fetchBriefPage(url, lookup: public, connect: (_, _) => client),
        throwsA(isA<BriefSourceException>()),
      );
    }
    expect(asked, 1);
    final failing = MockClient((_) async => http.Response('', 503));
    await expectLater(
      fetchBriefPage('https://www.example.com/', lookup: public, connect: (_, _) => failing),
      throwsA(isA<BriefSourceException>()),
    );
  });

  test('the brief never fetches from this device or a private network', () async {
    var asked = 0;
    final client = MockClient((_) async {
      asked++;
      return http.Response('<p>secret</p>', 200);
    });
    for (final url in [
      'https://localhost/admin',
      'https://127.0.0.1/',
      'https://10.1.2.3/',
      'https://172.20.0.1/',
      'https://192.168.1.1/',
      'https://169.254.169.254/latest/meta-data',
      'https://100.100.100.100/',
      'https://[::1]/',
      'https://[fd12:3456::1]/',
      'https://[fe80::1]/',
      'https://[::ffff:192.168.1.1]/',
    ]) {
      await expectLater(
        fetchBriefPage(url, lookup: public, connect: (_, _) => client),
        throwsA(isA<BriefSourceException>()),
        reason: url,
      );
    }
    // A public-looking name that resolves to a private address.
    Future<List<InternetAddress>> inside(String _) async => [InternetAddress('10.0.0.5')];
    await expectLater(
      fetchBriefPage('https://intranet.example.com/', lookup: inside, connect: (_, _) => client),
      throwsA(isA<BriefSourceException>()),
    );
    expect(asked, 0);
    expect(isPrivateAddress(InternetAddress('203.0.113.10')), isFalse);
    expect(isPrivateAddress(InternetAddress('100.64.0.1')), isTrue);
    expect(isPrivateAddress(InternetAddress('172.15.0.1')), isFalse);
    expect(isPrivateAddress(InternetAddress('172.31.255.1')), isTrue);
  });

  test('redirects are followed by hand, each hop checked, at most five', () async {
    final hops = <String>[];
    Future<List<InternetAddress>> lookup(String host) async => [
      InternetAddress(host == 'inside.example.com' ? '192.168.0.10' : '203.0.113.10'),
    ];
    http.Response hop(http.Request r) {
      hops.add(r.url.toString());
      expect(r.followRedirects, isFalse);
      return switch (r.url.path) {
        '/a' => http.Response('', 302, headers: {'location': '/b'}),
        '/b' => http.Response('<title>B</title><p>Fine.</p>', 200),
        '/plain' => http.Response('', 301, headers: {'location': 'http://www.example.com/b'}),
        '/inside' => http.Response('', 302, headers: {'location': 'https://inside.example.com/'}),
        _ => http.Response('', 302, headers: {'location': '/loop'}),
      };
    }

    final client = MockClient((r) async => hop(r));
    final page = await fetchBriefPage('https://www.example.com/a', lookup: lookup, connect: (_, _) => client);
    expect(page.title, 'B');
    expect(hops, ['https://www.example.com/a', 'https://www.example.com/b']);
    for (final start in ['/plain', '/inside', '/loop']) {
      hops.clear();
      await expectLater(
        fetchBriefPage('https://www.example.com$start', lookup: lookup, connect: (_, _) => client),
        throwsA(isA<BriefSourceException>()),
        reason: start,
      );
      expect(hops.any((h) => h.contains('inside.example.com') || h.startsWith('http:')), isFalse);
    }
    expect(hops.length, briefMaxRedirects + 1);
  });

  test('IPv6: only plain global addresses are public; IPv4 inside IPv6 is judged as IPv4', () {
    bool private(String a) => isPrivateAddress(InternetAddress(a));
    // Public.
    for (final a in [
      '203.0.113.10',
      '2a00:1:2::1',
      '2606:4700::1111',
      '2002:cb00:710a::1',
      '64:ff9b::cb00:710a',
    ]) {
      expect(private(a), isFalse, reason: a);
    }
    for (final a in [
      '::', // unspecified
      '::1', // loopback
      '::a00:1', // ::10.0.0.1 (IPv4-compatible)
      '::ffff:192.168.1.1', // IPv4-mapped
      '::ffff:127.0.0.1',
      '64:ff9b::a00:1', // NAT64 of 10.0.0.1
      '64:ff9b::7f00:1', // NAT64 of 127.0.0.1
      '64:ff9b:1::1', // NAT64 local use
      '2002:a00:1::1', // 6to4 of 10.0.0.1
      '2002:c0a8:101::1', // 6to4 of 192.168.1.1
      '2002:6440:1::1', // 6to4 of 100.64.0.1
      '2001::1', // Teredo
      'fc00::1', 'fd12:3456::1', // unique-local
      'fe80::1', // link-local
      'fec0::1', // site-local
      'ff02::1', // multicast
      '100::1', // discard-only
      '4000::1', 'e000::1', // outside 2000::/3
    ]) {
      expect(private(a), isTrue, reason: a);
    }
  });

  test('each hop connects to the address that was checked, even if the name later changes', () async {
    // A rebinding site: public on the first look-up, private afterwards.
    var lookups = 0;
    Future<List<InternetAddress>> rebinding(String _) async => [
      InternetAddress(lookups++ == 0 ? '203.0.113.10' : '10.0.0.5'),
    ];
    final connected = <String>[];
    final client = MockClient(
      (r) async => r.url.path == '/a'
          ? http.Response('', 302, headers: {'location': '/b'})
          : http.Response('<p>Fine.</p>', 200),
    );
    http.Client connect(String host, InternetAddress address) {
      connected.add('$host@${address.address}');
      return client;
    }

    // One look-up per hop: the first hop goes to the checked public address;
    // the second look-up says private, so the redirect is refused.
    await expectLater(
      fetchBriefPage('https://www.example.com/a', lookup: rebinding, connect: connect),
      throwsA(isA<BriefSourceException>()),
    );
    expect(connected, ['www.example.com@203.0.113.10']);
    expect(lookups, 2);
  });

  test('the real client connects only to the checked address, not a fresh look-up', () async {
    // A local listener stands in for the checked address; the name is never
    // looked up, so reaching it proves the connection is pinned.
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final reached = Completer<void>();
    server.listen((s) {
      if (!reached.isCompleted) reached.complete();
      s.destroy();
    });
    final client = pinnedClient('brief.example.invalid', InternetAddress.loopbackIPv4);
    addTearDown(client.close);
    await expectLater(
      client.get(Uri.parse('https://brief.example.invalid:${server.port}/')),
      throwsA(anything),
    );
    await reached.future.timeout(const Duration(seconds: 5));
    // Another name through the same client is refused before connecting.
    await expectLater(
      client.get(Uri.parse('https://other.example.invalid:${server.port}/')),
      throwsA(anything),
    );
  });

  test('a brief page is read only up to its size cap', () async {
    final big = '<p>${'a' * (briefMaxBytes + 1000)}</p>';
    final client = MockClient((_) async => http.Response(big, 200));
    final page = await fetchBriefPage('https://www.example.com/', lookup: public, connect: (_, _) => client);
    expect(page.text.length, lessThanOrEqualTo(briefMaxBytes));
  });

  test('items are kept once each with their source link and date, and sync', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(book.db.close);
    const items = [NoteDraft(NoteKind.value, 'Compassion'), NoteDraft(NoteKind.redFlag, 'Short-staffed')];
    final first = await book.keepEmployerNotes(
      employer: 'Sample Trust',
      items: items,
      url: 'https://www.example.com/values',
      title: 'Our values',
      sourceDate: '2026-11-30',
    );
    final again = await book.keepEmployerNotes(
      employer: 'sample trust',
      items: items,
      url: 'https://x.example.com/',
    );
    expect((first, again), (2, 0));
    final notes = await book.employerNotes(employer: 'Sample  Trust');
    expect(notes, hasLength(2));
    expect(
      notes.every((n) => n.sourceUrl == 'https://www.example.com/values' && n.sourceDate == '2026-11-30'),
      isTrue,
    );
    expect((await book.employerNotes(employer: 'Other Trust')), isEmpty);
    expect((await book.employerNotes(kind: NoteKind.redFlag)).single.body, 'Short-staffed');
    final queued = await book.db.select(book.db.outbox).get();
    expect(queued.where((o) => o.entity == 'career_employer_notes'), hasLength(2));
  });

  test('brief items and research notes can be deleted, and the delete syncs', () async {
    final book = CareerBook(await Store.open(memoryDatabase()));
    addTearDown(book.db.close);
    await book.keepEmployerNotes(
      employer: 'Sample Trust',
      url: 'https://www.example.com/values',
      items: const [NoteDraft(NoteKind.value, 'Compassion'), NoteDraft(NoteKind.value, 'Respect')],
    );
    await book.keepEmployerNotes(
      employer: 'Sample Trust',
      url: 'https://www.linkedin.com/company/sample',
      items: const [NoteDraft(NoteKind.capture, 'A post about ward openings')],
    );
    final values = await book.employerNotes(kind: NoteKind.value);
    await book.deleteEmployerNote(values.first.id);
    expect((await book.employerNotes(kind: NoteKind.value)).map((n) => n.body), ['Respect']);
    expect(await book.deleteEmployerNotes(kind: NoteKind.capture), 1);
    expect(await book.employerNotes(kind: NoteKind.capture), isEmpty);
    final queued = await book.db.select(book.db.outbox).get();
    expect(
      queued.where((o) => o.entity == 'career_employer_notes' && o.rowId == values.first.id),
      isNotEmpty,
    );
  });
}
