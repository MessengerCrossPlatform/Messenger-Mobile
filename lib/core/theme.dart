import 'package:flutter/material.dart';

class AppTheme {
  static const Color seed = Color(0xFF6C5CE7);

  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get light => _build(Brightness.light);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    ).copyWith(
      primary: isDark ? const Color(0xFF8B7CFF) : seed,
      surface: isDark ? const Color(0xFF12141A) : const Color(0xFFF8F9FC),
    );

    final scaffold = isDark ? const Color(0xFF0D0F14) : const Color(0xFFF2F4F9);
    final card = isDark ? const Color(0xFF181B24) : Colors.white;
    final field = isDark ? const Color(0xFF1D212C) : Colors.white;
    final divider = isDark ? const Color(0xFF242936) : const Color(0xFFE5E8F0);

    final baseText = TextStyle(
      color: isDark ? Colors.white : const Color(0xFF16181D),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      dividerColor: divider,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold,
        foregroundColor: isDark ? Colors.white : const Color(0xFF16181D),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: baseText.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      textTheme: ThemeData(brightness: brightness).textTheme.apply(
            bodyColor: isDark ? const Color(0xFFE7E9EF) : const Color(0xFF1D2028),
            displayColor: isDark ? Colors.white : const Color(0xFF16181D),
          ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        hintStyle: TextStyle(
          color: isDark ? const Color(0xFF8A90A2) : const Color(0xFF8B91A1),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF12141A) : Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primary.withValues(alpha: 0.18),
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : (isDark
                    ? const Color(0xFF8A90A2)
                    : const Color(0xFF7A8090)),
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : (isDark
                    ? const Color(0xFF8A90A2)
                    : const Color(0xFF7A8090)),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? const Color(0xFF262B38) : const Color(0xFF2E3340),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : (isDark ? const Color(0xFF8A90A2) : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : (isDark ? const Color(0xFF2A2F3D) : const Color(0xFFD7DBE5)),
        ),
      ),
    );
  }

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color chatBackground(BuildContext context) => isDark(context)
      ? const Color(0xFF0B0D12)
      : const Color(0xFFE9EDF5);

  static Color bubbleOther(BuildContext context) => isDark(context)
      ? const Color(0xFF1C202B)
      : Colors.white;

  static Color bubbleOtherText(BuildContext context) => isDark(context)
      ? const Color(0xFFE9EBF2)
      : const Color(0xFF1B1E25);

  static Color surfaceCard(BuildContext context) =>
      isDark(context) ? const Color(0xFF181B24) : Colors.white;

  static Color subtleText(BuildContext context) => isDark(context)
      ? const Color(0xFF8A90A2)
      : const Color(0xFF7A8090);

  static Color inputFill(BuildContext context) =>
      isDark(context) ? const Color(0xFF1D212C) : Colors.white;

  static LinearGradient headerGradient(BuildContext context) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark(context)
            ? [const Color(0xFF20243A), const Color(0xFF141722)]
            : [const Color(0xFF6C5CE7), const Color(0xFF8B7CFF)],
      );
}
