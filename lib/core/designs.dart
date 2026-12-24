import 'package:flutter/material.dart';

/// Описание дизайнов интерфейса.
///
/// Идея повторяет веб-версию: дизайн — это не только акцентный цвет, а
/// целый набор цветов, шрифт, форма пузырей и фон переписки. Настройки
/// хранятся локально в [Session], поэтому применяются мгновенно и не
/// зависят от сервера.

enum DesignOptionType { swatch, choice, toggle, range }

enum DesignPattern { none, dots, scanlines }

class DesignChoice {
  final String id;
  final String label;
  final String? color;
  final List<String>? gradient;

  const DesignChoice({
    required this.id,
    required this.label,
    this.color,
    this.gradient,
  });
}

class DesignOption {
  final String key;
  final String label;
  final DesignOptionType type;
  final dynamic defaultValue;
  final List<String> values;
  final List<DesignChoice> choices;
  final double min;
  final double max;
  final double step;
  final String unit;

  const DesignOption.swatch({
    required this.key,
    required this.label,
    required String defaultColor,
    required this.values,
  })  : type = DesignOptionType.swatch,
        defaultValue = defaultColor,
        choices = const [],
        min = 0,
        max = 0,
        step = 0,
        unit = '';

  const DesignOption.choice({
    required this.key,
    required this.label,
    required String defaultChoice,
    required this.choices,
  })  : type = DesignOptionType.choice,
        defaultValue = defaultChoice,
        values = const [],
        min = 0,
        max = 0,
        step = 0,
        unit = '';

  const DesignOption.toggle({
    required this.key,
    required this.label,
    required bool defaultOn,
  })  : type = DesignOptionType.toggle,
        defaultValue = defaultOn,
        values = const [],
        choices = const [],
        min = 0,
        max = 0,
        step = 0,
        unit = '';

  const DesignOption.range({
    required this.key,
    required this.label,
    required double initialValue,
    required this.min,
    required this.max,
    this.step = 1,
    this.unit = '',
  })  : type = DesignOptionType.range,
        defaultValue = initialValue,
        values = const [],
        choices = const [];
}

class DesignSpec {
  final String id;
  final String name;
  final String hint;
  final List<DesignOption> options;

  /// null — пользователь сам выбирает светлую или тёмную тему.
  final Brightness? forcedBrightness;

  const DesignSpec({
    required this.id,
    required this.name,
    required this.hint,
    this.options = const [],
    this.forcedBrightness,
  });
}

class DesignStyle {
  final Brightness brightness;
  final Color accent;
  final Color onAccent;
  final Color scaffold;
  final Color surface;
  final Color card;
  final Color field;
  final Color divider;
  final Color text;
  final Color subtle;
  final Color chatBackground;
  final Color bubbleMine;
  final Color bubbleMineText;
  final Color bubbleOther;
  final Color bubbleOtherText;
  final Color appBar;
  final Color navBar;
  final Color? bubbleBorder;
  final double bubbleBorderWidth;
  final List<BoxShadow> bubbleShadow;
  final double bubbleRadius;
  final double cardRadius;
  final String? fontFamily;
  final DesignPattern pattern;
  final List<Color>? backdropGradient;
  final double chatTint;
  final bool glowText;

  const DesignStyle({
    required this.brightness,
    required this.accent,
    required this.onAccent,
    required this.scaffold,
    required this.surface,
    required this.card,
    required this.field,
    required this.divider,
    required this.text,
    required this.subtle,
    required this.chatBackground,
    required this.bubbleMine,
    required this.bubbleMineText,
    required this.bubbleOther,
    required this.bubbleOtherText,
    required this.appBar,
    required this.navBar,
    this.bubbleBorder,
    this.bubbleBorderWidth = 0,
    this.bubbleShadow = const [],
    this.bubbleRadius = 18,
    this.cardRadius = 16,
    this.fontFamily,
    this.pattern = DesignPattern.none,
    this.backdropGradient,
    this.chatTint = 0,
    this.glowText = false,
  });

  bool get isDark => brightness == Brightness.dark;
  bool get hasBackdrop => backdropGradient != null;
}

