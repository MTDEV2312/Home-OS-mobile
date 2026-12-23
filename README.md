# HomeOS Mobile

Flutter mobile client for HomeOS sharing the existing Supabase backend (Auth, Postgres with RLS, Storage, and Realtime) with offline-first SQLite caching.

## Local Setup

1. Copy `env.example.json` to `env.json` (gitignored) and fill in your public Supabase client keys:
   - `SUPABASE_URL`
   - `SUPABASE_PUBLISHABLE_KEY`
2. Run the app:
   ```sh
   flutter run --dart-define-from-file=env.json
   ```
3. Run quality checks:
   ```sh
   flutter analyze
   flutter test
   ```

> Never place server secrets (`service_role`, `RESEND_API_KEY`, etc.) in `env.json` or the mobile binary.

## Automated Releases (GitHub Actions)

The **Release APK** workflow (`.github/workflows/release-apk.yml`) automates semantic versioning, build number increments, static analysis, tests, Android APK compilation (API 37 with core library desugaring), and GitHub Release publication.

### Triggers

- **Push to `main`**: Automatically calculates the next bump from Conventional Commits since the last tag (`feat!` / `BREAKING CHANGE:` -> major, `feat:` -> minor, `fix:` / other -> patch). Release commits (`chore(release): ... [skip ci]`) are skipped to prevent CI loops.
- **Manual run (`workflow_dispatch`)**: Open **Actions -> Release APK -> Run workflow** and select `auto`, `patch`, `minor`, or `major`.

### Required Repository Secrets

Configure these under **Settings -> Environments -> Production** (or **Settings -> Secrets and variables -> Actions** if you prefer repository-level secrets):

| Secret | Required | Description |
| --- | --- | --- |
| `SUPABASE_URL` | Yes | Public Supabase project URL passed via `--dart-define`. |
| `SUPABASE_PUBLISHABLE_KEY` | Yes | Public Supabase publishable key passed via `--dart-define`. |

### Optional Android Release Signing Secrets

If all four secrets below are configured, the workflow decodes the keystore temporarily into the runner and signs the release APK. If any of them is omitted, Gradle falls back to the `debug` signing config so early releases still succeed.

| Secret | Required | Description |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Optional | Base64-encoded `.jks` / `.keystore` file. |
| `ANDROID_KEYSTORE_PASSWORD` | Optional | Store password for the keystore. |
| `ANDROID_KEY_ALIAS` | Optional | Alias of the upload/release key. |
| `ANDROID_KEY_PASSWORD` | Optional | Password for the release key alias. |

For local signed builds, place your properties in gitignored `android/key.properties` with `storeFile`, `storePassword`, `keyAlias`, and `keyPassword`.

### Local Version Utility Dry-Run

Preview the next version without modifying `pubspec.yaml`:

```sh
dart run tool/release_version.dart --mode patch
```

Each published GitHub Release attaches:
- `home-os-mobile-v<version>.apk`
- `home-os-mobile-v<version>.apk.sha256`
- Auto-generated release notes from repository history
