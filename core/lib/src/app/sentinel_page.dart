import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dates.dart';
import '../db/synced_database.dart' show appDataDirectory;
import '../help/ask_ai_ui.dart';
import '../sentinel/core_checks.dart';
import '../sentinel/digest.dart';
import '../sentinel/history.dart';
import '../sentinel/osv.dart';
import '../sentinel/report_export.dart';
import '../sentinel/rules.dart';
import '../sentinel/sentinel.dart';
import '../sentinel/threats.dart';
import '../ui/hints.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'providers.dart';

/// The report in a few words: "All clear", "2 to look at" or "Checking…".
String sentinelSummary(SentinelReport r) {
  final n = r.toFix.length;
  if (n > 0) return '$n to look at';
  return r.checking ? 'Checking…' : 'All clear';
}

/// The shield for a report's [SentinelReport.status].
IconData sentinelIcon(Status status) => switch (status) {
  Status.good || Status.info => Icons.gpp_good_outlined,
  Status.warning => Icons.gpp_maybe_outlined,
  Status.serious || Status.critical => Icons.gpp_bad_outlined,
};

Future<void> openSentinel(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SentinelPage()));

/// Sentinel's row in Settings: the summary, opening the Sentinel page.
class SentinelTile extends ConsumerWidget {
  const SentinelTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(sentinelProvider);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(sentinelIcon(r.status), color: r.status == Status.good ? null : r.status.color),
      title: const Hint('settings.sentinel', child: Text('Sentinel')),
      subtitle: Text(sentinelSummary(r)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openSentinel(context),
    );
  }
}

/// Everything Sentinel found, most severe first, each with its fix.
class SentinelPage extends ConsumerStatefulWidget {
  const SentinelPage({super.key});

  @override
  ConsumerState<SentinelPage> createState() => _SentinelPageState();
}

