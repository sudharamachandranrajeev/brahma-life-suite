import 'dart:convert';
import 'dart:io';

import '../dates.dart';
import '../ui/widgets.dart' show Status;
import 'rules.dart';
import 'sentinel.dart';
import 'threats.dart';

/// Export format for a Sentinel security report.
enum SentinelExportFormat { markdown, json }

final _emailRe = RegExp(r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b');
final _winPathRe = RegExp(
  r'\b[A-Za-z]:\\[^\s"'
  "'"
  r'<>|]+',
);
final _unixHomeRe = RegExp(
  r'/(?:Users|home)/[^\s"'
  "'"
  r'<>|]+',
);
final _tokenRe = RegExp(r'\b(?:Bearer\s+[A-Za-z0-9._-]{8,}|(?:ghp_|github_pat_|sk-)[A-Za-z0-9._-]{8,})\b');

/// Redacts accidental emails, local file paths, or bearer/API tokens before export.
String redactReportText(String input) => input
    .replaceAll(_emailRe, '[redacted-email]')
    .replaceAll(_winPathRe, '[redacted-path]')
    .replaceAll(_unixHomeRe, '[redacted-path]')
    .replaceAll(_tokenRe, '[redacted-token]');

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
      for (final c in checks) {'id': c.id, 'title': redactReportText(c.title)},
    ],
    'findings': [
      for (final f in report.findings)
        {
          'id': f.id,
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
  };
}

/// Formats a redacted Sentinel security report as pretty-printed JSON.
String formatSentinelJson({
  required String appName,
  required SentinelReport report,
  required List<SecurityCheck> checks,
  SentinelRules? rules,
  ThreatList? threats,
  DateTime? generatedAt,
}) {
  final data = buildSentinelReportData(
    appName: appName,
    report: report,
    checks: checks,
    rules: rules,
    threats: threats,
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
      '- **Privacy note:** Redacted automatically — no emails, keys, tokens, or local paths are included.',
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

  return b.toString();
}

/// Saves [content] into a `reports` folder inside [baseDir] with a dated filename.
/// Refuses symlinks and returns the written [File].
Future<File> saveSentinelReportFile({
  required Directory baseDir,
  required String content,
  required SentinelExportFormat format,
  DateTime? generatedAt,
}) async {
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
  await file.writeAsString(content);
  return file;
}
