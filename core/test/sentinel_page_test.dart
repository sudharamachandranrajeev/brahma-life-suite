import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Sync extends SyncController {
  @override
  SyncState build() => const SyncState(SyncPhase.signedOut);
}

class _Snoozes extends Snoozes {
  @override
  Future<Map<String, String>> build() async => const {};
}

class _Updates extends UpdateChecks {
  @override
  Future<bool> build() async => true;
}

class _ThreatWatch extends ThreatWatch {
  @override
  Future<bool> build() async => true;
}

class _OsvWatch extends OsvWatch {
  @override
  Future<bool> build() async => true;
}

const _app = AppIdentity(
  id: 'brahma',
  name: 'Brahma',
  androidPackage: 'dev.brahma.app',
  releases: 'o/brahma',
);

void main() {
  testWidgets('SentinelPage shows Posture Card, worst-severity pill, and Global Active Threats', (
    tester,
  ) async {
    final multiCheck = SecurityCheck(
      id: 'device',
      title: 'This device',
      findings: FutureProvider(
        (_) async => const [
          Finding(id: 'dev.warn', status: Status.warning, title: 'Low disk', why: 'Free up space'),
          Finding(id: 'dev.serious', status: Status.serious, title: 'No screen lock', why: 'Set a PIN'),
        ],
      ),
    );
    final clearCheck = SecurityCheck(
      id: 'sync',
      title: 'Sync',
      findings: FutureProvider((_) async => const []),
    );

    final threatList = ThreatList(DateTime(2026, 12, 15), const [
      Threat(
        cve: 'CVE-2026-9999',
        vendor: 'Adobe',
        product: 'Acrobat Reader',
        name: 'Active PDF exploit',
        added: '2026-12-14',
        ransomware: true,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWithValue(_app),
          syncProvider.overrideWith(_Sync.new),
          snoozesProvider.overrideWith(_Snoozes.new),
          updateChecksProvider.overrideWith(_Updates.new),
          threatWatchProvider.overrideWith(_ThreatWatch.new),
          osvWatchProvider.overrideWith(_OsvWatch.new),
          sentinelRulesProvider.overrideWith(
            (_) async => SentinelRules(DateTime.utc(2026, 12, 14), null, const []),
          ),
          sentinelChecksProvider.overrideWithValue([multiCheck, clearCheck]),
          threatsProvider.overrideWith((_) async => threatList),
        ],
        child: const MaterialApp(home: SentinelPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 to look at'), findsOneWidget);
    expect(find.text('1 of 2 security checks clear'), findsOneWidget);
    expect(find.text('Signed rules verified (2026-12-14)'), findsOneWidget);
    expect(find.text('This device (2)'), findsOneWidget);
    expect(find.text('Sync'), findsOneWidget);
    expect(find.text('Global active threats'), findsOneWidget);
    expect(find.text('Active PDF exploit'), findsOneWidget);
    expect(find.text('Ransomware'), findsOneWidget);
    expect(find.text('Check software advisories (OSV)'), findsOneWidget);

    // Verify per-check sorting put Status.serious first inside byCheck.
    final container = ProviderScope.containerOf(tester.element(find.byType(SentinelPage)));
    final report = container.read(sentinelProvider);
    expect(report.actionableFor(['device']).first.status, Status.serious);
  });
}
