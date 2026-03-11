import '../../core/utils/hash_helper.dart';
import '../../core/utils/account_id_generator.dart';
import '../models/user_model.dart';
import '../models/account_model.dart';
import 'storage_service.dart';

class AuthService {
  AuthService._();

  static Future<void> register({
    required String username,
    required String password,
  }) async {
    final passwordHash = HashHelper.hashPassword(password);

    final user = UserModel(username: username, passwordHash: passwordHash);

    await StorageService.userBox.put('user', {
      'username': user.username,
      'passwordHash': user.passwordHash,
    });

    final account = AccountModel(
      accountId: AccountIdGenerator.generate(),
      balance: 5000,
    );

    await StorageService.accountBox.put('account', {
      'accountId': account.accountId,
      'balance': account.balance,
    });
  }

  static bool hasUser() {
    return StorageService.userBox.isNotEmpty;
  }

  static Map? getUser() {
    return StorageService.userBox.get('user');
  }

  static Map? getAccount() {
    return StorageService.accountBox.get('account');
  }

  static Future<void> logout() async {
    // For now, logout only navigates back to Login from UI.
    // We keep stored data so the user can log in again.
  }
}
