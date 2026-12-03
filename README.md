# Nova Bank

[![CI](https://github.com/Jadedmike/Nova-bank/actions/workflows/ci.yml/badge.svg)](https://github.com/Jadedmike/Nova-bank/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.50.0-02569B?logo=flutter&logoColor=white)
![Dart SDK](https://img.shields.io/badge/Dart%20SDK-%5E3.11.1-0175C2?logo=dart&logoColor=white)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

A full-stack **Flutter + Supabase + PostgreSQL** banking simulation engineered with Clean Architecture, Riverpod (`flutter_riverpod`) dependency injection and state management, declarative `GoRouter` navigation, dual Mock/Remote backend isolation, bilingual English (LTR) & Arabic (RTL) localization, demonstrative Virtual Cards, Row Level Security (RLS), and atomic `SECURITY DEFINER` financial RPCs.

> **Disclaimer:** Nova Bank is a portfolio engineering project and banking simulation. It is **not** a licensed financial institution, does not connect to real payment rails or card networks, and does not process real money, settlements, or real card payments.

---

## Table of Contents

- [Project Overview & Feature Highlights](#project-overview--feature-highlights)
- [Screenshots](#screenshots)
- [Architecture](#architecture)
- [Backend Modes (Mock vs. Remote) & Release Safety](#backend-modes-mock-vs-remote--release-safety)
- [Authentication, Onboarding & Routing](#authentication-onboarding--routing)
- [Database, RLS & Virtual Cards Security](#database-rls--virtual-cards-security)
- [Admin Provisioning](#admin-provisioning)
- [Localization & Responsive Design](#localization--responsive-design)
- [Technology Stack](#technology-stack)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Testing, Static Analysis & CI](#testing-static-analysis--ci)
- [Limitations and Disclaimer](#limitations-and-disclaimer)
- [License](#license)

---

## Project Overview & Feature Highlights

Nova Bank models end-to-end personal banking workflows across two isolated backends that share a backend-agnostic Domain layer:

- **Onboarding & Authentication:** Persisted first-launch onboarding (`GetStartedScreen` -> `AuthChoiceScreen` -> `LoginScreen` / `RegisterScreen`), email/password registration with confirmation-flow support, and refresh-capable session restoration on restart.
- **Primary Accounts & Financial Operations:** Explicit primary account provisioning (`NB-...` public account numbers), one-tap Copy Account Number, Remote Admin Deposit, customer Withdraw, two-step Transfer (review/confirmation dialog with Option A counterparty UUID privacy), and keyset-paginated Activity history (`created_at DESC, id DESC`).
- **Demo Virtual Cards:** One auto-provisioned default virtual card plus up to five non-closed custom cards (`active` or `frozen`), a swipeable `PageView` carousel (`CardsTabView`), Home preview (`CardsPreviewSection`), status toggling (freeze/unfreeze), and masked/revealed details. *All cards use synthetic `NV-DEMO-XXXX-XXXX` identifiers and cannot process real payments.*
- **Bilingual Localization & Responsive UI:** English (`en`, LTR) and Arabic (`ar`, RTL) with live language switching, Material 3 breakpoints (`compact`, `medium`, `expanded`, `large`), floating capsule navigation on mobile, `NavigationRail` on wider viewports, and Nova Premium Fintech styling (`#101923` Deep Navy, `#202B34` Elevated Surface, `#35CFC1` Turquoise, `#B9F52A` Neon Lime).
- **Exact Integer Minor-Unit Arithmetic (`Money`):** Safe integer minor units (`0` to `9007199254740991`, `0–4` fractional digits) with zero floating-point arithmetic.

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="pics/get%20started.png" alt="Nova Bank Get Started onboarding screen with dual virtual card artwork and language switcher" width="190" /><br />
      <sub><b>Get Started (Onboarding)</b></sub>
    </td>
    <td align="center">
      <img src="pics/get%20in%20page.png" alt="Nova Bank Authentication Choice screen with Sign In and Sign Up options" width="190" /><br />
      <sub><b>Authentication Choice</b></sub>
    </td>
    <td align="center">
      <img src="pics/Sign%20in%20page.png" alt="Nova Bank Sign In screen with email, password, and language selector" width="190" /><br />
      <sub><b>Sign In</b></sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center">
      <img src="pics/Home%20Dashboard.png" alt="Nova Bank Home Dashboard showing balance hero card, quick actions, and virtual card preview" width="185" /><br />
      <sub><b>Home Dashboard</b></sub>
    </td>
    <td align="center">
      <img src="pics/Cards%20page.png" alt="Nova Bank Virtual Cards horizontal swipeable carousel showing 1 of 2 cards and Create a New Card button" width="185" /><br />
      <sub><b>Virtual Cards Carousel</b></sub>
    </td>
    <td align="center">
      <img src="pics/Activity%20page.png" alt="Nova Bank Activity tab with floating capsule navigation bar" width="185" /><br />
      <sub><b>Activity</b></sub>
    </td>
    <td align="center">
      <img src="pics/Profile%20page.png" alt="Nova Bank Account Details tab with Copy Account ID and English/Arabic language selector" width="185" /><br />
      <sub><b>Account &amp; Language</b></sub>
    </td>
  </tr>
</table>

> **Note on Current Screenshots:** Captured in **Mock Mode** (English LTR) on mobile viewport. Additional captures for Arabic RTL, populated Activity / Transfer review confirmation, Remote Mode (account provisioning &amp; Admin Deposit), and tablet/desktop `NavigationRail` layouts can be added in a future update.

---

## Architecture

Nova Bank organizes code into four explicit layers using `flutter_riverpod` (`^3.5.0`) as the sole dependency injection and state management mechanism:

- **Domain (`lib/core/domain/`, `lib/core/errors/`):** Pure Dart entities (`User`, `BankAccount`, `BankTransaction`, `VirtualCard`, `TransferReceipt`, `AdminDepositReceipt`, `RegistrationResult`, `TransactionPagination`), `Money`, sealed `Result<T>` / `BankingFailure`, and four repository interfaces (`AuthRepository`, `AccountRepository`, `TransactionRepository`, `CardRepository`). Zero Flutter, Supabase, or Hive imports.
- **Data (`lib/data/`):** Mock backend (`MockBankingApi`, `MockBankStore`, `Mock*Repository`) and Remote Supabase backend (`Supabase*DataSource`, `SupabaseConfig`, `SupabaseErrorMapper`, `Supabase*Repository`).
- **Application Composition & State (`lib/app/`):** `AppInitializer`, `BackendMode`, `GoRouter` (`app_router.dart`, `auth_navigation_notifier.dart`), and Riverpod providers/notifiers (`banking_providers.dart`, `dashboard_providers.dart`, `CardsNotifier`, `ActiveAccountsNotifier`, `OnboardingNotifier`, `AppLocaleNotifier`).
- **Presentation (`lib/presentation/`, `lib/l10n/`):** Screens, extracted tab views (`HomeTabView`, `CardsTabView`, `ActivityTabView`, `AccountTabView`), extracted dialogs, responsive layout helpers, reusable widgets, failure message mapper, and EN/AR localization.

> **Design Note:** Riverpod notifiers and screen coordination callbacks invoke repository interfaces directly; there is no separate Use Case / Interactor layer and no `get_it` / `injectable` container.

```mermaid
flowchart TD
    UI["Presentation Layer\n(Screens, TabViews, Dialogs, Widgets, Failure Mapper)"] --> Router["GoRouter Navigation\n(appRouterProvider, resolveAppRedirect)"]
    UI --> State["Riverpod State & DI (Sole DI / State Layer)\n(banking_providers, dashboard_providers,\nCardsNotifier, ActiveAccountsNotifier,\nAuthNavigationNotifier, OnboardingNotifier, AppLocaleNotifier)"]
    Router --> State
    State --> Domain["Domain Layer (Pure Dart)\n(Entities incl. VirtualCard, Money, Result/BankingFailure,\nAuthRepository, AccountRepository, TransactionRepository, CardRepository)"]

    MockRepo["Mock Repositories\n(MockAuth / MockAccount / MockTransaction / MockCard)"] --> Domain
    MockRepo --> MockApi["MockBankingApi + MockBankStore\n(Local Hive Box: mock_bank_state)"]

    RemoteRepo["Supabase Repositories\n(SupabaseAuth / SupabaseAccount / SupabaseTransaction / SupabaseCard)"] --> Domain
    RemoteRepo --> RemoteDS["Supabase DataSources + SupabaseConfig + SupabaseErrorMapper"]
    RemoteDS --> SupaAuth["Supabase Auth (GoTrue)\n(SignUp, SignIn, SignOut, getSession Refresh)"]
    RemoteDS --> PostgREST["PostgREST RLS-Enforced Reads\n(public.bank_accounts, public.transactions, public.virtual_cards)"]
    RemoteDS --> RPCs["PostgreSQL SECURITY DEFINER RPCs (7 RPCs)\n(provision_primary_account, is_current_user_admin,\nadmin_deposit, withdraw_funds, transfer_funds,\ncreate_virtual_card, set_virtual_card_status)"]
    PostgREST --> PG["PostgreSQL Database\n(RLS, CHECK Constraints, Advisory Locks, Idempotency)"]
    RPCs --> PG
```

---

## Backend Modes (Mock vs. Remote) & Release Safety

Backend selection is controlled via `--dart-define=NOVA_BANK_BACKEND=mock|remote` in `lib/app/backend_mode.dart` and initialized once at startup in `lib/app/app_initializer.dart`:

| Capability | Mock Mode (`NOVA_BANK_BACKEND=mock`, debug/profile default) | Remote Mode (`NOVA_BANK_BACKEND=remote`) |
| :--- | :--- | :--- |
| **Persistence** | Local Hive box (`mock_bank_state`) | Supabase Auth + PostgreSQL |
| **External Dependencies** | None (works 100% offline) | Local or hosted Supabase instance |
| **Primary Account & Default Card** | Auto-created on registration (`USD 5,000.00`); default card lazily ensured on read | Explicit `provision_primary_account` RPC (`USD 0.00` + atomic default card creation) |
| **Deposits** | Simulated self-deposit enabled for demo | Restricted to database-verified Admins (`admin_deposit` RPC) |
| **Virtual Cards** | Up to 5 non-closed custom cards + freeze/unfreeze + demo CVV | Enforced via `create_virtual_card` & `set_virtual_card_status` RPCs |
| **Startup Failure Behavior** | Throws `StateError` -> renders `StartupErrorApp` | Validates `SupabaseConfig` eagerly -> renders `StartupErrorApp` (never falls back to Mock) |
| **Release Build Availability** | **Prohibited** (`kReleaseMode` throws `StateError` / `ArgumentError`) | **Required** (`NOVA_BANK_BACKEND=remote` mandatory) |

### Release-Mode Safety (`AppBackendConfig`, `SupabaseConfig`, `formatStartupError`, Android Manifest)

- **Mock Mode Prohibited in Release Builds:** Both `AppBackendConfig.fromEnvironment` (`lib/app/backend_mode.dart`) and `AppInitializer.initialize` (`lib/app/app_initializer.dart`) reject unset or `mock` values when `kReleaseMode == true`, preventing accidental Mock-mode release binaries.
- **Strict `SupabaseConfig` Validation (`lib/data/remote/supabase/supabase_config.dart`):** When `requireHttps == kReleaseMode` (`true` in release builds):
  - Requires an `https://` scheme for remote endpoints.
  - Rejects local/non-routable development hosts over both `http` and `https` using canonical byte-level IP parsing (`Uri.parseIPv4Address` / `Uri.parseIPv6Address`) and hostname normalization: `localhost` (including trailing-dot forms such as `localhost.`), `127.0.0.0/8`, `0.0.0.0`, `::`, `::1`, IPv4-mapped IPv6 local equivalents (`::ffff:127.0.0.1`, etc.), and Android emulator host `10.0.2.2`.
  - Actively rejects embedded `sb_secret_` keys and legacy JWTs containing `role == "service_role"`, redacting sensitive values (`[REDACTED]`) from error output.
- **Sanitized Release Startup Errors (`lib/main.dart`):** `formatStartupError` displays actionable `ArgumentError` / `StateError` diagnostics in Debug/Profile builds, while in Release builds it returns only a localized generic startup error message in `StartupErrorApp` so URLs, keys, and stack details never appear in release UI.
- **Android Manifest Hardening (`android/app/src/main/AndroidManifest.xml`):** Configures `android:allowBackup="false"` and `android:usesCleartextTraffic="false"`.

---

## Authentication, Onboarding & Routing

### First-Launch & Navigation Flow

- **First Launch:** Persisted onboarding completion (`SharedPreferencesOnboardingStorage` via `onboardingProvider` in `lib/app/providers/onboarding_provider.dart`) routes first-time users through **Get Started** (`/get-started`) -> **Authentication Choice** (`/auth`) -> **Sign In** (`/login`) or **Sign Up** (`/register`).
- **Declarative `GoRouter` Guards (`lib/app/router/app_router.dart`):** `appRouterProvider` listens to `authNavigationProvider` and `onboardingProvider`. Pure function `resolveAppRedirect` guarantees one-hop redirect convergence (blocking `/dashboard` while unauthenticated, redirecting authenticated users away from auth/onboarding routes, and serving `RouteNotFoundScreen` for unknown routes).

### Session Handling, Remote Sign-Out Cleanup & Stale Response Protection

- **Registration & Email Confirmation:** `SupabaseAuthRepository.register()` returns a sealed `RegistrationResult` (`RegistrationAuthenticated` when a session is issued immediately, or `RegistrationConfirmationRequired` when email confirmation is enabled without enumerating existing accounts). Local development (`supabase/config.jsonc`) sets `enable_confirmations: false` for local testing.
- **Session Restoration:** `SupabaseAuthDataSource.getCurrentUser()` awaits `_client.auth.getSession()`, allowing GoTrue to refresh expired-but-refreshable persisted sessions on restart. Only explicit unrecoverable session/refresh codes (`refresh_token_not_found`, `refresh_token_already_used`, `invalid_refresh_token`, `invalid_grant`, `session_expired`, `session_not_found`, `bad_jwt`, or refresh-specific `validation_failed`) return `null`; transient network, socket, timeout, HTTP `404`/`408`/`429`/`5xx`, and API-key `401`/`403` errors propagate cleanly to the UI.
- **Explicit Remote Sign-Out Cleanup (`lib/app/router/auth_navigation_notifier.dart`):** When `RemoteAuthSessionEvent.signedOut` arrives while authenticated, `AuthNavigationNotifier` explicitly checks `.exists` and calls `.clear()` on `transactionHistoryProvider`, `cardsProvider`, `activeAccountsProvider`, `accountDashboardProvider`, and `adminCapabilityProvider`.
- **Stale Async & Concurrency Protection:** `AccountDashboardNotifier`, `TransactionHistoryNotifier`, and `AdminCapabilityNotifier` guard async writes with monotonic `_requestId` counters and `authSessionEpochProvider` (bumped on login/registration). `CardsNotifier` (`lib/app/providers/card_providers.dart`) separates `_lifecycleGeneration`, `_readRequestId`, and `_mutationRevision` and tracks per-card status updates via unmodifiable `Set<String> updatingCardIds`, discarding stale reads across sign-out or committed mutations while preserving in-flight flags across refreshes.

---

## Database, RLS & Virtual Cards Security

### Schema & Row Level Security

Nine additive migrations in `supabase/migrations/` define and harden **seven `public` tables** — all with RLS enabled:

| Table | Purpose | Direct Client Access (`authenticated`) |
| :--- | :--- | :--- |
| `public.profiles` | User profile (auto-created by `on_auth_user_created` trigger on `auth.users`) | `SELECT` own row, `UPDATE (username)` own row only |
| `public.bank_accounts` | Primary customer accounts (`NB-[0-9]{6,}`, `balance_minor_units` `0..9007199254740991`) | `SELECT` own accounts only (no direct writes) |
| `public.transactions` | Immutable ledger entries (`deposit`, `withdrawal`, `transfer_debit`, `transfer_credit`, `performed_by_user_id`) | `SELECT` own account transactions only, keyset-indexed on `(account_id, created_at DESC, id DESC)` |
| `public.transfers` | Parent transfer records linking two ledger legs (`sender_account_id <> recipient_account_id`) | **Revoked** (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`) for Option A counterparty UUID privacy |
| `public.user_roles` | Trusted database-controlled Admin role assignments (`role IN ('admin')`) | **Revoked** (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`) |
| `public.idempotency_keys` | Durable per-`(user_id, operation, idempotency_key)` SHA-256 request hashes & cached responses | **Revoked** (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`) |
| `public.virtual_cards` | Demo virtual cards (`default` + up to 5 non-closed `custom` cards; `NV-DEMO-XXXX-XXXX`, no CVV column) | `SELECT` own cards linked to own `bank_accounts` via `virtual_cards_select_own` (no direct `INSERT`/`UPDATE`/`DELETE`) |

### `SECURITY DEFINER` RPCs (`OWNER TO postgres`, `SET search_path = ''`)

All state-changing database operations are granted `EXECUTE` to `authenticated` only (revoked from `PUBLIC` and `anon`):

- **`public.provision_primary_account(p_currency_code text)`:** Idempotently creates the caller's primary active `USD` account (`NB-...`) and atomically provisions their single pre-created `default` virtual card via `_ensure_default_virtual_card`.
- **`public.is_current_user_admin()`:** Server-derived Admin capability check against `public.user_roles`.
- **`public.admin_deposit(p_target_account_number, p_amount_minor_units, p_currency_code, p_idempotency_key, p_description)`:** Locks the caller's Admin role row (`FOR SHARE`), locks the target active account (`FOR UPDATE`), checks safe-integer balance overflow, credits balance, inserts a `deposit` ledger entry attributed to `performed_by_user_id`, and returns `AdminDepositReceipt`.
- **`public.withdraw_funds(p_amount_minor_units, p_currency_code, p_idempotency_key, p_account_id, p_description)`:** Verifies account ownership (`owner_user_id = auth.uid()`), enforces active status and sufficient balance (returning available minor units in SQL `HINT` on `P0001`), debits atomically, and writes a `withdrawal` ledger row.
- **`public.transfer_funds(p_recipient_account_number, p_amount_minor_units, p_currency_code, p_idempotency_key, p_sender_account_id, p_description)`:** Resolves recipient by public `NB-...` number, rejects self-transfer (`23505` / `self_transfer`), locks both accounts in deterministic ascending internal UUID order (`FOR UPDATE`) to prevent deadlocks, writes one `public.transfers` row and two `public.transactions` legs (`transfer_debit` and `transfer_credit`) sharing the same `transfer_id`, and returns an **Option A** receipt (`recipientAccountId == null`, `recipientAccountNumber` populated).
- **`public.create_virtual_card(p_account_id, p_cardholder_name, p_idempotency_key)`:** Verifies active owned account, trims Unicode whitespace and validates a 2–64 character cardholder name without control/zero-width characters, serializes per-user creation with `pg_advisory_xact_lock`, enforces the maximum of 5 non-closed (`active` or `frozen`) custom cards, generates a unique `NV-DEMO-XXXX-XXXX` identifier, and records idempotency atomically.
- **`public.set_virtual_card_status(p_card_id, p_status, p_idempotency_key)`:** Verifies owned card and linked account via `FOR UPDATE OF vc`, rejects `closed` cards, applies idempotent `active` <-> `frozen` status transitions, and persists the SHA-256 idempotency record.

### Virtual Cards Demo-Only Security Boundaries

- **Strictly Demonstrative (Non-Payment):** Virtual cards are simulated UI/database records using synthetic `NV-DEMO-XXXX-XXXX` identifiers. They are **not** real Visa/Mastercard PANs and cannot authorize, settle, or process payments.
- **No Persisted CVV:** `public.virtual_cards` has **no CVV column**. Plaintext CVVs are never stored in PostgreSQL or returned by PostgREST/RPC payloads; the display-only 3-digit demo CVV is derived deterministically client-side in `VirtualCard` (`lib/core/domain/entities/virtual_card.dart`).
- **Auto-Masking Details:** Revealed card numbers and demo CVVs inside `CardsTabView` automatically reset to masked state when swiping to another card, creating a new card, or switching away from the Cards tab.

### Idempotency & Local vs. Cloud Deployment Status

- All five mutating RPCs (`admin_deposit`, `withdraw_funds`, `transfer_funds`, `create_virtual_card`, `set_virtual_card_status`) enforce canonical SHA-256 payload hashing and `pg_advisory_xact_lock` serialization in `public.idempotency_keys` (replays return cached responses; key reuse with different payloads raises `23505` / `idempotency_key_reused`; failed calls roll back without storing an idempotency row).
- Flutter financial and card creation dialogs (`AmountDialog`, `TransferDialog`, `AdminDepositDialog`, `CreateCardDialog`) allocate a UUID v4 idempotency key in `initState()`, reuse it on transient failure retry, and rotate it on input edit after failure. *(Each Freeze/Unfreeze tap generates a fresh UUID v4; server-side requests targeting the card's already-current status are handled as safe no-op operations, while retries using the same idempotency key replay the original response.)*
- **Local Verification vs. Hosted Cloud Deployment:** All **9 migrations** (including both Virtual Cards migrations `20261203003000_create_virtual_cards.sql` and `20261203010000_create_set_virtual_card_status_rpc.sql`) and all **4 pgTAP suites** have been applied and verified on the **local** Supabase Docker stack (`127.0.0.1:55321` / `55322`). Hosted **Supabase Cloud deployment** of the Virtual Cards migrations is a separate, explicit operational step and has **not** been executed from this repository.

---

## Admin Provisioning

Admin privileges are **never** hardcoded in migrations, seeded automatically, or self-assigned from the client:

- Roles live exclusively in `public.user_roles`, where `PUBLIC`, `anon`, and `authenticated` have zero table privileges (any client `SELECT` or `INSERT` fails with SQLSTATE `42501`).
- `is_current_user_admin()` and `admin_deposit()` query `public.user_roles` directly and ignore client-controllable JWT `user_metadata`.
- Service-role/secret keys must never be placed in Flutter source or build arguments (actively blocked by `SupabaseConfig`).

### Granting an Admin Role (LOCAL DEVELOPMENT ONLY)

After registering a user in your local Supabase instance and confirming their UUID in local Supabase Studio (`http://127.0.0.1:55323`), run the following privileged SQL against your **local** PostgreSQL database only (replace `<USER_UUID>` with the target user's UUID):

```sql
INSERT INTO public.user_roles (user_id, role)
VALUES ('<USER_UUID>'::uuid, 'admin')
ON CONFLICT (user_id, role) DO NOTHING;
```

---

## Localization & Responsive Design

### Bilingual Localization (English LTR & Arabic RTL)

- **ARB Workflow (`l10n.yaml`):** `lib/l10n/app_en.arb` (template) and `lib/l10n/app_ar.arb` generate `lib/l10n/generated/app_localizations*.dart`.
- **Live Language Switching & Persistence:** `LocaleSelectorChips` (on onboarding/auth screens) and the Account tab language selector switch between `en` (`TextDirection.ltr`) and `ar` (`TextDirection.rtl`) live without recreating `GoRouter`, persisted via `SharedPreferencesLocaleStorage` (`lib/app/providers/locale_provider.dart`).
- **Directionality Pinning:** Monetary amounts, public `NB-...` account numbers, and synthetic `NV-DEMO-XXXX-XXXX` card identifiers stay pinned LTR inside Arabic RTL layouts.

### Responsive Multi-Viewport Layout (`lib/presentation/layout/`)

`ResponsiveBreakpoints` (`lib/presentation/layout/breakpoints.dart`) defines four Material 3 viewport bands paired with `ResponsiveContentLayout` and `ResponsiveDialogContent` (`lib/presentation/layout/responsive_content.dart`):

| Viewport Band | Width Threshold | Navigation Chrome | Content Max Width | Layout Highlights |
| :--- | :--- | :--- | :--- | :--- |
| **`compact`** | `< 600px` | `FloatingCapsuleNavBar` (4 tabs) | Unconstrained (`infinity`) | Single-column scroll view; header logout icon |
| **`medium`** | `600–839px` | `NavigationRail` (`72px`, selected label) | `720px` | Desktop header refresh button; centered content |
| **`expanded`** | `840–1199px` | `NavigationRail` (`88px`, all labels + logout) | `900px` | Two-column Home layout when inner width >= `680px` |
| **`large`** | `>= 1200px` | `NavigationRail` (`88px`, all labels + logout) | `1040px` | Two-column Home layout + desktop refresh actions |

Layouts and financial/card dialogs are verified down to `320px` width and `480x320` landscape at `2.0x` text scaling.

---

## Technology Stack

| Layer | Technology / Package | Version |
| :--- | :--- | :--- |
| **Framework & Language** | Flutter / Dart | Flutter `3.50.0` (stable), Dart SDK `^3.11.1` |
| **State Management & DI** | `flutter_riverpod` | `^3.5.0` |
| **Routing & Navigation** | `go_router` | `^18.1.4` |
| **Remote Backend SDK** | `supabase_flutter` (`gotrue 2.27.3`, `postgrest 2.9.1`) | `^2.18.3` |
| **Database & SQL Testing** | PostgreSQL (via Supabase CLI) + pgTAP | 9 migrations, 4 pgTAP suites |
| **Localization & Preferences** | `flutter_localizations` (SDK), `intl`, `shared_preferences` | SDK, `^0.20.2`, `^2.5.6` |
| **Mock Persistence & Hashing** | `hive`, `hive_flutter`, `crypto` | `^2.2.3`, `^1.1.0`, `^3.0.3` |
| **UI Framework** | `material_ui` | `^1.1.0` |
| **Static Analysis, Testing & CI** | `flutter_lints`, `flutter_test` (SDK), GitHub Actions | `^6.0.0`, `.github/workflows/ci.yml` |

---

## Project Structure

```text
.github/workflows/ci.yml                        # GitHub Actions: format, analyze & test on Flutter 3.50.0
analysis_options.yaml                           # flutter_lints + strict-casts & 5 safety lints
l10n.yaml                                       # ARB localization generation config

lib/
├── main.dart                                   # Entry point, ProviderScope overrides & sanitized StartupErrorApp
├── app/
│   ├── app.dart                                # NovaBankApp MaterialApp.router (GoRouter + AppLocaleNotifier)
│   ├── app_initializer.dart                    # Mutually exclusive Mock (Hive) vs. Remote (Supabase) boot + release checks
│   ├── backend_mode.dart                       # BackendMode & AppBackendConfig (--dart-define + release enforcement)
│   ├── providers/
│   │   ├── banking_providers.dart              # Client, DataSource & Repository DI providers (4 repositories)
│   │   ├── card_providers.dart                 # CardsNotifier & ActiveAccountsNotifier (concurrency & lifecycle guards)
│   │   ├── dashboard_providers.dart            # Account, Transaction pagination & AdminCapability notifiers
│   │   ├── locale_provider.dart                # EN/AR locale state & SharedPreferences storage
│   │   └── onboarding_provider.dart            # First-launch onboarding persistence
│   └── router/
│       ├── app_router.dart                     # GoRouter configuration & resolveAppRedirect guards
│       ├── app_routes.dart                     # Typed route paths and names
│       └── auth_navigation_notifier.dart       # Auth route state sync & explicit Remote sign-out cleanup
├── core/
│   ├── constants/                              # AppConstants
│   ├── domain/
│   │   ├── currency_metadata.dart & money.dart # Exact minor-unit Money arithmetic
│   │   ├── entities/                           # User, BankAccount, BankTransaction, VirtualCard, Receipts, etc.
│   │   └── repositories/                       # AuthRepository, AccountRepository, TransactionRepository, CardRepository
│   ├── errors/                                 # Sealed Result<T> & BankingFailure hierarchy
│   ├── theme/                                  # AppColors (Nova Premium palette), AppTextStyles, AppGlassTheme, AppTheme
│   └── utils/                                  # Validators, IdempotencyKeyGenerator, AccountIdGenerator, HashHelper
├── data/
│   ├── mock_backend/                           # MockBankingApi, MockBankStore, MockBankConfig
│   ├── remote/
│   │   ├── datasources/                        # Supabase Auth, Account, Transaction & Card DataSources
│   │   └── supabase/                           # SupabaseConfig (HTTPS/host/key checks) & SupabaseErrorMapper
│   └── repositories/                           # Mock* & Supabase* implementations for all 4 repositories
├── l10n/                                       # app_en.arb, app_ar.arb, l10n.dart & generated localizations
└── presentation/
    ├── layout/                                 # ResponsiveBreakpoints, ResponsiveContentLayout, ResponsiveDialogContent
    ├── screens/
    │   ├── splash/                             # SplashScreen
    │   ├── onboarding/                         # GetStartedScreen
    │   ├── auth/                               # AuthChoiceScreen, LoginScreen, RegisterScreen
    │   ├── not_found/                          # RouteNotFoundScreen
    │   └── home/
    │       ├── dashboard_screen.dart           # 4-tab Dashboard shell (NavigationRail / FloatingCapsuleNavBar)
    │       ├── home_tab_view.dart              # Balance hero, quick actions, Cards preview, recent transactions
    │       ├── cards_tab_view.dart             # Horizontal Virtual Cards PageView carousel & actions menu
    │       ├── activity_tab_view.dart          # Keyset-paginated Activity ledger
    │       ├── account_tab_view.dart           # Account details, provisioning & language switcher
    │       └── dialogs/                        # AmountDialog, TransferDialog, AdminDepositDialog, CreateCardDialog
    ├── utils/                                  # BankingFailureMessageMapper, clipboard_helper.dart
    └── widgets/                                # BalanceHeroCard, VirtualCardDisplay, NovaCardArtwork, FloatingCapsuleNavBar, etc.

supabase/
├── config.jsonc                                # Local Supabase stack config (API 55321, DB 55322, Studio 55323)
├── migrations/                                 # 9 additive SQL migrations
│   ├── 20261125164000_create_core_banking_schema.sql
│   ├── 20261125164500_create_auth_user_profile_trigger.sql
│   ├── 20261125170200_harden_profile_username_normalization.sql
│   ├── 20261125171000_enable_banking_rls_and_privileges.sql
│   ├── 20261125212200_create_provision_primary_account_rpc.sql
│   ├── 20261126165500_create_financial_operations_rpcs.sql
│   ├── 20261126190500_revoke_direct_transfers_select.sql
│   ├── 20261203003000_create_virtual_cards.sql
│   └── 20261203010000_create_set_virtual_card_status_rpc.sql
└── tests/database/                             # 4 pgTAP suites
    ├── rls_security.test.sql
    ├── provision_primary_account.test.sql
    ├── financial_operations.test.sql
    └── virtual_cards.test.sql

test/                                           # 52 Dart test files
├── app/                                        # AppInitializer, banking/dashboard/card providers & GoRouter tests
├── core/                                       # Domain entities (incl. VirtualCard), Money, errors, theme & utils tests
├── data/                                       # Mock backend, remote datasources, config, error mapper & repo tests
├── integration/local_supabase_e2e_test.dart    # Opt-in live Local Supabase E2E tests + URL guard tests
├── l10n/                                       # EN LTR & AR RTL localization + SharedPreferences persistence tests
├── presentation/                               # Onboarding/auth, UX flows, responsive viewports, Cards & Remote dashboard tests
└── widget_test.dart                            # End-to-end Mock app shell & dialog tests
```

---

## Getting Started

### Prerequisites

- **Flutter SDK** `3.50.0` (Dart SDK `^3.11.1`)
- **Docker Desktop** & **Node.js** *(required only for Local Supabase Remote Mode, pgTAP SQL tests, and live E2E tests)*

### 1. Install Dependencies & Localization Codegen

```powershell
flutter pub get
```

Generated localization files under `lib/l10n/generated/` are committed. Whenever you modify `lib/l10n/app_en.arb` or `lib/l10n/app_ar.arb`, regenerate them with:

```powershell
flutter gen-l10n
```

### 2. Run in Default Mock Mode (Offline — No Docker / Supabase Required)

```powershell
flutter run
```

In Mock Mode, complete the **Get Started -> Auth Choice** onboarding flow and register any account to receive a pre-seeded `USD 5,000.00` checking account, an auto-created default virtual card, custom virtual card creation (up to 5 non-closed cards), freeze/unfreeze controls, simulated deposits/withdrawals, transfers to demo recipient `NB-100001`, and live English/Arabic switching.

### 3. Start Local Supabase & Apply Migrations (Remote Mode)

```powershell
npx supabase start
npx supabase migration up
```

`npx supabase migration up` applies all 9 migrations to your **local** Docker PostgreSQL database (`127.0.0.1:55322`). Deploying migrations to a hosted Supabase Cloud project is a separate, explicit step (`npx supabase db push`) and is **not** performed automatically.

Retrieve your local **publishable** (public anon) key safely without placing it in source files:

```powershell
npx supabase status
```

Copy only the **Publishable key** (`sb_publishable_...`) and replace `YOUR_LOCAL_PUBLISHABLE_KEY` in the commands below — **never** embed a `Secret` / `service_role` key in Flutter code or build flags.

### 4. Run in Remote Mode against Local Supabase (Windows PowerShell)

*(If using bash/zsh on macOS or Linux, replace trailing backticks `` ` `` with `\` or run on a single line.)*

**Desktop / Web (`http://127.0.0.1:55321`):**

```powershell
flutter run `
  --dart-define=NOVA_BANK_BACKEND=remote `
  --dart-define=SUPABASE_URL=http://127.0.0.1:55321 `
  "--dart-define=SUPABASE_ANON_KEY=YOUR_LOCAL_PUBLISHABLE_KEY"
```

**Android Emulator (`http://10.0.2.2:55321`):**

Android emulators reach the host machine's loopback interface via `10.0.2.2` during debug development:

```powershell
flutter run `
  --dart-define=NOVA_BANK_BACKEND=remote `
  --dart-define=SUPABASE_URL=http://10.0.2.2:55321 `
  "--dart-define=SUPABASE_ANON_KEY=YOUR_LOCAL_PUBLISHABLE_KEY"
```

> **Note:** Local Supabase (`supabase/config.jsonc`, `enable_confirmations: false`, HTTP loopback URLs including `10.0.2.2`) is strictly for debug/local development.

### 5. Release Build Configuration

Release builds enforce `NOVA_BANK_BACKEND=remote`, an `https://` `SUPABASE_URL`, a non-local host, and a publishable `SUPABASE_ANON_KEY`:

```powershell
flutter build apk --release `
  --dart-define=NOVA_BANK_BACKEND=remote `
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co `
  "--dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY"
```

---

## Testing, Static Analysis & CI

| Suite | Command | Prerequisites | Latest Verified Result |
| :--- | :--- | :--- | :--- |
| **Formatting Check** | `dart format --output=none --set-exit-if-changed .` | Dart SDK | Matches CI check (`0` unformatted files) |
| **Static Analysis** | `flutter analyze` | Flutter SDK | **0 issues** (`strict-casts: true` + 5 lints in `analysis_options.yaml`) |
| **Offline Flutter Suite** (`52` test files) | `flutter test --reporter compact` | Flutter SDK (offline) | **523 passed, 8 skipped, 0 failed** *(8 skipped = opt-in E2E below)* |
| **PostgreSQL pgTAP** (`4` SQL suites) | `npx supabase test db` | Local Supabase running (`127.0.0.1:55322`) | **224 local assertions passed** *(includes 65 Virtual Cards assertions in `virtual_cards.test.sql`)* |
| **Opt-In Local Supabase Dart E2E** | `flutter test --reporter compact --dart-define=NOVA_BANK_RUN_LOCAL_E2E=true test/integration/local_supabase_e2e_test.dart` | Local Supabase running (`127.0.0.1:55321`) | Covers Auth, Accounts, Transactions & Transfers *(see note below)* |

- **Virtual Cards Live Local Verification Note:** `test/integration/local_supabase_e2e_test.dart` currently automates Auth, Accounts, Transactions, and Transfers against local Supabase. Virtual Cards real HTTP/PostgREST verification (22/22 assertions) and live Android emulator multi-user Remote E2E testing were performed separately against the local Supabase stack and are not yet part of that Dart E2E file.
- **GitHub Actions CI (`.github/workflows/ci.yml`):** Automatically runs `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, and `flutter test --reporter compact` using Flutter `3.50.0` on every push and pull request.

---

## Limitations and Disclaimer

- **Simulation Only:** Nova Bank does not perform real-money settlement, interbank transfers, or card-network authorization, and is not a licensed bank or regulated financial service.
- **Demo Virtual Cards Only:** Virtual cards (`NV-DEMO-XXXX-XXXX`) and their client-derived demo CVVs are synthetic placeholders and cannot be used for real-world payments or external merchants.
- **Mock Storage Limitations:** Mock Mode persists simulated state in local Hive storage (`mock_bank_state`) using unsalted SHA-256 (`HashHelper`) for offline simulation only — it is **not** encrypted or intended for real credentials or financial data.
- **Local Supabase vs. Hosted Production:** Local Supabase settings (`enable_confirmations: false`, local Docker DB, HTTP loopback) are strictly for development, and the Virtual Cards migrations remain local-verified until explicitly deployed to a hosted Supabase project. A real production rollout would additionally require hosted HTTPS Supabase with email confirmations enabled, MFA/step-up auth, rate limiting/fraud monitoring, immutable audit/archival controls, automated deployment/release pipelines, and formal security & regulatory compliance reviews.

---

## License

MIT License — Copyright (c) 2026 Axion Digital. See [LICENSE](LICENSE) for full terms.