class _SentinelPageState extends ConsumerState<SentinelPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recordIfReady());
  }

  Future<void> _recordIfReady() async {
    if (!mounted) return;
    final report = ref.read(sentinelProvider);
    if (report.checking || ref.read(snoozesProvider).isLoading) return;
    final checksRun = ref.read(sentinelChecksProvider).length;
    try {
      await ref.read(sentinelHistoryProvider.notifier).record(report, checksRun: checksRun);
    } on Object {
      // Non-fatal: history recording is best-effort (and skipped in minimal widget tests).
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SentinelReport>(sentinelProvider, (prev, next) {
      if (!next.checking) _recordIfReady();
    });
    final r = ref.watch(sentinelProvider);
    final checks = ref.watch(sentinelChecksProvider);
    final updates = ref.watch(updateChecksProvider).value ?? true;
    final threatsOn = ref.watch(threatWatchProvider).value ?? true;
    final osvOn = ref.watch(osvWatchProvider).value ?? true;
    final digest = ref.watch(sentinelDigestProvider).value ?? const SentinelDigestPrefs();
    final history = ref.watch(sentinelHistoryProvider).value ?? const <SentinelHistoryEntry>[];
    final threatList = ref.watch(threatsProvider).value;
    final osvAsync = ref.watch(osvReportProvider);
    final osvReport = osvAsync.hasError ? null : osvAsync.value;
    final rulesAsync = ref.watch(sentinelRulesProvider);
    final rules = rulesAsync.hasError ? null : rulesAsync.value;
    final synced = ref.watch(syncProvider.select((s) => s.server != null));
    return PageScaffold(
      title: 'Sentinel',
      actions: [
        IconButton(
          tooltip: 'Export security report',
          icon: const Icon(Icons.download_outlined),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => _ExportReportDialog(
              appName: ref.read(appIdentityProvider).name,
              report: r,
              checks: checks,
              rules: rules,
              threats: threatsOn ? threatList : null,
              history: history,
            ),
          ),
        ),
        IconButton(tooltip: 'Check again', icon: const Icon(Icons.refresh), onPressed: () => recheck(ref)),
      ],
      children: [
        _PostureCard(report: r, checks: checks, rules: rules),
        for (final f in r.findings) _FindingCard(f),
        _FeedFreshnessCard(
          report: r,
          checks: checks,
          rules: rules,
          rulesError: rulesAsync.hasError,
          threatsOn: threatsOn,
          threats: threatList,
          osvOn: osvOn,
          osv: osvReport,
        ),
        if (threatsOn && threatList != null && threatList.threats.isNotEmpty) _GlobalThreatsCard(threatList),
        _HistoryCard(history: history),
        SectionCard(
          title: 'Settings',
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            children: [
              if (ref.watch(appIdentityProvider).releases != null)
                SwitchListTile(
                  title: const Text('Look for new versions'),
                  subtitle: const Text('Asks GitHub for the newest release once each start.'),
                  value: updates,
                  onChanged: (v) => ref.read(updateChecksProvider.notifier).set(v),
                ),
              SwitchListTile(
                title: const Text('Watch for attacks under way'),
                subtitle: Text(
                  synced
                      ? 'Your sync server fetches CISA\'s list of flaws used in real attacks, twice a day.'
                      : 'Fetches CISA\'s list of flaws used in real attacks from cisa.gov, twice a day.',
                ),
                value: threatsOn,
                onChanged: (v) => ref.read(threatWatchProvider.notifier).set(v),
              ),
              SwitchListTile(
                title: const Text('Check software advisories (OSV)'),
                subtitle: const Text(
                  'Checks core bundled libraries against osv.dev once a day for known flaws.',
                ),
                value: osvOn,
                onChanged: (v) => ref.read(osvWatchProvider.notifier).set(v),
              ),
              SwitchListTile(
                title: const Text('Scheduled security digest'),
                subtitle: Text(
                  digest.lastReviewed == null
                      ? 'Reminds you on Home to review Sentinel posture and active threats.'
                      : 'Last reviewed ${digest.lastReviewed}.',
                ),
                value: digest.enabled,
                onChanged: (v) => ref.read(sentinelDigestProvider.notifier).setEnabled(v),
              ),
              if (digest.enabled)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Digest schedule')),
                      SegmentedButton<SentinelDigestCadence>(
                        segments: const [
                          ButtonSegment(value: SentinelDigestCadence.daily, label: Text('Daily')),
                          ButtonSegment(value: SentinelDigestCadence.weekly, label: Text('Weekly')),
                        ],
                        selected: {digest.cadence},
                        onSelectionChanged: (s) =>
                            ref.read(sentinelDigestProvider.notifier).setCadence(s.first),
                      ),
                    ],
                  ),
                ),
              _SnoozeManagerSection(report: r),
            ],
          ),
        ),
      ],
    );
  }
}

class _SnoozeManagerSection extends ConsumerStatefulWidget {
  const _SnoozeManagerSection({required this.report});

  final SentinelReport report;

  @override
  ConsumerState<_SnoozeManagerSection> createState() => _SnoozeManagerSectionState();
}

class _SnoozeManagerSectionState extends ConsumerState<_SnoozeManagerSection> {
  var _busy = false;

