import 'dart:math';

class AccountIdGenerator {
  AccountIdGenerator._();

  static String generate() {
    final random = Random();
    final number = 100000 + random.nextInt(900000);
    return 'NB-$number';
  }
}
