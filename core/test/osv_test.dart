import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parseOsvBatch maps results to packages and deduplicates ids', () {
    const packages = [
      OsvPackage(ecosystem: 'Pub', name: 'sqlite3', version: '3.8.0'),
      OsvPackage(ecosystem: 'Pub', name: 'http', version: '1.6.0'),
    ];
    final parsed = parseOsvBatch({
      'results': [
        {
          'vulns': [
            {'id': 'GHSA-1111', 'modified': '2026-12-10T00:00:00Z'},
            {'id': 'GHSA-1111', 'modified': '2026-12-10T00:00:00Z'},
          ],
        },
        {
          'vulns': [
            {'id': 'CVE-2026-4242'},
          ],
        },
      ],
    }, packages);

    expect(parsed, hasLength(2));
    expect(parsed[0].package, 'sqlite3');
    expect(parsed[0].id, 'GHSA-1111');
    expect(parsed[1].package, 'http');
    expect(parsed[1].id, 'CVE-2026-4242');
  });

  test('parseOsvBatch throws FormatException on invalid or truncated payloads', () {
    expect(() => parseOsvBatch({'unexpected': true}, defaultOsvPackages), throwsFormatException);
    expect(() => parseOsvBatch({'results': const <Object>[]}, defaultOsvPackages), throwsFormatException);
  });

  test('OsvReport round-trips through JSON cleanly', () {
    final now = DateTime.utc(2026, 12, 15, 3, 0);
    final report = OsvReport(now, const [
      OsvAdvisory(id: 'GHSA-9999', package: 'drift', modified: '2026-12-12T00:00:00Z'),
    ]);
    final restored = OsvReport.fromJson(report.toJson());
    expect(restored, isNotNull);
    expect(restored!.fetched, now);
    expect(restored.advisories, hasLength(1));
    expect(restored.advisories.first.id, 'GHSA-9999');
    expect(restored.advisories.first.package, 'drift');
  });

  test(
    'osvFindings produces plain-English warning findings with distinct library count and composite id',
    () {
      expect(osvFindings(const []), isEmpty);
      final findings = osvFindings(const [
        OsvAdvisory(id: 'GHSA-2', package: 'sqlite3'),
        OsvAdvisory(id: 'GHSA-1', package: 'sqlite3'),
      ]);
      expect(findings, hasLength(1));
      expect(findings.first.status, Status.warning);
      expect(findings.first.id, 'osv.GHSA-1,GHSA-2');
      expect(findings.first.title, 'A bundled library has a known security advisory');
      expect(findings.first.why, contains('sqlite3 (GHSA-1)'));
      expect(findings.first.why, contains('sqlite3 (GHSA-2)'));
    },
  );
}
