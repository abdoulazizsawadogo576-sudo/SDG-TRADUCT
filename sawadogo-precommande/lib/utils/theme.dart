import 'package:material_ui/material_ui.dart';

import '../models/shop_settings.dart';

/// Thème premium : fond clair, noir profond, accents dorés discrets.
class AppTheme {
  AppTheme._();

  static const String serif = 'serif';

  static ThemeData build(ShopSettings s) {
    final primary = Color(s.primaryColor);
    final accent = Color(s.accentColor);
    final background = Color(s.backgroundColor);
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      secondary: accent,
      onSecondary: Colors.white,
      tertiary: accent,
      surface: Colors.white,
      onSurface: const Color(0xFF1A1A1A),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF6F4EF),
      surfaceContainer: const Color(0xFFF1EEE7),
      outline: const Color(0xFFD9D4C7),
      outlineVariant: const Color(0xFFE9E5DB),
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
    );
    final text = base.textTheme.apply(
      bodyColor: const Color(0xFF1A1A1A),
      displayColor: const Color(0xFF111111),
    );
    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall
            ?.copyWith(fontFamily: serif, fontWeight: FontWeight.w600),
        titleLarge: text.titleLarge
            ?.copyWith(fontFamily: serif, fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: primary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: serif,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: primary,
          letterSpacing: 0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFECE8DE)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2DDD0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2DDD0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(
              fontWeight: FontWeight.w600, letterSpacing: 0.3),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 48),
          side: const BorderSide(color: Color(0xFFD9D4C7)),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: Colors.white,
        selectedColor: primary,
        secondarySelectedColor: primary,
        side: const BorderSide(color: Color(0xFFE2DDD0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: const TextStyle(fontSize: 13),
      ),
      dividerTheme: const DividerThemeData(
          color: Color(0xFFECE8DE), thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }

  static const whatsappGreen = Color(0xFF1FA855);
}
