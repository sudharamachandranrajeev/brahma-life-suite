import 'dart:convert';
import 'dart:io';

import '../dates.dart';
import '../ui/widgets.dart' show Status;
import 'history.dart';
import 'rules.dart';
import 'sentinel.dart';
import 'threats.dart';

/// Export format for a Sentinel security report.
enum SentinelExportFormat { markdown, json }

final _urlRe = RegExp(
  r'\b(?:https?|file|artha|brahma|kosha|udyoga|vidya|bhojana|vani)://[^\s"'
  "'"
  r'<>)]+',
  caseSensitive: false,
);
final _emailRe = RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b');
final _privateIpRe = RegExp(
  r'\b(?:10\.\d{1,3}\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3})\b',
);
final _uncPathRe = RegExp(
  r'\\\\[A-Za-z0-9._-]+\\[^\s"'
  "'"
  r'<>|]+',
);
final _winPathRe = RegExp(
  r'\b[A-Za-z]:[\\/][^\s"'
  "'"
  r'<>|]+',
);
final _unixPathRe = RegExp(
  r'/(?:Users|home|data|storage|root|var|tmp|opt|mnt)/[^\s"'
  "'"
  r'<>|]+',
);
final _headerSecretRe = RegExp(
  r'\b(?:x-api-key|x-goog-api-key|x-udyoga-secret)\s*[:=]\s*\S+',
  caseSensitive: false,
);
final _bearerRe = RegExp(r'\bBearer\s+[A-Za-z0-9._~+/=-]{8,}', caseSensitive: false);
final _tokenRe = RegExp(r'\b(?:(?:gh[pousr]_|github_pat_|sk-)[A-Za-z0-9._-]{8,}|AIza[0-9A-Za-z_-]{20,})\b');

/// Redacts accidental URLs, emails, private IPs, local paths, or bearer/API tokens before export.
String redactReportText(String input) => input
    .replaceAll(_urlRe, '[redacted-url]')
    .replaceAll(_headerSecretRe, '[redacted-token]')
    .replaceAll(_bearerRe, '[redacted-token]')
    .replaceAll(_tokenRe, '[redacted-token]')
    .replaceAll(_emailRe, '[redacted-email]')
    .replaceAll(_privateIpRe, '[redacted-ip]')
    .replaceAll(_uncPathRe, '[redacted-path]')
    .replaceAll(_winPathRe, '[redacted-path]')
    .replaceAll(_unixPathRe, '[redacted-path]');

String _statusLabel(Status s) => switch (s) {
  Status.good => 'good',
  Status.info => 'info',
  Status.warning => 'warning',
  Status.serious => 'serious',
  Status.critical => 'critical',
};

/// Builds a redacted, machine-readable Sentinel report object (`brahma-sentinel-report/v1`).
Map<String, Object?> buildSentinelReportData({
  required String appName,
  required SentinelReport report,
  required List<SecurityCheck> checks,
  SentinelRules? rules,
  ThreatList? threats,
  List<SentinelHistoryEntry> history = const [],
  DateTime? generatedAt,
}) {
  final ts = (generatedAt ?? DateTime.now()).toUtc();
  return {
    'schema': 'brahma-sentinel-report/v1',
    'app': redactReportText(appName),
    'generatedAtUtc': ts.toIso8601String(),
    'posture': _statusLabel(report.status),
    'checking': report.checking,
    'checksRun': checks.length,
    'actionableCount': report.toFix.length,
    'snoozedCount': report.snoozed,
    'rulesSignedDate': rules == null ? null : isoDate(rules.issued),
    'checks': [
      for (final c in checks) {'id': redactReportText(c.id), 'title': redactReportText(c.title)},
    ],
    'findings': [
      for (final f in report.findings)
        {
          'id': redactReportText(f.id),
          'severity': _statusLabel(f.status),
          'title': redactReportText(f.title),
          'why': redactReportText(f.why),
          if (f.steps != null) 'steps': redactReportText(f.steps!),
        },
    ],
    if (threats != null && threats.threats.isNotEmpty)
      'activeGlobalThreats': [
        for (final t in threats.threats.take(10))
          {
            'cve': t.cve,
            'vendor': redactReportText(t.vendor),
            'product': redactReportText(t.product),
            'knownRansomware': t.ransomware,
            'added': t.added,
          },
      ],
    if (history.isNotEmpty)
      'history': [
        for (final h in history.take(30))
          {
            'recordedAtUtc': redactReportText(h.recordedAtUtc),
            'date': h.date,
            'status': h.status.name,
            'actionableCount': h.actionableCount,
            'checksRun': h.checksRun,
            'findingIds': [for (final id in h.findingIds) redactReportText(id)],
            if (h.resolvedIds.isNotEmpty)
              'resolvedIds': [for (final id in h.resolvedIds) redactReportText(id)],
          },
      ],
  };
}