const List<String> _midnightAccents = [
  '#3a5bdb',
  '#7a4fd6',
  '#0e7c66',
  '#c2410c',
];

const List<String> _glassAccents = [
  '#0a63d6',
  '#7b3de0',
  '#c2185b',
  '#0b7a5e',
];

const List<String> _paperAccents = [
  '#d23f00',
  '#1f45d1',
  '#151515',
  '#0b7a5e',
];

const List<String> _brutalAccents = [
  '#ffd84d',
  '#ff9ec7',
  '#9ee6c4',
  '#a8c7ff',
];

const List<String> _brutalBackgrounds = [
  '#e6deff',
  '#fff4d6',
  '#d9f5e8',
  '#ffe1ec',
];

const List<String> _retroTitles = [
  '#000080',
  '#800000',
  '#006400',
  '#400080',
];

const List<String> _retroDesktops = [
  '#008080',
  '#3a6ea5',
  '#5a4a7a',
  '#4a6a3a',
];

const List<String> _airAccents = [
  '#2b6e51',
  '#3a55c8',
  '#b4472d',
  '#1d2321',
];

const List<DesignChoice> _glassGradients = [
  DesignChoice(
    id: 'aurora',
    label: 'Аврора',
    gradient: ['#140e3a', '#ff548c', '#ffaa3c', '#2e6eff', '#823cff'],
  ),
  DesignChoice(
    id: 'sunset',
    label: 'Закат',
    gradient: ['#2a0e1f', '#ff7a45', '#ffc75f', '#d6336c', '#6a1b9a'],
  ),
  DesignChoice(
    id: 'ocean',
    label: 'Океан',
    gradient: ['#061a2e', '#00b4d8', '#7ae7c7', '#0353a4', '#3a0ca3'],
  ),
  DesignChoice(
    id: 'forest',
    label: 'Лес',
    gradient: ['#0b1f14', '#2d9f6b', '#c5e063', '#126e82', '#1b4332'],
  ),
  DesignChoice(
    id: 'graphite',
    label: 'Графит',
    gradient: ['#121316', '#5e6472', '#a3a9b6', '#2f333b', '#7c8494'],
  ),
];

const List<DesignChoice> _terminalColors = [
  DesignChoice(id: 'green', label: 'Зелёный', color: '#9cff9c'),
  DesignChoice(id: 'amber', label: 'Янтарный', color: '#ffb347'),
  DesignChoice(id: 'cyan', label: 'Голубой', color: '#7fe7ff'),
  DesignChoice(id: 'white', label: 'Белый', color: '#e8e8e8'),
];

