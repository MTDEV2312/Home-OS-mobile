# HomeOS Mobile

Flutter mobile client for **HomeOS**, sharing the existing Supabase backend (Auth, Postgres with RLS, Storage, and Realtime) with offline-first SQLite caching and automated Android APK releases.

## Quick Start

### Prerequisites

- **Flutter**: `3.50.1` (`stable` channel, Dart `^3.14.0`)
- **Java**: JDK `21`
- **Android SDK**: `platform-tools` and `platforms;android-37.0` (`compileSdk = 37`)

### Local Run & Verification

1. Copy `env.example.json` to `env.json` (gitignored) and set your public Supabase client keys:
   ```json
   {
     "SUPABASE_URL": "https://<your-project>.supabase.co",
     "SUPABASE_PUBLISHABLE_KEY": "<your-publishable-key>"
   }
   ```
2. Install packages and run the app:
   ```sh
   flutter pub get
   flutter run --dart-define-from-file=env.json
   ```
3. Run static analysis and tests:
   ```sh
   flutter analyze
   flutter test
   ```
4. Build a debug APK locally:
   ```sh
   flutter build apk --debug --dart-define-from-file=env.json
   ```

> **Security:** Only public Supabase client keys belong in `env.json` (`--dart-define-from-file`). Never place server secrets (`service_role`, `RESEND_API_KEY`, etc.) in the app binary or git.

---

## Modules & Capabilities

| Module | Route / Area | Summary |
| --- | --- | --- |
| Auth & Profile | `/login`, `/signup`, `/forgot-password`, `/reset-password` | Email/password sign-in, signup verification with resend, password recovery via deep link `io.homeos.mobile://reset-password`. |
| Households | `/household-setup`, `/residence` | Multi-household switching, creation, join by invite code or QR scan (`mobile_scanner`), rename, regenerate code, leave, and delete. |
| Members | `/members` | Member directory with roles (`OWNER`, `ADMIN`, `MEMBER`), invite QR/code sharing, and profile avatars. |
| Dashboard | `/` | Active household summary, pending tasks (tap opens detail sheet), unread notifications badge, and quick navigation shell. |
| Tasks | `/tasks` | Full CRUD, filters, assignee with avatar, recurrence, reactive task detail sheet, and offline FIFO sync. |
| Shopping Lists | `/shopping` | Multiple lists, items with quantity/unit/category, progress tracking, archive/restore, and offline FIFO sync. |
| Expenses & Budgets | `/expenses` | Expense CRUD, categories, monthly budgets, 6-month history charts (`fl_chart`), PDF export (`pdf`/`printing`), and offline FIFO sync. |
| Inventory | `/inventory` | Stock tracking, category filters, status alerts, send-to-shopping integration, and offline FIFO sync. |
| Maintenance | `/maintenance` | Household assets, service logs with quick next-service shortcuts, reactive history sheet, and parent-child offline sync. |
| Documents | `/documents` | Browse/filter household files, inline image preview, metadata detail, upload/download via `file_picker`, and offline FIFO sync. |
| Reports | `/reports` | Cross-module KPIs, spend vs. budget and task charts (`fl_chart`), top shopping items, period filters (`3m`/`6m`/`1a`), and CSV export. |
| Notifications | In-app + OS | Derived overdue task, budget, and maintenance alerts merged with persisted read/dismissed state plus OS heads-up/status-bar banners (`flutter_local_notifications`, no Firebase/FCM). |
| Realtime | Background coordinator | Single-channel-per-household Supabase `postgres_changes` listener with burst debouncing, offline pause/resume, and OS banners respecting Settings toggles. |
| Settings | `/settings` | Theme switcher (Light / Dark / System), per-user notification category toggles, display name, password change, and avatar upload/delete. |

---

## Architecture & Tech Stack

| Layer | Technology |
| --- | --- |
| UI & Theme | Flutter Material 3 via `package:material_ui/material_ui.dart` (do not import `package:flutter/material.dart`), `google_fonts` (`Manrope`, `DM Mono`) |
| State & Routing | `flutter_riverpod`, `go_router` (`ShellRoute` with persistent 5-tab bottom navigation bar + grouped `Más` sheet) |
| Backend | `supabase_flutter` (`publishableKey`), Postgres RLS, RPCs (`join_household_by_invite_code`, `get_household_members_details`), Storage (`avatars`, `household-documents`), Realtime |
| Offline & Sync | `drift` (SQLite), `connectivity_plus`, FIFO pending-operations queue synchronized on reconnect |
| Notifications | `flutter_local_notifications` (Supabase-only local notifications; no Firebase/FCM background push) |
| Features | `fl_chart`, `qr_flutter`, `mobile_scanner`, `file_picker`, `pdf`, `printing`, `shared_preferences` |

### Multi-Tenant & Data Rules

- Users can belong to multiple households; all data is isolated by `household_id` and enforced by Supabase Row-Level Security (RLS).
- Household roles: `OWNER`, `ADMIN`, `MEMBER`.
- UI locale is neutral Spanish with a single currency matching the web application.

### Repository Layout

