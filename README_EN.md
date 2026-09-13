# MC Pixel Todo · Minecraft-Style Task Manager

[🇨🇳 中文](README.md)

![License](https://img.shields.io/badge/License-MIT-green.svg)
![Stars](https://img.shields.io/github/stars/10086ggqq/mc_pixel_todo?style=social)
![Version](https://img.shields.io/badge/version-1.5.1-blue.svg)
![Flutter](https://img.shields.io/badge/Flutter-3.27%2B-02569B?logo=flutter)

A **quadrant-based to-do list and focus timer** wrapped in a nostalgic Minecraft pixel-art skin. Instead of sorting tasks into abstract priority buckets, you drop them into one of four color-coded quadrants — the color *is* the priority. Completing tasks earns XP, levels you up, and unlocks achievements, turning your daily grind into a block-by-block adventure. Runs on Android, Windows, and the Web. Local-first and fully usable offline with no account; optionally point it at your own cloud storage to sync across devices.

## Features

- [x] **Four-quadrant matrix** — Red (urgent & important), Yellow (important, not urgent), Blue (urgent, not important), Green (neither). Drag a card between quadrants to re-prioritize; the priority derives from the color automatically
- [x] **Unlimited task nesting** — Subtasks inside subtasks, collapsible by default with drag-to-reorder among siblings. A collapsed parent shows its *last unfinished subtask* as the cover, so the next action is always the first thing you see
- [x] **Daily check-ins** — Turn any task into a "do it once every day" habit. Checking in hides it from today's list until tomorrow, with a running streak counter
- [x] **Habit goals** — Attach a target number of days (60, 90, whatever you like) to a daily task. A gold progress bar fills up as you go, and hitting the goal auto-completes the task with bonus XP
- [x] **Focus timer** — Double-click any task to start a countdown or stopwatch session. Elapsed time is tracked against the wall clock, so locking your phone mid-session won't lose a single second. When a session ends, the task is checked off automatically, with an optional written review
- [x] **Gamified progression** — XP for completing, checking in, and staying focused. Level up and unlock achievement badges along the way
- [x] **Analytics dashboard** — Completion trends, quadrant distribution, focus-time stats, and a word cloud built from your task titles
- [x] **Folders with live counts** — Colorful folders whose badges switch between pending-only and total counts as you toggle "show completed"
- [x] **Android home-screen widget** — Glance at your four quadrant counts without opening the app
- [x] **Light & dark pixel themes** — A full pixel-art dark mode for late-night mining sessions
- [x] **Import / export** — One-click JSON backup and restore for moving between devices
- [x] **Bring-your-own-cloud sync** — Sync across devices using your own bucket: **S3-compatible storage** (Alibaba Cloud OSS, AWS S3, Cloudflare R2, MinIO) or any **WebDAV** server (Nextcloud, Jianguoyun, Synology)

## Cloud Sync (Optional)

Every feature works **fully offline**; cloud sync is an optional extra for keeping Android / Windows / Web in step. It relies on **no server operated by this project** — your data goes straight into your own bucket.

### Supported storage

| Type | Compatible services | Configuration |
| ---- | ------------------- | ------------- |
| S3-compatible | Alibaba Cloud OSS, AWS S3, Cloudflare R2, MinIO, Qiniu | Endpoint / Bucket / Region / remote path |
| WebDAV | Nextcloud, ownCloud, Jianguoyun, Synology, Apache mod_dav | Server URL / username / password / remote path |

S3 support is a from-scratch **AWS Signature Version 4** implementation (HMAC-SHA256, pure Dart) shared across all three platforms.

The addressing style is chosen automatically from the Endpoint — no manual configuration:

| Endpoint | Addressing style | Request URL shape |
| -------- | ---------------- | ----------------- |
| `*.aliyuncs.com` (Alibaba Cloud OSS) | Virtual Hosted-Style | `https://{bucket}.oss-cn-hangzhou.aliyuncs.com/{key}` |
| `s3.*.amazonaws.com` (AWS S3) | Virtual Hosted-Style | `https://{bucket}.s3.us-west-2.amazonaws.com/{key}` |
| R2 / MinIO / self-hosted gateways | Path-Style | `https://{host}/{bucket}/{key}` |

> **Alibaba Cloud OSS rejects Path-Style requests**, returning `SecondLevelDomainForbidden: Please use virtual hosted style to access.` This is not a permission problem — do not go adjusting your Bucket policy.
>
> Configuration tips: put the **regional domain** in Endpoint (e.g. `https://oss-cn-hangzhou.aliyuncs.com`) rather than a domain already containing the bucket; enter the bucket separately as `mc-pixel-todo` (without the `.aliyuncs.com` suffix).

### What you get

- **Incremental sync** — Per-collection version comparison (tasks / folders / habits / focus records / achievements / reviews / comments); only what actually changed is uploaded or downloaded
- **Two-way merge** — Additions made on either side survive; it is not a blind overwrite
- **Conflict handling** — Entity-level three-way comparison (`version` → `updatedAt` → `deviceId`) that resolves identically on both devices. Two strategies:
  - **Use latest version** (default): whichever side changed last wins
  - **Keep both versions**: the loser is saved as `xxx_conflict_yyy` with "（conflict copy）" appended to its title — nothing is lost
- **Deletion sync** — Deletes propagate as *tombstones*, so removing a task on one device correctly syncs to the others
- **First-sync decision** — When connecting a new service with data on both sides, you are explicitly asked to *use local / use cloud / merge*. It **never silently overwrites**
- **Automatic sync** — Optional "sync on launch" and "sync on change" (debounced by 4 seconds to avoid hammering the bucket)
- **Rollback on failure** — If any step fails mid-sync, local data is restored from the pre-sync snapshot

### How your data is stored

The cloud side is plain JSON — no proprietary format, no database. You can inspect or migrate it by hand at any time:

```text
<remote path>/
├── manifest.json           # Per-collection version / hash / item count / device list
├── data/                   # One file per synced collection
│   ├── tasks.json
│   ├── folders.json
│   ├── habits.json
│   ├── focus_records.json
│   ├── achievements.json
│   ├── reviews.json
│   └── comments.json
└── devices/<deviceId>.json # Last sync state per device, for troubleshooting
```

### Credential security

The AccessKey Secret, STS session token, and WebDAV password **never** touch `SharedPreferences`, exported JSON, or logs. They go into the platform's secure storage:

| Platform | Secure storage |
| -------- | -------------- |
| Android | EncryptedSharedPreferences / Keystore |
| Windows | DPAPI |
| Web | WebCrypto (encrypted in-browser, then localStorage) |

If no system keyring is available, secrets degrade to **in-memory only for the current session**, and the UI says so — rather than quietly writing plaintext to local storage.

S3 also accepts a **custom STS endpoint**: once configured, your long-lived AccessKey no longer takes part in signing.

### Setting it up

1. Go to **Profile → Cloud Sync** and pick a service (S3-compatible / WebDAV)
2. Fill in the connection details; for S3, tap **Configure Credentials** to enter the AccessKey ID / Secret
3. Tap **Test Connection** to verify (this makes a real request)
4. Tap **Sync Now**; on first connect you'll be asked how to reconcile the two sides
5. Optionally enable "sync on launch" / "sync on change" and choose a conflict strategy

> **Clear sync configuration** removes only the local config and saved secrets — it does **not** delete your local data, and does **not** touch anything in the cloud.

## Getting Started

### 1. Prerequisites

| Requirement | Version |
| ----------- | ------- |
| Flutter SDK | >= 3.27 (Dart ^3.6.0) |
| Android toolchain | Android SDK 34+ (Gradle 8 wrapper included) |
| Windows toolchain | Visual Studio 2022 with the *Desktop development with C++* workload |
| Web | Any modern browser (Chrome / Edge / Firefox) |

Verify your setup:

```bash
flutter doctor
```

### 2. Clone & install dependencies

```bash
git clone https://github.com/10086ggqq/mc_pixel_todo.git
cd mc_pixel_todo
flutter pub get
```

### 3. Run the app

```bash
# Debug mode on whatever device is connected
flutter run

# Target a specific platform
flutter run -d chrome        # Web
flutter run -d windows       # Windows
flutter run -d <android-id>  # Android (run `flutter devices` to list ids)
```

### 4. Release builds

```bash
flutter build apk --release   # Android APK
flutter build web --release   # Static site — host it anywhere
flutter build windows --release
```

> **Heads-up:** the Android signing keystore (`key.properties` and `*.jks`) is intentionally excluded from this repository. Before building a release APK, follow the [official signing guide](https://docs.flutter.dev/deployment/android#signing-the-app) to generate your own, or temporarily switch the signing config in `android/app/build.gradle` to debug.

### 5. Run the test suite

```bash
flutter test
```

There are **54 tests** in total: `widget_test.dart` covers models / state / pages (25), while `sync_test.dart`
covers cloud sync — AWS Signature V4, the S3 and WebDAV providers, the sync engine, conflict strategies,
first-sync flows, incremental & idempotent sync, tombstone deletion, error mapping and rollback, manifest
corruption guards, and anomaly protection (29).

## Tech Stack

| Technology | Purpose | Version |
| ---------- | ------- | ------- |
| Flutter | Cross-platform UI framework (Android / Windows / Web) | >= 3.27 |
| Dart | Primary language | ^3.6.0 |
| provider | State management (ChangeNotifier + Consumer) | ^6.1.2 |
| shared_preferences | Local persistence (no backend, works offline) | ^2.3.3 |
| google_fonts | Pixel font (Press Start 2P, bundled locally for offline use) | ^6.2.1 |
| intl | Date & time formatting | ^0.19.0 |
| file_picker + archive | JSON backup import / export | ^8.1.6 / ^3.6.1 |
| path_provider | Platform file paths | ^2.1.4 |
| http | HTTP client for cloud sync (works on Android / Windows / Web) | ^1.2.2 |
| crypto | Hand-rolled AWS Signature V4 (HMAC-SHA256 / SHA256) | ^3.0.6 |
| xml | WebDAV `PROPFIND` multistatus parsing | ^6.5.0 |
| flutter_secure_storage | Secure storage for AccessKey Secret / WebDAV password | ^9.2.2 |
| Kotlin | Native Android home-screen widget (AppWidgetProvider) | — |
| flutter_test | Unit & widget tests | SDK built-in |

## Project Structure

```text
mc_pixel_todo/
├── lib/                                # Dart source
│   ├── main.dart                       # Entry point & root widget
│   ├── core/
│   │   ├── palette.dart                # Pixel color scheme & quadrant colors
│   │   ├── pixel_widgets.dart          # Pixel UI kit (buttons/cards/dialogs/pickers)
│   │   └── theme.dart                  # Light/dark themes & fonts
│   ├── data/
│   │   ├── repository.dart             # SharedPreferences persistence & JSON I/O
│   │   └── local_repository.dart       # Collection-based local read/write, snapshots, rollback
│   ├── models/
│   │   └── models.dart                 # Data models (tasks/folders/sessions) + serialization
│   ├── presentation/
│   │   ├── shell.dart                  # Bottom-nav scaffold (Todo/Quadrant/Stats/Profile)
│   │   ├── todo/
│   │   │   ├── todo_page.dart          # Main list: folder nav + nested task tree
│   │   │   ├── task_editor.dart        # Create/edit task (color-quadrant, check-in, habits)
│   │   │   └── task_detail_page.dart   # Task detail: subtasks, check-ins, focus history
│   │   ├── quadrant/
│   │   │   └── quadrant_page.dart      # Matrix view (cross-axis on wide, stacked on narrow)
│   │   ├── timer/
│   │   │   └── timer_dialog.dart       # Focus timer dialog
│   │   ├── stats/
│   │   │   ├── stats_page.dart         # Analytics dashboard
│   │   │   ├── pixel_charts.dart       # Pixel-style chart widgets
│   │   │   ├── word_cloud_page.dart    # Task-title word cloud
│   │   │   └── review_editor.dart      # Post-session review editor
│   │   ├── profile/                    # Profile: level / achievements / settings / backup / sync
│   │   │   ├── profile_page.dart       # Profile home (cloud sync entry & status)
│   │   │   ├── cloud_sync_page.dart    # Cloud sync config (provider/credentials/test/sync)
│   │   │   ├── import_export_page.dart # Data import & export
│   │   │   └── settings_page.dart      # App settings
│   │   ├── widgets/
│   │   │   ├── task_tile.dart          # Task card (shared by list & quadrant views)
│   │   │   └── active_timer_bar.dart   # Global floating timer bar
│   │   └── task_routes.dart            # Routing & dialog helpers
│   ├── services/                       # File I/O & web download adapters
│   ├── sync/                           # Cloud sync (decoupled from UI, independently testable)
│   │   ├── sync_manager.dart           # Orchestrator: config, lock, debounce, status broadcast
│   │   ├── sync_engine.dart            # Two-way incremental sync algorithm (vendor-agnostic)
│   │   ├── providers/
│   │   │   ├── cloud_provider.dart     # Cloud storage abstraction
│   │   │   ├── s3_provider.dart        # S3-compatible impl (hand-rolled AWS Sig V4)
│   │   │   └── webdav_provider.dart    # WebDAV impl (PROPFIND / MKCOL / PUT)
│   │   ├── conflict_resolver.dart      # Conflict comparison & resolution (latest / keep both)
│   │   ├── sync_manifest.dart          # Remote manifest structure & conditional writes
│   │   ├── sync_metadata.dart          # Local sync metadata (versions/hashes/tombstones/stats)
│   │   ├── sync_metadata_store.dart    # Metadata persistence
│   │   ├── credential_provider.dart    # Credential sources (static AK / STS temporary)
│   │   ├── secret_store.dart           # Secure storage (with in-memory fallback)
│   │   ├── encryption_service.dart     # Encryption seam (currently NoOp; AES-GCM reserved)
│   │   ├── sync_config.dart            # Sync config models & remote layout
│   │   ├── sync_result.dart            # Sync result & statistics
│   │   ├── sync_status.dart            # Sync status enum
│   │   ├── sync_exception.dart         # Unified exceptions & error mapping
│   │   └── sync_util.dart              # Sync-field helpers (hashing/tombstones/time parsing)
│   └── state/
│       └── app_state.dart              # Global state: tasks / timer / check-ins / XP
├── android/
│   └── app/src/main/kotlin/.../
│       ├── MainActivity.kt             # Android entry point
│       └── QuadrantWidgetProvider.kt   # Home-screen widget (reads local data)
├── test/
│   ├── widget_test.dart                # 25 regression tests (models/state/pages)
│   ├── sync_test.dart                  # 29 cloud sync tests (signing/providers/engine/conflicts)
│   └── screenshot_test.dart            # README screenshot generator (golden captures)
├── web/                                # Web platform assets (manifest / icons)
├── windows/                            # Windows platform project
├── google_fonts/                       # Bundled pixel font (works offline)
├── asset/                              # App icon & static resources
└── pubspec.yaml                        # Dependencies & version (currently 1.5.1+9)
```

## Screenshots

| Todo list | Quadrant matrix |
| --------- | --------------- |
| ![Todo list](docs/screenshots/todo.png) | ![Quadrant](docs/screenshots/quadrant.png) |

| Focus timer | Analytics |
| ----------- | --------- |
| ![Focus timer](docs/screenshots/timer.png) | ![Analytics](docs/screenshots/stats.png) |

## License

Released under the [MIT License](https://opensource.org/licenses/MIT).

![License](https://img.shields.io/badge/License-MIT-green.svg)

> The pixel-art aesthetic is a homage to Minecraft. This project is a fan work and is not affiliated with Mojang or Microsoft.

## Contributing

Issues and pull requests are both welcome!

### Filing an Issue

- **Bug reports** — label it `bug` and include:
  - Step-by-step reproduction instructions
  - What you expected vs. what actually happened
  - Platform and app version (Android / Windows / Web)
  - Full error logs, if any
- **Feature requests** — label it `feature` and describe the *use case* you want supported, not just a proposed implementation

### Submitting a Pull Request

1. Fork the repository
2. Branch off the latest `main`: `git checkout -b feature/your-feature`
3. Make your changes and make sure both `flutter analyze` and `flutter test` pass
4. Open a PR describing what changed and why, linking any related issue (e.g. `Closes #12`)
5. Respond to review feedback, then merge

> Commit messages should follow the `type: summary` convention, e.g. `fix: timer no longer freezes when screen locks` or `feat: add habit progress bar`.
