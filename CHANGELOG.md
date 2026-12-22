# Changelog

Releases of Brahma, the suite app in `app/`. Each app keeps its own
changelog in `apps/<name>`.

## Unreleased

- **Sight**: read the text in a picture or a window, then copy it, search it, remember it or send it to a workflow. Watch windows you pick, with a "Watching" bar and a Stop button on Home. Watching waits while the app lock is on and never starts by itself after a restart.
- **Workflows**: a "When… and… then…" editor with a live pattern check, a test that runs nothing, a log, **Pause all**, and suggestions you can turn on or decline. Steps that copy, remember or send wait for your yes, on Home too, with the exact values shown. If what a step would do changes after your yes, it asks again, and a quick double click cannot answer the next question. What happens while a workflow is busy or at its limit for the hour has its turn afterwards, up to 20 events for each workflow. Those are lost when Brahma closes, and window changes are dropped when you stop watching or turn Sight off. A run at a time of day is skipped instead when the workflow is busy, waits for your yes or is at a limit for the hour then (its own, or the 60 automatic starts for all workflows together), and the log says so. Workflows shows how many events wait and how many were left out. A question to an AI names that AI and the learned items that go with it, and is asked again when you choose another AI. If those items change after your yes, nothing is sent.
- **What Brahma has learned**: search, change, add, delete, save a copy or pause learning. Old guesses that are no longer used have their own section, and so do the repeated actions Brahma counts to suggest workflows. **Delete all** deletes both. Which suggestions you answered is kept, so they do not come back. Nothing goes to an online AI unless you switch it on for that item, and a local AI counts as online until you say it keeps your questions at home.
- Sight, Workflows and What Brahma has learned open from Home, Settings and Quick Search (Ctrl+K), with new Help topics.
- **Mantri** (Windows): **Settings → Choose & manage apps** finds the Mantri dictation app when it is installed, opens it, shows the words it has been taught and teaches it new ones.

## 1.23.0 (2026-12-16)

- **Companion app Ed25519 signature verification**: wired `brahma_core`'s `signedReleaseProblem` verifier into the in-suite App Manager (`LinkedApp.updateKeys`, `LinkedReleaseInfo.checksumsSignatureUrl`, fail-fast checksum + Ed25519 signature verification before downloading the installer binary, and a verified badge in **Settings → Choose & manage apps**).

## 1.22.0 (2026-12-16)

- **Sentinel per-check freshness & status dashboard**: added a **Security feeds & freshness** card to Sentinel displaying last-checked timestamps and counts for Ed25519-signed maintainer rules, CISA KEV active threats, OSV.dev bundled library advisories, and local security checks, with individual one-tap **Refresh** buttons that preserve cached offline data on failure.

## 1.21.1 (2026-12-16)

- **Windows MSVC build fix**: added `webview_windows_plugin` to `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` in `app/windows/CMakeLists.txt` so Windows release builds compile cleanly on Visual Studio 2026 / MSVC 14.52+.

## 1.21.0 (2026-12-16)

- **In-suite App Manager polish**: added **Check for updates** (`clearLinkedReleasesCache` + live refresh) and **Update all (N)** in **Settings → Choose & manage apps**, and updated the in-app **Help & FAQ** and `README.md` guides for the in-suite App Store & Manager, passphrase strength meter, and storage breakdowns.

## 1.20.0 (2026-12-16)

- **Built-in module upgrades**: pulled the latest upstream `main` releases for **Udyoga (`0.11.0` → `0.12.3`)** (Case Studies, Profile Interview, Question Inventory, Employer Notes, Form Fill, Research Mode, Learn Use) and **Vidya (`0.5.0` → `0.6.1`)** (Work Log, Work Topics, spoken interview improvements), and refreshed bundled version badges in Home and **Settings → Manage apps**.

## 1.19.0 (2026-12-16)

