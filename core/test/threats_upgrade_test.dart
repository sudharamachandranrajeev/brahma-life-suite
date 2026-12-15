import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Threat.hits covers macOS, common desktop apps, and routers/VPNs', () {
    const mac = Threat(
      cve: 'CVE-2026-1001',
      vendor: 'Apple',
      product: 'macOS Sequoia',
      name: 'WebKit flaw',
      added: '2026-12-10',
    );
    const pdf = Threat(
      cve: 'CVE-2026-1002',
      vendor: 'Adobe',
      product: 'Acrobat Reader',
      name: 'PDF parser bug',
      added: '2026-12-10',
      ransomware: true,
    );
    const router = Threat(
      cve: 'CVE-2026-1003',
      vendor: 'TP-Link',
      product: 'Archer Router',
      name: 'Command injection',
      added: '2026-12-10',
    );

    expect(mac.hits('macos'), isTrue);
    expect(mac.hits('windows'), isFalse);
    expect(pdf.hits('apps'), isTrue);
    expect(pdf.hits('network'), isFalse);
    expect(router.hits('network'), isTrue);
    expect(router.hits('apps'), isFalse);
  });

  test('threatFindings reports common app ransomware as warning and router flaws as info', () {
    final now = DateTime(2026, 12, 14);
    final findings = threatFindings(
      const [
        Threat(
          cve: 'CVE-2026-2001',
          vendor: 'Adobe',
          product: 'Acrobat Reader',
          name: 'Use-after-free',
          added: '2026-12-12',
          ransomware: true,
        ),
        Threat(
          cve: 'CVE-2026-2002',
          vendor: 'Synology',
          product: 'DiskStation NAS',
          name: 'Auth bypass',
          added: '2026-12-11',
        ),
      ],
      os: 'windows',
      patched: '2026-12-13',
      now: now,
    );

    expect(
      findings.map((f) => f.id),
      containsAll(['threat.apps.CVE-2026-2001', 'threat.network.CVE-2026-2002']),
    );
    final appFinding = findings.firstWhere((f) => f.id == 'threat.apps.CVE-2026-2001');
    expect(appFinding.status, Status.warning);
    expect(appFinding.why, contains('Ransomware gangs'));

    final netFinding = findings.firstWhere((f) => f.id == 'threat.network.CVE-2026-2002');
    expect(netFinding.status, Status.info);
  });

  test('SentinelReport groups actionable findings by check id', () {
    const warn = Finding(id: 'a.1', status: Status.warning, title: 'Token old', why: 'Refresh it');
    const info = Finding(id: 'a.2', status: Status.info, title: 'Heads up', why: 'FYI');
    const serious = Finding(id: 'b.1', status: Status.serious, title: 'Expired', why: 'Renew');
    const report = SentinelReport(
      [serious, warn, info],
      checking: false,
      snoozed: 0,
      byCheck: {
        'app.a': [warn, info],
        'app.b': [serious],
      },
    );

    expect(report.actionableFor(['app.a']), [warn]);
    expect(report.statusFor(['app.a']), Status.warning);
    expect(report.statusFor(['app.a', 'app.b']), Status.serious);
    expect(report.statusFor(['app.missing']), Status.good);
  });
}