const List<DesignSpec> kDesigns = [
  DesignSpec(
    id: 'classic',
    name: 'Классика',
    hint: 'Исходный вид приложения. Светлая и тёмная тема на выбор.',
  ),
  DesignSpec(
    id: 'midnight',
    name: 'Midnight',
    hint: 'Глубокий графит, один яркий акцент и мягкие пузыри.',
    forcedBrightness: Brightness.dark,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'dark',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.swatch(
        key: 'accent',
        label: 'Акцент',
        defaultColor: '#3a5bdb',
        values: _midnightAccents,
      ),
      DesignOption.toggle(
        key: 'dots',
        label: 'Точечный узор в переписке',
        defaultOn: true,
      ),
    ],
  ),
  DesignSpec(
    id: 'glass',
    name: 'Liquid Glass',
    hint: 'Стеклянные панели с размытием поверх цветного градиента.',
    forcedBrightness: Brightness.dark,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'dark',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.choice(
        key: 'gradient',
        label: 'Градиент фона',
        defaultChoice: 'aurora',
        choices: _glassGradients,
      ),
      DesignOption.swatch(
        key: 'accent',
        label: 'Цвет своих сообщений',
        defaultColor: '#0a63d6',
        values: _glassAccents,
      ),
      DesignOption.range(
        key: 'tint',
        label: 'Затемнение стекла',
        initialValue: 32,
        min: 0,
        max: 80,
        step: 2,
        unit: '%',
      ),
    ],
  ),
  DesignSpec(
    id: 'paper',
    name: 'Бумага',
    hint: 'Светлый строгий стиль: крупный шрифт, тонкие линии, лента сообщений.',
    forcedBrightness: Brightness.light,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'light',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.swatch(
        key: 'accent',
        label: 'Акцент',
        defaultColor: '#d23f00',
        values: _paperAccents,
      ),
      DesignOption.toggle(
        key: 'feed',
        label: 'Лента без пузырей',
        defaultOn: true,
      ),
    ],
  ),
  DesignSpec(
    id: 'brutal',
    name: 'Брутализм',
    hint: 'Яркие цвета, толстые обводки и жёсткие тени.',
    forcedBrightness: Brightness.light,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'light',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.swatch(
        key: 'accent',
        label: 'Свои сообщения и кнопки',
        defaultColor: '#ffd84d',
        values: _brutalAccents,
      ),
      DesignOption.swatch(
        key: 'background',
        label: 'Фон',
        defaultColor: '#e6deff',
        values: _brutalBackgrounds,
      ),
      DesignOption.range(
        key: 'shadow',
        label: 'Глубина тени',
        initialValue: 5,
        min: 0,
        max: 10,
        unit: 'px',
      ),
    ],
  ),
  DesignSpec(
    id: 'terminal',
    name: 'Терминал',
    hint: 'Моноширинный шрифт и светящийся текст старого монитора.',
    forcedBrightness: Brightness.dark,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'dark',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.choice(
        key: 'phosphor',
        label: 'Цвет люминофора',
        defaultChoice: 'green',
        choices: _terminalColors,
      ),
      DesignOption.toggle(
        key: 'scanlines',
        label: 'Строки развёртки',
        defaultOn: true,
      ),
      DesignOption.toggle(
        key: 'glow',
        label: 'Свечение текста',
        defaultOn: true,
      ),
    ],
  ),
  DesignSpec(
    id: 'retro',
    name: 'Ретро-98',
    hint: 'Серые объёмные окна и синие заголовки, как в мессенджерах нулевых.',
    forcedBrightness: Brightness.light,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'light',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.swatch(
        key: 'titlebar',
        label: 'Заголовки окон',
        defaultColor: '#000080',
        values: _retroTitles,
      ),
      DesignOption.swatch(
        key: 'desktop',
        label: 'Рабочий стол',
        defaultColor: '#008080',
        values: _retroDesktops,
      ),
    ],
  ),
  DesignSpec(
    id: 'air',
    name: 'Воздух',
    hint: 'Светлый и спокойный: много воздуха, мягкие тени.',
    forcedBrightness: Brightness.light,
    options: [
      DesignOption.choice(
        key: 'chatBackground',
        label: 'Фон переписки',
        defaultChoice: 'light',
        choices: [
          DesignChoice(id: 'light', label: 'Светлый', color: '#F4F4F4'),
          DesignChoice(id: 'dark', label: 'Тёмный', color: '#17191F'),
        ],
      ),
      DesignOption.swatch(
        key: 'accent',
        label: 'Акцент',
        defaultColor: '#2b6e51',
        values: _airAccents,
      ),
    ],
  ),
];

DesignSpec designById(String id) {
  for (final design in kDesigns) {
    if (design.id == id) return design;
  }
  return kDesigns.first;
}

Color colorFromHex(String? value, Color fallback) {
  if (value == null) return fallback;
  var text = value.trim();
  if (!text.startsWith('#')) text = '#$text';
  if (text.length == 7) {
    final parsed = int.tryParse(text.substring(1), radix: 16);
    if (parsed != null) return Color(0xFF000000 | parsed);
  }
  return fallback;
}

String _optionString(
  Map<String, dynamic> options,
  String key,
  String fallback,
) {
  final value = options[key];
  return value is String && value.isNotEmpty ? value : fallback;
}

bool _optionBool(Map<String, dynamic> options, String key, bool fallback) {
  final value = options[key];
  return value is bool ? value : fallback;
}

