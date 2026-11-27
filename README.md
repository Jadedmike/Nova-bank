# Nova Bank

A full-stack **Flutter + Supabase + PostgreSQL** banking simulation engineered with Clean Architecture, Riverpod dependency injection, dual Mock/Remote backend isolation, Row Level Security (RLS), atomic `SECURITY DEFINER` financial RPCs, and a Navy & Cyan glassmorphic UI.

> **Disclaimer:** Nova Bank is a portfolio banking simulation built for software engineering evaluation. It is **not** a licensed financial institution, does not connect to real payment rails, and does not process real money or settlements.

---

## Table of Contents

- [Project Overview](#project-overview)
- [Key Engineering Highlights](#key-engineering-highlights)
- [Architecture](#architecture)
- [Backend Modes (Mock vs. Remote)](#backend-modes-mock-vs-remote)
- [Authentication and Session Handling](#authentication-and-session-handling)
- [Database and Financial Security](#database-and-financial-security)
- [Admin Provisioning](#admin-provisioning)
- [Technology Stack](#technology-stack)
- [Project Structure](#project-structure)
- [Getting Started (Windows PowerShell)](#getting-started-windows-powershell)
- [Testing and Quality](#testing-and-quality)
- [Screenshots](#screenshots)
- [Limitations and Disclaimer](#limitations-and-disclaimer)
- [License](#license)

---

## Project Overview

Nova Bank models end-to-end personal banking workflows across two isolated backends that share a single backend-agnostic Domain layer:

- **Onboarding & Authentication:** Email/password registration (including email-confirmation handling), login, logout, and automatic session restoration on restart.
- **Primary Account Lifecycle:** Explicit primary account provisioning (`NB-...` public account numbers), balance display, and account details with one-tap **Copy Account Number** on both the Dashboard and Account tabs.
- **Financial Operations:** Admin-only deposits (in Remote Mode), customer withdrawals, and customer-to-customer transfers by public account number with canonical idempotency protection.
- **Transaction Ledger:** Deterministic, keyset-paginated activity history (`created_at DESC, id DESC`) with cross-user isolation.

---

## Key Engineering Highlights

- **Dual Mock / Remote Architecture:** Explicit compile-time backend selection (`NOVA_BANK_BACKEND=mock|remote`) with strict isolation — Remote Mode never falls back silently to Mock Mode.
- **Clean Architecture & Riverpod (`^3.5.0`):** Pure Domain contracts (`User`, `BankAccount`, `BankTransaction`, `TransferReceipt`, `AdminDepositReceipt`, `Money`, `Result<T>`, `BankingFailure`) with zero Supabase or Hive SDK imports.
- **Supabase Email Authentication:** Refresh-capable session restoration (`auth.getSession()`), narrow unrecoverable-session classification, and stale-response guards across Riverpod notifiers.
- **PostgreSQL RLS & `SECURITY DEFINER` RPCs:** Zero direct client writes on financial tables; all balance mutations run inside atomic, `search_path = ''`, `postgres`-owned PostgreSQL RPCs.
- **Canonical Idempotency:** UUID idempotency keys paired with SHA-256 canonical payload hashes and `pg_advisory_xact_lock` serialization prevent duplicate debits/credits under retries and reject key reuse with altered payloads.
- **Exact Integer Minor-Unit Arithmetic (`Money`):** Safe integer minor units (`0` to `9007199254740991`, `0–4` fractional digits) with zero floating-point arithmetic.
- **Transfer Privacy (Option A):** Remote transfer receipts omit the recipient's internal account UUID (`recipientAccountId == null`) and expose only the public account number (`NB-...`), while direct client `SELECT` on `public.transfers` is revoked.
- **Trusted Out-of-Band Admin Authorization:** Database-controlled `public.user_roles` table (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`), `FOR SHARE` row locking during `admin_deposit`, and zero trust in client-editable JWT metadata.
- **Navy & Cyan Glassmorphic UI:** Custom `AppTheme.darkTheme` + `AppGlassTheme` (`ThemeExtension`), responsive down to `320px` width at `2.0x` text scale, with a shared Copy Account Number action on Dashboard and Account screens.

---

## Architecture

Nova Bank separates **Presentation**, **Application DI (Riverpod)**, **Domain Contracts**, and **Data Implementations**. In Remote Mode, read paths query RLS-enforced PostgREST views/tables directly, whereas every state-changing financial operation executes through a PostgreSQL `SECURITY DEFINER` RPC:

```mermaid
flowchart TD
    UI["Presentation Layer\n(Screens, Widgets, Failure Mapper, Clipboard Helper)"] --> Providers["Application DI & State\n(Riverpod: banking_providers & dashboard_providers)"]
    Providers --> Domain["Domain Layer (Pure Dart)\n(Entities, Money, Result/BankingFailure, Repository Interfaces)"]

    MockRepo["Mock Repositories\n(MockAuth / MockAccount / MockTransaction)"] --> Domain
    MockRepo --> MockApi["MockBankingApi + MockBankStore\n(Local Hive Box: mock_bank_state)"]

    RemoteRepo["Supabase Repositories\n(SupabaseAuth / SupabaseAccount / SupabaseTransaction)"] --> Domain
    RemoteRepo --> RemoteDS["Supabase DataSources + SupabaseErrorMapper"]
    RemoteDS --> SupaAuth["Supabase Auth (GoTrue)\n(SignUp, SignIn, SignOut, getSession Refresh)"]
    RemoteDS --> PostgREST["PostgREST RLS-Enforced Reads\n(public.bank_accounts, public.transactions)"]
    RemoteDS --> RPCs["PostgreSQL SECURITY DEFINER RPCs\n(provision_primary_account, is_current_user_admin,\nadmin_deposit, withdraw_funds, transfer_funds)"]
    PostgREST --> PG["PostgreSQL Database\n(RLS, CHECK Constraints, Advisory Locks, Idempotency)"]
    RPCs --> PG
```

---

## Backend Modes (Mock vs. Remote)

Backend selection is controlled via `--dart-define=NOVA_BANK_BACKEND=mock|remote` in `lib/app/backend_mode.dart` and initialized once at startup in `lib/app/app_initializer.dart`:

| Capability | Mock Mode (`NOVA_BANK_BACKEND=mock`, default) | Remote Mode (`NOVA_BANK_BACKEND=remote`) |
| :--- | :--- | :--- |
| **Persistence** | Local Hive box (`mock_bank_state`) | Supabase Auth + PostgreSQL |
| **External Dependencies** | None (works 100% offline) | Local or hosted Supabase instance |
| **Account Provisioning** | Auto-created on registration (`USD 5,000.00` demo balance) | Explicit `provision_primary_account` RPC (`USD 0.00`) |
| **Deposits** | Simulated self-deposit enabled for demo | Restricted to database-verified Admins (`admin_deposit` RPC) |
| **Startup Failure Behavior** | Throws `StateError` → renders `StartupErrorApp` | Validates `SupabaseConfig` eagerly → renders `StartupErrorApp` (never falls back to Mock) |

### Release-Mode Configuration Safety (`SupabaseConfig`)

`lib/data/remote/supabase/supabase_config.dart` enforces strict startup validation when `requireHttps == kReleaseMode` (`true` in release builds):

- Requires an `https://` scheme for remote endpoints.
- Rejects local/non-routable development hosts over both `http` and `https` using canonical byte-level IP parsing (`Uri.parseIPv4Address` / `Uri.parseIPv6Address`) and hostname normalization: `localhost` (including trailing-dot forms like `localhost.`), `127.0.0.0/8`, `0.0.0.0`, `::`, `::1`, IPv4-mapped IPv6 local equivalents (`::ffff:127.0.0.1`, etc.), and Android emulator host `10.0.2.2`.
- Actively rejects embedded `sb_secret_` keys and legacy JWTs containing `role == "service_role"`, redacting sensitive values (`[REDACTED]`) from error output.

---

## Authentication and Session Handling

- **Registration & Email Confirmation:** `SupabaseAuthRepository.register()` returns a sealed `RegistrationResult` (`RegistrationAuthenticated` when a session is issued immediately, or `RegistrationConfirmationRequired` when email confirmation is enabled without enumerating existing accounts). Local development (`supabase/config.jsonc`) sets `enable_confirmations: false` for frictionless local testing.
- **Login & Logout:** Delegates to GoTrue `signInWithPassword` / `signOut`; passwords and session tokens never cross into Domain entities or logs.
- **Session Restoration:** `SupabaseAuthDataSource.getCurrentUser()` awaits `_client.auth.getSession()`, allowing GoTrue to refresh expired-but-refreshable persisted sessions on restart. Only explicit unrecoverable session/refresh codes (`refresh_token_not_found`, `refresh_token_already_used`, `invalid_refresh_token`, `invalid_grant`, `session_expired`, `session_not_found`, `bad_jwt`, or refresh-specific `validation_failed`) return `null`; transient network, socket, timeout, HTTP `404`/`408`/`429`/`5xx`, and API-key `401`/`403` errors propagate cleanly to the UI.
- **Stale Async Response Protection:** `AccountDashboardNotifier`, `TransactionHistoryNotifier`, and `AdminCapabilityNotifier` guard every async write with monotonic `_requestId` counters and `authSessionEpochProvider` (bumped on login/registration), plus explicit `.clear()` calls on logout or `UnauthenticatedFailure`, preventing late responses from a prior user session from overwriting newer state.

---

## Database and Financial Security

### Schema & Row Level Security

Seven additive migrations in `supabase/migrations/` define and harden six `public` tables — **all with RLS enabled**:

| Table | Purpose | Direct Client Access (`authenticated`) |
| :--- | :--- | :--- |
| `public.profiles` | User profile (auto-created by `on_auth_user_created` trigger on `auth.users`) | `SELECT` own row, `UPDATE (username)` own row only |
| `public.bank_accounts` | Primary customer accounts (`NB-[0-9]{6,}`, `balance_minor_units` `0..9007199254740991`) | `SELECT` own accounts only (no direct writes) |
| `public.transactions` | Immutable ledger entries (`deposit`, `withdrawal`, `transfer_debit`, `transfer_credit`, `performed_by_user_id`) | `SELECT` own account transactions only, keyset-indexed on `(account_id, created_at DESC, id DESC)` |
| `public.transfers` | Parent transfer records linking two ledger legs (`sender_account_id <> recipient_account_id`) | **Revoked** (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`) for Option A counterparty UUID privacy |
| `public.user_roles` | Trusted database-controlled Admin role assignments (`role IN ('admin')`) | **Revoked** (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`) |
| `public.idempotency_keys` | Durable per-`(user_id, operation, idempotency_key)` SHA-256 request hashes & cached responses | **Revoked** (`REVOKE ALL` from `PUBLIC`, `anon`, `authenticated`) |

### Financial RPCs (`SECURITY DEFINER`, `OWNER TO postgres`, `SET search_path = ''`)

All financial mutations are granted `EXECUTE` to `authenticated` only (revoked from `PUBLIC` and `anon`):

- **`public.provision_primary_account(p_currency_code text)`:** Idempotently creates the caller's primary active `USD` account with a unique `NB-...` public account number.
- **`public.is_current_user_admin()`:** Server-derived Admin capability check against `public.user_roles`.
- **`public.admin_deposit(p_target_account_number, p_amount_minor_units, p_currency_code, p_idempotency_key, p_description)`:** Locks the caller's Admin role row (`FOR SHARE`), locks the target active account (`FOR UPDATE`), checks safe-integer balance overflow, credits balance, inserts a `deposit` ledger entry attributed to `performed_by_user_id`, and returns `AdminDepositReceipt`.
- **`public.withdraw_funds(p_amount_minor_units, p_currency_code, p_idempotency_key, p_account_id, p_description)`:** Verifies account ownership (`owner_user_id = auth.uid()`), enforces active status and sufficient balance (returning available minor units in SQL `HINT` on `P0001`), debits atomically, and writes a `withdrawal` ledger row.
- **`public.transfer_funds(p_recipient_account_number, p_amount_minor_units, p_currency_code, p_idempotency_key, p_sender_account_id, p_description)`:** Resolves recipient by public `NB-...` number, rejects self-transfer (`23505` / `self_transfer`), locks both accounts in deterministic ascending internal UUID order (`FOR UPDATE`) to prevent deadlocks, writes one `public.transfers` row and two `public.transactions` legs (`transfer_debit` and `transfer_credit`) sharing the same `transfer_id`, and returns an **Option A** receipt (`recipientAccountId == null`, `recipientAccountNumber` populated).

### Idempotency & Monetary Arithmetic

- Each financial mutation RPC (`admin_deposit`, `withdraw_funds`, `transfer_funds`) uses an idempotency key and canonical SHA-256 payload hash, serialized through `pg_advisory_xact_lock`. Replaying the same key with the same payload returns the original stored receipt without executing the mutation again; reusing the same key with a different payload is rejected (`23505` / `idempotency_key_reused`).
- Flutter dialogs generate a UUID v4 idempotency key per open dialog (`IdempotencyKeyGenerator`) and reuse it on retry.
- `Money` stores integer minor units (`bigint` in PostgreSQL, `int` in Dart) bounded to `9007199254740991` with `0–4` fractional digits (`USD` / `2` fractional digits enforced by Remote RPCs).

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

## Technology Stack

| Layer | Technology / Package | Version |
| :--- | :--- | :--- |
| **Framework & Language** | Flutter / Dart | Flutter `3.50.0` (stable), Dart SDK `^3.11.1` |
| **State Management & DI** | `flutter_riverpod` | `^3.5.0` |
| **Remote Backend SDK** | `supabase_flutter` (`gotrue 2.27.3`, `postgrest 2.9.1`) | `^2.18.3` |
| **Database & SQL Testing** | PostgreSQL (via Supabase CLI) + pgTAP | Local Supabase stack |
| **Mock Persistence** | `hive`, `hive_flutter` | `^2.2.3`, `^1.1.0` |
| **UI & Styling** | `material_ui`, `cupertino_icons` | `^1.1.0`, `^1.0.8` |
| **Hashing (Mock Mode)** | `crypto` | `^3.0.3` |
| **Linting & Testing** | `flutter_lints`, `flutter_test` | `^6.0.0` |

---

## Project Structure

```text
lib/
├── main.dart                                   # Entry point, ProviderScope overrides & StartupErrorApp
├── app/
│   ├── app.dart                                # NovaBankApp MaterialApp & AppTheme
│   ├── app_initializer.dart                    # Mutually exclusive Mock (Hive) vs. Remote (Supabase) boot
│   ├── backend_mode.dart                       # BackendMode & AppBackendConfig (--dart-define)
│   └── providers/
│       ├── banking_providers.dart              # Client, DataSource & Repository DI providers
│       └── dashboard_providers.dart            # Account, Transaction pagination & AdminCapability notifiers
├── core/
│   ├── constants/                              # AppConstants
│   ├── domain/                                 # Money, CurrencyMetadata, entities/, repositories/
│   ├── errors/                                 # Sealed Result<T> & BankingFailure hierarchy
│   ├── theme/                                  # AppColors, AppTextStyles, AppGlassTheme, AppTheme
│   └── utils/                                  # Validators, IdempotencyKeyGenerator, AccountIdGenerator, HashHelper
├── data/
│   ├── mock_backend/                           # MockBankingApi, MockBankStore, MockBankConfig
│   ├── remote/
│   │   ├── datasources/                        # SupabaseAuth / SupabaseAccount / SupabaseTransaction DataSources
│   │   └── supabase/                           # SupabaseConfig & SupabaseErrorMapper
│   └── repositories/                           # Mock*Repository & Supabase*Repository implementations
└── presentation/
    ├── screens/
    │   ├── splash/                             # SplashScreen (session check & routing)
    │   ├── auth/                               # LoginScreen, RegisterScreen
    │   └── home/                               # DashboardScreen, ActivityTabView, AccountTabView
    ├── utils/                                  # BankingFailureMessageMapper, clipboard_helper.dart
    └── widgets/                                # BalanceHeroCard, ActionTileButton, TransactionListTile, GlassContainer, etc.

supabase/
├── config.jsonc                                # Local Supabase stack config (API 55321, DB 55322, Studio 55323)
├── migrations/
│   ├── 20261125164000_create_core_banking_schema.sql
│   ├── 20261125164500_create_auth_user_profile_trigger.sql
│   ├── 20261125170200_harden_profile_username_normalization.sql
│   ├── 20261125171000_enable_banking_rls_and_privileges.sql
│   ├── 20261125212200_create_provision_primary_account_rpc.sql
│   ├── 20261126165500_create_financial_operations_rpcs.sql
│   └── 20261126190500_revoke_direct_transfers_select.sql
└── tests/database/
    ├── rls_security.test.sql                   # Table RLS, grants, transfers privacy & signup trigger tests
    ├── provision_primary_account.test.sql      # Primary account provisioning RPC tests
    └── financial_operations.test.sql           # Admin auth, deposit, withdraw, transfer & idempotency tests

test/                                           # 41 Dart test files
├── app/                                        # Initializer, banking & dashboard provider tests
├── core/                                       # Domain entities, Money, errors, theme & utils tests
├── data/                                       # Mock backend, remote datasources, config, error mapper & repo tests
├── integration/local_supabase_e2e_test.dart    # Opt-in live Local Supabase E2E suite + URL guard tests
├── presentation/                               # Widget primitives, tab views, failure mapper & Remote UI tests
└── widget_test.dart                            # App Shell & end-to-end Mock widget tests
```

---

## Getting Started (Windows PowerShell)

### Prerequisites

- **Flutter SDK** (`3.50.0` / Dart `^3.11.1`)
- **Docker Desktop** & **Node.js** (required only for Local Supabase Remote Mode, pgTAP, and live E2E tests)

### 1. Install Dependencies

```powershell
flutter pub get
```

### 2. Run in Default Mock Mode (No Docker / Supabase Required)

```powershell
flutter run
```

In Mock Mode, register any account to receive a pre-seeded `USD 5,000.00` checking account and test deposits, withdrawals, and transfers to demo recipient `NB-100001`.

### 3. Start Local Supabase & Apply Migrations (Remote Mode)

```powershell
npx supabase start
npx supabase migration up
```

Retrieve your local **publishable** (public anon) key safely without hardcoding it in source files:

```powershell
npx supabase status
```

Copy only the **Publishable key** (`sb_publishable_...`) and replace `YOUR_LOCAL_PUBLISHABLE_KEY` in the commands below with that value — **never** use or embed the `Secret` / `service_role` key in Flutter.

### 4. Run in Remote Mode (Desktop / Web against Local Supabase)

```powershell
flutter run `
  --dart-define=NOVA_BANK_BACKEND=remote `
  --dart-define=SUPABASE_URL=http://127.0.0.1:55321 `
  "--dart-define=SUPABASE_ANON_KEY=YOUR_LOCAL_PUBLISHABLE_KEY"
```

### 5. Run in Remote Mode on Android Emulator

Android emulators reach the host machine's loopback interface via `10.0.2.2`:

```powershell
flutter run `
  --dart-define=NOVA_BANK_BACKEND=remote `
  --dart-define=SUPABASE_URL=http://10.0.2.2:55321 `
  "--dart-define=SUPABASE_ANON_KEY=YOUR_LOCAL_PUBLISHABLE_KEY"
```

> **Note:** Local Supabase (`supabase/config.jsonc`, `enable_confirmations: false`, HTTP loopback URLs) is strictly for local development and testing — it is **not** a production configuration. Release builds automatically reject local/non-routable hosts and non-HTTPS URLs.

---

## Testing and Quality

| Suite | Command (PowerShell) | Prerequisites | Verified Result |
| :--- | :--- | :--- | :--- |
| **Static Analysis** | `flutter analyze` | Flutter SDK | **0 issues** (verified on `b52cea8`) |
| **Offline Flutter Suite** (41 test files: unit, domain, repos, providers, widgets, Remote UI, URL guard) | `flutter test --reporter compact` | Flutter SDK (offline) | **396 passed, 8 skipped** (verified on `b52cea8`; opt-in E2E skipped by default) |
| **Opt-In Local Supabase E2E** (URL guard + 8 live Auth/RLS/RPC scenarios with UUID-scoped cleanup) | `flutter test --reporter compact --dart-define=NOVA_BANK_RUN_LOCAL_E2E=true test/integration/local_supabase_e2e_test.dart` | Local Supabase running (`127.0.0.1:55321`) + Docker (`supabase_db_NOVA_BANK`) | **10 passed, 0 residual rows** (previously verified on `2fec535`; no backend/E2E changes in `b52cea8`) |
| **PostgreSQL pgTAP** (3 SQL test suites) | `npx supabase test db` | Local Supabase running (`127.0.0.1:55322`) | **159 tests passed** across 3 files (previously verified on `2fec535`; no SQL changes in `b52cea8`) |
| **Formatting & Diff Hygiene** | `dart format --output=none --set-exit-if-changed lib test; git diff --check` | Dart / Git | Clean |

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="pics/Splash%20Screen.png" alt="Nova Bank Splash Screen checking active session" width="220" /><br />
      <sub><b>Splash Screen</b></sub>
    </td>
    <td align="center">
      <img src="pics/Login%20Register.png" alt="Nova Bank Login Screen with frosted glass card" width="220" /><br />
      <sub><b>Login</b></sub>
    </td>
    <td align="center">
      <img src="pics/Dashboard.png" alt="Nova Bank Home Dashboard showing balance hero card and quick actions" width="220" /><br />
      <sub><b>Home Dashboard</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="pics/Transfer.png" alt="Nova Bank Transfer dialog over Home Dashboard" width="220" /><br />
      <sub><b>Transfer Dialog</b></sub>
    </td>
    <td align="center">
      <img src="pics/Activity.png" alt="Nova Bank Activity tab showing chronological transaction history" width="220" /><br />
      <sub><b>Activity History</b></sub>
    </td>
    <td align="center">
      <img src="pics/Account.png" alt="Nova Bank Account Overview showing account details" width="220" /><br />
      <sub><b>Account Overview</b></sub>
    </td>
  </tr>
</table>

> **Note:** These screenshots were captured in **Mock Mode** (simulated local ledger). **Remote Mode** additionally supports explicit primary account provisioning (`Create Primary Account`), server-derived **Admin Deposit**, and keyset-paginated Supabase transaction history.

---

## Limitations and Disclaimer

- **Simulation Only:** Nova Bank does not perform real-money settlement, interbank transfers, or payment-network integration, and is not a licensed bank or regulated financial service.
- **Mock Storage Limitations:** Mock Mode persists simulated state in local Hive storage (`mock_bank_state`) using unsalted SHA-256 (`HashHelper`) for local simulation only — it is **not** encrypted or suitable for production credentials or financial data.
- **Local Supabase vs. Production:** Local Supabase settings (`enable_confirmations: false`, local Docker DB, HTTP loopback) are intended strictly for development. A real production deployment would additionally require hosted HTTPS Supabase with email confirmations enabled, MFA/step-up auth, rate limiting/fraud monitoring, immutable audit/archival controls, CI/CD pipelines, and formal security & regulatory compliance reviews.

---

## License

MIT License — Copyright (c) 2026 Axion Digital. See [LICENSE](LICENSE) for full terms.
