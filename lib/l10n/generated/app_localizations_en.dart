// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get startupErrorTitle => 'Startup Error';

  @override
  String get startupErrorGeneric =>
      'Unable to initialize the configured backend. Please verify your startup configuration and network connectivity.';

  @override
  String get startupErrorReleaseGeneric =>
      'Unable to start Nova Bank right now. Please check your connection and restart the app.';

  @override
  String get retry => 'Retry';

  @override
  String get refresh => 'Refresh';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get send => 'Send';

  @override
  String get loading => 'Loading...';

  @override
  String get logout => 'Logout';

  @override
  String get checkingSession => 'Checking session...';

  @override
  String get login => 'Login';

  @override
  String get loginSubtitle => 'Login to your account';

  @override
  String get register => 'Register';

  @override
  String get registerSubtitle => 'Create your account';

  @override
  String get createAccount => 'Create Account';

  @override
  String get emailHint => 'Email';

  @override
  String get passwordHint => 'Password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get dontHaveAccountPrompt => 'Don\'t have an account? ';

  @override
  String get alreadyHaveAccountPrompt => 'Already have an account? ';

  @override
  String registrationConfirmationRequired(String email) {
    return 'Check $email to confirm your account before logging in.';
  }

  @override
  String get welcomeBack => 'Welcome back';

  @override
  String get navHome => 'Home';

  @override
  String get navActivity => 'Activity';

  @override
  String get navAccount => 'Account';

  @override
  String get currentBalance => 'Current Balance';

  @override
  String get deposit => 'Deposit';

  @override
  String get withdraw => 'Withdraw';

  @override
  String get transfer => 'Transfer';

  @override
  String get adminDeposit => 'Admin Deposit';

  @override
  String get adminOnlyInRemoteMode => 'Admin only in Remote Mode';

  @override
  String get remoteDepositsAdminOnlyNotice =>
      'Deposits in Remote Mode are restricted to administrators.';

  @override
  String get recentTransactions => 'Recent Transactions';

  @override
  String get noTransactionsYet => 'No transactions yet';

  @override
  String get accountUnavailable => 'Account unavailable';

  @override
  String get accountStatusActive => 'Active';

  @override
  String get accountStatusFrozen => 'Frozen';

  @override
  String get accountStatusClosed => 'Closed';

  @override
  String accountStatusTooltip(String status) {
    return 'Account is $status';
  }

  @override
  String accountIdLabel(String accountNumber) {
    return 'Account ID: $accountNumber';
  }

  @override
  String get copyAccountNumber => 'Copy account number';

  @override
  String get accountNumberCopied => 'Account number copied';

  @override
  String get unableToCopyAccountNumber => 'Unable to copy account number';

  @override
  String get noBankAccountYet => 'No bank account found yet.';

  @override
  String get createPrimaryAccount => 'Create Primary Account';

  @override
  String get enterAmountHint => 'Enter amount';

  @override
  String get recipientAccountNumberHint => 'Recipient Account Number (NB-...)';

  @override
  String get amountHint => 'Amount';

  @override
  String get targetAccountNumberHint => 'Target Account Number (NB-...)';

  @override
  String get amountUsdHint => 'Amount (USD)';

  @override
  String adminDepositSuccess(String amount, String accountNumber) {
    return 'Deposited $amount to $accountNumber';
  }

  @override
  String get transactionHistorySubtitle => 'Transaction history';

  @override
  String get loadMore => 'Load More';

  @override
  String transferTo(String recipient) {
    return 'To $recipient';
  }

  @override
  String transferFrom(String sender) {
    return 'From $sender';
  }

  @override
  String get accountOverviewSubtitle => 'Account overview';

  @override
  String get accountDetails => 'Account Details';

  @override
  String get accountId => 'Account ID';

  @override
  String get status => 'Status';

  @override
  String get ownerId => 'Owner ID';

  @override
  String get currency => 'Currency';

  @override
  String get language => 'Language';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageArabic => 'العربية';

  @override
  String get pageNotFound => 'Page Not Found';

  @override
  String get routeNotFoundGeneric => 'The requested page does not exist.';

  @override
  String routeNotFoundForPath(String location) {
    return 'No route exists for \"$location\".';
  }

  @override
  String get returnToNovaBank => 'Return to Nova Bank';

  @override
  String get errorStorage => 'Storage error. Please try again.';

  @override
  String get errorNetwork =>
      'Network unavailable. Please check your connection and try again.';

  @override
  String get errorTimeout => 'Request timed out. Please try again.';

  @override
  String get errorInsufficientBalance => 'Insufficient balance';

  @override
  String get errorRecipientNotFound => 'Recipient account not found';

  @override
  String get errorAccountNotFound => 'Account not found';

  @override
  String get errorSelfTransfer => 'Cannot transfer to the same account';

  @override
  String get errorAccountNotActive => 'Account is not active';

  @override
  String get errorDuplicateRequest =>
      'Duplicate request conflict. Please start a new operation.';

  @override
  String get errorEnterValidAmount => 'Enter valid amount';

  @override
  String get errorEnterValidData => 'Enter valid data';

  @override
  String get errorSessionExpired => 'Session expired. Please log in again.';

  @override
  String get errorUnauthorized => 'Unauthorized operation';

  @override
  String get errorOperationFailed => 'Operation failed. Please try again.';

  @override
  String get errorEmailNotConfirmed =>
      'Please confirm your email before logging in.';

  @override
  String get errorInvalidCredentials => 'Invalid email or password';

  @override
  String get errorRateLimited =>
      'Too many attempts. Please wait a moment and try again.';

  @override
  String get errorLoginFailed => 'Login failed. Please try again.';

  @override
  String get errorDuplicateEmail => 'Email already exists';

  @override
  String get errorDuplicateUsername => 'Username already exists';

  @override
  String get errorEmailEmpty => 'Email cannot be empty';

  @override
  String get errorEmailInvalid => 'Enter a valid email address';

  @override
  String get errorUsernameEmpty => 'Username cannot be empty';

  @override
  String get errorUsernameTooShort => 'Username must be at least 3 characters';

  @override
  String get errorPasswordEmpty => 'Password cannot be empty';

  @override
  String get errorPasswordTooShort => 'Password must be at least 6 characters';

  @override
  String get errorPasswordWeak =>
      'Password does not meet security requirements';

  @override
  String get errorInvalidRegistrationDetails => 'Invalid registration details';

  @override
  String get errorRegistrationFailed =>
      'Registration failed. Please try again.';

  @override
  String get errorSplashVerifyFailed =>
      'Unable to verify account status. Please try again.';

  @override
  String availableBalanceLabel(String amount) {
    return 'Available: $amount';
  }

  @override
  String get amountLabel => 'Amount';

  @override
  String get recipientAccountNumberLabel => 'Recipient account';

  @override
  String get targetAccountNumberLabel => 'Target account';

  @override
  String get amountUsdLabel => 'Amount (USD)';

  @override
  String get reviewTransferTitle => 'Review Transfer';

  @override
  String get recipientLabel => 'Recipient';

  @override
  String get back => 'Back';

  @override
  String get confirmTransfer => 'Confirm Transfer';

  @override
  String depositSuccess(String amount) {
    return 'Deposited $amount';
  }

  @override
  String withdrawSuccess(String amount) {
    return 'Withdrew $amount';
  }

  @override
  String transferSuccess(String amount, String recipient) {
    return 'Transferred $amount to $recipient';
  }

  @override
  String get seeAll => 'See all';
}
