import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/designs.dart';
import '../../core/session.dart';
import '../../core/theme.dart';

class DesignSettingsScreen extends StatelessWidget {
  const DesignSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final current = session.design;
    final options = session.optionsFor(current.id);
    final subtle = AppTheme.subtleText(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Дизайн')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Text(
            'Дизайн меняет цвета, форму пузырей, фон переписки и шрифт. '
            'Настройки сохраняются на этом устройстве.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: subtle),
          ),
          const SizedBox(height: 14),
          for (final design in kDesigns) ...[
            _DesignCard(
              design: design,
              selected: design.id == current.id,
              style: AppTheme.resolveFor(session, design.id),
              onTap: () => session.setDesign(design.id),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          _OptionsCard(
            design: current,
            options: options,
            hasCustom: session.hasCustomOptions(current.id),
            onReset: () => session.resetDesignOptions(current.id),
          ),
        ],
      ),
    );
  }
}

class _DesignCard extends StatelessWidget {
  final DesignSpec design;
  final bool selected;
  final DesignStyle style;
  final VoidCallback onTap;

  const _DesignCard({
    required this.design,
    required this.selected,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);

    return Material(
      color: AppTheme.surfaceCard(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 1.7,
            ),
          ),
          child: Row(
            children: [
              _DesignPreview(style: style),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            design.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: scheme.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      design.hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        color: subtle,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesignPreview extends StatelessWidget {
  final DesignStyle style;

  const _DesignPreview({required this.style});

  @override
  Widget build(BuildContext context) {
    final gradient = style.backdropGradient;
    return Container(
      width: 102,
      height: 68,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: style.scaffold,
        gradient: gradient == null || gradient.isEmpty
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PreviewBubble(
            color: style.bubbleOther,
            width: 46,
            textColor: style.bubbleOtherText,
            radius: style.bubbleRadius * 0.35,
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: _PreviewBubble(
              color: style.bubbleMine,
              width: 38,
              textColor: style.bubbleMineText,
              radius: style.bubbleRadius * 0.35,
            ),
          ),
          const SizedBox(height: 4),
          _PreviewBubble(
            color: style.bubbleOther,
            width: 29,
            textColor: style.bubbleOtherText,
            radius: style.bubbleRadius * 0.35,
          ),
        ],
      ),
    );
  }
}

class _PreviewBubble extends StatelessWidget {
  final Color color;
  final Color textColor;
  final double width;
  final double radius;

  const _PreviewBubble({
    required this.color,
    required this.textColor,
    required this.width,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 10,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius.clamp(2, 7)),
      ),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Container(
        width: width * 0.55,
        height: 2,
        color: textColor.withValues(alpha: 0.5),
      ),
    );
  }
}

class _OptionsCard extends StatelessWidget {
  final DesignSpec design;
  final Map<String, dynamic> options;
  final bool hasCustom;
  final VoidCallback onReset;

  const _OptionsCard({
    required this.design,
    required this.options,
    required this.hasCustom,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    final subtle = AppTheme.subtleText(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      design.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Настройки выбранного дизайна',
                      style: TextStyle(fontSize: 11.5, color: subtle),
                    ),
                  ],
                ),
              ),
              if (hasCustom)
                TextButton(
                  onPressed: onReset,
                  child: const Text('Сбросить'),
                ),
            ],
          ),
          if (design.options.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'У этого дизайна нет дополнительных параметров.',
                style: TextStyle(fontSize: 12.5, color: subtle),
              ),
            )
          else ...[
            const SizedBox(height: 12),
            for (final option in design.options) ...[
              _OptionField(
                option: option,
                value: options[option.key] ?? option.defaultValue,
                onChanged: (value) => session.setDesignOption(
                  design.id,
                  option.key,
                  value,
                ),
              ),
              if (option != design.options.last) const SizedBox(height: 16),
            ],
          ],
        ],
      ),
    );
  }
}

class _OptionField extends StatelessWidget {
  final DesignOption option;
  final dynamic value;
  final ValueChanged<dynamic> onChanged;

  const _OptionField({
    required this.option,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtle = AppTheme.subtleText(context);

    if (option.type == DesignOptionType.toggle) {
      return Row(
        children: [
          Expanded(
            child: Text(
              option.label,
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
          Switch(
            value: value == true,
            onChanged: onChanged,
          ),
        ],
      );
    }

    if (option.type == DesignOptionType.range) {
      final current = value is num
          ? value.toDouble()
          : double.tryParse('$value') ?? option.min;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  option.label,
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
              Text(
                '${current.round()}${option.unit}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ],
          ),
          Slider(
            value: current.clamp(option.min, option.max),
            min: option.min,
            max: option.max,
            divisions: ((option.max - option.min) / option.step)
                .round()
                .clamp(1, 100),
            onChanged: onChanged,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(option.label, style: const TextStyle(fontSize: 13.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: option.type == DesignOptionType.swatch
              ? [
                  for (final color in option.values)
                    _Swatch(
                      color: colorFromHex(color, scheme.primary),
                      selected: value == color,
                      onTap: () => onChanged(color),
                    ),
                ]
              : [
                  for (final choice in option.choices)
                    _ChoiceChip(
                      choice: choice,
                      selected: value == choice.id,
                      onTap: () => onChanged(choice.id),
                    ),
                ],
        ),
        if (option.type == DesignOptionType.choice) ...[
          const SizedBox(height: 6),
          Text(
            'Выбранный вариант применяется сразу.',
            style: TextStyle(fontSize: 11, color: subtle),
          ),
        ],
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 2.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: selected
            ? Icon(
                Icons.check_rounded,
                size: 20,
                color: _isLight(color) ? Colors.black : Colors.white,
              )
            : null,
      ),
    );
  }

  bool _isLight(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.light;
}

class _ChoiceChip extends StatelessWidget {
  final DesignChoice choice;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceChip({
    required this.choice,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gradient = choice.gradient;
    final color = choice.color == null ? null : colorFromHex(choice.color, scheme.primary);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: 0.16)
              : AppTheme.inputFill(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (gradient != null && gradient.isNotEmpty) ...[
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  gradient: LinearGradient(
                    colors: gradient
                        .map((value) => colorFromHex(value, scheme.primary))
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ] else if (color != null) ...[
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              choice.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? scheme.primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