- **Android native in-suite APK installer**: added `dev.brahma.app/update` (`installApk`) in `MainActivity.kt` with a strictly scoped `FileProvider` (`update_paths.xml`) and `REQUEST_INSTALL_PACKAGES` permission, enabling SHA-256-verified in-app companion APK installs and updates on Android.
- **Storage Cleaner companion-app breakdown**: **Settings → Storage cleaner** now measures installed companion apps inside `<dataDir>/managed_apps/` with a direct **Manage apps** shortcut, and safely cleans temporary `.downloads`/`.installers`/`.staging-*`/`.backup-*` files without touching installed apps or databases.
- **Pending module purge cancellation**: toggling a built-in module back ON before restarting cancels any queued database deletion.

## 1.18.0 (2026-12-16)

- **In-suite App Store & Manager**: built-in and companion Brahma apps now display their versions on Home and in **Settings → Manage apps**. Companion apps ("More Brahma apps") no longer open external browser links — Brahma downloads, verifies (`SHA256SUMS`), installs into Brahma's managed apps folder, updates with live progress, launches, and uninstalls them directly inside the suite (always asking before deleting saved data). Built-in modules also support one-tap removal/uninstall with optional local database cleanup in **Manage apps**.

## 1.17.0 (2026-12-16)

- **Backup passphrase strength meter & verify-all health check**: **Settings → Backup & restore** now displays a 100% local real-time passphrase strength meter while creating encrypted backups, plus a one-tap **Verify all** health check that inspects every local `.brahma-backup` archive (either fast structural/envelope validation without a passphrase or full Argon2id + XChaCha20-Poly1305 verification with your passphrase).

## 1.16.0 (2026-12-16)

- **Sentinel advisory rule-freshness alert**: Sentinel now raises a warning (`rules.stale`) if this device has not verified Ed25519-signed maintainer advisories in 30 or more days, with a one-tap **Refresh rules** quick fix that preserves anti-rollback verification, keeps offline fallback intact, and surfaces network or signature errors cleanly.

## 1.15.0 (2026-12-16)

- **Storage Cleaner backup breakdown**: **Settings → Storage cleaner** now measures and displays local `.brahma-backup` archive storage alongside encrypted databases and temporary cache, with a direct **Manage & prune** shortcut to **Backup & restore** that refreshes sizes on return.

## 1.14.0 (2026-12-16)

- **Backup auto-retention & safe pruning**: choose **Unlimited** (default), **Last 5**, or **Last 10** under **Settings → Backup & restore → Backup reminder & retention** to automatically prune older `.brahma-backup` files after each new backup (or prune on demand with confirmation), while strictly protecting live databases, symlinks, and `pre-restore-*` snapshots.

## 1.13.0 (2026-12-16)

- **In-app Help & FAQ refresh**: expanded Brahma Suite's searchable **Help & FAQ** hub with 6 new plain-English guides covering encrypted local & cross-device backups, Sentinel snoozed & muted checks / posture history / report exports, settings profile export/import, redacted diagnostics bundles, What's new, and uninstall data safety, plus updated Quick Search & keyboard shortcut tips (`Ctrl+1..9`, `Ctrl+/`, `?`).

## 1.12.0 (2026-12-16)

- **README & user-guide refresh**: updated `README.md` to cover all v1.0–v1.11 features (encrypted local & cross-device backups, Sentinel posture history & snooze manager, settings profiles, redacted diagnostics bundle, keyboard shortcuts, and storage cleaner), with step-by-step OS install & updating guides, a Mermaid architecture diagram, and an expanded plain-English FAQ.

## 1.11.0 (2026-12-16)

- **In-app Diagnostics & support bundle**: open **Settings → Diagnostics & support bundle** or search **Diagnostics** in Quick Search (`Ctrl+K`) to preview, copy as Markdown, or save as JSON (`brahma-diagnostics/v1`) a privacy-redacted summary of app version, OS, database/cache sizes, backup freshness, and Sentinel posture — never includes keys, tokens, emails, file paths, or personal data.

## 1.10.0 (2026-12-16)

- **Sentinel Snoozed & muted checks manager**: Sentinel Settings now lists every snoozed alert with its title and expiry date (`Hidden until YYYY-MM-DD`), letting you **Restore** individual checks or **Restore all** at once, with hardened local snooze storage.

