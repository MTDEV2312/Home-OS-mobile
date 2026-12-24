# HomeOS Mobile — Project Context & Stack

## Context
Flutter mobile port of HomeOS (web application), sharing its existing Supabase backend:
- **Auth**: Email/password, email verification, password reset, and `user_metadata` profile.
- **Database**: PostgreSQL with PostgREST, RPCs (`join_household_by_invite_code`, `get_household_members_details`), and Row-Level Security (RLS) scoped by `household_id`.
- **Storage**: `avatars` and `household-documents` buckets protected by `storage.objects` RLS policies.
- **Realtime**: `postgres_changes` subscriptions.
- **Closed-App Notifications**: Combines scheduled OS local reminders for overdue tasks and due maintenance with remote push notifications via Firebase Cloud Messaging (FCM Spark free tier, HTTP v1 API) dispatched by Supabase Database Webhooks and Edge Functions for shared household updates.
- **Scope**: All authenticated operational modules (Auth/Profile, Households/Members, Dashboard/Notifications, Tasks, Shopping Lists, Expenses/Budgets, Inventory, Maintenance, Documents, Reports, Settings). Excludes the public landing page and direct Resend support email sending.

## Stack
- **UI & Theme**: Flutter Material 3 via `package:material_ui/material_ui.dart` (never import deprecated `package:flutter/material.dart` on Flutter 3.47+), `google_fonts` (`Manrope`, `DM Mono`)
- **Backend**: `supabase_flutter` (pass `publishableKey` in `Supabase.initialize`, not deprecated `anonKey`)
- **Offline Cache & Sync**: `drift` (SQLite), `connectivity_plus`
- **State & Routing**: `flutter_riverpod`, `go_router`
- **Feature Packages**: `fl_chart` (reports), `qr_flutter` & `mobile_scanner` (household invites), `file_picker` (documents & avatars), `printing` & `pdf` (report export), `flutter_local_notifications` (OS local & scheduled reminders), Firebase Cloud Messaging (FCM Spark free tier via HTTP v1 API for closed-app remote push)
- **Branding (Icons & Splash)**: Official HomeOS vector logo (`Logo.tsx` / `logo.svg`) styled with HomeOS tokens (`#F5F4EF` / `#181817` light, `#151613` / `#F1F0E9` dark) for Android (adaptive + legacy launcher icons and Android 12+ splash) and iOS.
- **Android Build & Release CI**: `compileSdk = 37` (`platforms;android-37.0`), core library desugaring (`desugar_jdk_libs:2.1.4`), conditional `android/key.properties` signing with debug fallback, production `AndroidManifest.xml` (`INTERNET`, `ACCESS_NETWORK_STATE`, `CAMERA`, `POST_NOTIFICATIONS`, `allowBackup="false"`, `io.homeos.mobile://reset-password`), and `.github/workflows/release-apk.yml` (`Production` environment + `tool/release_version.dart`). Automatic releases on `main` only trigger when app or build-relevant files change (ignoring unrelated repository/docs files), while manual `workflow_dispatch` remains available.
- **Form Date Input**: Date fields across operational forms (Tasks, Expenses, Inventory, Maintenance) use calendar date pickers instead of manual text input to prevent invalid date formats.
- **Android In-App Updates**: Checks public GitHub Releases (`MTDEV2312/Home-OS-mobile`, published with APK + `.sha256` by `.github/workflows/release-apk.yml`), shows a dismissible in-app update alert on startup, and lets Android users manually check for updates from Settings with a confirmation prompt before running the download, verification, and system installer flow (declining leaves the app unchanged; requires consistent release keystore signing across versions).
- **Closed-App Notifications**: Scheduled OS local reminders for overdue tasks and due maintenance (working offline), plus remote push via FCM HTTP v1 triggered by Supabase Database Webhooks -> Edge Functions for cross-member household changes (tasks, shopping, expenses/budget thresholds, maintenance), respecting Settings category toggles and stopping on sign-out or household leave.

## Architectural Constraints (Expensive Decisions)
- **Multi-tenant**: Multiple households per user, isolated by `household_id` and enforced via Supabase RLS.
- **Roles & Permissions**: `OWNER`, `ADMIN`, `MEMBER` per household.
- **Offline-first & Sync**: Local SQLite cache for reading and editing without internet, synchronizing pending changes upon reconnection.
- **Locale & Currency**: Spanish only and single currency (matching the web app).

## Environment Variables & Security
- `env.example.json` is the committed template; copy it to gitignored `env.json` for local values and pass `--dart-define-from-file=env.json` when running or building.
- `lib/core/config/env_config.dart` reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` as compile-time constants with `const String.fromEnvironment(...)`.
- Compile-time defines (`--dart-define` / `--dart-define-from-file`) embed values into the compiled binary. This is acceptable only for public Supabase client keys, because security is enforced by Auth + Postgres RLS.
- Never include server secrets (`service_role`, `RESEND_API_KEY`, Firebase service account credentials, etc.) in the Flutter app; FCM HTTP v1 signing credentials live strictly in Supabase Edge Function secrets.
- Signing credentials (`android/key.properties`, `*.jks`, `*.keystore`) are gitignored and must never be committed; CI injects `SUPABASE_*` and optional `ANDROID_KEYSTORE_*` / `ANDROID_KEY_*` secrets from the `Production` GitHub environment.

## Design Tokens (Web Parity)
- **Theme Modes**: Light, Dark, System.
- **Typography**: `Manrope` (UI), `DM Mono` (amounts, metrics, codes).
- **Light Palette**:
  - Background: `#F5F4EF` | Surface: `#FFFFFF` | Surface Dim: `#EEF0EA` | Surface Container: `#ECEADB` | Surface Container High: `#E5DCC8`
  - Ink (On-Surface): `#181817` | Muted: `#77766E` | Line (Outline Variant): `#D9D8D0`
  - Primary (Olive): `#9D9652` | Primary Soft: `#ECEADB` | Sage: `#C7CDBE` | Softblue: `#BBD9DC` | Sand: `#E5DCC8` | Error (Terracotta): `#C97963`
- **Dark Palette**:
  - Background: `#151613` | Surface: `#1D1E1A` | Surface-2: `#252620` | Olive Soft: `#2A2B1F`
  - Ink (On-Surface): `#F1F0E9` | Muted: `#A8A79F` | Line (Outline Variant): `#34352F`
  - Primary (Olive): `#B1A75D` | Sage: `#8B9682` | Softblue: `#76999E` | Sand: `#CFC5A9` | Error (Terracotta): `#B86E5A`
