# MC Pixel Todo · Minecraft-Style Task Manager

[🇨🇳 中文](README.md)

![License](https://img.shields.io/badge/License-MIT-green.svg)
![Stars](https://img.shields.io/github/stars/10086ggqq/mc_pixel_todo?style=social)
![Version](https://img.shields.io/badge/version-1.4.1-blue.svg)
![Flutter](https://img.shields.io/badge/Flutter-3.27%2B-02569B?logo=flutter)

A **quadrant-based to-do list and focus timer** wrapped in a nostalgic Minecraft pixel-art skin. Instead of sorting tasks into abstract priority buckets, you drop them into one of four color-coded quadrants — the color *is* the priority. Completing tasks earns XP, levels you up, and unlocks achievements, turning your daily grind into a block-by-block adventure. Runs on Android, Windows, and the Web. Fully offline, no account, no tracking.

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

## Tech Stack

| Technology | Purpose | Version |
| ---------- | ------- | ------- |
| Flutter | Cross-platform UI framework (Android / Windows / Web) | >= 3.27 |
| Dart | Primary language | ^3.6.0 |
| provider | State management (ChangeNotifier + Consumer) | ^6.1.2 |
| shared_preferences | Local persistence (fully offline, no backend) | ^2.3.3 |
| google_fonts | Pixel font (Press Start 2P, bundled locally for offline use) | ^6.2.1 |
| intl | Date & time formatting | ^0.19.0 |
| file_picker + archive | JSON backup import / export | ^8.1.6 / ^3.6.1 |
| path_provider | Platform file paths | ^2.1.4 |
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
│   │   └── repository.dart             # SharedPreferences persistence & JSON I/O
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
│   │   ├── profile/                    # Profile: level / achievements / settings / backup
│   │   ├── widgets/
│   │   │   ├── task_tile.dart          # Task card (shared by list & quadrant views)
│   │   │   └── active_timer_bar.dart   # Global floating timer bar
│   │   └── task_routes.dart            # Routing & dialog helpers
│   ├── services/                       # File I/O & web download adapters
│   └── state/
│       └── app_state.dart              # Global state: tasks / timer / check-ins / XP
├── android/
│   └── app/src/main/kotlin/.../
│       ├── MainActivity.kt             # Android entry point
│       └── QuadrantWidgetProvider.kt   # Home-screen widget (reads local data)
├── test/
│   ├── widget_test.dart                # 25 regression tests (models/state/pages)
│   └── screenshot_test.dart            # README screenshot generator (golden captures)
├── web/                                # Web platform assets (manifest / icons)
├── windows/                            # Windows platform project
├── google_fonts/                       # Bundled pixel font (works offline)
├── asset/                              # App icon & static resources
└── pubspec.yaml                        # Dependencies & version (currently 1.4.1+7)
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
