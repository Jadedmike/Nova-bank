# Nova Bank

A Flutter banking simulation and portfolio project demonstrating Clean Architecture, Riverpod state management, Hive-backed local persistence, exhaustive failure handling, and a Navy & Cyan design system with restrained Glassmorphism.

> **Disclaimer:** Nova Bank is a local banking simulation built for engineering portfolio evaluation. It does not connect to real banking APIs or process real financial transactions.

---

## Project Overview

Nova Bank models core personal banking workflows end-to-end—onboarding, authentication, session persistence, balance tracking, deposits, withdrawals, transfers, and transaction ledger history—without external backend dependencies. The project emphasizes predictable state transitions, integer minor-unit currency arithmetic (`Money`), compile-time exhaustive failure mapping, and deterministic widget and unit testability.

---

## Features

- **Authentication & Onboarding:** User registration and login with client-side and backend validation (`Validators`), password visibility toggle, and duplicate-submission guards.
- **Persistent Local Session:** Splash screen session detection via `MockBankingApi.getCurrentUser()` and `hasRegisteredUsers()`, routing directly to Dashboard, Login, or Register, with recoverable storage-error retry.
- **Home Dashboard & Balance Hero:** Displays formatted `Money` balances (`USD 5,000.00` initial demo balance) with `tabularFigures` typography, currency badge, and account ID.
- **Deposit, Withdraw & Transfer Simulation:** Modal dialogs with decimal/text input handling, positive-amount and recipient validation, insufficient-funds and self-transfer protection, and automatic cross-tab state refresh.
- **Activity & Account Tabs:** `IndexedStack` + Material 3 `NavigationBar` shell preserving scroll positions across Home, Activity (newest-first `SliverList`), and Account details without duplicate repository reads.
- **Session Expiration Handling:** `UnauthenticatedFailure` on initial load or mutations triggers single-shot redirection to `LoginScreen` with user-facing feedback.
- **Navy & Cyan Glassmorphism:** Custom `AppTheme.darkTheme` with `AppGlassTheme` (`ThemeExtension`), `AmbientBackground`, and `GlassContainer` (`BackdropFilter` restricted to static hero/card surfaces with `enableBlur` fallback; zero blur inside scrolling list rows).

---

## Architecture

Nova Bank follows a layered Clean Architecture structure where **Presentation** depends on **Domain** contracts and **Data** implements those contracts, wired at startup through **Riverpod** overrides.

```mermaid
flowchart LR
    UI["Presentation Layer\nScreens & Widgets (ConsumerStatefulWidget)"] --> Providers["Riverpod Providers\n(banking_providers.dart)"]
    UI --> Mapper["BankingFailureMessageMapper"]
    Providers --> Contracts["Domain Layer\nEntities, Money, Result, Repository Contracts"]
    Data["Data Layer\nMock Repositories + MockBankingApi"] --> Contracts
    Data --> Store["MockBankStore\n(Hive Box: mock_bank_state)"]
    Init["AppInitializer.init()"] --> Store
    Init --> Providers
```

- **Presentation Layer (`lib/presentation/`):** Stateful/stateless screens and reusable UI primitives (`BalanceHeroCard`, `ActionTileButton`, `TransactionListTile`, `DashboardTabHeader`, `GlassContainer`, `AmbientBackground`, `CustomTextField`, `PrimaryButton`), plus exhaustive `BankingFailureMessageMapper`.
- **Domain Layer (`lib/core/`):** Immutable entities (`User`, `BankAccount`, `BankTransaction`, `TransferReceipt`), `Money` (integer minor-unit arithmetic) & `CurrencyMetadata`, `Result<T, BankingFailure>` sealed hierarchy, and abstract repository contracts (`AuthRepository`, `AccountRepository`, `TransactionRepository`).
- **Data Layer (`lib/data/`):** Repository implementations delegating to `MockBankingApi`, which executes atomic state updates against `MockBankStore` persisted in Hive.

---

## Technology Stack

| Category | Technology |
| :--- | :--- |
| **Framework & Language** | Flutter `3.50.0` (stable), Dart `3.14.0` (`sdk: ^3.11.1`) |
| **State Management** | `flutter_riverpod` (`^3.5.0`) |
| **Local Persistence** | `hive` (`^2.2.3`), `hive_flutter` (`^1.1.0`) |
| **UI & Icons** | Material 3 (`material_ui: ^1.1.0`), `cupertino_icons` (`^1.0.8`) |
| **Hashing (Simulation)** | `crypto` (`^3.0.3`) |
| **Linting & Testing** | `flutter_lints` (`^6.0.0`), `flutter_test` |

---

## Project Structure

