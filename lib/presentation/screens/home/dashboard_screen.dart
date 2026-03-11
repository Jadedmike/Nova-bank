import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/services/bank_service.dart';
import '../../../data/services/storage_service.dart';
import '../../../data/services/auth_service.dart';
import '../auth/login_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map? account;
  List transactions = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    account = BankService.getAccount();
    transactions = StorageService.transactionBox.get('list') ?? [];
    setState(() {});
  }

  Future<void> _logout() async {
    await AuthService.logout();

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  Future<void> _showAmountDialog({
    required String title,
    required Future<void> Function(double amount)? onDeposit,
    required Future<bool> Function(double amount)? onWithdraw,
  }) async {
    final controller = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(title, style: AppTextStyles.sectionTitle),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            style: AppTextStyles.body,
            decoration: InputDecoration(
              hintText: 'Enter amount',
              hintStyle: AppTextStyles.bodySecondary,
              filled: true,
              fillColor: AppColors.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: AppTextStyles.bodySecondary),
            ),
            TextButton(
              onPressed: () async {
                final amount = double.tryParse(controller.text);

                if (amount == null || amount <= 0) {
                  _showMessage('Enter valid amount');
                  return;
                }

                if (title == 'Deposit' && onDeposit != null) {
                  await onDeposit(amount);
                }

                if (title == 'Withdraw' && onWithdraw != null) {
                  final success = await onWithdraw(amount);

                  if (!success) {
                    Navigator.pop(context);
                    _showMessage('Insufficient balance');
                    _loadData();
                    return;
                  }
                }

                Navigator.pop(context);
                _loadData();
              },
              child: Text(
                'Confirm',
                style: AppTextStyles.body.copyWith(color: AppColors.primary),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showTransferDialog() async {
    final accountController = TextEditingController();
    final amountController = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text('Transfer', style: AppTextStyles.sectionTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: accountController,
                style: AppTextStyles.body,
                decoration: InputDecoration(
                  hintText: 'Account ID',
                  hintStyle: AppTextStyles.bodySecondary,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                style: AppTextStyles.body,
                decoration: InputDecoration(
                  hintText: 'Amount',
                  hintStyle: AppTextStyles.bodySecondary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: AppTextStyles.bodySecondary),
            ),
            TextButton(
              onPressed: () async {
                final accountId = accountController.text.trim();
                final amount = double.tryParse(amountController.text.trim());

                if (accountId.isEmpty || amount == null || amount <= 0) {
                  _showMessage('Enter valid data');
                  return;
                }

                final success = await BankService.transfer(amount, accountId);

                Navigator.pop(context);

                if (!success) {
                  _showMessage('Insufficient balance');
                }

                _loadData();
              },
              child: Text(
                'Send',
                style: AppTextStyles.body.copyWith(color: AppColors.primary),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surface,
        behavior: SnackBarBehavior.floating,
        content: Text(
          message,
          style: AppTextStyles.body.copyWith(color: AppColors.textPrimary),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final balance = account?['balance'] ?? 0;
    final accountId = account?['accountId'] ?? 'NB-000000';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Nova Bank', style: AppTextStyles.appTitle),
                  IconButton(
                    icon: const Icon(Icons.logout),
                    color: AppColors.textPrimary,
                    onPressed: _logout,
                  ),
                ],
              ),

              const SizedBox(height: 6),

              Text('Welcome back', style: AppTextStyles.bodySecondary),

              const SizedBox(height: 30),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Current Balance', style: AppTextStyles.bodySecondary),
                    const SizedBox(height: 12),
                    Text(
                      '\$${balance.toString()}',
                      style: AppTextStyles.appTitle,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Account ID: $accountId',
                      style: AppTextStyles.bodySecondary,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ActionButton(
                    icon: Icons.arrow_downward,
                    text: 'Deposit',
                    onTap: () {
                      _showAmountDialog(
                        title: 'Deposit',
                        onDeposit: BankService.deposit,
                        onWithdraw: null,
                      );
                    },
                  ),
                  _ActionButton(
                    icon: Icons.arrow_upward,
                    text: 'Withdraw',
                    onTap: () {
                      _showAmountDialog(
                        title: 'Withdraw',
                        onDeposit: null,
                        onWithdraw: BankService.withdraw,
                      );
                    },
                  ),
                  _ActionButton(
                    icon: Icons.swap_horiz,
                    text: 'Transfer',
                    onTap: _showTransferDialog,
                  ),
                ],
              ),

              const SizedBox(height: 30),

              Text('Recent Transactions', style: AppTextStyles.screenTitle),

              const SizedBox(height: 16),

              Expanded(
                child: transactions.isEmpty
                    ? Center(
                        child: Text(
                          'No transactions yet',
                          style: AppTextStyles.bodySecondary,
                        ),
                      )
                    : ListView.builder(
                        itemCount: transactions.length,
                        itemBuilder: (context, index) {
                          final tx =
                              transactions[transactions.length - 1 - index];

                          final type = tx['type'];
                          final amount = tx['amount'];
                          final toAccount = tx['to'];

                          final isDeposit = type == 'Deposit';

                          String title;

                          if (type == 'Transfer' && toAccount != null) {
                            title = 'Transfer → $toAccount';
                          } else {
                            title = type;
                          }

                          return _TransactionItem(
                            title: title,
                            amount: isDeposit ? '+$amount' : '-$amount',
                            color: isDeposit ? Colors.green : Colors.red,
                            icon: isDeposit
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.textPrimary),
            const SizedBox(height: 6),
            Text(text, style: AppTextStyles.body),
          ],
        ),
      ),
    );
  }
}

class _TransactionItem extends StatelessWidget {
  final String title;
  final String amount;
  final Color color;
  final IconData icon;

  const _TransactionItem({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 14),
          Expanded(child: Text(title, style: AppTextStyles.body)),
          Text(amount, style: AppTextStyles.body.copyWith(color: color)),
        ],
      ),
    );
  }
}