  Future<void> _runAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(const SnackBar(content: Text('Could not update snoozed Sentinel checks.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snoozesAsync = ref.watch(snoozesProvider);
    final now = today();
    final rawSnoozes = snoozesAsync.value ?? const <String, String>{};
    final activeSnoozes = <String, String>{
      for (final e in rawSnoozes.entries)
        if (isValidIsoDate(e.value) && e.value.compareTo(now) > 0) e.key: e.value,
    };
    final byId = <String, Finding>{for (final f in widget.report.snoozedFindings) f.id: f};
    final ids = activeSnoozes.keys.toList()..sort();
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;

    if (snoozesAsync.isLoading && !snoozesAsync.hasValue) {
      return const ListTile(title: Text('Snoozed & muted checks'), subtitle: Text('Loading snoozed checks…'));
    }

    if (snoozesAsync.hasError && !snoozesAsync.hasValue) {
      return ListTile(
        title: const Text('Snoozed & muted checks'),
        subtitle: const Text('Could not load snoozed checks.'),
        trailing: OutlinedButton(
          onPressed: () => ref.invalidate(snoozesProvider),
          child: const Text('Retry'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: const Text('Snoozed & muted checks'),
          subtitle: Text(
            ids.isEmpty
                ? 'No snoozed checks — all Sentinel alerts are active.'
                : '${ids.length} ${ids.length == 1 ? 'check' : 'checks'} snoozed on this device.',
          ),
          trailing: OutlinedButton(
            onPressed: _busy || ids.isEmpty
                ? null
                : () => _runAction(() => ref.read(snoozesProvider.notifier).restore()),
            child: const Text('Restore all'),
          ),
        ),
        for (final id in ids)
          ListTile(
            dense: true,
            leading: Icon(
              byId[id] != null ? sentinelIcon(byId[id]!.status) : Icons.notifications_off_outlined,
              size: 20,
              color: byId[id] != null ? byId[id]!.status.color : scheme.onSurfaceVariant,
            ),
            title: Text(byId[id]?.title ?? id, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              'Hidden until ${activeSnoozes[id]}',
              style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            trailing: TextButton(
              onPressed: _busy
                  ? null
                  : () => _runAction(() => ref.read(snoozesProvider.notifier).unsnooze(id)),
              child: const Text('Restore'),
            ),
          ),
      ],
    );
  }
}

class _PostureCard extends StatelessWidget {
  const _PostureCard({required this.report, required this.checks, this.rules});
  final SentinelReport report;
  final List<SecurityCheck> checks;
  final SentinelRules? rules;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final clearCount = checks.where((c) => report.actionableFor([c.id]).isEmpty).length;
    final accent = report.status == Status.good ? StatusColors.good : report.status.color;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: Color.alphaBlend(accent.withValues(alpha: 0.08), scheme.surfaceContainerLow),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(sentinelIcon(report.status), size: 40, color: accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sentinelSummary(report), style: type.headlineSmall),
                      Text(
                        report.checking
                            ? 'Running ${checks.length} security checks…'
                            : '$clearCount of ${checks.length} security checks clear',
                        style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      if (rules != null)
                        Text(
                          'Signed rules verified (${isoDate(rules!.issued.toUtc())})',
                          style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (checks.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in checks) _CheckPill(check: c, hits: report.actionableFor([c.id])),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckPill extends StatelessWidget {
  const _CheckPill({required this.check, required this.hits});
  final SecurityCheck check;
  final List<Finding> hits;

  @override
  Widget build(BuildContext context) {
    final clear = hits.isEmpty;
    final color = clear ? StatusColors.good : hits.first.status.color;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Color.alphaBlend(color.withValues(alpha: 0.12), scheme.surface),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(clear ? Icons.check_circle_outline : hits.first.status.icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            clear ? check.title : '${check.title} (${hits.length})',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

class _GlobalThreatsCard extends StatelessWidget {
  const _GlobalThreatsCard(this.list);
  final ThreatList list;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final recent = list.threats.take(5).toList();
    final source = list.fromServer ? 'your sync server' : 'cisa.gov';
    return SectionCard(
      title: 'Global active threats',
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tracking ${list.threats.length} recent flaws used in real attacks (via $source). '
            'Latest listed by CISA:',
            style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          for (final t in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    t.ransomware ? Icons.warning_amber_rounded : Icons.public,
                    size: 18,
                    color: t.ransomware ? Status.serious.color : scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.name.isEmpty ? '${t.vendor} ${t.product}' : t.name,
                          style: type.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${t.cve} · ${t.vendor} ${t.product} · ${t.added}',
                              style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                            if (t.ransomware)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  color: Status.serious.color.withValues(alpha: 0.15),
                                ),
                                child: Text(
                                  'Ransomware',
                                  style: type.labelSmall?.copyWith(
                                    color: Status.serious.color,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FindingCard extends ConsumerWidget {
  const _FindingCard(this.finding);
  final Finding finding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = finding;
    final type = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(f.status.icon, color: f.status.color),
                const SizedBox(width: 12),
                Expanded(child: Text(f.title, style: type.titleMedium)),
              ],
            ),
            const SizedBox(height: 8),
            Text(f.why),
            if (f.steps != null) ...[const SizedBox(height: 8), Text(f.steps!)],
            const SizedBox(height: 4),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                AskAiButton(screen: 'Sentinel', topic: [f.title, f.why, ?f.steps].join('\n')),
                TextButton(
                  onPressed: () async {
                    try {
                      await ref.read(snoozesProvider.notifier).snooze(f.id);
                    } on Object {
                      if (context.mounted) {
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(content: Text('Could not update snoozed Sentinel checks.')),
                        );
                      }
                    }
                  },
                  child: const Text('Snooze 30 days'),
                ),
                if (f.fix case final fix?)
                  FilledButton.tonal(
                    // Checks watch what a fix changes, so they rerun by themselves.
                    onPressed: () => guarded(context, () => fix.run(context, ref)),
                    child: Text(fix.label),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportReportDialog extends StatefulWidget {
  const _ExportReportDialog({
    required this.appName,
    required this.report,
    required this.checks,
    required this.rules,
    required this.threats,
    this.history = const [],
  });

  final String appName;
  final SentinelReport report;
  final List<SecurityCheck> checks;
  final SentinelRules? rules;
  final ThreatList? threats;
  final List<SentinelHistoryEntry> history;

  @override
  State<_ExportReportDialog> createState() => _ExportReportDialogState();
}

class _ExportReportDialogState extends State<_ExportReportDialog> {
  var _format = SentinelExportFormat.markdown;
  var _saving = false;
  late final DateTime _generatedAt = DateTime.now().toUtc();

  String get _text => _format == SentinelExportFormat.markdown
      ? formatSentinelMarkdown(
          appName: widget.appName,
          report: widget.report,
          checks: widget.checks,
          rules: widget.rules,
          threats: widget.threats,
          history: widget.history,
          generatedAt: _generatedAt,
        )
      : formatSentinelJson(
          appName: widget.appName,
          report: widget.report,
          checks: widget.checks,
          rules: widget.rules,
          threats: widget.threats,
          history: widget.history,
          generatedAt: _generatedAt,
        );

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied ${_format == SentinelExportFormat.markdown ? 'Markdown' : 'JSON'} report to clipboard.',
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final dir = await appDataDirectory();
      final file = await saveSentinelReportFile(
        baseDir: dir,
        content: _text,
        format: _format,
        generatedAt: _generatedAt,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Saved ${file.uri.pathSegments.last} in reports folder.')));
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save report: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = _text;
    return AlertDialog(
      title: const Text('Export security report'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Automatically redacted — no emails, keys, tokens, or local paths are included.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SegmentedButton<SentinelExportFormat>(
              segments: const [
                ButtonSegment(value: SentinelExportFormat.markdown, label: Text('Markdown')),
                ButtonSegment(value: SentinelExportFormat.json, label: Text('JSON')),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        OutlinedButton.icon(
          onPressed: _copy,
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.save_alt, size: 18),
          label: Text(_saving ? 'Saving…' : 'Save file'),
        ),
      ],
    );
  }
}

/// Dismissible in-app Sentinel digest banner shown when the scheduled digest is due.
class SentinelDigestBanner extends ConsumerWidget {
  const SentinelDigestBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final digestAsync = ref.watch(sentinelDigestProvider);
    final prefs = digestAsync.value;
    if (prefs == null || !prefs.isDue()) return const SizedBox.shrink();

    final report = ref.watch(sentinelProvider);
    if (report.checking) return const SizedBox.shrink();

    final checks = ref.watch(sentinelChecksProvider);
    final history = ref.watch(sentinelHistoryProvider).value ?? const <SentinelHistoryEntry>[];
    final threatsOn = ref.watch(threatWatchProvider).value ?? true;
    final threatList = ref.watch(threatsProvider).value;
    final rulesAsync = ref.watch(sentinelRulesProvider);
    final rules = rulesAsync.hasError ? null : rulesAsync.value;
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;

    final cadenceLabel = prefs.cadence == SentinelDigestCadence.daily ? 'Daily' : 'Weekly';
    final threatsNote = (threatsOn && threatList != null && threatList.threats.isNotEmpty)
        ? ' · ${threatList.threats.length} active global threats tracked'
        : '';

    return Card(
      margin: const EdgeInsets.only(top: 14),
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: report.status == Status.good
              ? scheme.outlineVariant.withValues(alpha: 0.6)
              : report.status.color.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  sentinelIcon(report.status),
                  color: report.status == Status.good ? scheme.primary : report.status.color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$cadenceLabel Sentinel digest — ${sentinelSummary(report)}',
                    style: type.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${checks.length} security checks monitored$threatsNote.',
              style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: () {
                    ref.read(sentinelDigestProvider.notifier).markReviewed();
                    openSentinel(context);
                  },
                  child: const Text('Review in Sentinel'),
                ),
                OutlinedButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ExportReportDialog(
                      appName: ref.read(appIdentityProvider).name,
                      report: report,
                      checks: checks,
                      rules: rules,
                      threats: threatsOn ? threatList : null,
                      history: history,
                    ),
                  ),
                  child: const Text('Export report'),
                ),
                TextButton(
                  onPressed: () => ref.read(sentinelDigestProvider.notifier).markReviewed(),
                  child: const Text('Mark reviewed'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({required this.history});

  final List<SentinelHistoryEntry> history;

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear posture history?'),
        content: const Text(
          'Removes saved Sentinel posture snapshots on this device. Active security checks are unaffected.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await guarded(context, () => ref.read(sentinelHistoryProvider.notifier).clear());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    return SectionCard(
      title: 'Posture history',
      child: history.isEmpty
          ? Text(
              'Sentinel keeps a privacy-safe local timeline of your security posture (dates, counts, '
              'and resolved finding IDs — never personal data).',
              style: type.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in history.take(10))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          sentinelIcon(entry.status),
                          size: 18,
                          color: entry.status == Status.good ? scheme.primary : entry.status.color,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${entry.date} · ${entry.actionableCount == 0 ? 'All clear' : '${entry.actionableCount} to look at'}',
                                style: type.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                entry.resolvedIds.isEmpty
                                    ? '${entry.checksRun} checks monitored'
                                    : '${entry.checksRun} checks · Resolved: ${entry.resolvedIds.join(', ')}',
                                style: type.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => _confirmClear(context, ref),
                    child: const Text('Clear history'),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Formats a security feed's last-checked timestamp in plain English,
/// handling disabled feeds, missing checks, and negative clock skew cleanly.
String formatFreshnessLabel(DateTime? checkedAt, {DateTime? now, bool enabled = true}) {
  if (!enabled) return 'Turned off';
  if (checkedAt == null) return 'Not checked yet';
  final current = (now ?? DateTime.now()).toUtc();
  final checked = checkedAt.toUtc();
  final diff = current.difference(checked);
  if (diff.isNegative || diff.inMinutes < 1) return 'Checked just now';
  if (diff.inMinutes < 60) return 'Checked ${diff.inMinutes} min ago';
  if (diff.inHours < 24) return 'Checked ${diff.inHours} hr ago';
  final days = diff.inDays;
  return 'Checked ${isoDate(checked)} ($days ${days == 1 ? 'day' : 'days'} ago)';
}

/// Per-feed freshness & one-tap refresh dashboard inside Sentinel.
class _FeedFreshnessCard extends ConsumerStatefulWidget {
  const _FeedFreshnessCard({
    required this.report,
    required this.checks,
    required this.rules,
    required this.rulesError,
    required this.threatsOn,
    required this.threats,
    required this.osvOn,
    required this.osv,
  });

  final SentinelReport report;
  final List<SecurityCheck> checks;
  final SentinelRules? rules;
  final bool rulesError;
  final bool threatsOn;
  final ThreatList? threats;
  final bool osvOn;
  final OsvReport? osv;

  @override
  ConsumerState<_FeedFreshnessCard> createState() => _FeedFreshnessCardState();
}

class _FeedFreshnessCardState extends ConsumerState<_FeedFreshnessCard> {
  final _busyFeeds = <String>{};

  Future<void> _refreshFeed(String id, Future<void> Function() action) async {
    if (_busyFeeds.contains(id)) return;
    setState(() => _busyFeeds.add(id));
    try {
      await guarded(context, action);
    } finally {
      if (mounted) setState(() => _busyFeeds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final clearCount = widget.checks.where((c) => widget.report.actionableFor([c.id]).isEmpty).length;
    final rulesSubtitle = widget.rulesError
        ? 'Could not verify rules'
        : widget.rules == null
        ? 'Not checked yet'
        : '${formatFreshnessLabel(widget.rules!.fetchedAt ?? widget.rules!.issued)} · '
              'issued ${isoDate(widget.rules!.issued.toUtc())}';
    final threatsSubtitle = !widget.threatsOn
        ? 'Turned off'
        : widget.threats == null
        ? 'Not checked yet'
        : '${formatFreshnessLabel(widget.threats!.fetched)} · ${widget.threats!.threats.length} tracked';
    final osvSubtitle = !widget.osvOn
        ? 'Turned off'
        : widget.osv == null
        ? 'Not checked yet'
        : '${formatFreshnessLabel(widget.osv!.fetched)} · '
              '${widget.osv!.advisories.length} '
              '${widget.osv!.advisories.length == 1 ? 'advisory' : 'advisories'}';
    final checksSubtitle = widget.report.checking
        ? 'Running ${widget.checks.length} security checks…'
        : '$clearCount of ${widget.checks.length} checks clear';

    return SectionCard(
      title: 'Security feeds & freshness',
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          _FeedRow(
            icon: Icons.verified_user_outlined,
            title: 'Signed rules (Ed25519)',
            subtitle: rulesSubtitle,
            busy: _busyFeeds.contains('rules'),
            tooltip: 'Refresh signed rules',
            onRefresh: () => _refreshFeed('rules', () => refreshSentinelRules(ref)),
          ),
          _FeedRow(
            icon: Icons.public,
            title: 'Active threats (CISA KEV)',
            subtitle: threatsSubtitle,
            busy: _busyFeeds.contains('threats'),
            tooltip: 'Refresh active threats',
            onRefresh: widget.threatsOn ? () => _refreshFeed('threats', () => refreshThreatsFeed(ref)) : null,
          ),
          _FeedRow(
            icon: Icons.bug_report_outlined,
            title: 'Library advisories (OSV.dev)',
            subtitle: osvSubtitle,
            busy: _busyFeeds.contains('osv'),
            tooltip: 'Refresh OSV advisories',
            onRefresh: widget.osvOn ? () => _refreshFeed('osv', () => refreshOsvFeed(ref)) : null,
          ),
          _FeedRow(
            icon: Icons.shield_outlined,
            title: 'Device, lock, sync & backups',
            subtitle: checksSubtitle,
            busy: widget.report.checking,
            tooltip: 'Run all security checks',
            onRefresh: widget.report.checking ? null : () => recheck(ref),
          ),
        ],
      ),
    );
  }
}

class _FeedRow extends StatelessWidget {
  const _FeedRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.tooltip,
    required this.onRefresh,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool busy;
  final String tooltip;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: tooltip,
              icon: const Icon(Icons.refresh, size: 20),
              onPressed: onRefresh,
            ),
    );
  }
}