```text
lib/
├── main.dart                          # App entry point & ProviderScope override
├── app/
│   ├── app.dart                       # NovaBankApp MaterialApp & AppTheme
│   ├── app_initializer.dart           # Hive initialization & MockBankConfig seeding
│   └── providers/                     # Riverpod providers for API & repositories
├── core/
│   ├── constants/                     # AppConstants (Hive box name)
│   ├── domain/                        # Entities, Money, CurrencyMetadata, repositories
│   ├── errors/                        # Result<T> & BankingFailure hierarchy
│   ├── theme/                         # AppColors, AppTextStyles, AppGlassTheme, AppTheme
│   └── utils/                         # Validators, AccountIdGenerator, HashHelper
├── data/
│   ├── mock_backend/                  # MockBankingApi, MockBankStore, MockBankConfig
│   └── repositories/                  # MockAuthRepository, MockAccountRepository, MockTransactionRepository
└── presentation/
    ├── screens/
    │   ├── splash/                    # SplashScreen
    │   ├── auth/                      # LoginScreen, RegisterScreen
    │   └── home/                      # DashboardScreen, ActivityTabView, AccountTabView
    ├── utils/                         # BankingFailureMessageMapper
    └── widgets/                       # Shared glass & banking UI primitives

test/
├── app/                               # Initializer & provider tests
├── core/                              # Domain, Money, errors, theme contrast & utils tests
├── data/                              # Mock backend, store & repository tests
├── helpers/                           # Shared test helpers
├── presentation/                      # Widget primitive, failure mapper & tab view tests
└── widget_test.dart                   # End-to-end screen & App Shell integration tests
```

---

## Demo Instructions

No pre-registered personal credentials are required:

1. Launch the app—if no users are registered yet, `SplashScreen` routes to **Register**.
2. Create an account (username: at least 3 characters; password: at least 6 characters).
3. Registration automatically provisions a checking account with **`USD 5,000.00`** and signs you in.
4. On **Home**, test:
   - **Deposit** and **Withdraw** with valid and invalid amounts.
   - **Transfer** using the pre-seeded demo recipient Account ID **`NB-100001`** (initial balance `USD 1,000.00`).
5. Switch between **Home**, **Activity**, and **Account** to inspect newest-first transaction history and account metadata.
6. Tap **Logout** in the header and log back in with the credentials you created, or restart the app to verify persisted Hive state.

---

## Installation & Development

```bash
# Install dependencies
flutter pub get

# Run static analysis
flutter analyze

# Run the full test suite
flutter test

# Launch on a connected device or emulator
flutter run
```

---

## Testing

The test suite spans `24` test files across unit, repository, provider, theme/contrast, widget primitive, and screen integration layers:

- **Domain & Core:** `Money` integer arithmetic, `CurrencyMetadata`, entity validation, `Result`, `BankingFailure`, `Validators`, `AccountIdGenerator`, `HashHelper`.
- **Theme & Accessibility:** `AppColors` WCAG AA contrast ratio checks, `AppGlassTheme` (`copyWith`, `lerp`, equality), `AppTheme.darkTheme` registration.
- **Data & Providers:** `MockBankStore` persistence, `MockBankingApi` auth/ledger/transfer atomicity, repository contracts, `AppInitializer`, and Riverpod provider wiring.
- **Presentation & Integration:** `GlassContainer` / `AmbientBackground` blur and fallback behavior, `320px` + `2.0x` text-scale responsiveness, keyboard `viewInsets` scrolling, `IndexedStack` scroll preservation, zero duplicate repository reads on tab switches, deposit propagation, and single-shot session-expiration routing.

Latest verified run: `flutter test` (**240 passing tests**, 0 failures) and `flutter analyze` (**0 issues**).

---

## Security & Limitations

- **Portfolio Simulation Only:** Nova Bank is not a real banking service, does not connect to live banking APIs, and handles no real money or financial settlements.
- **Local Unencrypted Storage:** Hive stores simulated state locally in `mock_bank_state` without hardware-backed encryption or banking-grade data-at-rest protection.
- **Mock Authentication:** `MockBankingApi` uses unsalted SHA-256 (`HashHelper.hashPassword`) strictly for local simulation and is **not** suitable for production authentication.
- **Production Requirements:** A production banking application would require TLS-pinned backend APIs, server-side authorization and ledger enforcement, salted memory-hard password hashing (e.g., Argon2id) or OIDC/OAuth2 + MFA, encrypted secure storage, and regulatory/audit controls.

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="pics/Splash%20Screen.png" alt="Nova Bank Splash Screen checking local session" width="220" /><br />
      <sub><b>Splash Screen</b></sub>
    </td>
    <td align="center">
      <img src="pics/Login%20Register.png" alt="Nova Bank Login Screen with frosted glass form card" width="220" /><br />
      <sub><b>Login</b></sub>
    </td>
    <td align="center">
      <img src="pics/Dashboard.png" alt="Nova Bank Home Dashboard showing USD 6,000.00 balance and quick actions" width="220" /><br />
      <sub><b>Home Dashboard</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="pics/Transfer.png" alt="Nova Bank Transfer dialog over Home Dashboard" width="220" /><br />
      <sub><b>Transfer Dialog</b></sub>
    </td>
    <td align="center">
      <img src="pics/Activity.png" alt="Nova Bank Activity History showing outgoing USD 1,000.00 transfer" width="220" /><br />
      <sub><b>Activity History</b></sub>
    </td>
    <td align="center">
      <img src="pics/Account.png" alt="Nova Bank Account Overview showing Account ID, Owner ID, Currency, and Balance" width="220" /><br />
      <sub><b>Account Overview</b></sub>
    </td>
  </tr>
</table>

> **Note:** The screenshots show both sides of a simulated transfer between two demo accounts in the local mock backend (not real banking operations). The Dashboard screenshot shows the recipient account after receiving `USD 1,000.00` (balance: `USD 6,000.00`), while the Transfer, Activity, and Account screenshots show the sender account after sending `USD 1,000.00` (balance: `USD 4,000.00`).
