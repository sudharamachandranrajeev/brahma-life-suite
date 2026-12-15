import 'dart:convert';
import 'dart:io';

import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('redactReportText strips emails, URLs, private IPs, local paths, and tokens', () {
    const raw =
        r'Account alice@example.com at C:\Users\Alice\vault.sqlite, C:/Users/Bob/db.sqlite, '
        r'\\nas\share\file.db, /home/alice/key, /data/user/0/dev.brahma.app/db.sqlite, '
        '/storage/emulated/0/backup, https://sync.mybox.ts.net/api?token=abc, 100.80.12.34, '
        '192.168.1.5, bearer abc+def/ghi==, gho_1234567890abcdef, '
        'AIzaSyD1234567890abcdefghijklmno, x-api-key: secret123456';
    final clean = redactReportText(raw);
    expect(clean, isNot(contains('alice@example.com')));
    expect(clean, isNot(contains(r'C:\Users\Alice')));
    expect(clean, isNot(contains('C:/Users/Bob')));
    expect(clean, isNot(contains(r'\\nas\share')));
    expect(clean, isNot(contains('/home/alice/key')));
    expect(clean, isNot(contains('/data/user/0')));
    expect(clean, isNot(contains('/storage/emulated/0')));
    expect(clean, isNot(contains('mybox.ts.net')));
    expect(clean, isNot(contains('100.80.12.34')));
    expect(clean, isNot(contains('192.168.1.5')));
    expect(clean, isNot(contains('abc+def/ghi==')));
    expect(clean, isNot(contains('gho_1234567890abcdef')));
    expect(clean, isNot(contains('AIzaSyD')));
    expect(clean, isNot(contains('secret123456')));
    expect(clean, contains('[redacted-email]'));
    expect(clean, contains('[redacted-url]'));
    expect(clean, contains('[redacted-ip]'));
    expect(clean, contains('[redacted-path]'));
    expect(clean, contains('[redacted-token]'));
  });

  test('formatSentinelMarkdown and formatSentinelJson produce valid redacted reports', () {
    final checks = [
      SecurityCheck(id: 'updates', title: 'Updates', findings: FutureProvider((_) async => const [])),
    ];
    const report = SentinelReport(
      [
        Finding(
          id: 'sync.stale',
          status: Status.warning,
          title: 'Sync delayed for alice@example.com',
          why: r'Could not read C:\Users\Alice\sync.log',
          steps: 'Tap Sync now',
        ),
      ],
      checking: false,
      snoozed: 2,
    );
    final rules = SentinelRules(DateTime.utc(2026, 12, 15), DateTime.utc(2027, 1, 15), const []);
    final threats = ThreatList(DateTime.utc(2026, 12, 15), const [
      Threat(
        cve: 'CVE-2026-0001',
        vendor: 'Example',
        product: 'Browser',
        name: 'Zero-day bug',
        added: '2026-12-14',
        ransomware: true,
      ),
    ]);
    final ts = DateTime.utc(2026, 12, 15, 14, 0, 0);

    final md = formatSentinelMarkdown(
      appName: 'Brahma',
      report: report,
      checks: checks,
      rules: rules,
      threats: threats,
      generatedAt: ts,
    );
    expect(md, contains('# Brahma — Sentinel Security Report'));
    expect(md, contains('[WARNING] Sync delayed for [redacted-email]'));
    expect(md, contains('[redacted-path]'));
    expect(md, contains('CVE-2026-0001'));
    expect(md, contains('[Ransomware]'));
    expect(md, contains('Signed advisories verified:** 2026-12-15'));

    final rawJson = formatSentinelJson(
      appName: 'Brahma',
      report: report,
      checks: checks,
      rules: rules,
      threats: threats,
      generatedAt: ts,
    );
    final decoded = jsonDecode(rawJson) as Map<String, Object?>;
    expect(decoded['schema'], 'brahma-sentinel-report/v1');
    expect(decoded['posture'], 'warning');
    expect(decoded['snoozedCount'], 2);
    expect(decoded['rulesSignedDate'], '2026-12-15');
    final findings = decoded['findings']! as List;
    expect(findings, hasLength(1));
    expect((findings.first as Map)['title'], 'Sync delayed for [redacted-email]');
  });

  test('saveSentinelReportFile writes dated markdown and json files', () async {
    final tmp = await Directory.systemTemp.createTemp('brahma_report_test_');
    addTearDown(() => tmp.delete(recursive: true));

    final ts = DateTime.utc(2026, 12, 15);
    final mdFile = await saveSentinelReportFile(
      baseDir: tmp,
      content: '# Report\n',
      format: SentinelExportFormat.markdown,
      generatedAt: ts,
    );
    expect(mdFile.uri.pathSegments.last, 'sentinel-report-2026-12-15.md');
    expect(await mdFile.readAsString(), '# Report\n');

    final jsonFile = await saveSentinelReportFile(
      baseDir: tmp,
      content: '{}\n',
      format: SentinelExportFormat.json,
      generatedAt: ts,
    );
    expect(jsonFile.uri.pathSegments.last, 'sentinel-report-2026-12-15.json');
    expect(await jsonFile.readAsString(), '{}\n');
  });
}
