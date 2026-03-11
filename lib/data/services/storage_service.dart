import 'package:hive/hive.dart';
import '../../core/constants/app_constants.dart';

class StorageService {
  StorageService._();

  static Box get userBox => Hive.box(AppConstants.userBox);
  static Box get accountBox => Hive.box(AppConstants.accountBox);
  static Box get transactionBox => Hive.box(AppConstants.transactionBox);
}