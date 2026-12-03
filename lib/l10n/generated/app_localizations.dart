// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @startupErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Startup Error'**
  String get startupErrorTitle;

  /// No description provided for @startupErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Unable to initialize the configured backend. Please verify your startup configuration and network connectivity.'**
  String get startupErrorGeneric;

  /// No description provided for @startupErrorReleaseGeneric.
  ///
  /// In en, this message translates to:
  /// **'Unable to start Nova Bank right now. Please check your connection and restart the app.'**
  String get startupErrorReleaseGeneric;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @checkingSession.
  ///
  /// In en, this message translates to:
  /// **'Checking session...'**
  String get checkingSession;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Login to your account'**
  String get loginSubtitle;

  /// No description provided for @register.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get register;

  /// No description provided for @registerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get registerSubtitle;

  /// No description provided for @getStartedHeadline.
  ///
  /// In en, this message translates to:
  /// **'Send, receive, and organize your finances with zero friction.'**
  String get getStartedHeadline;

  /// No description provided for @getStartedButton.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get getStartedButton;

  /// No description provided for @authChoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Nova Bank'**
  String get authChoiceTitle;

  /// No description provided for @authChoiceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your accounts, transfers, and daily banking in one secure place.'**
  String get authChoiceSubtitle;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign Up'**
  String get signUp;

  /// No description provided for @novaVirtualCard.
  ///
  /// In en, this message translates to:
  /// **'NOVA VIRTUAL'**
  String get novaVirtualCard;

  /// No description provided for @novaPremierCard.
  ///
  /// In en, this message translates to:
  /// **'NOVA PREMIER'**
  String get novaPremierCard;

  /// No description provided for @quickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick Actions'**
  String get quickActions;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccount;

  /// No description provided for @emailHint.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailHint;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordHint;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @dontHaveAccountPrompt.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? '**
  String get dontHaveAccountPrompt;

  /// No description provided for @alreadyHaveAccountPrompt.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? '**
  String get alreadyHaveAccountPrompt;

  /// No description provided for @registrationConfirmationRequired.
  ///
  /// In en, this message translates to:
  /// **'Check {email} to confirm your account before logging in.'**
  String registrationConfirmationRequired(String email);

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcomeBack;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get navActivity;

  /// No description provided for @navAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get navAccount;

  /// No description provided for @currentBalance.
  ///
  /// In en, this message translates to:
  /// **'Current Balance'**
  String get currentBalance;

  /// No description provided for @deposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get deposit;

  /// No description provided for @withdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get withdraw;

  /// No description provided for @transfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get transfer;

  /// No description provided for @adminDeposit.
  ///
  /// In en, this message translates to:
  /// **'Admin Deposit'**
  String get adminDeposit;

  /// No description provided for @adminOnlyInRemoteMode.
  ///
  /// In en, this message translates to:
  /// **'Admin only in Remote Mode'**
  String get adminOnlyInRemoteMode;

  /// No description provided for @remoteDepositsAdminOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'Deposits in Remote Mode are restricted to administrators.'**
  String get remoteDepositsAdminOnlyNotice;

  /// No description provided for @recentTransactions.
  ///
  /// In en, this message translates to:
  /// **'Recent Transactions'**
  String get recentTransactions;

  /// No description provided for @noTransactionsYet.
  ///
  /// In en, this message translates to:
  /// **'No transactions yet'**
  String get noTransactionsYet;

  /// No description provided for @accountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account unavailable'**
  String get accountUnavailable;

  /// No description provided for @accountStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get accountStatusActive;

  /// No description provided for @accountStatusFrozen.
  ///
  /// In en, this message translates to:
  /// **'Frozen'**
  String get accountStatusFrozen;

  /// No description provided for @accountStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get accountStatusClosed;

  /// No description provided for @accountStatusTooltip.
  ///
  /// In en, this message translates to:
  /// **'Account is {status}'**
  String accountStatusTooltip(String status);

  /// No description provided for @accountIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Account ID: {accountNumber}'**
  String accountIdLabel(String accountNumber);

  /// No description provided for @copyAccountNumber.
  ///
  /// In en, this message translates to:
  /// **'Copy account number'**
  String get copyAccountNumber;

  /// No description provided for @accountNumberCopied.
  ///
  /// In en, this message translates to:
  /// **'Account number copied'**
  String get accountNumberCopied;

  /// No description provided for @unableToCopyAccountNumber.
  ///
  /// In en, this message translates to:
  /// **'Unable to copy account number'**
  String get unableToCopyAccountNumber;

  /// No description provided for @noBankAccountYet.
  ///
  /// In en, this message translates to:
  /// **'No bank account found yet.'**
  String get noBankAccountYet;

  /// No description provided for @createPrimaryAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Primary Account'**
  String get createPrimaryAccount;

  /// No description provided for @enterAmountHint.
  ///
  /// In en, this message translates to:
  /// **'Enter amount'**
  String get enterAmountHint;

  /// No description provided for @recipientAccountNumberHint.
  ///
  /// In en, this message translates to:
  /// **'Recipient Account Number (NB-...)'**
  String get recipientAccountNumberHint;

  /// No description provided for @amountHint.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amountHint;

  /// No description provided for @targetAccountNumberHint.
  ///
  /// In en, this message translates to:
  /// **'Target Account Number (NB-...)'**
  String get targetAccountNumberHint;

  /// No description provided for @amountUsdHint.
  ///
  /// In en, this message translates to:
  /// **'Amount (USD)'**
  String get amountUsdHint;

  /// No description provided for @adminDepositSuccess.
  ///
  /// In en, this message translates to:
  /// **'Deposited {amount} to {accountNumber}'**
  String adminDepositSuccess(String amount, String accountNumber);

  /// No description provided for @transactionHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Transaction history'**
  String get transactionHistorySubtitle;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load More'**
  String get loadMore;

  /// No description provided for @transferTo.
  ///
  /// In en, this message translates to:
  /// **'To {recipient}'**
  String transferTo(String recipient);

  /// No description provided for @transferFrom.
  ///
  /// In en, this message translates to:
  /// **'From {sender}'**
  String transferFrom(String sender);

  /// No description provided for @accountOverviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Account overview'**
  String get accountOverviewSubtitle;

  /// No description provided for @accountDetails.
  ///
  /// In en, this message translates to:
  /// **'Account Details'**
  String get accountDetails;

  /// No description provided for @accountId.
  ///
  /// In en, this message translates to:
  /// **'Account ID'**
  String get accountId;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @ownerId.
  ///
  /// In en, this message translates to:
  /// **'Owner ID'**
  String get ownerId;

  /// No description provided for @currency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get currency;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get languageArabic;

  /// No description provided for @pageNotFound.
  ///
  /// In en, this message translates to:
  /// **'Page Not Found'**
  String get pageNotFound;

  /// No description provided for @routeNotFoundGeneric.
  ///
  /// In en, this message translates to:
  /// **'The requested page does not exist.'**
  String get routeNotFoundGeneric;

  /// No description provided for @routeNotFoundForPath.
  ///
  /// In en, this message translates to:
  /// **'No route exists for \"{location}\".'**
  String routeNotFoundForPath(String location);

  /// No description provided for @returnToNovaBank.
  ///
  /// In en, this message translates to:
  /// **'Return to Nova Bank'**
  String get returnToNovaBank;

  /// No description provided for @errorStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage error. Please try again.'**
  String get errorStorage;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network unavailable. Please check your connection and try again.'**
  String get errorNetwork;

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Please try again.'**
  String get errorTimeout;

  /// No description provided for @errorInsufficientBalance.
  ///
  /// In en, this message translates to:
  /// **'Insufficient balance'**
  String get errorInsufficientBalance;

  /// No description provided for @errorRecipientNotFound.
  ///
  /// In en, this message translates to:
  /// **'Recipient account not found'**
  String get errorRecipientNotFound;

  /// No description provided for @errorAccountNotFound.
  ///
  /// In en, this message translates to:
  /// **'Account not found'**
  String get errorAccountNotFound;

  /// No description provided for @errorSelfTransfer.
  ///
  /// In en, this message translates to:
  /// **'Cannot transfer to the same account'**
  String get errorSelfTransfer;

  /// No description provided for @errorAccountNotActive.
  ///
  /// In en, this message translates to:
  /// **'Account is not active'**
  String get errorAccountNotActive;

  /// No description provided for @errorDuplicateRequest.
  ///
  /// In en, this message translates to:
  /// **'Duplicate request conflict. Please start a new operation.'**
  String get errorDuplicateRequest;

  /// No description provided for @errorEnterValidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter valid amount'**
  String get errorEnterValidAmount;

  /// No description provided for @errorEnterValidData.
  ///
  /// In en, this message translates to:
  /// **'Enter valid data'**
  String get errorEnterValidData;

  /// No description provided for @errorSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Please log in again.'**
  String get errorSessionExpired;

  /// No description provided for @errorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Unauthorized operation'**
  String get errorUnauthorized;

  /// No description provided for @errorOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Operation failed. Please try again.'**
  String get errorOperationFailed;

  /// No description provided for @errorEmailNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your email before logging in.'**
  String get errorEmailNotConfirmed;

  /// No description provided for @errorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password'**
  String get errorInvalidCredentials;

  /// No description provided for @errorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please wait a moment and try again.'**
  String get errorRateLimited;

  /// No description provided for @errorLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'Login failed. Please try again.'**
  String get errorLoginFailed;

  /// No description provided for @errorDuplicateEmail.
  ///
  /// In en, this message translates to:
  /// **'Email already exists'**
  String get errorDuplicateEmail;

  /// No description provided for @errorDuplicateUsername.
  ///
  /// In en, this message translates to:
  /// **'Username already exists'**
  String get errorDuplicateUsername;

  /// No description provided for @errorEmailEmpty.
  ///
  /// In en, this message translates to:
  /// **'Email cannot be empty'**
  String get errorEmailEmpty;

  /// No description provided for @errorEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get errorEmailInvalid;

  /// No description provided for @errorUsernameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Username cannot be empty'**
  String get errorUsernameEmpty;

  /// No description provided for @errorUsernameTooShort.
  ///
  /// In en, this message translates to:
  /// **'Username must be at least 3 characters'**
  String get errorUsernameTooShort;

  /// No description provided for @errorPasswordEmpty.
  ///
  /// In en, this message translates to:
  /// **'Password cannot be empty'**
  String get errorPasswordEmpty;

  /// No description provided for @errorPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get errorPasswordTooShort;

  /// No description provided for @errorPasswordWeak.
  ///
  /// In en, this message translates to:
  /// **'Password does not meet security requirements'**
  String get errorPasswordWeak;

  /// No description provided for @errorInvalidRegistrationDetails.
  ///
  /// In en, this message translates to:
  /// **'Invalid registration details'**
  String get errorInvalidRegistrationDetails;

  /// No description provided for @errorRegistrationFailed.
  ///
  /// In en, this message translates to:
  /// **'Registration failed. Please try again.'**
  String get errorRegistrationFailed;

  /// No description provided for @errorSplashVerifyFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to verify account status. Please try again.'**
  String get errorSplashVerifyFailed;

  /// No description provided for @availableBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Available: {amount}'**
  String availableBalanceLabel(String amount);

  /// No description provided for @amountLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amountLabel;

  /// No description provided for @recipientAccountNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipient account'**
  String get recipientAccountNumberLabel;

  /// No description provided for @targetAccountNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Target account'**
  String get targetAccountNumberLabel;

  /// No description provided for @amountUsdLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount (USD)'**
  String get amountUsdLabel;

  /// No description provided for @reviewTransferTitle.
  ///
  /// In en, this message translates to:
  /// **'Review Transfer'**
  String get reviewTransferTitle;

  /// No description provided for @recipientLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipient'**
  String get recipientLabel;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @confirmTransfer.
  ///
  /// In en, this message translates to:
  /// **'Confirm Transfer'**
  String get confirmTransfer;

  /// No description provided for @depositSuccess.
  ///
  /// In en, this message translates to:
  /// **'Deposited {amount}'**
  String depositSuccess(String amount);

  /// No description provided for @withdrawSuccess.
  ///
  /// In en, this message translates to:
  /// **'Withdrew {amount}'**
  String withdrawSuccess(String amount);

  /// No description provided for @transferSuccess.
  ///
  /// In en, this message translates to:
  /// **'Transferred {amount} to {recipient}'**
  String transferSuccess(String amount, String recipient);

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @navCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get navCards;

  /// No description provided for @cardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Virtual Cards'**
  String get cardsTitle;

  /// No description provided for @cardsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your demo virtual cards'**
  String get cardsSubtitle;

  /// No description provided for @defaultVirtualCardLabel.
  ///
  /// In en, this message translates to:
  /// **'Default Virtual Card'**
  String get defaultVirtualCardLabel;

  /// No description provided for @customVirtualCardLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom Virtual Card'**
  String get customVirtualCardLabel;

  /// No description provided for @cardStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get cardStatusActive;

  /// No description provided for @cardStatusFrozen.
  ///
  /// In en, this message translates to:
  /// **'Frozen'**
  String get cardStatusFrozen;

  /// No description provided for @cardStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get cardStatusClosed;

  /// No description provided for @createNewCard.
  ///
  /// In en, this message translates to:
  /// **'Create a New Card'**
  String get createNewCard;

  /// No description provided for @cardholderNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Cardholder Name'**
  String get cardholderNameLabel;

  /// No description provided for @cardholderNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter cardholder name'**
  String get cardholderNameHint;

  /// No description provided for @selectAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Linked Account'**
  String get selectAccountLabel;

  /// No description provided for @maxCustomCardsReached.
  ///
  /// In en, this message translates to:
  /// **'Maximum of 5 custom virtual cards reached'**
  String get maxCustomCardsReached;

  /// No description provided for @freezeCard.
  ///
  /// In en, this message translates to:
  /// **'Freeze Card'**
  String get freezeCard;

  /// No description provided for @unfreezeCard.
  ///
  /// In en, this message translates to:
  /// **'Unfreeze Card'**
  String get unfreezeCard;

  /// No description provided for @cardCreatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Virtual card created'**
  String get cardCreatedSuccess;

  /// No description provided for @cardFrozenSuccess.
  ///
  /// In en, this message translates to:
  /// **'Virtual card frozen'**
  String get cardFrozenSuccess;

  /// No description provided for @cardUnfrozenSuccess.
  ///
  /// In en, this message translates to:
  /// **'Virtual card unfrozen'**
  String get cardUnfrozenSuccess;

  /// No description provided for @noCardsYet.
  ///
  /// In en, this message translates to:
  /// **'No virtual cards yet'**
  String get noCardsYet;

  /// No description provided for @noActiveAccountForCard.
  ///
  /// In en, this message translates to:
  /// **'An active bank account is required to create a virtual card'**
  String get noActiveAccountForCard;

  /// No description provided for @demoCardDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Demo virtual card — not a real payment card'**
  String get demoCardDisclaimer;

  /// No description provided for @demoCvvLabel.
  ///
  /// In en, this message translates to:
  /// **'Demo CVV'**
  String get demoCvvLabel;

  /// No description provided for @expiryLabel.
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get expiryLabel;

  /// No description provided for @showCardDetails.
  ///
  /// In en, this message translates to:
  /// **'Show Card Details'**
  String get showCardDetails;

  /// No description provided for @hideCardDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide Card Details'**
  String get hideCardDetails;

  /// No description provided for @errorCardholderNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid cardholder name (2–64 characters)'**
  String get errorCardholderNameInvalid;

  /// No description provided for @errorCardNotFound.
  ///
  /// In en, this message translates to:
  /// **'Virtual card not found'**
  String get errorCardNotFound;

  /// No description provided for @errorCardClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed virtual cards cannot change status'**
  String get errorCardClosed;

  /// No description provided for @errorCardLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to load virtual cards. Please try again.'**
  String get errorCardLoadFailed;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @cardsPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Virtual Cards'**
  String get cardsPreviewTitle;

  /// No description provided for @cardNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Card Number'**
  String get cardNumberLabel;

  /// No description provided for @cardCountSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} / 5 Custom Cards'**
  String cardCountSummary(int count);

  /// No description provided for @selectCardLabel.
  ///
  /// In en, this message translates to:
  /// **'Your Cards'**
  String get selectCardLabel;

  /// No description provided for @creatingCard.
  ///
  /// In en, this message translates to:
  /// **'Creating...'**
  String get creatingCard;

  /// No description provided for @cardActionsMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Card actions'**
  String get cardActionsMenuTooltip;

  /// No description provided for @cardStatusSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Card status: {status}'**
  String cardStatusSemanticLabel(String status);

  /// No description provided for @cardCarouselPositionSemantic.
  ///
  /// In en, this message translates to:
  /// **'Card {current} of {total}'**
  String cardCarouselPositionSemantic(int current, int total);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
