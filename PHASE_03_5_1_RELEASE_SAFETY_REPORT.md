# NOVA BANK — PHASE 03.5.1: Release Backend Safety & Startup Error Sanitization Report

## 1. Root Cause of Both Findings

1. **Release build silent Mock Mode fallback:**
   - In [backend_mode.dart](file:///d:/NOVA_BANK/lib/app/backend_mode.dart), `AppBackendConfig.fromEnvironment()` read `const String.fromEnvironment('NOVA_BANK_BACKEND', defaultValue: 'mock')` with no awareness of `kReleaseMode`.
   - As a result, any Release binary compiled without `--dart-define=NOVA_BANK_BACKEND=remote` (or with `NOVA_BANK_BACKEND=mock`) would silently boot into local Hive-backed `BackendMode.mock`.
   - Similarly, `AppInitializer.initialize()` did not guard against `BackendMode.mock` in Release builds or forward an explicit `isReleaseMode` flag to `SupabaseConfig.fromEnvironment(requireHttps: ...)`.

2. **Raw internal exceptions shown in Release startup errors:**
   - In [main.dart](file:///d:/NOVA_BANK/lib/main.dart), `_formatStartupError(error, locale)` returned `error.toString()` for any `ArgumentError` or `StateError` regardless of build mode.
   - While `SupabaseConfig` redacts invalid URLs/keys, any other `ArgumentError` or `StateError` thrown during startup in a Release build would expose raw internal exception text directly in `StartupErrorApp`.

---

## 2. Files Modified and Why

| File | Why Modified |
|---|---|
| [lib/app/backend_mode.dart](file:///d:/NOVA_BANK/lib/app/backend_mode.dart) | Added explicit `bool isReleaseMode = kReleaseMode` to `AppBackendConfig.fromEnvironment`; removed implicit `'mock'` default from `String.fromEnvironment` so missing, `'mock'`, and unknown values are all rejected in Release mode while Debug/Profile preserve existing behavior. |
| [lib/app/app_initializer.dart](file:///d:/NOVA_BANK/lib/app/app_initializer.dart) | Added `bool isReleaseMode = kReleaseMode` defense-in-depth to `AppInitializer.initialize`: rejects `BackendMode.mock` with `StateError` before touching Hive in Release mode, and passes `requireHttps: isReleaseMode` to `SupabaseConfig.fromEnvironment`. |
| [lib/main.dart](file:///d:/NOVA_BANK/lib/main.dart) | Replaced private `_formatStartupError` with testable `formatStartupError(Object error, Locale locale, {bool isReleaseMode = kReleaseMode})`. Release mode always returns localized `startupErrorReleaseGeneric`; Debug/Profile preserve `ArgumentError`/`StateError` diagnostics. |
| [lib/l10n/app_en.arb](file:///d:/NOVA_BANK/lib/l10n/app_en.arb) & [lib/l10n/app_ar.arb](file:///d:/NOVA_BANK/lib/l10n/app_ar.arb) | Added localized `startupErrorReleaseGeneric` in English and Arabic with a non-sensitive connection/restart instruction. |
| `lib/l10n/generated/app_localizations*.dart` | Regenerated cleanly via `flutter gen-l10n` for the new `startupErrorReleaseGeneric` key. |
| [test/app/app_initializer_test.dart](file:///d:/NOVA_BANK/test/app/app_initializer_test.dart) | Added 8 focused unit and widget tests verifying Release/Debug/Profile backend resolution, HTTPS/privileged-key enforcement, no Hive fallback, and EN/AR Release startup error sanitization. |

---

## 3. Backend Configuration Behavior: Before vs. After

| Build Mode & `NOVA_BANK_BACKEND` | Before | After |
|---|---|---|
| Debug / Profile — unset or `""` | `BackendMode.mock` | `BackendMode.mock` (preserved) |
| Debug / Profile — `mock` | `BackendMode.mock` | `BackendMode.mock` (preserved) |
| Debug / Profile — `remote` | `BackendMode.remote` | `BackendMode.remote` (preserved) |
| Debug / Profile — unknown (e.g. `staging`) | Throws `ArgumentError` | Throws `ArgumentError` (preserved) |
| **Release — unset or `""`** | Silently booted `BackendMode.mock` | **Rejected (`ArgumentError`)** |
| **Release — `mock`** | Booted `BackendMode.mock` | **Rejected (`ArgumentError`)** |
| **Release — unknown (e.g. `staging`)** | Throws `ArgumentError` | **Rejected (`ArgumentError`)** |
| **Release — `remote` + missing/invalid Supabase config** | Rejected by `SupabaseConfig` | **Rejected (`ArgumentError`) with HTTPS/host/privileged-key checks enforced; Hive never opened** |
| **Release — `remote` + valid HTTPS Supabase config** | `BackendMode.remote` | **`BackendMode.remote`; Hive never opened** |
| **Release — direct `AppInitializer.initialize(config: AppBackendConfig.mock)`** | Booted `BackendMode.mock` | **Rejected (`StateError`); Hive never opened** |

---

## 4. Startup Error Behavior: Before vs. After

| Build Mode & Error Type | Before | After |
|---|---|---|
| Debug / Profile — `ArgumentError` / `StateError` | Raw `error.toString()` | Raw `error.toString()` (preserved for developer diagnostics) |
| Debug / Profile — other `Object` | Localized `startupErrorGeneric` | Localized `startupErrorGeneric` (preserved) |
| **Release — `ArgumentError`** | Raw `error.toString()` | **Localized `startupErrorReleaseGeneric` (no exception text, URLs, tokens, or stack traces)** |
| **Release — `StateError`** | Raw `error.toString()` | **Localized `startupErrorReleaseGeneric`** |
| **Release — any other `Object`** | Localized `startupErrorGeneric` | **Localized `startupErrorReleaseGeneric`** |

Localized messages added:
- **English (LTR):** `"Unable to start Nova Bank right now. Please check your connection and restart the app."`
- **Arabic (RTL):** `"تعذر تشغيل نوفا بنك في الوقت الحالي. يرجى التحقق من اتصالك وإعادة تشغيل التطبيق."`

---

## 5. Tests Added and Exact Validation Results

8 new tests added in [test/app/app_initializer_test.dart](file:///d:/NOVA_BANK/test/app/app_initializer_test.dart):
1. Debug and Profile (`isReleaseMode: false`) preserve mock default when unset and accept `remote`.
2. Release (`isReleaseMode: true`) rejects empty, whitespace, `mock`, ` MOCK `, and unknown (`staging`) backend values.
3. Release rejects `AppInitializer.initialize(config: AppBackendConfig.mock, isReleaseMode: true)` with `StateError` without opening Hive.
4. Release accepts explicit `remote` with valid HTTPS `SupabaseConfig` and never touches Hive.
5. Release rejects missing `SupabaseConfig`, HTTP URL, localhost URL, and `sb_secret_` privileged key without invoking initializer or opening Hive.
6. Debug/Profile `formatStartupError` retains `ArgumentError` and `StateError` diagnostics.
7. Release `formatStartupError` sanitizes `ArgumentError`, `StateError`, and arbitrary `Exception` in both EN and AR with zero leakage of URLs, tokens, file paths, or exception type names.
8. `StartupErrorApp` widget test renders sanitized localized title + message in English LTR and Arabic RTL without exposing sensitive exception payloads.

### Command Results

| Validation Command | Exact Result |
|---|---|
| `flutter analyze` | `No issues found! (ran in 51.1s)` |
| `flutter test --reporter compact test/app/app_initializer_test.dart test/data/remote/supabase/supabase_config_test.dart` | **24 passed, 0 failed** |
| `flutter test --reporter compact test/app/providers/banking_providers_test.dart test/data/repositories/supabase_auth_repository_test.dart` | **19 passed, 0 failed** |
| `flutter test --reporter compact test/l10n/localization_test.dart` | **7 passed, 0 failed** |
| `flutter test --reporter compact` (full suite) | **474 passed, 8 skipped, 0 failed** (vs. previous baseline **466 passed, 8 skipped, 0 failed** → **+8 new passing tests, 0 regressions**) |
| `git diff --check` | **0 issues (`exit 0`)** |

---

## 6. Limitations / Unresolved Issues

- **Release-mode testing mechanism:** Mode-dependent behavior was verified via unit and widget tests passing explicit `isReleaseMode: true` / `false` (connected by default to Flutter's `kReleaseMode`), not by executing a compiled `flutter build --release` binary on a target device.
- **Unrelated Phase 03.4 items intentionally deferred:** `material_ui` migration, `DashboardScreen` decomposition, CI workflow setup, and `analysis_options.yaml` tightening were kept out of scope for this focused phase.

---

## 7. Confirmation of Preserved Unrelated Changes

All pre-existing tracked and untracked files (Supabase schema/migrations/RLS/pgTAP tests, repositories, Riverpod providers, GoRouter, Phase 03.1/03.2.1 UX & responsive files, `pubspec.yaml`/`pubspec.lock`, and previous audit reports) were preserved untouched. No dependencies were added or upgraded.

---

## 8. Confirmation of No Git Mutations

No Git mutation commands (`add`, `commit`, `push`, `stash`, `reset`, `clean`, `checkout`, or `restore`) were executed; only read-only `git diff --check` was run.
