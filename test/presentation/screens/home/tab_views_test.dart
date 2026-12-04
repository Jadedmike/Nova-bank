import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/theme/app_glass_theme.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/presentation/screens/home/account_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/activity_tab_view.dart';
import 'package:bank_systm/presentation/widgets/glass_container.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _wrap({required Widget child, double textScale = 1.0}) {
  return MaterialApp(
    theme: AppTheme.darkTheme,
    builder: (context, appChild) {
      return MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: appChild!,
      );
    },
    home: Scaffold(body: child),
  );
}

void main() {
  group('ActivityTabView', () {
    final timestamp = DateTime.utc(2026, 11, 22, 10, 30);

    testWidgets(
      'renders header, loading, empty, populated ordering, logout, and responsive layout',
      (tester) async {
        var logoutCalls = 0;

        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: const <BankTransaction>[],
              isLoading: true,
              onLogout: () => logoutCalls += 1,
            ),
          ),
        );
        expect(find.text('Activity'), findsOneWidget);
        expect(find.text('Transaction history'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: const <BankTransaction>[],
              isLoading: false,
              onLogout: () => logoutCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget);
        expect(find.text('No transactions yet'), findsOneWidget);

        final transactions = <BankTransaction>[
          BankTransaction(
            id: 'tx-2',
            accountId: 'NB-200001',
            type: BankTransactionType.withdrawal,
            amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
            createdAt: timestamp,
          ),
          BankTransaction(
            id: 'tx-1',
            accountId: 'NB-200001',
            type: BankTransactionType.deposit,
            amount: Money.fromMinorUnits(25000, currencyCode: 'USD'),
            createdAt: timestamp.subtract(const Duration(minutes: 5)),
          ),
        ];

        _setViewport(tester, const Size(320, 640));

        await tester.pumpWidget(
          _wrap(
            textScale: 2.0,
            child: ActivityTabView(
              transactions: transactions,
              isLoading: false,
              onLogout: () => logoutCalls += 1,
            ),
          ),
        );

        expect(find.text('-USD 50.00'), findsOneWidget);
        expect(find.text('+USD 250.00'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('-USD 50.00')).dy,
          lessThan(tester.getTopLeft(find.text('+USD 250.00')).dy),
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.logout));
        expect(logoutCalls, 1);
      },
    );

    testWidgets(
      'uses zero BackdropFilters across loading, empty, and populated states with glass empty icon badge',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: const <BankTransaction>[],
              isLoading: true,
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);

        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: const <BankTransaction>[],
              isLoading: false,
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);
        final emptyIconContainer = tester.widget<Container>(
          find
              .ancestor(
                of: find.byIcon(Icons.receipt_long_outlined),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = emptyIconContainer.decoration! as BoxDecoration;
        expect(decoration.gradient, isNotNull);
        expect(decoration.shape, BoxShape.circle);

        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: <BankTransaction>[
                BankTransaction(
                  id: 'tx-1',
                  accountId: 'NB-200001',
                  type: BankTransactionType.deposit,
                  amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
                  createdAt: timestamp,
                ),
              ],
              isLoading: false,
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'uses zero BackdropFilters across loading, empty, and populated states with glass empty icon badge',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: const <BankTransaction>[],
              isLoading: true,
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);

        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: const <BankTransaction>[],
              isLoading: false,
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);
        final emptyIconContainer = tester.widget<Container>(
          find
              .ancestor(
                of: find.byIcon(Icons.receipt_long_outlined),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = emptyIconContainer.decoration! as BoxDecoration;
        expect(decoration.gradient, isNotNull);
        expect(decoration.shape, BoxShape.circle);

        await tester.pumpWidget(
          _wrap(
            child: ActivityTabView(
              transactions: <BankTransaction>[
                BankTransaction(
                  id: 'tx-1',
                  accountId: 'NB-200001',
                  type: BankTransactionType.deposit,
                  amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
                  createdAt: timestamp,
                ),
              ],
              isLoading: false,
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );
  });

  group('AccountTabView', () {
    testWidgets(
      'renders header, loading, error, account fields, logout, and responsive layout',
      (tester) async {
        var logoutCalls = 0;

        await tester.pumpWidget(
          _wrap(
            child: AccountTabView(
              account: null,
              isLoading: true,
              errorMessage: null,
              onLogout: () => logoutCalls += 1,
            ),
          ),
        );
        expect(find.text('Account'), findsOneWidget);
        expect(find.text('Account overview'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            child: AccountTabView(
              account: null,
              isLoading: false,
              errorMessage: 'Storage error. Please try again.',
              onLogout: () => logoutCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        expect(find.text('Storage error. Please try again.'), findsOneWidget);

        final account = BankAccount(
          id: 'NB-200001',
          ownerUserId: 'usr-1',
          accountNumber: 'NB-200001',
          balance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );

        _setViewport(tester, const Size(320, 640));

        await tester.pumpWidget(
          _wrap(
            textScale: 2.0,
            child: AccountTabView(
              account: account,
              isLoading: false,
              errorMessage: null,
              onLogout: () => logoutCalls += 1,
            ),
          ),
        );

        expect(find.text('Account Details'), findsOneWidget);
        expect(find.text('NB-200001'), findsOneWidget);
        expect(find.text('usr-1'), findsOneWidget);
        expect(find.text('USD'), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(Icons.logout));
        expect(logoutCalls, 1);
      },
    );

    testWidgets(
      'uses GlassContainer with single BackdropFilter in loaded and error states and respects enableBlur=false',
      (tester) async {
        final account = BankAccount(
          id: 'NB-200001',
          ownerUserId: 'usr-1',
          accountNumber: 'NB-200001',
          balance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );

        await tester.pumpWidget(
          _wrap(
            child: AccountTabView(
              account: account,
              isLoading: false,
              errorMessage: null,
              onLogout: () {},
            ),
          ),
        );
        expect(
          find.descendant(
            of: find.byType(AccountTabView),
            matching: find.byType(GlassContainer),
          ),
          findsNWidgets(3),
        );
        expect(find.byType(BackdropFilter), findsOneWidget);

        await tester.pumpWidget(
          _wrap(
            child: AccountTabView(
              account: null,
              isLoading: false,
              errorMessage: 'Account unavailable',
              onLogout: () {},
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsOneWidget);

        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: disabledBlurTheme,
            home: Scaffold(
              body: AccountTabView(
                account: account,
                isLoading: false,
                errorMessage: null,
                onLogout: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('Account Details'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            theme: disabledBlurTheme,
            home: Scaffold(
              body: AccountTabView(
                account: null,
                isLoading: false,
                errorMessage: 'Account unavailable',
                onLogout: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('Account unavailable'), findsOneWidget);
      },
    );

    testWidgets(
      'AccountTabView shows copy button on Account ID row only, invokes callback once, hides when account missing, and stays overflow-free at 320px / 2.0x',
      (tester) async {
        final account = BankAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: 'usr-1',
          accountNumber: 'NB-300001',
          balance: Money.fromMinorUnits(125000, currencyCode: 'USD'),
        );
        var copyCalls = 0;

        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          _wrap(
            textScale: 2.0,
            child: AccountTabView(
              account: account,
              isLoading: false,
              errorMessage: null,
              onLogout: () {},
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Account ID'), findsOneWidget);
        expect(find.text('NB-300001'), findsOneWidget);
        expect(find.text('Status'), findsOneWidget);
        expect(find.text('Owner ID'), findsOneWidget);
        expect(find.text('Currency'), findsOneWidget);
        expect(find.text('Current Balance'), findsOneWidget);
        expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
        expect(find.byTooltip('Copy account number'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Copy account number'));
        await tester.pump();
        expect(copyCalls, 1);

        // Absent when loading or account is null.
        await tester.pumpWidget(
          _wrap(
            child: AccountTabView(
              account: null,
              isLoading: true,
              errorMessage: null,
              onLogout: () {},
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.copy_rounded), findsNothing);

        await tester.pumpWidget(
          _wrap(
            child: AccountTabView(
              account: null,
              isLoading: false,
              errorMessage: 'Account unavailable',
              onLogout: () {},
              onCopyAccountNumber: () => copyCalls += 1,
            ),
          ),
        );
        expect(find.byIcon(Icons.copy_rounded), findsNothing);
      },
    );
  });
}
