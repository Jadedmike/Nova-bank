// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get startupErrorTitle => 'خطأ في بدء التشغيل';

  @override
  String get startupErrorGeneric =>
      'تعذر تهيئة الخادم المحدد. يرجى التحقق من إعدادات التشغيل واتصال الشبكة.';

  @override
  String get startupErrorReleaseGeneric =>
      'تعذر تشغيل نوفا بنك في الوقت الحالي. يرجى التحقق من اتصالك وإعادة تشغيل التطبيق.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get refresh => 'تحديث';

  @override
  String get cancel => 'إلغاء';

  @override
  String get confirm => 'تأكيد';

  @override
  String get send => 'إرسال';

  @override
  String get loading => 'جاري التحميل...';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get checkingSession => 'جاري التحقق من الجلسة...';

  @override
  String get login => 'تسجيل الدخول';

  @override
  String get loginSubtitle => 'سجّل الدخول إلى حسابك';

  @override
  String get register => 'إنشاء حساب';

  @override
  String get registerSubtitle => 'أنشئ حسابك';

  @override
  String get getStartedHeadline => 'أرسل واستقبل ونظّم أموالك بكل سلاسة.';

  @override
  String get getStartedButton => 'ابدأ الآن';

  @override
  String get authChoiceTitle => 'مرحباً بك في نوفا بنك';

  @override
  String get authChoiceSubtitle =>
      'أدر حساباتك وتحويلاتك ومعاملاتك اليومية في مكان واحد آمن.';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get signUp => 'إنشاء حساب';

  @override
  String get novaVirtualCard => 'نوفا الافتراضية';

  @override
  String get novaPremierCard => 'نوفا بريمير';

  @override
  String get quickActions => 'إجراءات سريعة';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get emailHint => 'البريد الإلكتروني';

  @override
  String get passwordHint => 'كلمة المرور';

  @override
  String get showPassword => 'إظهار كلمة المرور';

  @override
  String get hidePassword => 'إخفاء كلمة المرور';

  @override
  String get dontHaveAccountPrompt => 'ليس لديك حساب؟ ';

  @override
  String get alreadyHaveAccountPrompt => 'لديك حساب بالفعل؟ ';

  @override
  String registrationConfirmationRequired(String email) {
    return 'تحقق من $email لتأكيد حسابك قبل تسجيل الدخول.';
  }

  @override
  String get welcomeBack => 'مرحباً بعودتك';

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navActivity => 'النشاط';

  @override
  String get navAccount => 'الحساب';

  @override
  String get currentBalance => 'الرصيد الحالي';

  @override
  String get deposit => 'إيداع';

  @override
  String get withdraw => 'سحب';

  @override
  String get transfer => 'تحويل';

  @override
  String get adminDeposit => 'إيداع إداري';

  @override
  String get adminOnlyInRemoteMode => 'للمسؤولين فقط في الوضع البعيد';

  @override
  String get remoteDepositsAdminOnlyNotice =>
      'الإيداعات في الوضع البعيد مقتصرة على المسؤولين.';

  @override
  String get recentTransactions => 'أحدث المعاملات';

  @override
  String get noTransactionsYet => 'لا توجد معاملات بعد';

  @override
  String get accountUnavailable => 'الحساب غير متاح';

  @override
  String get accountStatusActive => 'نشط';

  @override
  String get accountStatusFrozen => 'مجمد';

  @override
  String get accountStatusClosed => 'مغلق';

  @override
  String accountStatusTooltip(String status) {
    return 'الحساب $status';
  }

  @override
  String accountIdLabel(String accountNumber) {
    return 'رقم الحساب: $accountNumber';
  }

  @override
  String get copyAccountNumber => 'نسخ رقم الحساب';

  @override
  String get accountNumberCopied => 'تم نسخ رقم الحساب';

  @override
  String get unableToCopyAccountNumber => 'تعذر نسخ رقم الحساب';

  @override
  String get noBankAccountYet => 'لم يتم العثور على حساب بنكي بعد.';

  @override
  String get createPrimaryAccount => 'إنشاء الحساب الأساسي';

  @override
  String get enterAmountHint => 'أدخل المبلغ';

  @override
  String get recipientAccountNumberHint => 'رقم حساب المستلم (NB-...)';

  @override
  String get amountHint => 'المبلغ';

  @override
  String get targetAccountNumberHint => 'رقم الحساب المستهدف (NB-...)';

  @override
  String get amountUsdHint => 'المبلغ (USD)';

  @override
  String adminDepositSuccess(String amount, String accountNumber) {
    return 'تم إيداع $amount في الحساب $accountNumber';
  }

  @override
  String get transactionHistorySubtitle => 'سجل المعاملات';

  @override
  String get loadMore => 'تحميل المزيد';

  @override
  String transferTo(String recipient) {
    return 'إلى $recipient';
  }

  @override
  String transferFrom(String sender) {
    return 'من $sender';
  }

  @override
  String get accountOverviewSubtitle => 'نظرة عامة على الحساب';

  @override
  String get accountDetails => 'تفاصيل الحساب';

  @override
  String get accountId => 'رقم الحساب';

  @override
  String get status => 'الحالة';

  @override
  String get ownerId => 'معرّف المالك';

  @override
  String get currency => 'العملة';

  @override
  String get language => 'اللغة';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageArabic => 'العربية';

  @override
  String get pageNotFound => 'الصفحة غير موجودة';

  @override
  String get routeNotFoundGeneric => 'الصفحة المطلوبة غير موجودة.';

  @override
  String routeNotFoundForPath(String location) {
    return 'لا يوجد مسار لـ \"$location\".';
  }

  @override
  String get returnToNovaBank => 'العودة إلى Nova Bank';

  @override
  String get errorStorage => 'خطأ في التخزين. يرجى المحاولة مرة أخرى.';

  @override
  String get errorNetwork =>
      'الشبكة غير متاحة. يرجى التحقق من اتصالك والمحاولة مرة أخرى.';

  @override
  String get errorTimeout => 'انتهت مهلة الطلب. يرجى المحاولة مرة أخرى.';

  @override
  String get errorInsufficientBalance => 'الرصيد غير كافٍ';

  @override
  String get errorRecipientNotFound => 'حساب المستلم غير موجود';

  @override
  String get errorAccountNotFound => 'الحساب غير موجود';

  @override
  String get errorSelfTransfer => 'لا يمكن التحويل إلى نفس الحساب';

  @override
  String get errorAccountNotActive => 'الحساب غير نشط';

  @override
  String get errorDuplicateRequest =>
      'تعارض في تكرار الطلب. يرجى بدء عملية جديدة.';

  @override
  String get errorEnterValidAmount => 'أدخل مبلغاً صالحاً';

  @override
  String get errorEnterValidData => 'أدخل بيانات صالحة';

  @override
  String get errorSessionExpired => 'انتهت الجلسة. يرجى تسجيل الدخول مرة أخرى.';

  @override
  String get errorUnauthorized => 'عملية غير مصرح بها';

  @override
  String get errorOperationFailed => 'فشلت العملية. يرجى المحاولة مرة أخرى.';

  @override
  String get errorEmailNotConfirmed =>
      'يرجى تأكيد بريدك الإلكتروني قبل تسجيل الدخول.';

  @override
  String get errorInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة';

  @override
  String get errorRateLimited =>
      'محاولات كثيرة جداً. يرجى الانتظار قليلاً والمحاولة مرة أخرى.';

  @override
  String get errorLoginFailed => 'فشل تسجيل الدخول. يرجى المحاولة مرة أخرى.';

  @override
  String get errorDuplicateEmail => 'البريد الإلكتروني مستخدم بالفعل';

  @override
  String get errorDuplicateUsername => 'اسم المستخدم مستخدم بالفعل';

  @override
  String get errorEmailEmpty => 'لا يمكن ترك البريد الإلكتروني فارغاً';

  @override
  String get errorEmailInvalid => 'أدخل عنوان بريد إلكتروني صالحاً';

  @override
  String get errorUsernameEmpty => 'لا يمكن ترك اسم المستخدم فارغاً';

  @override
  String get errorUsernameTooShort =>
      'يجب أن يتكون اسم المستخدم من 3 أحرف على الأقل';

  @override
  String get errorPasswordEmpty => 'لا يمكن ترك كلمة المرور فارغة';

  @override
  String get errorPasswordTooShort =>
      'يجب أن تتكون كلمة المرور من 6 أحرف على الأقل';

  @override
  String get errorPasswordWeak => 'كلمة المرور لا تستوفي متطلبات الأمان';

  @override
  String get errorInvalidRegistrationDetails => 'بيانات التسجيل غير صالحة';

  @override
  String get errorRegistrationFailed => 'فشل التسجيل. يرجى المحاولة مرة أخرى.';

  @override
  String get errorSplashVerifyFailed =>
      'تعذر التحقق من حالة الحساب. يرجى المحاولة مرة أخرى.';

  @override
  String availableBalanceLabel(String amount) {
    return 'المتاح: $amount';
  }

  @override
  String get amountLabel => 'المبلغ';

  @override
  String get recipientAccountNumberLabel => 'حساب المستلم';

  @override
  String get targetAccountNumberLabel => 'الحساب المستهدف';

  @override
  String get amountUsdLabel => 'المبلغ (USD)';

  @override
  String get reviewTransferTitle => 'مراجعة التحويل';

  @override
  String get recipientLabel => 'المستلم';

  @override
  String get back => 'رجوع';

  @override
  String get confirmTransfer => 'تأكيد التحويل';

  @override
  String depositSuccess(String amount) {
    return 'تم إيداع $amount';
  }

  @override
  String withdrawSuccess(String amount) {
    return 'تم سحب $amount';
  }

  @override
  String transferSuccess(String amount, String recipient) {
    return 'تم تحويل $amount إلى $recipient';
  }

  @override
  String get seeAll => 'عرض الكل';

  @override
  String get navCards => 'البطاقات';

  @override
  String get cardsTitle => 'البطاقات الافتراضية';

  @override
  String get cardsSubtitle => 'إدارة بطاقاتك الافتراضية التجريبية';

  @override
  String get defaultVirtualCardLabel => 'البطاقة الافتراضية الأساسية';

  @override
  String get customVirtualCardLabel => 'بطاقة افتراضية مخصصة';

  @override
  String get cardStatusActive => 'نشطة';

  @override
  String get cardStatusFrozen => 'مجمّدة';

  @override
  String get cardStatusClosed => 'مغلقة';

  @override
  String get createNewCard => 'إنشاء بطاقة جديدة';

  @override
  String get cardholderNameLabel => 'اسم حامل البطاقة';

  @override
  String get cardholderNameHint => 'أدخل اسم حامل البطاقة';

  @override
  String get selectAccountLabel => 'الحساب المرتبط';

  @override
  String get maxCustomCardsReached =>
      'تم الوصول إلى الحد الأقصى وهو 5 بطاقات افتراضية مخصصة';

  @override
  String get freezeCard => 'تجميد البطاقة';

  @override
  String get unfreezeCard => 'إلغاء التجميد';

  @override
  String get cardCreatedSuccess => 'تم إنشاء البطاقة الافتراضية';

  @override
  String get cardFrozenSuccess => 'تم تجميد البطاقة الافتراضية';

  @override
  String get cardUnfrozenSuccess => 'تم إلغاء تجميد البطاقة الافتراضية';

  @override
  String get noCardsYet => 'لا توجد بطاقات افتراضية بعد';

  @override
  String get noActiveAccountForCard =>
      'يلزم وجود حساب بنكي نشط لإنشاء بطاقة افتراضية';

  @override
  String get demoCardDisclaimer =>
      'بطاقة افتراضية تجريبية — ليست بطاقة دفع حقيقية';

  @override
  String get demoCvvLabel => 'رمز CVV تجريبي';

  @override
  String get expiryLabel => 'تنتهي في';

  @override
  String get showCardDetails => 'إظهار تفاصيل البطاقة';

  @override
  String get hideCardDetails => 'إخفاء تفاصيل البطاقة';

  @override
  String get errorCardholderNameInvalid =>
      'أدخل اسم حامل بطاقة صالحاً (من 2 إلى 64 حرفاً)';

  @override
  String get errorCardNotFound => 'البطاقة الافتراضية غير موجودة';

  @override
  String get errorCardClosed => 'لا يمكن تغيير حالة البطاقة الافتراضية المغلقة';

  @override
  String get errorCardLoadFailed =>
      'تعذر تحميل البطاقات الافتراضية. يرجى المحاولة مرة أخرى.';

  @override
  String get viewAll => 'عرض البطاقات';

  @override
  String get cardsPreviewTitle => 'البطاقات الافتراضية';

  @override
  String get cardNumberLabel => 'رقم البطاقة';

  @override
  String cardCountSummary(int count) {
    return '$count / 5 بطاقات مخصصة';
  }

  @override
  String get selectCardLabel => 'بطاقاتك';

  @override
  String get creatingCard => 'جاري الإنشاء...';

  @override
  String get cardActionsMenuTooltip => 'إجراءات البطاقة';

  @override
  String cardStatusSemanticLabel(String status) {
    return 'حالة البطاقة: $status';
  }

  @override
  String cardCarouselPositionSemantic(int current, int total) {
    return 'البطاقة $current من $total';
  }
}
