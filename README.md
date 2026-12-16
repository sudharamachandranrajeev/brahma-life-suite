<h1 align="center">
  <br>
  <a href="https://github.com/sudharamachandranrajeev/brahma-life-suite"><img src="app/branding/brahma-512.png" alt="Brahma" width="140"></a>
  <br>
  Brahma
  <br>
</h1>

<h4 align="center">Your money, home, car, career, learning, shopping and social media in one private app, on your phone and computer.</h4>

<p align="center">
  <a href="https://github.com/sudharamachandranrajeev/brahma-life-suite/releases"><img src="https://img.shields.io/github/v/release/sudharamachandranrajeev/brahma-life-suite?color=8a5cf6&label=download" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/works%20on-Windows%20%7C%20Linux%20%7C%20Android-555" alt="Works on Windows, Linux and Android">
  <img src="https://img.shields.io/badge/your%20data-encrypted-2e7d32" alt="Your data is encrypted">
  <img src="https://img.shields.io/badge/apps%20inside-7-8a5cf6" alt="Seven apps inside">
  <img src="https://img.shields.io/badge/licence-Apache--2.0-blue" alt="Licence: Apache-2.0">
</p>

<p align="center">
  <a href="#-what-it-does">What it does</a> •
  <a href="#-the-brahma-family">The family</a> •
  <a href="#-get-started">Get started</a> •
  <a href="#%EF%B8%8F-updating">Updating</a> •
  <a href="#-how-it-works">How it works</a> •
  <a href="#-faq">FAQ</a> •
  <a href="#%EF%B8%8F-for-developers">For developers</a>
</p>

<p align="center">
  <img src="docs/screenshots/hero.png" alt="The Brahma home screen on a desktop window and a phone" width="100%">
</p>

Brahma is for anyone who wants their everyday personal tools in one calm, private place without
handing their life to cloud subscriptions. For example: check your bills in **Artha**, review a
job application in **Udyoga**, and run a security check-up in **Sentinel** — all inside one window.
Each app keeps its own look and its own encrypted database on your device, and nothing leaves your
device unless you turn on sync through a server you own.

> [!WARNING]
> Your sync password and recovery key are the only ways to unlock synced data, and your backup
> passphrase is the only way to unlock a `.brahma-backup` file. Nobody — not even the server owner
> — can reset them for you. Keep a written copy somewhere safe.

## ✨ What it does

- 🏠 **Live life dashboard** – the Home screen shows a live glance strip (Sentinel status, active
  and pinned apps, local backup freshness, and Quick Search) plus a card for each app with quick
  actions (`⋮` menu to Open, Pin, or Hide).
- ⌨️ **Fast keyboard navigation** – press `Ctrl+K` (`⌘+K` on macOS) for **Quick Search** with
  recent-query chips, `Ctrl+1` through `Ctrl+9` to launch pinned apps instantly, and `Ctrl+/` or
  `?` on Home to open the **Keyboard shortcuts** cheat sheet.
- 🧩 **Seven apps in one + in-suite App Manager** – money, career, property, cars, learning,
  shopping and social media run directly inside Brahma with live version badges. Ten companion
  Brahma family apps can be downloaded, SHA-256 verified, installed into Brahma's managed apps
  folder, updated (individually or via **Update all**), launched, and uninstalled directly inside
  the suite — no external browser links required.
- 🔒 **Encrypted on your device** – each app's data lives in its own encrypted SQLite database
  (`SQLite3MultipleCiphers`), with keys stored in your operating system's secure keychain.
- 🛡️ **Sentinel security watch** – built-in security check-up with a Posture Card, per-app Home
  badges, active global threats (CISA KEV), bundled library advisories (OSV.dev), Ed25519-signed
  rules verification, a 90-entry privacy-safe Posture History timeline, a **Snoozed & muted checks**
  manager, Daily/Weekly digest reminders, and redacted **Markdown / JSON** report exports.
