import 'package:brahma_core/brahma_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Current Brahma Suite release version shown in "What's new".
/// Verified against `app/pubspec.yaml` by `app/test/whats_new_test.dart`.
const latestReleaseVersion = '1.24.0';

/// One release's plain-English highlights for the in-app "What's new" screen.
class ReleaseNote {
  const ReleaseNote({required this.version, required this.date, required this.highlights});

  final String version;
  final String date;
  final List<String> highlights;
}

/// Curated plain-English release notes for Brahma Suite, newest first.
const brahmaReleaseNotes = <ReleaseNote>[
  ReleaseNote(
    version: '1.24.0',
    date: '2026-12-17',
    highlights: [
      'Security & dependency sweep: patched all 5 known OSV/Dependabot vulnerabilities across bundled web and hub tooling (critical Vite dev-server RCE in Bhojana web, plus high-severity ws and medium-severity semver updates via Wrangler in Bhojana server and Vani hub) — 0 known vulnerabilities across all 15 repository lockfiles.',
    ],
  ),
  ReleaseNote(
    version: '1.23.0',
    date: '2026-12-16',
    highlights: [
      'Companion app Ed25519 signature verification: Brahma\'s in-suite App Manager now verifies SHA256SUMS.txt.sig against an app\'s Ed25519 update keys before downloading the installer, failing closed on missing or forged signatures and displaying a verified badge in Manage apps.',
    ],
  ),
  ReleaseNote(
    version: '1.22.0',
    date: '2026-12-16',
    highlights: [
      'Sentinel per-check freshness & status dashboard: Sentinel now displays a Security feeds & freshness card showing when Ed25519-signed rules, CISA active threats, OSV.dev library advisories, and local security checks were last verified — with one-tap Refresh buttons for each feed.',
    ],
  ),
  ReleaseNote(
    version: '1.21.1',
    date: '2026-12-16',
    highlights: [
      'Windows build compatibility fix: added MSVC STL1011 coroutine flag for webview_windows_plugin so Windows release installers and portable builds compile cleanly alongside Udyoga v0.12.3.',
    ],
  ),
  ReleaseNote(
    version: '1.21.0',
    date: '2026-12-16',
    highlights: [
      'In-suite App Manager polish: added one-tap "Check for updates" refresh and "Update all" in Settings → Choose & manage apps, plus refreshed in-app Help & FAQ and README guides covering in-suite companion app installs, updates, and safe uninstalls.',
    ],
  ),
  ReleaseNote(
    version: '1.20.0',
    date: '2026-12-16',
    highlights: [
      'Built-in module upgrades (Udyoga v0.12.3 & Vidya v0.6.1): pulled the latest upstream releases for Udyoga (Case Studies, Profile Interview, Question Inventory, Employer Notes, Form Fill, Research Mode, Learn Use) and Vidya (Work Log, Work Topics, spoken interview polish) with updated Home & Manage apps version badges.',
    ],
  ),
  ReleaseNote(
    version: '1.19.0',
    date: '2026-12-16',
    highlights: [
      'Android in-suite APK installer & Storage Cleaner companion-app breakdown: Android devices can now install SHA-256-verified companion APKs directly from Brahma via a scoped FileProvider, and Settings → Storage cleaner now tracks installed companion app space and cleans temporary installer downloads.',
    ],
  ),
  ReleaseNote(
    version: '1.18.0',
    date: '2026-12-16',
    highlights: [
      'In-suite App Store & Manager: every built-in and companion Brahma app now shows its latest version on Home and in Settings → Manage apps — with one-tap Get, Update (with SHA-256 verification and live progress), Open, and Uninstall (always asking before deleting saved data) directly inside Brahma instead of external browser links.',
    ],
  ),
  ReleaseNote(
    version: '1.17.0',
    date: '2026-12-16',
    highlights: [
      'Backup passphrase strength meter & verify-all health check: Backup & restore now rates your backup passphrase locally as you type and lets you verify all saved .brahma-backup archives in one tap (fast structural check or full passphrase verification).',
    ],
  ),
  ReleaseNote(
    version: '1.16.0',
    date: '2026-12-16',
    highlights: [
      'Sentinel advisory rule-freshness alert: Sentinel now warns if this device has not verified Ed25519-signed maintainer advisories in 30+ days, with a one-tap "Refresh rules" quick fix that preserves anti-rollback verification and reports network or signature errors clearly.',
    ],
  ),
  ReleaseNote(
    version: '1.15.0',
    date: '2026-12-16',
    highlights: [
      'Storage Cleaner backup breakdown: Storage Cleaner now measures and displays your local .brahma-backup archive space alongside encrypted databases and temporary cache, with a one-tap "Manage & prune" shortcut to Backup & restore.',
    ],
  ),
  ReleaseNote(
    version: '1.14.0',
    date: '2026-12-16',
    highlights: [
      'Backup auto-retention & safe pruning: optionally cap local .brahma-backup files under Settings → Backup & restore (Unlimited, Last 5, or Last 10) with on-demand pruning and automatic post-backup cleanup — never touches live databases, symlinks, or pre-restore snapshots.',
    ],
  ),
  ReleaseNote(
    version: '1.13.0',
    date: '2026-12-16',
    highlights: [
      'Refreshed in-app Help & FAQ: added plain-English searchable guides for encrypted backups & cross-device transfers, Sentinel snooze manager & posture history, settings profiles, diagnostics bundles, keyboard shortcuts (Ctrl+1..9, Ctrl+/, ?), What\'s new, and uninstall data safety.',
    ],
  ),
  ReleaseNote(
    version: '1.12.0',
    date: '2026-12-16',
    highlights: [
      'Refreshed README & user guide: updated installation, updating, FAQ, and architecture docs covering all v1.0–v1.11 features including encrypted backups, Sentinel posture history & snooze manager, settings profiles, diagnostics bundles, and keyboard shortcuts.',
    ],
  ),
  ReleaseNote(
    version: '1.11.0',
    date: '2026-12-16',
    highlights: [
      'In-app Diagnostics & support bundle: preview, copy, or save a privacy-redacted diagnostics summary (version, OS, DB/cache sizes, backup freshness, Sentinel posture) from Settings or Quick Search — never includes keys, tokens, emails, file paths, or personal data.',
    ],
  ),
  ReleaseNote(
    version: '1.10.0',
    date: '2026-12-16',
    highlights: [
      'Sentinel Snoozed & muted checks manager: view every snoozed Sentinel alert with its expiry date, restore any single check immediately, or use Restore all from Sentinel Settings.',
    ],
  ),
  ReleaseNote(
    version: '1.9.0',
    date: '2026-12-16',
    highlights: [
      'Keyboard shortcuts cheat sheet: press Ctrl+/ (or ?) on Home or open "Keyboard shortcuts" in Quick Search to view all shortcuts and your pinned-app launch keys.',
      'Instant pinned-app launching: press Ctrl+1 through Ctrl+9 (Cmd+1..9 on macOS) on Home to jump straight into your pinned apps.',
      'Quick Search recent queries: Quick Search (Ctrl+K) now remembers your last 6 searches locally with one-tap chips and a Clear button.',
    ],
  ),
  ReleaseNote(
    version: '1.8.0',
    date: '2026-12-16',
    highlights: [
      'Settings profile export & import: save or restore your Brahma Suite preferences (theme, pinned/hidden apps, Sentinel digest, and backup reminder schedule) as a clean JSON file under Settings → Settings profile (never includes keys, tokens, or app data).',
    ],
  ),
  ReleaseNote(
    version: '1.7.0',
    date: '2026-12-15',
    highlights: [
      'In-app "What\'s new" changelog: shows a dismissible Home banner once after future Brahma updates and is always available under Settings → What\'s new or Quick Search (Ctrl+K).',
    ],
  ),
  ReleaseNote(
    version: '1.6.0',
    date: '2026-12-15',
    highlights: [
      'Automated backup reminder: Sentinel and the Home glance strip now alert you if no encrypted local backup has been created within your chosen interval (default 14 days; configurable to 7 / 14 / 30 days in Settings → Backup & restore).',
    ],
  ),
  ReleaseNote(
    version: '1.5.0',
    date: '2026-12-15',
    highlights: [
      'Sentinel posture history: keeps a privacy-safe local timeline of security scans and resolved findings (up to 90 entries, IDs and counts only) and includes it in exported Markdown & JSON reports.',
    ],
  ),
  ReleaseNote(
    version: '1.4.0',
    date: '2026-12-15',
    highlights: [
      'Backup file picker: import any .brahma-backup file from USB or Downloads to verify or restore, and save an encrypted copy to any folder.',
    ],
  ),
  ReleaseNote(
    version: '1.3.0',
    date: '2026-12-15',
    highlights: [
      'Cross-device portable backups: seals your local database encryption key inside the passphrase-protected .brahma-backup archive by default so you can restore on a new PC or after a fresh install.',
      'Scheduled Sentinel security digest banner on Home (Daily or Weekly in Sentinel → Settings).',
    ],
  ),
  ReleaseNote(
    version: '1.2.0',
    date: '2026-12-15',
    highlights: [
      'Live Home glance strip with interactive pills for Sentinel, active/pinned apps, local backups, and Quick Search.',
      'Per-app Quick Actions menu (⋮) on every built-in app card to open, pin/unpin, hide (with Undo), or jump to Sentinel and Backup.',
    ],
  ),
  ReleaseNote(
    version: '1.1.0',
    date: '2026-12-15',
    highlights: [
      'Sentinel security report export: preview, copy, or save redacted Markdown and JSON reports.',
      'Encrypted local backup & restore wizard (Argon2id + XChaCha20-Poly1305) with automatic pre-restore snapshots.',
    ],
  ),
  ReleaseNote(
    version: '1.0.0',
    date: '2026-12-15',
    highlights: [
      'Brahma Suite 1.0.0 milestone across Windows, Linux, and Android.',
      'Windows interactive uninstall now offers an optional clean-data removal prompt (default No, leaving standalone apps untouched).',
    ],
  ),
];

