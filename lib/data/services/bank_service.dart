import 'storage_service.dart';

class BankService {
  BankService._();

  static Map? getAccount() {
    return StorageService.accountBox.get('account');
  }

  static Future<void> deposit(double amount) async {
    final account = StorageService.accountBox.get('account');

    final newBalance = account['balance'] + amount;

    await StorageService.accountBox.put('account', {
      'accountId': account['accountId'],
      'balance': newBalance,
    });

    await _addTransaction('Deposit', amount);
  }

  static Future<bool> withdraw(double amount) async {
    final account = StorageService.accountBox.get('account');

    final balance = account['balance'];

    if (amount > balance) {
      return false;
    }

    final newBalance = balance - amount;

    await StorageService.accountBox.put('account', {
      'accountId': account['accountId'],
      'balance': newBalance,
    });

    await _addTransaction('Withdraw', amount);

    return true;
  }

  static Future<void> _addTransaction(
    String type,
    double amount, [
    String? toAccount,
  ]) async {
    final transactions = StorageService.transactionBox.get('list') ?? [];

    transactions.add({
      'type': type,
      'amount': amount,
      'to': toAccount,
      'date': DateTime.now().toString(),
    });

    await StorageService.transactionBox.put('list', transactions);
  }

  static Future<bool> transfer(double amount, String toAccount) async {
    final account = StorageService.accountBox.get('account');

    final balance = account['balance'];

    if (amount > balance) {
      return false;
    }

    final newBalance = balance - amount;

    await StorageService.accountBox.put('account', {
      'accountId': account['accountId'],
      'balance': newBalance,
    });

    await _addTransaction('Transfer', amount, toAccount);

    return true;
  }
}