- 💾 **Encrypted local & cross-device backups** – create, verify, import, save copies of, and
  restore passphrase-encrypted `.brahma-backup` archives (Argon2id + XChaCha20-Poly1305) under
  **Settings → Backup & restore**, with a live local passphrase strength meter, one-tap
  **Verify all** health check, optional portable key sealing, auto-retention (**Unlimited**,
  **Last 5**, **Last 10**), and configurable **7 / 14 / 30 day** backup reminders.
- 🔄 **End-to-end encrypted sync (optional)** – start with **Keep everything on this device**, or
  sync through your own home server or free Cloudflare worker. One account unlocks every Brahma
  app; add a new device by scanning a code.
- 📋 **Portable settings profiles** – export or import your Brahma Suite preferences (theme,
  pinned/hidden/ordered apps, Sentinel digest, and backup reminder schedule) as a clean JSON file
  under **Settings → Settings profile** — never includes keys, tokens, or app data.
- 🩺 **Privacy-redacted diagnostics** – preview, copy, or save a redacted troubleshooting summary
  (version, OS, storage sizes, backup freshness, Sentinel posture) under **Settings → Diagnostics &
  support bundle** or Quick Search.
- 🔐 **Optional App lock** – protect Brahma with a PIN, fingerprint, face unlock, or Windows Hello.
- 🧹 **Storage cleaner** – view every app's encrypted database size, local `.brahma-backup`
  archive space, and installed companion app storage, and safely clear temporary cache, installer
  temp downloads, and cached feeds without touching your databases.
- 💬 **Built-in Help, What's new & Appearance** – searchable **Help & FAQ**, automatic post-update
  **What's new** release notes, **System / Light / Dark** theme switching, **Ask AI**, and
  **Report a problem**.

## 🧩 The Brahma family

Seven apps run **inside** Brahma. Each one also ships on its own.