double _optionNumber(
  Map<String, dynamic> options,
  String key,
  double fallback,
) {
  final value = options[key];
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? fallback;
}

class _Phosphor {
  final Color foreground;
  final Color dim;
  final Color alternate;
  final Color background;
  final Color line;

  const _Phosphor({
    required this.foreground,
    required this.dim,
    required this.alternate,
    required this.background,
    required this.line,
  });
}

const Map<String, _Phosphor> _phosphors = {
  'green': _Phosphor(
    foreground: Color(0xFF9CFF9C),
    dim: Color(0xFF5FAF6F),
    alternate: Color(0xFFFFB347),
    background: Color(0xFF070B07),
    line: Color(0xFF2E7A40),
  ),
  'amber': _Phosphor(
    foreground: Color(0xFFFFB347),
    dim: Color(0xFFB88038),
    alternate: Color(0xFF9CFF9C),
    background: Color(0xFF0D0905),
    line: Color(0xFF7A5420),
  ),
  'cyan': _Phosphor(
    foreground: Color(0xFF7FE7FF),
    dim: Color(0xFF4F9FB3),
    alternate: Color(0xFFFFD36B),
    background: Color(0xFF05090C),
    line: Color(0xFF235E6E),
  ),
  'white': _Phosphor(
    foreground: Color(0xFFE8E8E8),
    dim: Color(0xFF9A9A9A),
    alternate: Color(0xFF7FD8FF),
    background: Color(0xFF0A0A0A),
    line: Color(0xFF4A4A4A),
  ),
};