## 1.9.0 (2026-12-16)

- **Keyboard shortcuts cheat sheet**: press `Ctrl+/` (or `?` on Home when not typing) or pick **Keyboard shortcuts** in Quick Search (`Ctrl+K`) to see all Brahma shortcuts and your live pinned-app keys.
- **Instant pinned-app launching**: press `Ctrl+1` through `Ctrl+9` (`Cmd+1..9` on macOS) on Home to launch pinned apps directly.
- **Quick Search recent queries**: Quick Search (`Ctrl+K`) now remembers up to 6 recent searches locally in encrypted settings, with tappable chips, single-item removal, and a **Clear** button.

## 1.8.0 (2026-12-16)

- **Settings profile export & import**: open **Settings → Settings profile** to export or import your Brahma Suite preferences (theme, pinned/hidden apps, Sentinel digest schedule, and backup reminder interval) as a clean JSON profile (`brahma-suite-profile/v1`) with a confirmation preview before applying — never includes keys, tokens, or app data.

## 1.7.0 (2026-12-15)

- **In-app "What's new" release notes**: shows a dismissible banner once after each Brahma Suite update (silent on brand-new installs so onboarding stays calm) and opens a clean plain-English changelog from Home, **Settings → What's new**, or Quick Search (`Ctrl+K`).

## 1.6.0 (2026-12-15)

- **Automated backup reminder badge**: Sentinel and the Home glance strip now alert you when no encrypted local `.brahma-backup` has been taken within your chosen interval (default **14 days**, configurable to **7 / 14 / 30 days** or off in **Settings → Backup & restore**), with a one-tap **Back up now** quick fix.

## 1.5.0 (2026-12-15)

- **Sentinel security posture history & audit log**: Sentinel now keeps a privacy-safe local timeline (up to 90 snapshots of dates, status, check counts, and resolved finding IDs — never personal data) shown under **Posture history** in Sentinel and included in exported **Markdown** and **JSON** security reports.

## 1.4.0 (2026-12-15)

- **Backup file picker (Import & Save copy)**: in **Settings → Backup & restore**, pick any `.brahma-backup` file from USB, Downloads, or another folder with **Import from file…** to verify or restore it, and use **Save copy** on any local backup to save an encrypted copy to another drive or folder.

## 1.3.0 (2026-12-15)

- **Cross-device portable backups**: encrypted `.brahma-backup` archives now include your local database encryption key by default (sealed inside Argon2id + XChaCha20-Poly1305, with a plain toggle to turn it off) so backups restore cleanly on a new device or after a fresh install, with automatic rollback if restore fails.
- **Sentinel scheduled security digest**: configurable **Daily** or **Weekly** in-app Sentinel digest banner on Home (on by default, toggle in **Sentinel → Settings**) with one-tap **Review in Sentinel**, **Export report**, and **Mark reviewed** actions.

## 1.2.0 (2026-12-15)

- **Live Home glance strip**: shows real-time status pills below the Home greeting for Sentinel posture, active/pinned apps, encrypted local backup count, and Quick Search (`Ctrl+K`).
- **Per-app Quick Actions menu**: tap the menu button (`⋮`) on any built-in app card to open, pin/unpin, hide (with one-tap Undo), jump to Sentinel checks, or open Backup & restore. Also adds an optional `SuiteApp.quickActions` hook in `brahma_core`.

## 1.1.0 (2026-12-15)

- **Sentinel security report export**: tap the **Export security report** button in Sentinel to preview, copy, or save a redacted **Markdown** or **JSON** security report (`brahma-sentinel-report/v1`) — automatically strips emails, local paths, and tokens.
- **Encrypted local backup & restore wizard**: open **Settings → Backup & restore** (or press `Ctrl+K` → `Backup`) to create, verify, and restore passphrase-encrypted `.brahma-backup` archives (Argon2id + XChaCha20-Poly1305) of all local Brahma `.sqlite` databases and `.keybackup` files, with automatic pre-restore snapshots.

