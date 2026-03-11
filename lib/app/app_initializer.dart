import 'package:hive_flutter/hive_flutter.dart';
import '../core/constants/app_constants.dart';

class AppInitializer {
  AppInitializer._();

  static Future<void> init() async {
    await Hive.initFlutter();

    await Hive.openBox(AppConstants.userBox);
    await Hive.openBox(AppConstants.accountBox);
    await Hive.openBox(AppConstants.transactionBox);
  }
}