| App | What it does for you |
| --- | --- |
| [Artha](https://github.com/sudharamachandranrajeev/artha-personal-finance) | Money: accounts, spending, bills and investments |
| [Udyoga](https://github.com/sudharamachandranrajeev/udyoga-career-manager) | Career: matched jobs, tailored CVs, applications and interview practice |
| [Graha Anveshana](https://github.com/sudharamachandranrajeev/graha-anveshana-property-search) | Property: finding a home to rent or buy, viewings and lettings |
| [Vahana Anveshana](https://github.com/sudharamachandranrajeev/vahana-anveshana-car-manager) | Cars: buying, owning and selling, with MOT and tax dates |
| [Vidya](https://github.com/sudharamachandranrajeev/vidya-learning-manager) | Learning: courses, flashcards, skills and focus time |
| [Bhojana](https://github.com/sudharamachandranrajeev/bhojana-grocery-shopping) | Shopping: lists and UK grocery prices compared across shops |
| [Vani](https://github.com/sudharamachandranrajeev/vani-social-media-manager) | Social media: scheduled posts, one inbox and alerts |

These companion apps are managed directly **inside Brahma** — tap **Get**, **Update**, or
**Open** on Home, or use **Settings → Choose & manage apps** to **Check for updates**,
**Update all**, or **Uninstall** (always asking before deleting saved data).

| App | What it does for you |
| --- | --- |
| [Vastra](https://github.com/sudharamachandranrajeev/vastra-fashion-finds) | Fashion and personal care: save products, find sellers, compare offers |
| [Arogya](https://github.com/sudharamachandranrajeev/arogya-health-records-ehr) | Health records |
| [Bhandara](https://github.com/sudharamachandranrajeev/bhandara-storage-monitor) | Storage: disk health and space |
| [Ganana](https://github.com/sudharamachandranrajeev/ganana-ai-usage-tracker) | AI use: tokens, costs and limits |
| [Kosha](https://github.com/sudharamachandranrajeev/kosha-sync-manager) | Encrypted files and cross-device sync |
| [Sachiva](https://github.com/sudharamachandranrajeev/sachiva) | A calm desk assistant for admin work |
| [Samriddhi](https://github.com/sudharamachandranrajeev/samriddhi-wealth-manager) | See where your money stands |
| [Nidhi](https://github.com/sudharamachandranrajeev/nidhi-wealth-file) | Private wealth file for personal finance |
| [Paattu](https://github.com/sudharamachandranrajeev/paattu) | Free and ad-free music player |
| [Chithram](https://github.com/sudharamachandranrajeev/chithram) | Watch YouTube, live TV and torrents |

## 📸 Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/home-phone-light.png" alt="Brahma home screen on a phone" width="220"><br><sub>Home</sub></td>
    <td align="center"><img src="docs/screenshots/home-phone-dark.png" alt="Brahma home screen in dark mode" width="220"><br><sub>Home (dark)</sub></td>
    <td align="center"><img src="docs/screenshots/udyoga-phone.png" alt="Udyoga inside Brahma" width="220"><br><sub>Udyoga inside Brahma</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/vidya-phone.png" alt="Vidya inside Brahma" width="220"><br><sub>Vidya inside Brahma</sub></td>
    <td align="center"><img src="docs/screenshots/vani-phone.png" alt="Vani inside Brahma" width="220"><br><sub>Vani inside Brahma</sub></td>
    <td align="center"><img src="docs/screenshots/home-desktop-dark.png" alt="Brahma home screen on a desktop in dark mode" width="220"><br><sub>Desktop (dark)</sub></td>
  </tr>
</table>

<sub>All screenshots show a made-up household, rendered from the current code.</sub>

## 🚀 Get started

### Step 1 – Download

Open the [Releases page](https://github.com/sudharamachandranrajeev/brahma-life-suite/releases)
and pick the file for your device under the newest release:

| Your device | File to download | Works on |
| --- | --- | --- |
| 🪟 Windows computer | `Brahma-<version>-windows-x64-setup.exe` (or `Brahma-<version>-windows-x64-portable.zip`) | Windows 10 and 11 (64-bit) |
| 🐧 Linux computer | `Brahma-<version>-linux-x64.tar.gz` (or one-line installer below) | Ubuntu 24.04, Fedora, Arch, Omarchy (64-bit x86) |
| 🤖 Android phone | `Brahma-<version>-android.apk` | Android 7 and newer |

Every release includes `SHA256SUMS.txt` so you can verify your download has not been altered.

### Step 2 – Install

<details>
<summary><b>🪟 Windows</b></summary>

1. Double-click `Brahma-<version>-windows-x64-setup.exe` (no administrator rights needed).
2. If Windows SmartScreen says *"Windows protected your PC"*, click **More info**, then click
   **Run anyway**. (This appears because the installer does not use a paid signing certificate yet.)
3. Choose your install folder if you like, click **Install**, and open **Brahma** from the Start
   menu.
4. Prefer a portable copy? Unzip `Brahma-<version>-windows-x64-portable.zip` anywhere and run
   `brahma.exe`.

</details>

<details>
<summary><b>🐧 Linux</b></summary>

**One command to install or update** (Arch, Omarchy, Ubuntu, Debian, Fedora). Open a terminal and
paste:

```sh
curl -fsSL https://raw.githubusercontent.com/sudharamachandranrajeev/brahma-life-suite/main/install-linux.sh | bash
```

This installs the small desktop libraries Brahma needs, downloads the newest release, checks its
SHA-256 fingerprint, and adds **Brahma** to your app menu. Prefer to read the script first? See
[install-linux.sh](install-linux.sh).

Or install manually from the release archive:

1. Open a terminal in your Downloads folder.
2. Unpack and run the user installer (do not use `sudo`):
   ```sh
   tar -xzf Brahma-*-linux-x64.tar.gz
   cd brahma-*-linux-x64 && ./install.sh
   ```
3. Open **Brahma** from your app menu.

Brahma requires GTK 3, `libsecret`, and a running desktop keyring (GNOME Keyring or KWallet).

</details>

<details>
<summary><b>🤖 Android</b></summary>

1. Tap the downloaded `Brahma-<version>-android.apk` file on your phone.
2. If Android asks, turn on **Allow from this source** for your browser or file manager.
3. Tap **Install**, then **Open**.

</details>

### Step 3 – First launch

1. Pick **Keep everything on this device** to start immediately offline (you can turn on sync
   later under **Settings → Sync**).
2. Tap **Choose apps** on the welcome card — or **Manage apps** any time — to hide apps you
   don't use and pin your favourites.
3. Tap any app card (for example **Artha**) to open it. Tap **All apps** (grid icon) to return
   Home, or press `Ctrl+K` to jump anywhere.

### Step 4 (optional) – Sync across devices

1. Set up your own sync server on a home Linux box or a free Cloudflare plan using the
   [sync server guide](server/README.md).
2. Open **Settings → Sync → Set up sync**, choose **Home server** or **Cloud server**, tap
   **I've done this, connect**, and paste your setup link (or tap **Find my home server** on the
   same Wi-Fi).
3. Tap **Create account** and **write down your recovery key** somewhere safe.
4. On another device, open **Settings → Sync → Add a device** on the first device; on the new
   device choose **Join from another device**, scan the QR code or paste the pairing link, and
   confirm the matching code.

## ⬆️ Updating

Brahma checks GitHub once a day for new releases (you can turn this off under **Sentinel**) and
shows an update banner with a **Download** button. After updating, a one-time **What's new** banner
summarizes the changes.

- **Windows:** run the newest `Brahma-<version>-windows-x64-setup.exe`. It upgrades in place and
  keeps all your encrypted databases and settings.
- **Linux:** re-run the one-line `install-linux.sh` command above, or unpack the new `.tar.gz` and
  run `./install.sh`. Your data stays untouched.
- **Android:** open the newest `.apk` and tap **Update**. Your data stays untouched.

## 🧩 How it works

```mermaid
flowchart LR
    U["📱💻 Brahma Suite<br/>Encrypted SQLite DBs (suite + 7 apps)"] -->|"Keys stay in OS Keychain"| K["🔐 KeyVault"]
    U -->|"Optional E2EE sync"| S[("🏠 Your Sync Server<br/>Home or Cloudflare")]
    U -->|"Passphrase-encrypted<br/>Argon2id + XChaCha20"| B["💾 .brahma-backup"]
    U -->|"Optional checks<br/>(toggleable in Sentinel)"| N["🛡️ GitHub / CISA KEV / OSV"]
```

- **Local-first & encrypted:** every app keeps its own encrypted SQLite database; database keys
  never leave your OS keychain unless you explicitly choose a portable encrypted backup or sync.
- **Zero-knowledge sync:** if you enable sync, changes are encrypted on your device before upload.
  The server cannot read your data.
- **Explicit network controls:** every external check (GitHub release check, CISA KEV active
  threats, OSV.dev library advisories) has its own plain toggle inside **Sentinel**.

## ❓ FAQ

<details>
<summary><b>Do I need an account or an internet connection?</b></summary>

No. Every core feature works completely offline on one device. You only need a server if you choose
to sync between devices.
</details>

<details>
<summary><b>How do I back up or move my data to a new computer or phone?</b></summary>

Open **Settings → Backup & restore** and tap **Create encrypted backup** (choose a strong
passphrase). To restore on a *different* device, keep **Include database key (portable across
devices)** turned on (enabled by default) when creating the backup, save a copy using **Save a copy
to another folder** (save icon), then use **Import from file…** and **Restore** on the new device.
</details>

<details>
<summary><b>Can I share just my Brahma layout and settings without my data?</b></summary>

Yes. Open **Settings → Settings profile** and tap **Export settings** to save a plain JSON file
containing only your theme, pinned/hidden/ordered apps, Sentinel digest schedule, and backup
reminder interval. No keys, tokens, or app data are included.
</details>

<details>
<summary><b>Windows says "Windows protected your PC" when installing</b></summary>

The installer is not signed with a paid code-signing certificate yet. Click **More info → Run
anyway**. You can verify the download against `SHA256SUMS.txt` on the Releases page before running
it.
</details>

<details>
<summary><b>Where is my data stored, and what happens if I uninstall?</b></summary>

- **Windows:** `%APPDATA%\Brahma\Brahma` (and cache under `%LOCALAPPDATA%\Brahma\Brahma`). Running
  the interactive uninstaller asks whether to remove local Brahma Suite data (default **No**), and
  never touches sibling standalone Brahma apps.
- **Linux:** `~/.local/share/dev.brahma.app`. Uninstalling leaves your data in place.
- **Android:** inside the app's private storage (Android deletes app storage on uninstall, so
  create an encrypted backup or enable sync first).
</details>

<details>
<summary><b>Linux: Brahma will not start and mentions a keyring</b></summary>

Brahma stores its database encryption keys in your desktop keyring. Make sure **GNOME Keyring** or
**KWallet** is installed, running, and unlocked, then start Brahma again.
</details>

<details>
<summary><b>Does Ask AI or the Diagnostics bundle see my personal data?</b></summary>

No. **Ask AI** sends only the screen name and your question. **Diagnostics & support bundle**
automatically redacts sensitive patterns and contains only counts, sizes, version, and OS family —
never keys, tokens, emails, sync URLs, file paths, or app records.
</details>

## 🛠️ For developers

<details>
<summary>Stack, folder layout, build and test commands</summary>

**Stack:** Flutter 3.47 / Dart 3.13, Riverpod 3, Drift + SQLite3MultipleCiphers, Rust (`sync-rs`),
TypeScript / Cloudflare Workers (`server/`, `watch/`).

| Folder | Purpose |
| --- | --- |
| `app/` | Brahma, the all-in-one Flutter suite app |
| `core/` | `brahma_core` shared package: encrypted DB, sync, pairing, Sentinel, UI kit ([core/README.md](core/README.md)) |
| `apps/<name>/` | Hosted apps pulled as git subtrees (edit upstream, then run `scripts/pull-apps.sh`) |
| `sync-rs/` | Rust sync client library (`brahma-sync`) |
| `server/` | Self-hosted or Cloudflare sync server ([server/README.md](server/README.md)) |
| `sentinel/` | Ed25519-signed security advisory rules ([sentinel/README.md](sentinel/README.md)) |
| `watch/` | Brahma Watch Cloudflare Worker for property alerts ([watch/README.md](watch/README.md)) |

**Prerequisites:** [Git](https://git-scm.com) and [Flutter](https://flutter.dev) 3.47+. On Linux
also install `clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libwebkit2gtk-4.1-dev libmpv-dev libunwind-dev libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev`.

```bash
git clone https://github.com/sudharamachandranrajeev/brahma-life-suite
cd brahma-life-suite/app
flutter pub get
flutter run -d linux        # or windows, or an Android device

# Format, analyze, and test
dart format lib test
flutter analyze
flutter test
```

A `v*` git tag triggers `.github/workflows/release.yml`, which builds, smoke-tests (Ubuntu 24.04,
Fedora, Arch, Android emulator), generates `SHA256SUMS.txt`, and publishes Windows, Linux, and
Android artifacts. Full version history: [CHANGELOG.md](CHANGELOG.md).

</details>

<details>
<summary>Credits</summary>

- [Flutter](https://flutter.dev) and [Riverpod](https://riverpod.dev)
- [drift](https://drift.simonbinder.eu) and [sqlite3](https://pub.dev/packages/sqlite3) with
  [SQLite3MultipleCiphers](https://utelle.github.io/SQLite3MultipleCiphers/)
- [cryptography](https://pub.dev/packages/cryptography),
  [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage),
  [file_picker](https://pub.dev/packages/file_picker), and [qr](https://pub.dev/packages/qr)
- [PocketBase](https://pocketbase.io) for the original sync server
- [ntfy](https://ntfy.sh) for Brahma Watch alerts
- CISA Known Exploited Vulnerabilities catalogue and OSV.dev advisories for Sentinel

</details>

## Related

- [Vinyasa](https://github.com/sudharamachandranrajeev/vinyasa-space-organiser) – plan and
  rearrange a room, built on the same core.
- [Adisthanam](https://github.com/sudharamachandranrajeev/adisthanam-home-server) – installs your
  own Brahma login and data server with one command.

## Licence

[Apache License 2.0](LICENSE). The apps under `apps/` come from their own repositories and follow
those repositories' licences ([NOTICE](NOTICE)).