List<int>? _parseVersionParts(String raw) {
  final core = raw.trim().split('+').first.split('-').first;
  if (core.isEmpty) return null;
  final parts = core.split('.');
  final nums = <int>[];
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 0) return null;
    nums.add(n);
  }
  return nums;
}

/// Returns true only when [currentVersion] is strictly newer than [lastSeenVersion].
/// Fresh installs (`lastSeenVersion == null`) and downgrades return false.
bool shouldShowWhatsNew({required String? lastSeenVersion, required String currentVersion}) {
  final cur = _parseVersionParts(currentVersion);
  if (cur == null) return false;
  final prevRaw = lastSeenVersion?.trim();
  if (prevRaw == null || prevRaw.isEmpty) return false;
  final prev = _parseVersionParts(prevRaw);
  if (prev == null) return prevRaw != currentVersion.trim();
  final len = cur.length > prev.length ? cur.length : prev.length;
  for (var i = 0; i < len; i++) {
    final c = i < cur.length ? cur[i] : 0;
    final p = i < prev.length ? prev[i] : 0;
    if (c != p) return c > p;
  }
  return false;
}

/// Tracks whether the user has seen the release notes for [latestReleaseVersion].
class WhatsNewNotifier extends AsyncNotifier<bool> {
  static const _key = 'suite.whats_new.seen_version';
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final run = _queue.then((_) => action());
    _queue = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<bool> build() {
    final db = ref.watch(coreSessionProvider).db;
    return _serialized(() async {
      if (!ref.mounted) return false;
      final saved = await db.localSetting(_key);
      if (!ref.mounted) return false;
      if (saved == null || saved.trim().isEmpty) {
        // Fresh install (or first run with this feature): record baseline silently.
        try {
          await db.setLocalSetting(_key, latestReleaseVersion);
        } on Object {
          // Non-fatal: keep onboarding calm if local settings cannot be written.
        }
        return false;
      }
      return shouldShowWhatsNew(lastSeenVersion: saved, currentVersion: latestReleaseVersion);
    });
  }

  Future<void> dismiss() => _serialized(() async {
    if (!ref.mounted) return;
    await ref.read(coreSessionProvider).db.setLocalSetting(_key, latestReleaseVersion);
    if (!ref.mounted) return;
    state = const AsyncData(false);
  });
}

final whatsNewAvailableProvider = AsyncNotifierProvider<WhatsNewNotifier, bool>(WhatsNewNotifier.new);
