import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _loadTheme();
  }

  static const String _prefKey = 'lifeos_theme_mode';

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_prefKey);
    if (val != null) {
      state = switch (val) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, mode.name);
  }

  Future<void> toggleTheme() async {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setThemeMode(next);
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

/// Catppuccin colour vocabulary: Mocha (dark) & Latte (light).
class LifeOSPalette {
  // Catppuccin Mocha surfaces
  static const canvas = Color(0xFF1E1E2E); // Mocha Base
  static const surfaceDark = Color(0xFF181825); // Mocha Mantle
  static const surfaceCard = Color(0xFF313244); // Mocha Surface0
  static const surfaceCardHover = Color(0xFF45475A); // Mocha Surface1
  static const borderDark = Color(0xFF45475A); // Mocha Surface1
  static const borderBright = Color(0xFF585B70); // Mocha Surface2

  // Catppuccin Mocha accents
  static const teal = Color(0xFF94E2D5); // Mocha Teal
  static const sage = Color(0xFFA6E3A1); // Mocha Green
  static const clay = Color(0xFFFAB387); // Mocha Peach
  static const sand = Color(0xFFF9E2AF); // Mocha Yellow
  static const rust = Color(0xFFF38BA8); // Mocha Red
  static const slate = Color(0xFF89B4FA); // Mocha Blue
}

class AppTheme {
  // Catppuccin Latte (Light)
  static final lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: const ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF179299), // Latte Teal
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFCDEEEB),
      onPrimaryContainer: Color(0xFF0C4A4E),
      secondary: Color(0xFF40A02B), // Latte Green
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFD7F2D1),
      onSecondaryContainer: Color(0xFF1D4D12),
      tertiary: Color(0xFFFE640B), // Latte Peach
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFFFFDFCC),
      onTertiaryContainer: Color(0xFF5E2502),
      error: Color(0xFFD20F39), // Latte Red
      onError: Colors.white,
      errorContainer: Color(0xFFFAD1D9),
      onErrorContainer: Color(0xFF5C0619),
      surface: Color(0xFFEFF1F5), // Latte Base
      onSurface: Color(0xFF4C4F69), // Latte Text
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFE6E9EF), // Latte Mantle
      surfaceContainer: Color(0xFFDCE0E8), // Latte Crust
      surfaceContainerHigh: Color(0xFFCCD0DA), // Latte Surface0
      surfaceContainerHighest: Color(0xFFBCC0CC), // Latte Surface1
      onSurfaceVariant: Color(0xFF6C6F85), // Latte Subtext0
      outline: Color(0xFF9CA0B0), // Latte Overlay0
      outlineVariant: Color(0xFFDCE0E8),
    ),
    scaffoldBackgroundColor: const Color(0xFFEFF1F5),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFDCE0E8), width: 1),
      ),
    ),
    appBarTheme: const AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Color(0xFFEFF1F5),
      foregroundColor: Color(0xFF4C4F69),
      centerTitle: false,
    ),
  );

  // Catppuccin Mocha (Dark)
  static final darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme(
      brightness: Brightness.dark,
      primary: LifeOSPalette.teal,
      onPrimary: Color(0xFF11111B),
      primaryContainer: Color(0xFF284647),
      onPrimaryContainer: Color(0xFF94E2D5),
      secondary: LifeOSPalette.sage,
      onSecondary: Color(0xFF11111B),
      secondaryContainer: Color(0xFF2B4230),
      onSecondaryContainer: Color(0xFFA6E3A1),
      tertiary: LifeOSPalette.clay,
      onTertiary: Color(0xFF11111B),
      tertiaryContainer: Color(0xFF47332A),
      onTertiaryContainer: Color(0xFFFAB387),
      error: LifeOSPalette.rust,
      onError: Color(0xFF11111B),
      errorContainer: Color(0xFF4A2532),
      onErrorContainer: Color(0xFFF38BA8),
      surface: LifeOSPalette.surfaceDark,
      onSurface: Color(0xFFCDD6F4), // Mocha Text
      surfaceContainerLowest: Color(0xFF11111B), // Mocha Crust
      surfaceContainerLow: LifeOSPalette.surfaceDark,
      surfaceContainer: LifeOSPalette.surfaceCard,
      surfaceContainerHigh: LifeOSPalette.surfaceCardHover,
      surfaceContainerHighest: LifeOSPalette.borderBright,
      onSurfaceVariant: Color(0xFFA6ADC8), // Mocha Subtext0
      outline: Color(0xFF6C7086), // Mocha Overlay0
      outlineVariant: LifeOSPalette.borderDark,
    ),
    scaffoldBackgroundColor: LifeOSPalette.canvas,
    cardTheme: CardThemeData(
      elevation: 0,
      color: LifeOSPalette.surfaceCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: LifeOSPalette.borderDark, width: 1),
      ),
    ),
    appBarTheme: const AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: LifeOSPalette.canvas,
      centerTitle: false,
      foregroundColor: Colors.white,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: LifeOSPalette.surfaceDark,
      modalBackgroundColor: LifeOSPalette.surfaceDark,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: LifeOSPalette.surfaceDark,
    ),
  );
}
