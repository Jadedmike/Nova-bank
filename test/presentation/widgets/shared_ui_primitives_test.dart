import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/theme/app_colors.dart';
import 'package:bank_systm/core/theme/app_glass_theme.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/presentation/widgets/action_tile_button.dart';
import 'package:bank_systm/presentation/widgets/ambient_background.dart';
import 'package:bank_systm/presentation/widgets/balance_hero_card.dart';
import 'package:bank_systm/presentation/widgets/custom_text_field.dart';
import 'package:bank_systm/presentation/widgets/glass_container.dart';
import 'package:bank_systm/presentation/widgets/primary_button.dart';
import 'package:bank_systm/presentation/widgets/transaction_list_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap({
  required Widget child,
  double width = 400,
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: AppTheme.darkTheme,
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 800),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

void main() {
  group('BalanceHeroCard', () {
    testWidgets('displays formatted Money balance, currency badge, and ID', (
      tester,
    ) async {
      final account = BankAccount(
        id: 'NB-200001',
        ownerUserId: 'usr-1',
        accountNumber: 'NB-200001',
        balance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
      );

      await tester.pumpWidget(_wrap(child: BalanceHeroCard(account: account)));

      expect(find.text('Current Balance'), findsOneWidget);
      expect(find.text('USD 5000.00'), findsOneWidget);
      expect(find.text('USD'), findsOneWidget);
      expect(find.text('Account ID: NB-200001'), findsOneWidget);
    });

    testWidgets('renders loading and error states cleanly', (tester) async {
      await tester.pumpWidget(
        _wrap(child: const BalanceHeroCard(isLoading: true)),
      );
      expect(find.text('Loading...'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          child: const BalanceHeroCard(errorMessage: 'Account unavailable'),
        ),
      );
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('Account unavailable'), findsOneWidget);
    });

    testWidgets('wraps long error message without overflow on narrow screens', (
      tester,
    ) async {
      const longError =
          'Unable to load account details right now due to a temporary storage issue. Please try again.';

      await tester.pumpWidget(
        _wrap(
          width: 300,
          textScale: 2.0,
          child: const BalanceHeroCard(errorMessage: longError),
        ),
      );

      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text(longError), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders without overflow on narrow screens and large text', (
      tester,
    ) async {
      final account = BankAccount(
        id: 'NB-200001',
        ownerUserId: 'usr-1',
        accountNumber: 'NB-200001',
        balance: Money.fromMinorUnits(123456789, currencyCode: 'USD'),
      );

      await tester.pumpWidget(
        _wrap(
          width: 300,
          textScale: 2.0,
          child: BalanceHeroCard(account: account),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'shows copy account number button when loaded with callback, hides when unavailable, and stays overflow-free at 320px / 2.0x',
      (tester) async {
        final account = BankAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: 'usr-1',
          accountNumber: 'NB-200001',
          balance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );
        var copyCalls = 0;

        await tester.pumpWidget(
          _wrap(
            width: 320,
            textScale: 2.0,
            child: BalanceHeroCard(
              account: account,
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );

        expect(find.text('Account ID: NB-200001'), findsOneWidget);
        expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
        expect(find.byTooltip('Copy account number'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Copy account number'));
        await tester.pump();
        expect(copyCalls, 1);

        // Absent when loading, empty, or error (no account loaded).
        await tester.pumpWidget(
          _wrap(
            child: BalanceHeroCard(
              isLoading: true,
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.copy_rounded), findsNothing);

        await tester.pumpWidget(
          _wrap(
            child: BalanceHeroCard(
              hasNoAccount: true,
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.copy_rounded), findsNothing);

        await tester.pumpWidget(
          _wrap(
            child: BalanceHeroCard(
              errorMessage: 'Account unavailable',
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.copy_rounded), findsNothing);
      },
    );

    testWidgets(
      'uses GlassContainer with single BackdropFilter when enabled and 0 when disabled',
      (tester) async {
        final account = BankAccount(
          id: 'NB-200001',
          ownerUserId: 'usr-1',
          accountNumber: 'NB-200001',
          balance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );

        await tester.pumpWidget(
          _wrap(child: BalanceHeroCard(account: account)),
        );

        expect(find.byType(GlassContainer), findsOneWidget);
        expect(find.byType(BackdropFilter), findsOneWidget);

        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: disabledBlurTheme,
            home: Scaffold(body: BalanceHeroCard(account: account)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GlassContainer), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('USD 5000.00'), findsOneWidget);
      },
    );
  });

  group('ActionTileButton', () {
    testWidgets('invokes callback when enabled and ignores tap when disabled', (
      tester,
    ) async {
      var taps = 0;

      await tester.pumpWidget(
        _wrap(
          child: ActionTileButton(
            title: 'Deposit',
            icon: Icons.arrow_downward,
            onTap: () => taps += 1,
          ),
        ),
      );

      await tester.tap(find.text('Deposit'));
      expect(taps, 1);

      await tester.pumpWidget(
        _wrap(
          child: const ActionTileButton(
            title: 'Deposit',
            icon: Icons.arrow_downward,
            onTap: null,
          ),
        ),
      );

      await tester.tap(find.text('Deposit'));
      expect(taps, 1);
    });

    testWidgets(
      'exposes single button semantics label for enabled and disabled states',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            _wrap(
              child: ActionTileButton(
                title: 'Deposit',
                icon: Icons.arrow_downward,
                tooltip: 'Deposit funds',
                onTap: () {},
              ),
            ),
          );

          final enabledMatcher = matchesSemantics(
            label: 'Deposit',
            isButton: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          );
          expect(
            tester.getSemantics(find.byType(ActionTileButton)),
            enabledMatcher,
          );
          expect(find.bySemanticsLabel('Deposit'), findsOneWidget);
          expect(find.bySemanticsLabel('Deposit funds'), findsNothing);

          await tester.pumpWidget(
            _wrap(
              child: const ActionTileButton(
                title: 'Deposit',
                icon: Icons.arrow_downward,
                tooltip: 'Deposit funds',
                onTap: null,
              ),
            ),
          );

          final disabledMatcher = matchesSemantics(
            label: 'Deposit',
            isButton: true,
            isEnabled: false,
            hasEnabledState: true,
            hasFocusAction: true,
            isFocusable: true,
          );
          expect(
            tester.getSemantics(find.byType(ActionTileButton)),
            disabledMatcher,
          );
          expect(find.bySemanticsLabel('Deposit'), findsOneWidget);
          expect(find.bySemanticsLabel('Deposit funds'), findsNothing);
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets('fits three Expanded tiles on 320px width with 2.0x text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          width: 320,
          textScale: 2.0,
          child: Row(
            children: <Widget>[
              Expanded(
                child: ActionTileButton(
                  title: 'Deposit',
                  icon: Icons.arrow_downward,
                  onTap: () {},
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ActionTileButton(
                  title: 'Withdraw',
                  icon: Icons.arrow_upward,
                  onTap: () {},
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ActionTileButton(
                  title: 'Transfer',
                  icon: Icons.swap_horiz,
                  onTap: () {},
                ),
              ),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'renders without BackdropFilter in enabled and disabled states',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: ActionTileButton(
                    title: 'Deposit',
                    icon: Icons.arrow_downward,
                    onTap: () {},
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: ActionTileButton(
                    title: 'Withdraw',
                    icon: Icons.arrow_upward,
                    onTap: null,
                  ),
                ),
              ],
            ),
          ),
        );

        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('Deposit'), findsOneWidget);
        expect(find.text('Withdraw'), findsOneWidget);
      },
    );
  });

  group('TransactionListTile', () {
    final timestamp = DateTime.utc(2026, 11, 20, 14, 5);

    testWidgets('renders incoming deposit with success color and timestamp', (
      tester,
    ) async {
      final tx = BankTransaction(
        id: 'tx-1',
        accountId: 'NB-200001',
        type: BankTransactionType.deposit,
        amount: Money.fromMinorUnits(50000, currencyCode: 'USD'),
        createdAt: timestamp,
        description: null,
      );

      await tester.pumpWidget(
        _wrap(child: TransactionListTile(transaction: tx)),
      );

      expect(find.text('Deposit'), findsOneWidget);
      final amountFinder = find.text('+USD 500.00');
      expect(amountFinder, findsOneWidget);
      expect(tester.widget<Text>(amountFinder).style?.color, AppColors.success);
      expect(
        find.text(TransactionListTile.formatTimestamp(timestamp)),
        findsOneWidget,
      );
    });

    testWidgets('renders outgoing transfer with danger color and long note', (
      tester,
    ) async {
      const longNote =
          'Transfer to NB-100001 for monthly rent and shared utilities settlement across accounts';
      final tx = BankTransaction(
        id: 'tx-2',
        accountId: 'NB-200001',
        type: BankTransactionType.transferDebit,
        amount: Money.fromMinorUnits(30000, currencyCode: 'USD'),
        createdAt: timestamp,
        description: longNote,
      );

      await tester.pumpWidget(
        _wrap(
          width: 320,
          textScale: 2.0,
          child: TransactionListTile(transaction: tx),
        ),
      );

      expect(find.text('Transfer'), findsOneWidget);
      expect(find.text('To NB-100001'), findsOneWidget);
      expect(find.text(longNote), findsOneWidget);
      final amountFinder = find.text('-USD 300.00');
      expect(amountFinder, findsOneWidget);
      expect(tester.widget<Text>(amountFinder).style?.color, AppColors.danger);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'renders transferCredit as incoming and withdrawal as outgoing',
      (tester) async {
        final credit = BankTransaction(
          id: 'tx-3',
          accountId: 'NB-100001',
          type: BankTransactionType.transferCredit,
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          createdAt: timestamp,
          description: 'Transfer from NB-200001',
        );
        final withdrawal = BankTransaction(
          id: 'tx-4',
          accountId: 'NB-100001',
          type: BankTransactionType.withdrawal,
          amount: Money.fromMinorUnits(2500, currencyCode: 'USD'),
          createdAt: timestamp,
        );

        await tester.pumpWidget(
          _wrap(
            child: Column(
              children: <Widget>[
                TransactionListTile(transaction: credit),
                TransactionListTile(transaction: withdrawal),
              ],
            ),
          ),
        );

        expect(find.text('Transfer'), findsOneWidget);
        expect(find.text('From NB-200001'), findsOneWidget);
        expect(find.text('Transfer from NB-200001'), findsNothing);
        expect(find.text('+USD 100.00'), findsOneWidget);
        expect(find.text('Withdraw'), findsOneWidget);
        expect(find.text('-USD 25.00'), findsOneWidget);
      },
    );

    testWidgets(
      'omits simple transfer descriptions while preserving deposit and withdrawal descriptions',
      (tester) async {
        final debit = BankTransaction(
          id: 'tx-5',
          accountId: 'NB-200001',
          type: BankTransactionType.transferDebit,
          amount: Money.fromMinorUnits(15000, currencyCode: 'USD'),
          createdAt: timestamp,
          description: 'Transfer to NB-100001',
        );
        final deposit = BankTransaction(
          id: 'tx-6',
          accountId: 'NB-200001',
          type: BankTransactionType.deposit,
          amount: Money.fromMinorUnits(20000, currencyCode: 'USD'),
          createdAt: timestamp,
          description: 'Payroll deposit',
        );
        final withdrawal = BankTransaction(
          id: 'tx-7',
          accountId: 'NB-200001',
          type: BankTransactionType.withdrawal,
          amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
          createdAt: timestamp,
          description: 'ATM cash withdrawal',
        );

        await tester.pumpWidget(
          _wrap(
            child: Column(
              children: <Widget>[
                TransactionListTile(transaction: debit),
                TransactionListTile(transaction: deposit),
                TransactionListTile(transaction: withdrawal),
              ],
            ),
          ),
        );

        expect(find.text('Transfer'), findsOneWidget);
        expect(find.text('To NB-100001'), findsOneWidget);
        expect(find.text('Transfer to NB-100001'), findsNothing);
        expect(find.text('Payroll deposit'), findsOneWidget);
        expect(find.text('ATM cash withdrawal'), findsOneWidget);
      },
    );

    testWidgets(
      'uses non-blurred translucent Ink decoration, preserves tap callback, and fits 320px with 2.0x text',
      (tester) async {
        var taps = 0;
        final deposit = BankTransaction(
          id: 'tx-8',
          accountId: 'NB-200001',
          type: BankTransactionType.deposit,
          amount: Money.fromMinorUnits(12500, currencyCode: 'USD'),
          createdAt: timestamp,
          description: 'Bonus credit',
        );

        await tester.pumpWidget(
          _wrap(
            width: 320,
            textScale: 2.0,
            child: TransactionListTile(
              transaction: deposit,
              onTap: () => taps += 1,
            ),
          ),
        );

        expect(find.byType(BackdropFilter), findsNothing);
        final ink = tester.widget<Ink>(find.byType(Ink));
        final decoration = ink.decoration! as BoxDecoration;
        expect(decoration.gradient, isNotNull);
        expect(decoration.border, isNotNull);
        expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
        expect(find.text('+USD 125.00'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byType(InkWell));
        expect(taps, 1);
      },
    );
  });

  group('CustomTextField', () {
    testWidgets('preserves defaults and forwards all optional parameters', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      String? submittedValue;

      await tester.pumpWidget(
        _wrap(
          child: CustomTextField(
            controller: controller,
            hintText: 'Username',
            obscureText: true,
            enabled: false,
            prefixIcon: const Icon(Icons.person_outline),
            suffixIcon: const Icon(Icons.visibility_outlined),
            textInputAction: TextInputAction.next,
            autofillHints: const <String>[AutofillHints.username],
            onSubmitted: (value) => submittedValue = value,
            fillColor: AppColors.background,
          ),
        ),
      );

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.controller, controller);
      expect(textField.obscureText, isTrue);
      expect(textField.enabled, isFalse);
      expect(textField.textInputAction, TextInputAction.next);
      expect(textField.autofillHints, const <String>[AutofillHints.username]);
      expect(textField.decoration?.hintText, 'Username');
      expect(textField.decoration?.fillColor, AppColors.background);
      expect(find.byIcon(Icons.person_outline), findsOneWidget);
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          child: CustomTextField(
            controller: controller,
            hintText: 'Password',
            onSubmitted: (value) => submittedValue = value,
          ),
        ),
      );

      final defaultField = tester.widget<TextField>(find.byType(TextField));
      expect(defaultField.obscureText, isFalse);
      expect(defaultField.enabled, isTrue);
      expect(defaultField.decoration?.fillColor, AppColors.surface);

      await tester.enterText(find.byType(TextField), 'secret123');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(submittedValue, 'secret123');
    });
  });

  group('PrimaryButton', () {
    testWidgets('handles enabled, disabled, and loading states cleanly', (
      tester,
    ) async {
      var taps = 0;

      await tester.pumpWidget(
        _wrap(
          child: PrimaryButton(text: 'Login', onPressed: () => taps += 1),
        ),
      );

      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      expect(taps, 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.pumpWidget(
        _wrap(
          child: PrimaryButton(
            text: 'Login',
            isLoading: true,
            onPressed: () => taps += 1,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Login'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      expect(taps, 1);

      await tester.pumpWidget(
        _wrap(child: const PrimaryButton(text: 'Login', onPressed: null)),
      );

      final disabledButton = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Login'),
      );
      expect(disabledButton.onPressed, isNull);
    });
  });

  group('GlassContainer', () {
    testWidgets(
      'renders child, preserves semantics, and omits BackdropFilter when useBlur is false',
      (tester) async {
        var taps = 0;

        await tester.pumpWidget(
          _wrap(
            child: GlassContainer(
              child: ElevatedButton(
                onPressed: () => taps += 1,
                child: const Text('Glass Action'),
              ),
            ),
          ),
        );

        expect(find.text('Glass Action'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(ClipRRect), findsNothing);

        await tester.tap(find.text('Glass Action'));
        expect(taps, 1);
      },
    );

    testWidgets(
      'builds BackdropFilter and rounded ClipRRect when useBlur and enableBlur are true',
      (tester) async {
        const radius = BorderRadius.all(Radius.circular(24));

        await tester.pumpWidget(
          _wrap(
            child: const GlassContainer(
              useBlur: true,
              borderRadius: radius,
              child: Text('Frosted'),
            ),
          ),
        );

        expect(find.text('Frosted'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsOneWidget);
        final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
        expect(clip.borderRadius, radius);
      },
    );

    testWidgets(
      'falls back to non-blurred translucent surface when AppGlassTheme.enableBlur is false',
      (tester) async {
        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: disabledBlurTheme,
            home: const Scaffold(
              body: GlassContainer(
                useBlur: true,
                child: Text('Fallback Glass'),
              ),
            ),
          ),
        );

        expect(find.text('Fallback Glass'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        final container = tester.widget<Container>(
          find.descendant(
            of: find.byType(GlassContainer),
            matching: find.byType(Container),
          ),
        );
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.gradient, isNotNull);
        expect(decoration.border, isNotNull);
      },
    );

    testWidgets(
      'applies custom padding, margin, radius, gradient, border, and shadow overrides',
      (tester) async {
        const customGradient = LinearGradient(
          colors: <Color>[AppColors.surface, AppColors.surfaceElevated],
        );
        const customShadow = <BoxShadow>[
          BoxShadow(color: AppColors.glassShadow, blurRadius: 16),
        ];
        const customRadius = BorderRadius.all(Radius.circular(28));

        await tester.pumpWidget(
          _wrap(
            child: const GlassContainer(
              padding: EdgeInsets.all(20),
              margin: EdgeInsets.all(12),
              borderRadius: customRadius,
              gradient: customGradient,
              borderColor: AppColors.primary,
              boxShadow: customShadow,
              child: Text('Styled Glass'),
            ),
          ),
        );

        final container = tester.widget<Container>(
          find.descendant(
            of: find.byType(GlassContainer),
            matching: find.byType(Container),
          ),
        );
        expect(container.padding, const EdgeInsets.all(20));
        expect(container.margin, const EdgeInsets.all(12));
        final decoration = container.decoration! as BoxDecoration;
        expect(decoration.borderRadius, customRadius);
        expect(decoration.gradient, customGradient);
        expect(decoration.border, Border.all(color: AppColors.primary));
        expect(decoration.boxShadow, customShadow);
      },
    );

    testWidgets('renders without overflow at 320px width and 2.0x text scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          width: 320,
          textScale: 2.0,
          child: const GlassContainer(
            useBlur: true,
            padding: EdgeInsets.all(16),
            child: Text(
              'Responsive glass container content that wraps cleanly on narrow viewports.',
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('AmbientBackground', () {
    testWidgets(
      'renders child, allows taps, excludes semantics, and uses no BackdropFilter',
      (tester) async {
        var taps = 0;

        await tester.pumpWidget(
          _wrap(
            child: AmbientBackground(
              child: Center(
                child: ElevatedButton(
                  onPressed: () => taps += 1,
                  child: const Text('Tap Through'),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Tap Through'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(
          find.descendant(
            of: find.byType(AmbientBackground),
            matching: find.byType(ExcludeSemantics),
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Tap Through'));
        expect(taps, 1);
      },
    );

    testWidgets('renders without overflow at 320px width and 2.0x text scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          width: 320,
          textScale: 2.0,
          child: const AmbientBackground(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Ambient background wraps narrow layout text cleanly.',
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