## 1.0.0 (2026-12-15)

- **Brahma Suite 1.0.0 milestone**: completes the core suite launcher and Sentinel security sentry across Windows, Linux, and Android — including modular app management, Sentinel Security Posture + CISA KEV + OSV.dev checks, Quick Search (`Ctrl+K`), persistent Appearance switcher, Storage cleaner, and searchable Help & FAQ.
- **Windows installer clean-uninstall option**: interactive uninstall now asks whether to also delete local Brahma data and settings (defaulting to **No**; silent upgrades/uninstalls keep user data untouched), backed by an automated AppId uniqueness test (`app/test/installer_test.dart`).
- **CI/Release workflow updates**: updated GitHub Actions (`checkout@v7`, `setup-java@v6`, `upload-artifact@v7`, `download-artifact@v8`).

## 0.9.0 (2026-12-15)

- **Searchable Help & FAQ hub**: tap the **Help** icon on Home, open **Settings → Help & FAQ**, or press `Ctrl+K` and type `Help` to search plain-English guides covering apps, Sentinel, sync, storage cleaner, and keyboard shortcuts.

## 0.8.0 (2026-12-15)

- **Storage cleaner**: open **Settings → Storage cleaner** to see the size of every app's encrypted database and safely clean temporary cache files or refresh cached security/release feeds (encrypted databases are protected and never modified).

## 0.7.0 (2026-12-15)

- **OSV.dev library advisory check**: Sentinel now checks core bundled libraries (`sqlite3`, `drift`, `cryptography`, `http`) against Google's Open Source Vulnerabilities database (`osv.dev`) once a day, with a plain toggle under **Sentinel → Settings → Check software advisories (OSV)**.
- **Sentinel rules health**: the Security Posture Card now shows the verification date of Sentinel's Ed25519-signed maintainer rules right at the top.

## 0.6.0 (2026-12-15)

