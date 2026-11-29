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

/// The app's colour vocabulary.
///
/// Deliberately low-saturation: muted slate surfaces with a single restrained
/// teal accent, so long sessions stay comfortable instead of glowing. The
/// three domain hues (teal / sage / clay) are desaturated versions of the old
/// neon accents and are used sparingly, mostly as small icons and thin rules.
class LifeOSPalette {
  // Base background & surfaces (refined deep slate)
  static const canvas = Color(0xFF0B0F14);
  static const surfaceDark = Color(0xFF121821);
  static const surfaceCard = Color(0xFF18202B);
  static const surfaceCardHover = Color(0xFF202A38);
  static const borderDark = Color(0xFF273242);
  static const borderBright = Color(0xFF39485E);

  // Crisp, modern domain accents
  static const teal = Color(0xFF2DD4BF); // Focus & primary accent
  static const sage = Color(0xFF4ADE80); // Habits & positive growth
  static const clay = Color(0xFFF59E0B); // Finance & budgets
  static const sand = Color(0xFFFBBF24); // Pending & warnings
  static const rust = Color(0xFFF87171); // Overdue & expenses
  static const slate = Color(0xFF60A5FA); // Tasks & cloud sync
}

class AppTheme {
  static final lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0D9488),
      brightness: Brightness.light,
      surface: const Color(0xFFF4F6F9),
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFEEF2F6),
      surfaceContainer: const Color(0xFFE5E9F0),
      surfaceContainerHigh: const Color(0xFFD8DEE8),
    ),
    scaffoldBackgroundColor: const Color(0xFFF4F6F9),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE5E9F0), width: 1),
      ),
    ),
    appBarTheme: const AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Color(0xFFF4F6F9),
      centerTitle: false,
    ),
  );

  static final darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme(
      brightness: Brightness.dark,
      primary: LifeOSPalette.teal,
      onPrimary: Color(0xFF06201D),
      primaryContainer: Color(0xFF133834),
      onPrimaryContainer: Color(0xFF99F6E4),
      secondary: LifeOSPalette.sage,
      onSecondary: Color(0xFF072112),
      secondaryContainer: Color(0xFF153222),
      onSecondaryContainer: Color(0xFFBBF7D0),
      tertiary: LifeOSPalette.clay,
      onTertiary: Color(0xFF261703),
      tertiaryContainer: Color(0xFF38270B),
      onTertiaryContainer: Color(0xFFFDE68A),
      error: LifeOSPalette.rust,
      onError: Color(0xFF2B0A0A),
      errorContainer: Color(0xFF3F1618),
      onErrorContainer: Color(0xFFFECACA),
      surface: LifeOSPalette.surfaceDark,
      onSurface: Color(0xFFF1F5F9),
      surfaceContainerLowest: LifeOSPalette.canvas,
      surfaceContainerLow: LifeOSPalette.surfaceDark,
      surfaceContainer: LifeOSPalette.surfaceCard,
      surfaceContainerHigh: LifeOSPalette.surfaceCardHover,
      surfaceContainerHighest: Color(0xFF273242),
      onSurfaceVariant: Color(0xFF94A3B8),
      outline: Color(0xFF475569),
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
