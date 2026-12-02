# NOVA BANK — PHASE 03.3: Dependency Injection & Architecture Audit Report

**Audit Type:** Strictly Read-Only Senior Architecture Audit  
**Scope:** Dependency Injection (DI), bootstrap lifecycle, Riverpod provider graph, Mock/Remote backend separation, testability, and evaluation of `get_it` / `injectable`  
**Final Verdict:** **KEEP RIVERPOD**

---

## 1. Executive Summary

NOVA BANK's current dependency management architecture is **clean, centralized, well-tested, and free of critical architectural defects**. All 22 Riverpod providers across 5 files follow strict constructor injection, maintain complete Mock/Remote backend isolation, avoid global singletons and service locators, and support isolated widget and unit testing through `ProviderScope` / `ProviderContainer` overrides (316 `overrideWith*` usages across 9 test files).

Introducing `get_it` (Option B) or `get_it` + `injectable` (Option C) would **degrade** rather than improve the architecture: it would split dependency ownership across two containers, introduce global mutable state into tests, add `build_runner` code-generation overhead where none currently exists, and complicate the existing reactive `backendModeProvider` switching.

**Recommendation:** **KEEP RIVERPOD** as the single DI and state-management solution. Address only the small, localized layering improvements identified in Section 6 within the existing Riverpod architecture when convenient.

---

## 2. Existing DI Architecture Overview

### 2.1 Bootstrap & Composition Root

NOVA BANK uses a **two-stage composition root**:

1. **Asynchronous bootstrap before `runApp`** ([lib/main.dart](file:///d:/NOVA_BANK/lib/main.dart#L12-L42), [lib/app/app_initializer.dart](file:///d:/NOVA_BANK/lib/app/app_initializer.dart#L54-L115)):
   - Initializes `SharedPreferences` (falling back safely to `InMemoryLocalePreferencesStorage` if unavailable) and loads the persisted `Locale`.
   - Reads `AppBackendConfig.fromEnvironment()` (`--dart-define=NOVA_BANK_BACKEND=mock|remote`, defaulting to `mock`, throwing `ArgumentError` on unknown values).
   - Calls `AppInitializer.initialize(config: config)`:
     - In `BackendMode.mock`: initializes Hive, opens `AppConstants.mockBankStateBox`, constructs `MockBankStore` + `MockBankingApi`, runs `api.initialize()`, and returns `AppInitializationResult.mock(api)`. **Supabase is never read or initialized.**
     - In `BackendMode.remote`: validates `SupabaseConfig.fromEnvironment()`, calls `Supabase.initialize(...)`, and returns `AppInitializationResult.remote(client)`. **Hive is never touched and Mock Mode is never instantiated.**
   - If bootstrap fails, renders `StartupErrorApp` explicitly without falling back silently.

2. **Root `ProviderScope` injection** ([lib/main.dart](file:///d:/NOVA_BANK/lib/main.dart#L20-L33)):
   - Injects the eagerly initialized bootstrap objects into Riverpod via `ProviderScope(overrides: [...])`:
     - `backendModeProvider`
     - `localePreferencesStorageProvider`
     - `initialLocaleProvider`
     - `mockBankingApiProvider` (only when `bootstrap.mockApi != null`)
     - `supabaseClientProvider` (only when `bootstrap.supabaseClient != null`)

### 2.2 Provider Inventory (22 Providers Total)

| File | Providers | Count | Lifetime / Scope |
|---|---|---:|---|
| [banking_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/banking_providers.dart) | `backendModeProvider`, `mockBankingApiProvider`, `supabaseClientProvider`, `supabaseAuthDataSourceProvider`, `supabaseAccountDataSourceProvider`, `supabaseTransactionDataSourceProvider`, `authRepositoryProvider`, `accountRepositoryProvider`, `transactionRepositoryProvider` | 9 | Lazy singleton per `ProviderScope` |
| [dashboard_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/dashboard_providers.dart) | `authSessionEpochProvider`, `accountDashboardProvider`, `transactionHistoryProvider`, `adminCapabilityProvider` | 4 | `authSessionEpochProvider`: scope lifetime; 3 dashboard notifiers: `NotifierProvider.autoDispose` |
| [locale_provider.dart](file:///d:/NOVA_BANK/lib/app/providers/locale_provider.dart) | `localePreferencesStorageProvider`, `initialLocaleProvider`, `appLocaleProvider` | 3 | Scope lifetime |
| [app_router.dart](file:///d:/NOVA_BANK/lib/app/router/app_router.dart) | `appRouterInitialLocationProvider` (`@visibleForTesting`), `appRouterObserversProvider` (`@visibleForTesting`), `appRouterProvider` | 3 | Scope lifetime (`ref.onDispose` disposes `GoRouter` and `_RouterRefreshListenable`) |
| [auth_navigation_notifier.dart](file:///d:/NOVA_BANK/lib/app/router/auth_navigation_notifier.dart) | `initialAuthNavigationStatusProvider` (`@visibleForTesting`), `remoteAuthSessionEventsProvider`, `authNavigationProvider` | 3 | Scope lifetime (`ref.onDispose` cancels remote auth `StreamSubscription`) |

### 2.3 Key Architectural Facts (Verified in Source)

- **No use-case layer currently exists:** There are no `*UseCase` classes in `lib/`. Screens and `Notifier`s depend directly on domain repository interfaces (`AuthRepository`, `AccountRepository`, `TransactionRepository`).
- **No global singletons or service locators:** `Supabase.instance` is never referenced in `lib/`. `Hive.openBox` is called only in [app_initializer.dart](file:///d:/NOVA_BANK/lib/app/app_initializer.dart#L90). `SharedPreferences.getInstance()` is called only in [main.dart](file:///d:/NOVA_BANK/lib/main.dart#L46).
- **Pure constructor injection:** All 3 remote data sources (`SupabaseAuthDataSource`, `SupabaseAccountDataSource`, `SupabaseTransactionDataSource`) and all 6 repository implementations (`Mock*Repository`, `Supabase*Repository`) use `const` constructor injection with `required` dependencies.
- **No DI code generation:** `pubspec.yaml` contains no `get_it`, `injectable`, `riverpod_generator`, or `build_runner` dependencies, and no `*.g.dart` or `*.config.dart` DI files exist.
- **Fail-fast guardrails:** Reading `mockBankingApiProvider` or `supabaseClientProvider` without a root override throws `UnimplementedError` immediately ([banking_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/banking_providers.dart#L34-L50)).

---

## 3. Dependency Graph

```mermaid
flowchart TD
  %% Bootstrap / Eager Layer
  subgraph Bootstrap["Eager Bootstrap (main.dart + AppInitializer)"]
    ENV["AppBackendConfig.fromEnvironment()"]
    SP["SharedPreferences -> LocalePreferencesStorage"]
    HIVE["Hive Box -> MockBankStore -> MockBankingApi"]
    SUPA["Supabase.initialize -> SupabaseClient"]
  end

  %% Root Overrides
  subgraph RootScope["Root ProviderScope Overrides"]
    BM["backendModeProvider"]
    LS["localePreferencesStorageProvider"]
    IL["initialLocaleProvider"]
    MAPI["mockBankingApiProvider"]
    SCLI["supabaseClientProvider"]
  end

  ENV --> BM
  SP --> LS
  SP --> IL
  HIVE -. "Mock Mode only" .-> MAPI
  SUPA -. "Remote Mode only" .-> SCLI

  %% Data Sources
  subgraph DataSources["Lazy Data Sources (Remote Mode only)"]
    SAUTH_DS["supabaseAuthDataSourceProvider"]
    SACC_DS["supabaseAccountDataSourceProvider"]
    STX_DS["supabaseTransactionDataSourceProvider"]
  end

  SCLI --> SAUTH_DS
  SCLI --> SACC_DS
  SCLI --> STX_DS

  %% Repositories
  subgraph Repos["Lazy Domain Repositories (Abstract Interfaces)"]
    AUTH_R["authRepositoryProvider (AuthRepository)"]
    ACC_R["accountRepositoryProvider (AccountRepository)"]
    TX_R["transactionRepositoryProvider (TransactionRepository)"]
  end

  BM --> AUTH_R
  BM --> ACC_R
  BM --> TX_R
  MAPI -. "Mock" .-> AUTH_R
  MAPI -. "Mock" .-> ACC_R
  MAPI -. "Mock" .-> TX_R
  SAUTH_DS -. "Remote" .-> AUTH_R
  SACC_DS -. "Remote" .-> ACC_R
  STX_DS -. "Remote" .-> TX_R

  %% Application State & Routing
  subgraph AppState["State Notifiers & Router"]
    EPOCH["authSessionEpochProvider"]
    ACC_N["accountDashboardProvider (autoDispose)"]
    TX_N["transactionHistoryProvider (autoDispose)"]
    ADM_N["adminCapabilityProvider (autoDispose)"]
    LOC_N["appLocaleProvider"]
    RAUTH["remoteAuthSessionEventsProvider"]
    AUTH_NAV["authNavigationProvider"]
    ROUTER["appRouterProvider (GoRouter)"]
  end

  EPOCH --> ACC_N
  BM --> ACC_N
  ACC_R --> ACC_N

  EPOCH --> TX_N
  BM --> TX_N
  TX_R --> TX_N
  ACC_N --> TX_N

  EPOCH --> ADM_N
  BM --> ADM_N
  ACC_R --> ADM_N

  IL --> LOC_N
  LS --> LOC_N

  BM --> RAUTH
  SAUTH_DS -. "Remote only" .-> RAUTH
  RAUTH --> AUTH_NAV
  AUTH_NAV --> ROUTER

  %% UI Layer
  subgraph UI["Presentation Screens"]
    APP["NovaBankApp"]
    SPLASH["SplashScreen"]
    AUTH_UI["LoginScreen / RegisterScreen"]
    DASH["DashboardScreen"]
  end

  ROUTER --> APP
  LOC_N --> APP
  AUTH_R --> SPLASH
  AUTH_NAV --> SPLASH
  AUTH_R --> AUTH_UI
  EPOCH --> AUTH_UI
  AUTH_NAV --> AUTH_UI
  ACC_N --> DASH
  TX_N --> DASH
  ADM_N --> DASH
  ACC_R --> DASH
  AUTH_R --> DASH
  LOC_N --> DASH
```

### Representative Dependency Chains

1. **UI → Provider → Repository → Supabase RPC (Banking Mutation):**
   `DashboardScreen._showTransferDialog` → `ref.read(accountRepositoryProvider)` → `SupabaseAccountRepository.transfer(...)` → `SupabaseAccountDataSource.transferFunds(...)` → `SupabaseClient.rpc(...)`.
2. **UI → State Notifier → Repository → Data Source (Dashboard Read):**
   `DashboardScreen.build` → `ref.watch(transactionHistoryProvider)` → watches `authSessionEpochProvider`, `backendModeProvider`, `accountDashboardProvider` (active account ID), and `transactionRepositoryProvider` → `SupabaseTransactionRepository` / `MockTransactionRepository`.
3. **Authentication → Router Synchronization:**
   `SplashScreen` / `LoginScreen` / `RegisterScreen` → `ref.read(authRepositoryProvider)` → `authSessionEpochProvider.notifier.bump()` + `authNavigationProvider.notifier.markAuthenticated()` → `appRouterProvider` (`_RouterRefreshListenable.notify()`) → `GoRouter.redirect`.
4. **Mock vs. Remote Selection:**
   Controlled solely by `backendModeProvider`. Because Riverpod evaluates providers lazily, `Mock` mode never evaluates `supabaseClientProvider` or any `supabase*DataSourceProvider`, and `Remote` mode never evaluates `mockBankingApiProvider`.

### Dependency Graph Health Check

- **Circular dependencies:** None. All edges form a strict DAG. (`AuthNavigationNotifier` clears dashboard providers only on `signedOut` via `ref.read(...exists)` — a one-way event callback, not a build-time dependency cycle.)
- **Eager vs. lazy balance:** Appropriately split — async I/O (`SharedPreferences`, Hive box, `Supabase.initialize`) completes eagerly before `runApp` so the widget tree never deals with uninitialized synchronous clients; everything else is lazily constructed on demand.

---

## 4. Riverpod Implementation Assessment

| Criterion | Assessment | Evidence |
|---|---|---|
| **Centralization & consistency** | **Strong.** Core DI bindings live in [banking_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/banking_providers.dart); feature state lives in [dashboard_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/dashboard_providers.dart), [locale_provider.dart](file:///d:/NOVA_BANK/lib/app/providers/locale_provider.dart), and `lib/app/router/`. | 22 providers across 5 cohesive files; zero scattered registrations. |
| **Testability & replaceability** | **Strong.** Every repository, data source, backend mode, locale storage, and initial route can be swapped per test via `ProviderScope(overrides: [...])` or `ProviderContainer(overrides: [...])`. | 316 `overrideWith*` usages across 9 test files; isolated `banking_providers_test.dart` verifies Mock/Remote switching without touching the opposite backend. |
| **Lifecycle & disposal** | **Strong.** Dashboard notifiers use `autoDispose`; router and auth stream subscriptions clean up in `ref.onDispose`. | [dashboard_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/dashboard_providers.dart#L220), [app_router.dart](file:///d:/NOVA_BANK/lib/app/router/app_router.dart#L133-L136), [auth_navigation_notifier.dart](file:///d:/NOVA_BANK/lib/app/router/auth_navigation_notifier.dart#L61). |
| **Duplicated registration** | **None.** Each dependency has exactly one provider definition. | Verified across all `lib/` files. |
| **Unnecessary abstractions** | **None.** No redundant wrapper providers or empty pass-through use cases. | Direct `Provider<Repo>` → concrete impl. |

---

## 5. Evaluation: `get_it` and `injectable` vs. Riverpod

| Dimension | Option A: Keep Riverpod Only | Option B: Add `get_it` Alongside Riverpod | Option C: Add `get_it` + `injectable` Alongside Riverpod |
|---|---|---|---|
| **Architectural benefits** | Single unified graph for DI + state; reactive dependency invalidation (`backendModeProvider`, `authSessionEpochProvider`); compile-safe provider references. | None measurable for NOVA BANK. Provides non-context global lookup (`GetIt.I<T>()`), which Riverpod's `ref` already handles without global mutable state. | Removes manual wiring of ~9 repository/datasource constructors via annotations — saving ~40 lines of already-trivial Dart in `banking_providers.dart`. |
| **Additional complexity** | Zero new packages or concepts. | Second DI container to learn, configure, and synchronize with Riverpod. | Adds `get_it`, `injectable`, `injectable_generator`, `build_runner`; requires code generation on every constructor/binding change. |
| **Testability** | Scoped, parallel-safe `ProviderScope`/`ProviderContainer` overrides; zero cross-test global state leakage. | **Regression:** `GetIt.I` is a process-wide singleton requiring disciplined `reset()` / `pushNewScope()` in every test; easy to leak mocks between tests. | Same global-state risk as Option B, plus environment tags (`@Environment('mock')` / `@Environment('remote')`) are coarser than Riverpod's per-test overrides. |
| **Maintainability** | High; entire DI graph is readable in one 106-line file (`banking_providers.dart`). | Lower; contributors must decide whether a new service belongs in `get_it` or Riverpod. | Lowest for this codebase size; splits truth between annotations, generated `*.config.dart`, and Riverpod providers. |
| **Generated-code maintenance** | None (only `flutter gen-l10n` for ARB files). | None. | Introduces `build_runner` watch/build cycle, analyzer/SDK version coupling, and generated-file diff noise. |
| **Lifecycle management** | Built-in `ref.onDispose`, `autoDispose`, and reactive rebuilds when `backendModeProvider` or `authSessionEpochProvider` changes. | Manual `dispose` callbacks; no reactive invalidation into Riverpod notifiers without bridging code. | Same manual lifecycle limits as Option B; still requires Riverpod `Provider` wrappers to expose dependencies to widgets/notifiers. |
| **Mock / Supabase separation** | Native, lazy, and verified by unit tests (`switch (ref.watch(backendModeProvider))`). | Requires conditional registration at startup (`if (mode == mock) ... else ...`), losing reactive test-time mode switching in a single container. | Environment-based registration (`@Environment`) works for static startup but clashes with Riverpod tests that override `backendModeProvider` dynamically. |
| **Duplication of responsibilities** | None. | High: `get_it` resolves singletons while Riverpod still manages `Notifier`s, `GoRouter`, and widget-bound state, forcing bridge providers (`Provider((ref) => getIt<Repo>())`). | Highest: same bridge-provider duplication as Option B plus generated registration boilerplate. |

---

## 6. Findings (Severity & File References)

### Critical Architectural Problems
- **None.** No circular dependencies, no global singleton leaks, no broken Mock/Remote isolation, and no testability blockers were found.

### Maintainability Improvements (Low / Medium — Solvable Within Riverpod)

| # | Severity | Location | Finding | Recommendation (Future Phase) |
|---|---|---|---|---|
| M1 | Medium | [auth_navigation_notifier.dart](file:///d:/NOVA_BANK/lib/app/router/auth_navigation_notifier.dart#L4-L47) | `remoteAuthSessionEventsProvider` imports `data/remote/datasources/supabase_auth_datasource.dart` directly and reads `supabaseAuthDataSourceProvider.authStateChanges`, bypassing the domain `AuthRepository` abstraction. | Optional: expose `Stream<AuthSessionEvent>? get authStateChanges` on `AuthRepository` (returning `null` in `MockAuthRepository`) so `app/router/` depends only on `core/domain`. |
| M2 | Low | [dashboard_screen.dart](file:///d:/NOVA_BANK/lib/presentation/screens/home/dashboard_screen.dart#L150-L355) | Financial mutation flows (`_showAmountDialog`, `_showTransferDialog`, `_showAdminDepositDialog`) read `accountRepositoryProvider` directly inside `DashboardScreen` and coordinate validation, mutation execution, and `_reloadAfterMutation`. | Optional: if banking mutations grow (e.g., scheduled transfers, fees, MFA), extract Riverpod-backed application/use-case classes or move mutation orchestration into `AccountDashboardNotifier` — no external DI package needed. |
| M3 | Low | [backend_mode.dart](file:///d:/NOVA_BANK/lib/app/backend_mode.dart#L56-L66) | `RemoteBackendUnavailableException` is unused legacy code from Phase 01 (before Remote Mode was implemented). | Remove when cleaning up `lib/app/backend_mode.dart`. |
| M4 | Low | [test/widget_test.dart](file:///d:/NOVA_BANK/test/widget_test.dart), [test/app/router/app_router_test.dart](file:///d:/NOVA_BANK/test/app/router/app_router_test.dart) | High repetition of `ProviderScope(overrides: [...])` boilerplate across tests (103 and 99 `overrideWith*` calls respectively). | Optional: introduce a shared test helper (e.g., `test/helpers/test_app_harness.dart`) to reduce boilerplate without changing production DI. |

### Areas Correctly Implemented (Leave Unchanged)
- **Root composition & fail-fast guards** ([main.dart](file:///d:/NOVA_BANK/lib/main.dart), [app_initializer.dart](file:///d:/NOVA_BANK/lib/app/app_initializer.dart), [banking_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/banking_providers.dart)).
- **Strict Mock/Remote lazy isolation** — Mock Mode never touches Supabase and Remote Mode never touches Hive.
- **Session-epoch invalidation & `autoDispose` dashboard notifiers** ([dashboard_providers.dart](file:///d:/NOVA_BANK/lib/app/providers/dashboard_providers.dart)).
- **Pure constructor injection** across all repositories and data sources.
- **Explicit disposal** of `GoRouter`, `_RouterRefreshListenable`, and remote auth `StreamSubscription`.

---

## 7. Recommended Architecture and Justification

**Recommended Architecture:** **Option A — Keep Riverpod as the sole DI and state-management container.**

**Justification:**
1. **Scale match:** The entire application has 22 providers, 3 data sources, and 3 repository interfaces. Riverpod handles this in ~106 lines of explicit, readable Dart (`banking_providers.dart`) with zero code generation.
2. **Superior scoping and lifecycle:** Riverpod's `ProviderScope`, `autoDispose`, `ref.onDispose`, and reactive dependency tracking (`authSessionEpochProvider`, `backendModeProvider`) provide capabilities that `get_it` cannot replicate without manual glue.
3. **Zero dual-container tax:** Avoiding `get_it` / `injectable` prevents bridge providers, global test resets, and `build_runner` maintenance overhead.
4. **Future-proof for growth:** If NOVA BANK later adds use cases or more repositories, they register cleanly as standard Riverpod `Provider`s without ever needing a second container.

---

## 8. Migration Plan

**Not applicable.** No DI tooling migration is justified. Any future cleanup (M1–M4 above) is an incremental refactor within the existing Riverpod architecture and does not require introducing new dependencies.

---

## 9. Testing Implications

- **Keeping Riverpod** preserves all 466 passing tests and 316 `overrideWith*` test overrides with zero churn, full parallel isolation, and deterministic Mock/Remote testing.
- **If `get_it` were introduced**, every test suite touching repositories or data sources would have to manage `GetIt.I.reset()` / scoped registrations alongside `ProviderScope`, increasing flakiness risk and doubling test setup surface area for no functional gain.

---

## 10. Final Verdict

### **KEEP RIVERPOD**

NOVA BANK's Riverpod-based DI architecture is already production-grade, well-isolated, and cleanly testable. Introducing `get_it` and/or `injectable` would add dependencies, code-generation friction, and dual-container complexity without solving any real problem in the codebase.

---

*Audit completed strictly read-only. No application source files, dependencies, generated files, Supabase configurations, or Git state were modified.*
