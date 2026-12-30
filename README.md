# WeBuddhist App

A Flutter app (package `flutter_pecha`) for learning, practising and sharing
Buddhist teachings: a text reader, practice plans, chants, mala and timer
tools, a Tibetan calendar, and community groups with chat and events.

Targets: Android and iOS (shipped), web (two public preview sites), macOS
(runs locally). Bundle / application IDs: `org.pecha.app` (prod),
`org.pecha.app.staging`, `org.pecha.app.dev`.

## 🛠 Features

Bottom navigation: **Home · Practice · Connect · Me**, plus **Learn** after
Home when `LEARN_TAB_ENABLED=true` (off in every CI build for now). Each module
lives in `lib/features/<name>/` and most have a `doc/README.md`
(index: [`lib/features/doc/README.md`](lib/features/doc/README.md)).

| Area | Feature modules |
| --- | --- |
| Home & shell | `home` (dashboard, verse of the day, streak, main navigation shell), `calendar` (Tibetan lunar calendar, moon phases) |
| Reading | `reader` (segmented reader, dual-version layout, search, commentary), `texts` (reader-facing text contracts), `library` (WeBuddhist Library API client: texts, TOC, editions, alignments, chant list), `recitation` (catalogue + "My Recitations"), `poems` (story-style poems viewer) |
| Practice | `practice` (Practice tab, daily routine), `plans` (enrol + track practice plans), `mala` (prayer-bead counter, personal + group accumulation), `timer` (meditation timers, lock-screen Live Activity) |
| Community | `connect` (Connect tab: feed, events, group discovery), `group_profile` (group pages, events, members, collective accumulators, recitation collections), `group_chat` (group + direct chat over WebSocket, reactions, prayer intentions, moderation), `space_create` (create and edit a space), `space_practices` (a space's practices, for its admins), `learn` (short videos and image carousels from spaces) |
| Account & settings | `auth` (sign-in, guest accounts, profile), `onboarding`, `more` (Me tab + settings), `feedback` (help / contact form, forwarded by the backend) |
| Notifications | `notifications` (local scheduled reminders), `push_notifications` (Firebase Cloud Messaging) |
| Placeholder | `explore` (not in navigation) |

Cross-cutting: light/dark themes, 13 UI languages (`en`, `bo`, `zh`,
`zh-Hans`, `hi`, `mr`, `mn`, `ne`, `th`, `my`, `vi`, `si`, `it`) with
over-the-air text via Tolgee, PostHog + Microsoft Clarity analytics, Firebase
Crashlytics, Airbridge attribution and deep links, and a forced-update prompt
(`upgrader`).

## 📦 Getting Started

### Requirements
- Flutter **3.41.9** (stable). Everyone uses this one version, the one CI
  builds with. `flutter pub get` fails on an older Flutter (`pubspec.yaml`),
  and CI fails when `pubspec.lock` was made with a newer one
  (`--enforce-lockfile`). With [FVM](https://fvm.app), run
  `fvm use` to get it from `.fvmrc`.
  To move to a new version, change it in one PR in every place it is set:
  `pubspec.yaml`, `.fvmrc`, `.github/workflows/*.yml` and
  this line, then run `flutter pub get` on the new version and commit
  `pubspec.lock`.
- Xcode (iOS/macOS) and Android Studio / JDK 17 (Android)

### 1. Clone the repository
```sh
git clone https://github.com/WeBuddhist/WeBuddhist-app.git
cd WeBuddhist-app
```

### 2. Install dependencies
```sh
flutter config --enable-swift-package-manager
flutter pub get
```
The iOS project uses Flutter's Swift Package Manager integration: plugins come
in through `FlutterGeneratedPluginSwiftPackage`, and the committed
`ios/Podfile.lock` only lists the pods SwiftPM cannot provide. CI enables the
same flag. Building with it off re-adds every Firebase pod and rewrites
`Podfile.lock`, so do not commit a lock produced that way.

### 3. Environment setup
Each entry file loads its own dotenv file (`lib/main_<server>.dart` →
`.env.<server>`). All three files are declared as assets in `pubspec.yaml`,
so **all three must exist** before any build, even if you only use one server:
```sh
cp .env.example .env.dev
cp .env.example .env.staging
cp .env.example .env.prod
```
Edit each file with the values for that server. Keys read by the app
(see `lib/env.dart`):

| Variable | Required | Description |
|----------|----------|-------------|
| `BASE_API_URL` | yes | WeBuddhist backend base URL |
| `ENVIRONMENT` | yes | `development` / `staging` / `production` |
| `LIBRARY_API_URL` | no | Library (texts) API; defaults to `https://library.webuddhist.com` |
| `LIBRARY_API_KEY` | yes for texts | Sent to the Library API as `X-API-Key` |
| `LIBRARY_CHANTS_TAG_ID` | yes for chants | Library tag that marks chants |
| `LOCATIONIQ_TOKEN` | no | Event venue search; empty hides the search box |
| `STT_API_URL` | no | Speech-to-text host for voice prayer requests; empty hides the mic |
| `LEARN_TAB_ENABLED` | no | `true` shows the Learn tab |
| `REELS_API_BASE_URL` | no | Another server for the Learn tab, such as the local mock in `tool/reels_mock` |

> The `.env.*` files are bundled into the app as assets and can be extracted
> from any build. Put **only client-safe values** in them — never server
> secrets such as webhook URLs or write API keys.

Native secrets (Airbridge SDK token etc.) live outside dotenv — copy
`ios/Flutter/Secrets.xcconfig.example` and `android/local.properties.example`;
see [Airbridge setup](docs/implementation/AIRBRIDGE_SETUP.md).

#### Analytics (optional)

Analytics keys are optional; when absent the SDK stays off. Each flavor should
use its own PostHog project token:

| Variable | Description |
|----------|-------------|
| `POSTHOG_API_KEY` | PostHog project API key for this flavor |
| `POSTHOG_HOST` | PostHog ingest host (default `https://us.i.posthog.com`) |
| `POSTHOG_ENABLED` | Set to `false` to disable analytics locally |

Screen views (`$screen`) come from the route observers on both the root and
the tab-shell navigator, so every named route is tracked. Product events are
declared once in `lib/core/analytics/analytics_events.dart` and follow the
team tracking plan (forum post "Current state of analytics in the WeBuddhist
app", section 5): `object_verb` names, snake_case properties, never text a
user typed. Each feature fires them through a small analytics class
(`PlanAnalytics`, `ReaderAnalytics`, `MalaAnalytics`, ...) in its
`presentation/utils` folder, so screens never spell out event names or
property keys themselves. Every share sheet reports one `content_shared`
event with a `surface` and the user's content `language`, only after the
sheet was actually used.

Microsoft Clarity adds session recordings and per-screen heatmaps on top of
PostHog. One Clarity project can serve every flavor: each session is tagged
with `environment` and `app_flavor`, so dev traffic can be filtered out on the
dashboard. Screens are named after the go_router route name (`reader`,
`home-settings`, …), imperatively pushed screens after their `RouteSettings`
name, and the four bottom tabs as `tab-home` / `tab-practice` / `tab-connect` /
`tab-me`.

| Variable | Description |
|----------|-------------|
| `CLARITY_PROJECT_ID` | Clarity project ID (Clarity dashboard → Settings → Overview). Empty disables Clarity |
| `CLARITY_ENABLED` | Set to `false` to disable Clarity locally |

### 4. Run the app

There is one app, `org.pecha.app`, so the flavor is always `prod`. The entry
file picks the server:

```sh
flutter run --flavor prod -t lib/main_dev.dart      # dev server
flutter run --flavor prod -t lib/main_staging.dart  # testing server
flutter run --flavor prod -t lib/main_prod.dart     # prod server

# macOS
flutter run -d macos --flavor dev -t lib/main_dev.dart
```

Release builds:
```sh
flutter build apk       --flavor prod -t lib/main_prod.dart
flutter build appbundle --flavor prod -t lib/main_prod.dart
flutter build ipa       --flavor prod -t lib/main_prod.dart
```

### Checks
```sh
dart run tool/generate_tolgee_bridge.dart --check
dart run tool/tolgee_sync.dart doctor
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```
CI also runs the brand tests; [AGENTS.md](AGENTS.md) has the full list.

### Integration tests (iOS Simulator, before a release)
```sh
ci/scripts/e2e.sh             # all the integration tests, on the test server
ci/scripts/e2e.sh --env dev   # the same, on the dev server (never production)
```
Not part of CI: the guest crawl alone takes 10–20 minutes. Details in [TESTING.md](TESTING.md).

### 5. Adding localizations

The app uses Flutter's built-in internationalization (l10n) with ARB files for translations.

**Localization files location:**
`lib/core/l10n/`

**To add a new translation string:**

1. Add the key to the ARB files (`app_en.arb` is the template; there is one
   `app_<language>.arb` for each other language):

```json
// app_en.arb
"my_new_key": "My English text",

// app_bo.arb
"my_new_key": "My Tibetan text",

// app_zh.arb
"my_new_key": "My Chinese text",
```

2. Generate localization files:
```sh
flutter gen-l10n
dart run tool/generate_tolgee_bridge.dart
```

The second command regenerates the Tolgee bridge so the new key can also be
updated over the air. CI fails if it is skipped — see
[Over-the-air translations](#-over-the-air-translations-tolgee).

3. Use in your widget:
```dart
import 'package:flutter_pecha/core/extensions/context_ext.dart';

// Access translation via context.l10n
Text(context.l10n.my_new_key)
```

**For translations with parameters:**

```json
// app_en.arb
"greeting": "Hello {name}",
"@greeting": {
  "placeholders": {
    "name": {"type": "String"}
  }
}
```

Usage:
```dart
Text(context.l10n.greeting('John'))
```

## 🌍 Over-the-air translations (Tolgee)

Translation text can be corrected in [Tolgee](https://tolgee.io) and picked up
by installed apps without shipping a new release. Nothing changes at call
sites: `context.l10n.my_key` keeps working exactly as before.

### How it works

`tool/generate_tolgee_bridge.dart` reads the gen-l10n output and emits
`TolgeeAppLocalizations`, a subclass of `AppLocalizations` that overrides every
key. Each override asks Tolgee first and falls back to the bundled ARB value.
It is registered in `main.dart` in place of `AppLocalizations.delegate`.

The ARB files stay the source of truth in git and are the offline fallback;
Tolgee is an override layer on top of them.

```
context.l10n.my_key
  -> TolgeeAppLocalizations.my_key      (generated override)
     -> Tolgee CDN value                (if loaded and for the right language)
     -> bundled ARB value               (otherwise)
```

Because the bundled ARB is always the fallback, the app behaves exactly as it
did before Tolgee whenever the CDN is unreachable, still fetching, or missing
a key.

The payload is fetched and parsed by the app rather than by the Tolgee SDK,
which cannot serve a multi-part language tag such as `bo-IN`. See
[docs/tolgee.md](docs/tolgee.md#why-the-sdk-is-not-used).

### Configuration

None. The Content Delivery URL is public and the same for every flavor, so it
lives in code as `TolgeeCdn.baseUrl`
([`tolgee_cdn.dart`](lib/core/l10n/tolgee/tolgee_cdn.dart)) and Tolgee is on in
every build. There are no `.env` lines or GitHub secrets for it.

To fix a bad translation, correct it in Tolgee and publish — see
[docs/tolgee.md](docs/tolgee.md#a-bad-translation-shipped).

> **Never put a Tolgee key in `.env`.** The files are bundled as assets and can
> be extracted from a release build. The app needs no key at all; the sync key
> below stays in your shell or GitHub secrets.

### Tolgee project requirements

- Most languages use the same code in the app and in Tolgee. Four differ:
  `bo` is `bo-IN`, `zh` is `zh-Hant-TW`, `zh_Hans` is `zh-Hans-CN` and `vi` is
  `vi-VN`. `TolgeeLocaleMap` maps them, and the CDN files must have the Tolgee
  names: the app never asks for `bo.json` or `zh.json`.
- Enable ICU placeholder support so plural strings are served as ICU source.
- Content Delivery must export **flat** JSON (nesting and arrays disabled),
  one file per language at `<TolgeeCdn.baseUrl>/<tag>.json`. The SDK's CDN parser
  expects `{"key": "value"}` and cannot read nested objects.

### When updates apply

Translations are fetched on app start, on language change, and when the app
returns to the foreground (at most every 5 minutes). An edit published in
Tolgee reaches users within minutes of their next launch or return to the app;
there is no live push. A cold start with no network shows the bundled ARB text
until a later return to the app fetches again.

### ARB sync (manual and CI)

Bundled ARB files stay the offline fallback; the Tolgee CDN is the OTA
override. Sync uses a write key that must never live in `.env.*`:

| Key | Where | Role |
| --- | --- | --- |
| `TOLGEE_SYNC_API_KEY` | shell env or GitHub Actions secret only | Local / CI ARB ↔ Tolgee sync (write) |

You can sync manually with `dart run tool/tolgee_sync.dart ...`, or let the
**Tolgee Sync** workflow do it on a schedule / via **Run workflow**. Keep both.
CI opens a reviewable PR — it does not merge to `develop` by itself.

Full command order, write-key creation (Tolgee → Project API Keys → + API Key),
rotate-after-exposure guidance, and CI auto-update risks are in
[Tolgee integration and sync](docs/tolgee.md).

## ⚙️ Project Structure

Feature modules follow **Clean Architecture** (presentation → domain → data),
with Riverpod for state and dependency injection.

```
lib/
├── main.dart                 # Shared bootstrap (Firebase, analytics, ProviderScope, router)
├── main_dev.dart             # Entry files: load .env.<server>, then call main.dart
├── main_staging.dart
├── main_prod.dart
├── env.dart                  # Typed access to dotenv keys
├── firebase_options.dart
├── core/                     # Shared infrastructure
│   ├── analytics/            # PostHog/Clarity service + event catalogue
│   ├── brand/                # The app's name, look, languages and feature switches
│   ├── cache/                # Hive-backed cache
│   ├── config/               # API config, feature flags, locale, router (go_router)
│   ├── deep_linking/         # Deep-link / Airbridge routing
│   ├── di/                   # Core Riverpod providers
│   ├── error/                # Failures / exceptions
│   ├── l10n/                 # ARB files, generated localizations, Tolgee bridge
│   ├── network/              # DioClient + interceptors, connectivity
│   ├── platform/             # Platform checks
│   ├── realtime/             # Live updates
│   ├── services/             # Audio, sharing, upgrade, background images
│   ├── storage/              # Preferences / secure storage
│   ├── theme/                # Themes and fonts (see theme/FONT_SYSTEM_GUIDE.md)
│   └── utils/, widgets/, extensions/, constants/, localization/
├── features/                 # One folder per feature (see Features above)
│   └── <feature>/
│       ├── data/             # DTOs, datasources, repository implementations
│       ├── domain/           # Entities, repository contracts, use cases
│       ├── presentation/     # Screens, widgets, providers
│       └── doc/README.md     # Feature documentation
└── shared/                   # Cross-feature data/domain/presentation helpers and widgets

packages/youtube_player_flutter/   # Vendored 9.1.3 with a playInBackground flag
brand/                              # One folder per app: brand.json, icon, images
functions/                          # Cloudflare function: library proxy for the web app
tool/                               # Tolgee bridge generator + sync CLI, brand tool, Tibetan font patcher, reels mock
ci/                                 # Version bump, .env generation, integration test runner, fastlane
```

### Networking

`lib/core/network/dio_client.dart` adds interceptors in this order:
`auth → timezone → cache → retry → error → logging`.

- **AuthInterceptor** attaches `Authorization: Bearer <access token>` for
  protected paths (`lib/core/config/protected_routes.dart`) and, when signed
  in, for optional-auth paths.
- **TimezoneInterceptor** sends the device time zone.
- **CacheInterceptor** serves/stores cacheable GET responses.
- **RetryInterceptor** queues 401s (and bearer-less 403s), forces one token
  refresh through `AuthService.forceRefreshAccessToken()`, replays the queue,
  and retries network errors with backoff.
- **ErrorInterceptor** maps `DioException`s to typed exceptions;
  **LoggingInterceptor** logs the final result.

The Library API uses a separate Dio (`libraryDioProvider` in
`lib/core/di/core_providers.dart`). It sends `LIBRARY_API_KEY` but no user
token, and shares the cache, error and logging interceptors.

### Authentication

People sign in with Google, Apple or phone through Firebase Authentication, or
with an email and password on the backend. Either way the session is the
backend's own access and refresh tokens, and `AuthService` is the single
refresh path. A first launch makes a guest account without asking and opens
onboarding. `auth0_flutter` is only there to remove the session older builds
left. The router (`lib/core/config/router/app_router.dart`) re-runs
`RouteGuard.redirect` whenever auth state changes.

Details: [`lib/features/auth/doc/README.md`](lib/features/auth/doc/README.md)
and [`lib/core/config/router/README.md`](lib/core/config/router/README.md).

## 🚚 CI/CD (GitHub Actions)

| Workflow | Trigger | What it does |
| --- | --- | --- |
| `ci.yml` | PR into `develop` / `main` | Tolgee bridge check, ARB doctor, `flutter analyze`, brand tests, and `flutter test` split over six jobs |
| `web-preview.yml` | PR into `develop` / `main`; called by `release-prod.yml` | On a PR, checks that the web app builds. On a release run, puts it on preview.webuddhist.com (**testing** server) and prod-preview.webuddhist.com (**prod** server) |
| `release-prod.yml` | push to `main` | Bumps the version (committed to `main`), builds `org.pecha.app` against the **testing** server, uploads to TestFlight + Play internal, and updates the two web preview sites |
| `release-prod.yml` | push a `vX.Y.Z` tag | Builds against the **prod** server, submits for App Store review (auto-release), Play production at 100%, GitHub Release. See [CONTRIBUTING.md](CONTRIBUTING.md) |
| `build-android.yml` / `build-ios.yml` | called by `release-prod.yml` | Signed `org.pecha.app` build for one server; `.env.<server>` written by `ci/scripts/create_env_files.sh` (URLs in the script, keys from secrets) |
| `tolgee-sync.yml` | weekly / manual | Syncs ARB ↔ Tolgee and opens a PR |
| `code-review.yml` | PRs, PR comments, pushes to `main` | Automated code review (Amchi) |

Versioning is automatic from commit messages / branch names — see
[CONTRIBUTING.md](CONTRIBUTING.md). `codemagic.yaml` is a legacy config and is
not the active pipeline.

## 📚 Further documentation

- [docs/README.md](docs/README.md) — documentation hub (architecture, implementation notes, Tolgee)
- [docs/SUMMARY.md](docs/SUMMARY.md) — index of every doc in the repo
- [TESTING.md](TESTING.md) — unit, widget and integration tests (the button crawler)
- [AGENTS.md](AGENTS.md) — rules for AI coding tools
- [brand/README.md](brand/README.md) — brands, for community apps built from this code
- [lib/features/doc/README.md](lib/features/doc/README.md) — feature doc index

## 🤝 Contributing
See [CONTRIBUTING.md](CONTRIBUTING.md). Pull requests target `develop`.