- **First-launch "Make Brahma yours" card**: new installs get a one-tap welcome card on Home to choose which apps to show, pin favourites, or keep all apps (dismissed automatically once you choose).
- **Live release version pills on linked apps**: More Brahma apps cards (Kosha, Sachiva, Samriddhi, Nidhi, Paattu, Chithram, Vastra, Arogya, Bhandara, Ganana) show their latest GitHub release version when available (cached for 12 hours locally and respects Sentinel's "Look for new versions" off switch).
- **Tests**: added unit and widget tests for `LinkedReleaseCache`, `AppPrefs.welcomed`, linked-app repo metadata, and `AppearanceCard`.

## 0.5.0 (2026-12-15)

- **Quick search (`Ctrl+K`)**: tap the search icon on the home screen (or press `Ctrl+K` / `Cmd+K`) to jump straight to any built-in app, linked Brahma app, Sentinel, Manage apps, or Settings.
- **Appearance switcher**: pick **System**, **Light**, or **Dark** mode under **Settings → Appearance**; your choice is saved in Brahma's encrypted local database across restarts and updates.
- **Five more Brahma family apps on Home**: **Sachiva** (calm desk assistant), **Samriddhi** (see where your money stands), **Nidhi** (private wealth file), **Paattu** (free ad-free music player), and **Chithram** (YouTube, live TV and torrents) — all toggleable under **Manage apps**.
- **Sentinel widget tests**: added end-to-end widget test coverage for Sentinel's Posture Card, worst-severity check pills, and Global Active Threats feed with ransomware highlights.

## 0.4.1 (2026-12-15)

- Android release builds now enable Java core library desugaring for reminder notifications, and Linux release smoke tests include WebKitGTK 4.1, GStreamer and libmpv runtime libraries (0.4.0 was not published because Android and Linux smoke checks failed).

## 0.4.0 (2026-12-14)

- **Choose your apps**: tap **Manage apps** on the home screen (or **Settings → Choose your apps**) to turn any built-in or linked app on or off, pin favourites to the top, and drag to reorder. Hiding an app pauses its background checks while keeping its encrypted data safe on your device.
- **Upgraded Sentinel & global threat watch**: a new Security Posture Summary shows every security check at a glance, app cards show a badge when an app has a security item to look at, and Sentinel now tracks a wider set of CISA active threats (macOS, common office/PDF/desktop apps, and home routers, NAS and VPNs) with ransomware highlights and a Global Active Threats feed.
- **Kosha** (encrypted files and cross-device sync) joins the home screen as a linked app, powered by the new shared Rust Brahma sync client (`sync-rs/`).
- **Apps updated**: Graha Anveshana 0.17.0, Udyoga 0.11.0, Vidya 0.5.0, Bhojana 0.9.1, and the latest work from Artha, Vahana Anveshana and Vani.
- **Security & reliability**: Apache-2.0 licence, Watch multi-photo advert alerts, and updated server/watch dependencies with zero known vulnerabilities.
- Linux: an app's keychain entry, database key included, could be emptied after a restart once it
  signed in to sync. A password-less GNOME keyring (the usual autologin setup) could not read back
  the saved sync session. Every keychain value is now stored encoded; values saved before are
  re-encoded at the next start.
- The database key now has a backup beside the database, sealed with the sync account's key. If
  the keychain ever loses the key, "Recover with your sync account" on the start-up screen puts it
  back, and the device syncs again.

## 0.3.1 (2026-10-28)

- Windows builds again with Visual Studio 2026: 0.3.0 was never published because the Windows
  build failed.

## 0.3.0 (2026-10-28)

- More Brahma apps on the home screen: Vastra (fashion and personal care), Arogya (health
  records), Bhandara (storage and disk health) and Ganana (AI tokens, costs and limits). They run
  on their own for now; each card opens the app's download page.
- One sync server for every Brahma app (`server/`): at home on any Linux computer that stays on
  (`server/home/install.sh` sets up the service, daily backups, the firewall and prints a setup
  link and QR code), or on Cloudflare's free plan (`npm run setup`). Same protocol, owner and
  invites in both.
- First start asks where your data lives: on this device only, or synced through a home or cloud
  server, with step-by-step guides in plain words.
- "Find my home server" looks for a home server on your Wi-Fi; connection problems are explained
  in everyday words with what to try; Settings, Sync shows the server's health and last backup.
- At start-up, once a day, each app says when a newer version is out, with What's new, a one-tap
  download (Android APK, Windows setup) and Later.
- Apps can add a header, a footer and a floating panel to their side rail.
- Apps updated: Bhojana 0.9.0, Udyoga 0.4.5, and the latest work from Graha Anveshana, Vahana
  Anveshana, Artha, Vani and Vidya.

## 0.2.0 (2026-10-25)

- New app: Bhojana (shopping, `apps/bhojana`), with UK shopping lists, price comparison across
  shops, live prices through your own shop logins and basket filling (Bhojana 0.1.0).
- Anveshana splits in two: Graha Anveshana (property, still `apps/anveshana`) and the new
  Vahana Anveshana (cars, `apps/vahana`), each with its own card, look and database.
- A redesigned home dashboard: a dusk-to-saffron header, cards tinted by each app's colour, and
  each card's figures in equal columns with the next thing to do.
- Every app's phone navigation is a scrolling dock plus a side panel (swipe right on any page);
  the bottom bar and its More sheet are gone. Vani keeps its own bar for now.
- Apps updated: Udyoga 0.4.1 (LinkedIn studio, humanizer), Vani 0.2.0 (Telegram, AI inbox tools,
  moderation), Graha Anveshana 0.4.1 (postcode lookups fixed), Vahana Anveshana 0.2.1,
  Artha 0.2.0-beta.15, Vidya 0.2.1.

## 0.1.0 (2026-10-24)

First test release.

- One app for Artha (money), Anveshana (property), Udyoga (career), Vani (social media) and
  Vidya (learning), each in its own look.
- Home is a life dashboard: a live card per app with its key figures and the next thing to do;
  a card opens the app and "All apps" comes back.
- One sign-in, one encryption key and one sync account cover every app; each app keeps its own
  encrypted database.
- Linux, Windows and Android builds.
