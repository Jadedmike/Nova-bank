import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text_styles.dart';

class AppTheme {
  AppTheme._();

  static ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    
    scaffoldBackgroundColor: AppColors.background,

    primaryColor: AppColors.primary,

    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      background: AppColors.background,
      surface: AppColors.surface
    ),

    textTheme: const TextTheme(
      displayLarge: AppTextStyles.appTitle,
      titleLarge: AppTextStyles.screenTitle,
      titleMedium: AppTextStyles.screenTitle,
      bodyLarge: AppTextStyles.body,
      bodyMedium: AppTextStyles.bodySecondary,
      labelLarge: AppTextStyles.button,
    ),

    cardColor : AppColors.surface,

    dividerColor: AppColors.border,
  );
}