```text
.github/workflows/release-apk.yml   # Automated versioning, checks, APK build, and GitHub Release
android/                            # Android config (compileSdk 37, desugaring, manifest, icons, splash)
assets/branding/homeos_logo.svg     # Reference source for official vector logo (not bundled in APK)
ios/                                # iOS Runner assets (AppIcon, light/dark LaunchImage & LaunchBackground)
lib/
  core/                             # Config, Drift database, theme tokens, shared widgets (navigation, avatar)
  features/                         # Vertical feature modules (auth, households, tasks, expenses, etc.)
  main.dart                         # App bootstrap, Riverpod overrides, GoRouter, notification tap routing
test/                               # Unit, widget, flow, and tooling contract tests
tool/                               # Deterministic SemVer & build-number release CLI
```

---

## Design Tokens & Branding

- **Theme modes:** Light, Dark, and System.
- **Typography:** `Manrope` (UI), `DM Mono` (amounts, metrics, codes).
- **Light palette:** Background `#F5F4EF`, Surface `#FFFFFF`, Ink `#181817`, Primary (Olive) `#9D9652`, Error (Terracotta) `#C97963`.
- **Dark palette:** Background `#151613`, Surface `#1D1E1A`, Ink `#F1F0E9`, Primary (Olive) `#B1A75D`, Error (Terracotta) `#B86E5A`.
- **Icons & Splash:** Built from `assets/branding/homeos_logo.svg` using the official HomeOS light/dark palette:
  - Android: adaptive + monochrome (`mipmap-anydpi-v26/ic_launcher.xml`), legacy mipmaps (`48`–`192` px), and Light/Dark splash (`values-v31` / `values-night-v31` + pre-12 `launch_background.xml`).
  - iOS: opaque `AppIcon.appiconset` PNGs and luminosity-aware `LaunchImage.imageset` + `LaunchBackground.colorset`.

---

## Android Build, Permissions & Signing

- **`compileSdk = 37`** (required by `flutter_local_notifications` and `androidx.core:core(-ktx):1.19.0`) with core library desugaring (`com.android.tools:desugar_jdk_libs:2.1.4`).
- **Production `android/app/src/main/AndroidManifest.xml`:**
  - Permissions: `INTERNET`, `ACCESS_NETWORK_STATE`, `CAMERA`, `POST_NOTIFICATIONS`.
  - Optional feature: `android.hardware.camera` (`android:required="false"`).
  - App attributes: `android:label="HomeOS"`, `android:allowBackup="false"`.
  - Deep link: `io.homeos.mobile://reset-password`.
  - No legacy `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` permissions (Storage Access Framework is used).
- **Conditional keystore signing:** `android/app/build.gradle.kts` loads `android/key.properties` when present and falls back to `debug` signing otherwise. `android/key.properties`, `*.jks`, `*.keystore`, `android/build/`, and `android/.kotlin/` are gitignored.

---

## Automated Releases (GitHub Actions)

The **Release APK** workflow (`.github/workflows/release-apk.yml`) runs in the **`Production`** environment and automates semantic versioning, build number increments, static analysis, tests, Android APK compilation, and GitHub Release publication.

### Triggers

- **Push to `main`**: Triggers only when changes touch app or build-relevant files (`lib/`, `android/`, `assets/`, `pubspec.yaml`, `pubspec.lock`), ignoring unrelated docs, tooling, or test changes. In `auto` mode, commit inspection since the last tag is scoped to those same paths (`feat!` / `BREAKING CHANGE:` -> `major`, `feat:` -> `minor`, `fix:` / other -> `patch`). Commits starting with `chore(release):` or containing `[skip ci]` are skipped to prevent infinite CI loops.
- **Manual run (`workflow_dispatch`)**: Go to **Actions -> Release APK -> Run workflow** and pick `auto`, `patch`, `minor`, or `major`.

### Required Secrets (`Production` Environment)

Configure these under **Settings -> Environments -> Production** (or **Settings -> Secrets and variables -> Actions** if using repository-level secrets):

| Secret | Required | Description |
| --- | --- | --- |
| `SUPABASE_URL` | Yes | Public Supabase project URL passed via `--dart-define`. |
| `SUPABASE_PUBLISHABLE_KEY` | Yes | Public Supabase publishable key passed via `--dart-define`. |

### Optional Android Release Signing Secrets

When all four secrets below are set, the workflow decodes the keystore to `$RUNNER_TEMP/upload-keystore.jks`, writes `android/key.properties`, signs the release APK, and deletes both files in an `if: always()` cleanup step. If any is missing, Gradle falls back to `debug` signing.

| Secret | Required | Description |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Optional | Base64-encoded `.jks` / `.keystore` file. |
| `ANDROID_KEYSTORE_PASSWORD` | Optional | Store password for the keystore. |
| `ANDROID_KEY_ALIAS` | Optional | Alias of the release/upload key. |
| `ANDROID_KEY_PASSWORD` | Optional | Password for the release key alias. |

### Version Utility Dry-Run

Preview the next computed version and build number without modifying `pubspec.yaml`:

```sh
dart run tool/release_version.dart --mode patch
```

### Release Artifacts

Each GitHub Release publishes:
- `home-os-mobile-v<version>.apk`
- `home-os-mobile-v<version>.apk.sha256`
- Auto-generated release notes from repository history

---

## Development Conventions

- Import `package:material_ui/material_ui.dart` everywhere; never import `package:flutter/material.dart`.
- Keep app UI strings in neutral Spanish; keep code, identifiers, comments, commits, and documentation in English.
- Use Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, etc.) so automated release bumps stay accurate.
- Never commit `env.json`, `android/key.properties`, `*.jks`, `*.keystore`, or real personal data in tests.
