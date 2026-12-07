import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Кнопка выбора эмодзи для панели реакций и настроек быстрой реакции.
class ReactionChoice extends StatelessWidget {
  final String emoji;
  final bool active;
  final VoidCallback onTap;
  final double size;

  const ReactionChoice({
    super.key,
    required this.emoji,
    required this.active,
    required this.onTap,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active
              ? scheme.primary.withValues(alpha: 0.18)
              : AppTheme.inputFill(context),
          borderRadius: BorderRadius.circular(size * 0.32),
          border: Border.all(
            color: active ? scheme.primary : AppTheme.styleOf(context).divider,
            width: active ? 1.6 : 1,
          ),
        ),
        child: Text(emoji, style: TextStyle(fontSize: size * 0.52, height: 1)),
      ),
    );
  }
}