DesignStyle resolveDesignStyle(
  String designId,
  Map<String, dynamic> options, {
  required bool lightTheme,
}) {
  switch (designId) {
    case 'midnight':
      final accent = colorFromHex(
        _optionString(options, 'accent', '#3a5bdb'),
        const Color(0xFF3A5BDB),
      );
      return DesignStyle(
        brightness: Brightness.dark,
        accent: accent,
        onAccent: Colors.white,
        scaffold: const Color(0xFF0B0D12),
        surface: const Color(0xFF11141A),
        card: const Color(0xFF161A22),
        field: const Color(0xFF1C212B),
        divider: const Color(0xFF252B36),
        text: const Color(0xFFE9EDF5),
        subtle: const Color(0xFF8A93A6),
        chatBackground: const Color(0xFF0B0D12),
        bubbleMine: accent,
        bubbleMineText: Colors.white,
        bubbleOther: const Color(0xFF1C212B),
        bubbleOtherText: const Color(0xFFE9EDF5),
        appBar: const Color(0xFF0B0D12),
        navBar: const Color(0xFF11141A),
        bubbleRadius: 16,
        cardRadius: 14,
        pattern: _optionBool(options, 'dots', true)
            ? DesignPattern.dots
            : DesignPattern.none,
      );

    case 'glass':
      final accent = colorFromHex(
        _optionString(options, 'accent', '#0a63d6'),
        const Color(0xFF0A63D6),
      );
      final gradientId = _optionString(options, 'gradient', 'aurora');
      final preset = _glassGradients.firstWhere(
        (choice) => choice.id == gradientId,
        orElse: () => _glassGradients.first,
      );
      final gradient = (preset.gradient ?? const [])
          .map((value) => colorFromHex(value, const Color(0xFF140E3A)))
          .toList();
      final tint = (_optionNumber(options, 'tint', 32) / 100).clamp(0.0, 0.8);
      return DesignStyle(
        brightness: Brightness.dark,
        accent: accent,
        onAccent: Colors.white,
        scaffold: Colors.transparent,
        surface: Colors.white.withValues(alpha: 0.08),
        card: Colors.white.withValues(alpha: 0.14),
        field: Colors.white.withValues(alpha: 0.18),
        divider: Colors.white.withValues(alpha: 0.18),
        text: Colors.white,
        subtle: Colors.white.withValues(alpha: 0.72),
        chatBackground: Colors.transparent,
        bubbleMine: accent,
        bubbleMineText: Colors.white,
        bubbleOther: Colors.white.withValues(alpha: 0.22),
        bubbleOtherText: Colors.white,
        appBar: Colors.transparent,
        navBar: Colors.white.withValues(alpha: 0.12),
        bubbleBorder: Colors.white.withValues(alpha: 0.24),
        bubbleBorderWidth: 1,
        bubbleRadius: 20,
        cardRadius: 20,
        backdropGradient: gradient,
        chatTint: tint,
      );

    case 'paper':
      final accent = colorFromHex(
        _optionString(options, 'accent', '#d23f00'),
        const Color(0xFFD23F00),
      );
      final feed = _optionBool(options, 'feed', true);
      return DesignStyle(
        brightness: Brightness.light,
        accent: accent,
        onAccent: Colors.white,
        scaffold: const Color(0xFFF3F1EC),
        surface: const Color(0xFFFAF9F6),
        card: const Color(0xFFFAF9F6),
        field: Colors.white,
        divider: const Color(0xFFDEDAD2),
        text: const Color(0xFF151515),
        subtle: const Color(0xFF6F6A61),
        chatBackground: const Color(0xFFF3F1EC),
        bubbleMine: feed ? const Color(0xFF151515) : accent,
        bubbleMineText: Colors.white,
        bubbleOther: feed ? const Color(0xFFFAF9F6) : Colors.white,
        bubbleOtherText: const Color(0xFF151515),
        appBar: const Color(0xFFF3F1EC),
        navBar: const Color(0xFFFAF9F6),
        bubbleRadius: feed ? 5 : 12,
        cardRadius: 4,
        pattern: DesignPattern.none,
      );

    case 'brutal':
      final accent = colorFromHex(
        _optionString(options, 'accent', '#ffd84d'),
        const Color(0xFFFFD84D),
      );
      final background = colorFromHex(
        _optionString(options, 'background', '#e6deff'),
        const Color(0xFFE6DEFF),
      );
      final shadow = _optionNumber(options, 'shadow', 5).clamp(0.0, 10.0);
      return DesignStyle(
        brightness: Brightness.light,
        accent: accent,
        onAccent: Colors.black,
        scaffold: background,
        surface: Colors.white,
        card: Colors.white,
        field: Colors.white,
        divider: Colors.black,
        text: Colors.black,
        subtle: const Color(0xFF4A4A4A),
        chatBackground: background,
        bubbleMine: accent,
        bubbleMineText: Colors.black,
        bubbleOther: Colors.white,
        bubbleOtherText: Colors.black,
        appBar: background,
        navBar: Colors.white,
        bubbleBorder: Colors.black,
        bubbleBorderWidth: 2,
        bubbleShadow: [
          BoxShadow(
            color: Colors.black,
            offset: Offset(shadow, shadow),
            blurRadius: 0,
          ),
        ],
        bubbleRadius: 4,
        cardRadius: 4,
      );

    case 'terminal':
      final phosphorId = _optionString(options, 'phosphor', 'green');
      final phosphor = _phosphors[phosphorId] ?? _phosphors['green']!;
      final scanlines = _optionBool(options, 'scanlines', true);
      final glow = _optionBool(options, 'glow', true);
      return DesignStyle(
        brightness: Brightness.dark,
        accent: phosphor.alternate,
        onAccent: phosphor.background,
        scaffold: phosphor.background,
        surface: Color.lerp(phosphor.background, phosphor.line, 0.12)!,
        card: Color.lerp(phosphor.background, phosphor.line, 0.16)!,
        field: Color.lerp(phosphor.background, phosphor.line, 0.22)!,
        divider: phosphor.line,
        text: phosphor.foreground,
        subtle: phosphor.dim,
        chatBackground: phosphor.background,
        bubbleMine: Color.lerp(phosphor.background, phosphor.line, 0.42)!,
        bubbleMineText: phosphor.foreground,
        bubbleOther: Color.lerp(phosphor.background, phosphor.line, 0.20)!,
        bubbleOtherText: phosphor.foreground,
        appBar: phosphor.background,
        navBar: phosphor.background,
        bubbleBorder: phosphor.line,
        bubbleBorderWidth: 1,
        bubbleRadius: 2,
        cardRadius: 2,
        fontFamily: 'monospace',
        pattern: scanlines ? DesignPattern.scanlines : DesignPattern.none,
        glowText: glow,
      );

    case 'retro':
      final titlebar = colorFromHex(
        _optionString(options, 'titlebar', '#000080'),
        const Color(0xFF000080),
      );
      final desktop = colorFromHex(
        _optionString(options, 'desktop', '#008080'),
        const Color(0xFF008080),
      );
      return DesignStyle(
        brightness: Brightness.light,
        accent: titlebar,
        onAccent: Colors.white,
        scaffold: desktop,
        surface: const Color(0xFFC0C0C0),
        card: const Color(0xFFC0C0C0),
        field: Colors.white,
        divider: const Color(0xFF808080),
        text: Colors.black,
        subtle: const Color(0xFF404040),
        chatBackground: Colors.white,
        bubbleMine: titlebar,
        bubbleMineText: Colors.white,
        bubbleOther: const Color(0xFFFFFFE1),
        bubbleOtherText: Colors.black,
        appBar: titlebar,
        navBar: const Color(0xFFC0C0C0),
        bubbleBorder: const Color(0xFF808080),
        bubbleBorderWidth: 1,
        bubbleShadow: const [
          BoxShadow(
            color: Color(0xFF808080),
            offset: Offset(2, 2),
            blurRadius: 0,
          ),
        ],
        bubbleRadius: 0,
        cardRadius: 0,
      );

    case 'air':
      final accent = colorFromHex(
        _optionString(options, 'accent', '#2b6e51'),
        const Color(0xFF2B6E51),
      );
      return DesignStyle(
        brightness: Brightness.light,
        accent: accent,
        onAccent: Colors.white,
        scaffold: const Color(0xFFF2F3F0),
        surface: Colors.white,
        card: Colors.white,
        field: const Color(0xFFEEF0ED),
        divider: const Color(0xFFE2E5E0),
        text: const Color(0xFF1D2321),
        subtle: const Color(0xFF6F7772),
        chatBackground: const Color(0xFFF2F3F0),
        bubbleMine: accent,
        bubbleMineText: Colors.white,
        bubbleOther: Colors.white,
        bubbleOtherText: const Color(0xFF1D2321),
        appBar: const Color(0xFFF2F3F0),
        navBar: Colors.white,
        bubbleRadius: 22,
        cardRadius: 18,
      );

    default:
      if (lightTheme) {
        return const DesignStyle(
          brightness: Brightness.light,
          accent: Color(0xFF6C5CE7),
          onAccent: Colors.white,
          scaffold: Color(0xFFF2F4F9),
          surface: Color(0xFFF8F9FC),
          card: Colors.white,
          field: Colors.white,
          divider: Color(0xFFE5E8F0),
          text: Color(0xFF1D2028),
          subtle: Color(0xFF7A8090),
          chatBackground: Color(0xFFE9EDF5),
          bubbleMine: Color(0xFF6C5CE7),
          bubbleMineText: Colors.white,
          bubbleOther: Colors.white,
          bubbleOtherText: Color(0xFF1B1E25),
          appBar: Color(0xFFF2F4F9),
          navBar: Colors.white,
        );
      }
      return const DesignStyle(
        brightness: Brightness.dark,
        accent: Color(0xFF8B7CFF),
        onAccent: Colors.white,
        scaffold: Color(0xFF0D0F14),
        surface: Color(0xFF12141A),
        card: Color(0xFF181B24),
        field: Color(0xFF1D212C),
        divider: Color(0xFF242936),
        text: Color(0xFFE7E9EF),
        subtle: Color(0xFF8A90A2),
        chatBackground: Color(0xFF0B0D12),
        bubbleMine: Color(0xFF8B7CFF),
        bubbleMineText: Colors.white,
        bubbleOther: Color(0xFF1C202B),
        bubbleOtherText: Color(0xFFE9EBF2),
        appBar: Color(0xFF0D0F14),
        navBar: Color(0xFF12141A),
      );
  }
}