/// Formats a redacted Sentinel security report as pretty-printed JSON.
String formatSentinelJson({
  required String appName,
  required SentinelReport report,
  required List<SecurityCheck> checks,
  SentinelRules? rules,
  ThreatList? threats,
  List<SentinelHistoryEntry> history = const [],
  DateTime? generatedAt,
}) {
  final data = buildSentinelReportData(
    appName: appName,
    report: report,
    checks: checks,
    rules: rules,
    threats: threats,
    history: history,
    generatedAt: generatedAt,
  );
  return '${const JsonEncoder.withIndent('  ').convert(data)}\n';
}

/// Formats a redacted Sentinel security report as plain-English Markdown.
String formatSentinelMarkdown({
  required String appName,
  required SentinelReport report,
  required List<SecurityCheck> checks,
  SentinelRules? rules,
  ThreatList? threats,
  List<SentinelHistoryEntry> history = const [],
  DateTime? generatedAt,
}) {
  final ts = (generatedAt ?? DateTime.now()).toUtc();
  final dateStr = ts.toIso8601String().split('T').first;
  final b = StringBuffer()
    ..writeln('# ${redactReportText(appName)} — Sentinel Security Report')
    ..writeln()
    ..writeln('- **Generated (UTC):** ${ts.toIso8601String()}')
    ..writeln(
      '- **Posture:** ${report.toFix.isEmpty ? 'All clear' : '${report.toFix.length} to look at'} (${_statusLabel(report.status)})',
    )
    ..writeln('- **Checks monitored:** ${checks.length}')
    ..writeln('- **Snoozed findings:** ${report.snoozed}');
  if (rules != null) {
    b.writeln('- **Signed advisories verified:** ${isoDate(rules.issued)}');
  }
  b
    ..writeln(
      '- **Privacy note:** Redacted automatically — URLs, emails, private IPs, keys, tokens, and local paths are stripped.',
    )
    ..writeln();

  if (report.findings.isEmpty) {
    b
      ..writeln('## Findings')
      ..writeln()
      ..writeln('No active security findings as of $dateStr.')
      ..writeln();
  } else {
    b
      ..writeln('## Findings (${report.findings.length})')
      ..writeln();
    for (final f in report.findings) {
      b
        ..writeln('### [${_statusLabel(f.status).toUpperCase()}] ${redactReportText(f.title)}')
        ..writeln()
        ..writeln(redactReportText(f.why));
      if (f.steps != null && f.steps!.trim().isNotEmpty) {
        b
          ..writeln()
          ..writeln('**Next step:** ${redactReportText(f.steps!)}');
      }
      b.writeln();
    }
  }

  if (threats != null && threats.threats.isNotEmpty) {
    b
      ..writeln('## Global Active Threats (CISA KEV — Top ${threats.threats.take(10).length})')
      ..writeln();
    for (final t in threats.threats.take(10)) {
      final rw = t.ransomware ? ' [Ransomware]' : '';
      b.writeln(
        '- **${t.cve}** — ${redactReportText(t.vendor)} ${redactReportText(t.product)}$rw (added ${t.added})',
      );
    }
    b.writeln();
  }

  if (history.isNotEmpty) {
    b
      ..writeln('## Posture History (Recent ${history.take(15).length})')
      ..writeln();
    for (final h in history.take(15)) {
      final summary = h.actionableCount == 0 ? 'All clear' : '${h.actionableCount} to look at';
      final resolvedNote = h.resolvedIds.isEmpty
          ? ''
          : ' — resolved: ${h.resolvedIds.map(redactReportText).join(', ')}';
      b.writeln('- **${h.date}** (${_statusLabel(h.status)}): $summary (${h.checksRun} checks)$resolvedNote');
    }
    b.writeln();
  }

  return b.toString();
}

/// Saves [content] atomically into a `reports` folder inside [baseDir] with a dated filename.
/// Refuses symlinks and returns the written [File].
Future<File> saveSentinelReportFile({
  required Directory baseDir,
  required String content,
  required SentinelExportFormat format,
  DateTime? generatedAt,
}) async {
  if (await FileSystemEntity.isLink(baseDir.path)) {
    throw const FileSystemException('Refusing to write into symlinked base directory');
  }
  final reportsDir = Directory('${baseDir.path}${Platform.pathSeparator}reports');
  if (await FileSystemEntity.isLink(reportsDir.path)) {
    throw const FileSystemException('Refusing to write into symlinked reports directory');
  }
  await reportsDir.create(recursive: true);
  final day = generatedAt != null ? isoDate(generatedAt) : today();
  final ext = format == SentinelExportFormat.markdown ? 'md' : 'json';
  final file = File('${reportsDir.path}${Platform.pathSeparator}sentinel-report-$day.$ext');
  if (await FileSystemEntity.isLink(file.path)) {
    throw const FileSystemException('Refusing to overwrite symlinked report file');
  }
  final tmp = File('${file.path}.part');
  if (await FileSystemEntity.isLink(tmp.path)) {
    throw const FileSystemException('Refusing to overwrite symlinked temp file');
  }
  try {
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(file.path);
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } on FileSystemException {
      // Best-effort cleanup of temp file.
    }
    rethrow;
  }
  return file;
}
