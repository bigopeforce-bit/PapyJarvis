import 'package:flutter/material.dart';

/// PapyJarvis 3D design system — deep cosmic glass with neon depth.
class AppTheme {
  AppTheme._();

  // Core palette
  static const bgTop = Color(0xFF07111F);
  static const bgBottom = Color(0xFF02060D);
  static const surface = Color(0xFF0D1A2B);
  static const surface2 = Color(0xFF13263D);
  static const panel = Color(0xFF162B42);

  static const cyan = Color(0xFF29F3FF);
  static const cyanDeep = Color(0xFF00A8C6);
  static const violet = Color(0xFF8B5CF6);
  static const mint = Color(0xFF4EF2C2);
  static const amber = Color(0xFFFFC857);
  static const warning = amber;
  static const danger = Color(0xFFFF5D7A);
  static const success = Color(0xFF35E39A);

  static const text = Color(0xFFECF7FF);
  static const textMuted = Color(0xFF8EA6BF);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: cyan,
      brightness: Brightness.dark,
      surface: surface,
    ).copyWith(
      primary: cyan,
      secondary: violet,
      tertiary: mint,
      onPrimary: const Color(0xFF001317),
      surface: surface,
      surfaceContainerHighest: surface2,
      onSurface: text,
      onSurfaceVariant: textMuted,
      outline: const Color(0xFF2A4563),
      error: danger,
    );
    return _base(scheme, dark: true).copyWith(
      scaffoldBackgroundColor: bgBottom,
      cardColor: surface,
    );
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: cyanDeep,
      brightness: Brightness.light,
      surface: const Color(0xFFF4FAFF),
    ).copyWith(
      primary: const Color(0xFF008DA8),
      secondary: const Color(0xFF6D4DE3),
      tertiary: const Color(0xFF00A97A),
      onPrimary: Colors.white,
      surface: const Color(0xFFF4FAFF),
      surfaceContainerHighest: Colors.white,
      onSurface: const Color(0xFF102033),
      onSurfaceVariant: const Color(0xFF567089),
      outline: const Color(0xFFC9DAEA),
      error: const Color(0xFFD94462),
    );
    return _base(scheme, dark: false).copyWith(
      scaffoldBackgroundColor: const Color(0xFFEAF3FB),
      cardColor: Colors.white,
    );
  }

  static ThemeData _base(ColorScheme scheme, {required bool dark}) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surface.withValues(alpha: dark ? 0.72 : 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: scheme.outline.withValues(alpha: dark ? 0.45 : 0.55)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.72 : 0.95),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.8)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outline.withValues(alpha: 0.45)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: scheme.outline.withValues(alpha: 0.45)),
        backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF16283D) : const Color(0xFF18324A),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outline.withValues(alpha: 0.35),
        thickness: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  /// 3D card decoration for containers.
  static BoxDecoration depthCard(BuildContext context, {Color? color, double radius = 24, bool glow = false}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = color ?? (dark ? surface : Colors.white);
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? [base.withValues(alpha: 0.95), Color.lerp(base, Colors.black, 0.25)!.withValues(alpha: 0.95)]
            : [Colors.white, Color.lerp(base, const Color(0xFFDCEAF8), 0.35)!],
      ),
      border: Border.all(color: dark ? Colors.white.withValues(alpha: 0.10) : Colors.white.withValues(alpha: 0.9), width: 1),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10),
          blurRadius: 22,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: (glow ? cyan : Colors.white).withValues(alpha: dark ? (glow ? 0.12 : 0.04) : 0.7),
          blurRadius: glow ? 18 : 2,
          offset: const Offset(0, -1),
        ),
      ],
    );
  }
}
