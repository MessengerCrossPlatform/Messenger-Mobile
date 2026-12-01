import 'package:flutter/material.dart';

import 'designs.dart';
import 'session.dart';

/// Расширение темы: все цвета дизайна, которые нельзя выразить стандартным
/// ColorScheme (фон переписки, пузыри, скругления, узор).
class MessengerTheme extends ThemeExtension<MessengerTheme> {
  final DesignStyle style;

  const MessengerTheme({required this.style});

  @override
  MessengerTheme copyWith({DesignStyle? style}) =>
      MessengerTheme(style: style ?? this.style);

  @override
  MessengerTheme lerp(ThemeExtension<MessengerTheme>? other, double t) {
    if (other is! MessengerTheme) return this;
    return MessengerTheme(style: t < 0.5 ? style : other.style);
  }
}

class AppTheme {
  static const Color seed = Color(0xFF6C5CE7);

  static DesignStyle resolve(Session session) {
    final forced = session.design.forcedBrightness;
    final light = forced == null ? session.isLightTheme : forced == Brightness.light;
    return resolveDesignStyle(
      session.designId,
      session.currentDesignOptions,
      lightTheme: light,
    );
  }

  static DesignStyle resolveFor(
    Session session,
    String designId,
  ) {
    final spec = designById(designId);
    final forced = spec.forcedBrightness;
    final light = forced == null ? session.isLightTheme : forced == Brightness.light;
    return resolveDesignStyle(
      designId,
      session.optionsFor(designId),
      lightTheme: light,
    );
  }

  static ThemeData themeFor(Session session) {
    final style = resolve(session);
    final scheme = ColorScheme.fromSeed(
      seedColor: style.accent,
      brightness: style.brightness,
    ).copyWith(
      primary: style.accent,
      onPrimary: style.onAccent,
      secondary: style.accent,
      onSecondary: style.onAccent,
      surface: style.surface,
      onSurface: style.text,
      surfaceContainerHighest: style.card,
      outline: style.divider,
      error: style.isDark ? const Color(0xFFFF6B6B) : const Color(0xFFD32F2F),
    );

    final baseText = TextStyle(color: style.text);
    final isDark = style.isDark;
    final field = style.field;
    final card = style.card;
    final divider = style.divider;

    final base = ThemeData(
      useMaterial3: true,
      brightness: style.brightness,
      colorScheme: scheme,
      fontFamily: style.fontFamily,
      scaffoldBackgroundColor: style.scaffold,
      canvasColor: style.scaffold,
      cardColor: card,
      dividerColor: divider,
      splashFactory: InkSparkle.splashFactory,
      extensions: [MessengerTheme(style: style)],
    );

    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: style.appBar,
        foregroundColor: style.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: baseText.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          fontFamily: style.fontFamily,
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: style.text,
        displayColor: style.text,
      ),
      primaryTextTheme: base.primaryTextTheme.apply(
        bodyColor: style.onAccent,
        displayColor: style.onAccent,
      ),
      iconTheme: IconThemeData(color: style.text),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: field,
        hintStyle: TextStyle(color: style.subtle),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.cardRadius),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.cardRadius),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.cardRadius),
          borderSide: BorderSide(color: style.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.cardRadius),
          borderSide: BorderSide(color: scheme.error, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          backgroundColor: style.accent,
          foregroundColor: style.onAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(style.cardRadius),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: style.accent,
          side: BorderSide(color: style.divider),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(style.cardRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: style.accent),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: style.accent,
        foregroundColor: style.onAccent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: style.navBar,
        surfaceTintColor: Colors.transparent,
        indicatorColor: style.accent.withValues(alpha: 0.18),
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
                ? style.accent
                : style.subtle,
            fontFamily: style.fontFamily,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? style.accent
                : style.subtle,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.cardRadius - 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(style.cardRadius + 8),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(style.cardRadius + 4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF262B38) : const Color(0xFF2E3340),
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: style.accent,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? style.onAccent
              : (isDark ? style.subtle : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? style.accent
              : (isDark ? const Color(0xFF2A2F3D) : const Color(0xFFD7DBE5)),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: style.accent,
        thumbColor: style.accent,
        inactiveTrackColor: style.subtle.withValues(alpha: 0.25),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: style.field,
        selectedColor: style.accent.withValues(alpha: 0.2),
        labelStyle: TextStyle(color: style.text),
        side: BorderSide(color: style.divider),
      ),
    );
  }

  static DesignStyle styleOf(BuildContext context) {
    final extension =
        Theme.of(context).extension<MessengerTheme>();
    if (extension != null) return extension.style;
    return resolveDesignStyle(
      'classic',
      const {},
      lightTheme: Theme.of(context).brightness == Brightness.light,
    );
  }

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color chatBackground(BuildContext context) =>
      styleOf(context).chatBackground;

  static Color bubbleOther(BuildContext context) =>
      styleOf(context).bubbleOther;

  static Color bubbleOtherText(BuildContext context) =>
      styleOf(context).bubbleOtherText;

  static Color surfaceCard(BuildContext context) => styleOf(context).card;

  static Color subtleText(BuildContext context) => styleOf(context).subtle;

  static Color inputFill(BuildContext context) => styleOf(context).field;

  static LinearGradient headerGradient(BuildContext context) {
    final style = styleOf(context);
    final backdrop = style.backdropGradient;
    if (backdrop != null && backdrop.isNotEmpty) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: backdrop,
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [style.surface, style.scaffold],
    );
  }
}
