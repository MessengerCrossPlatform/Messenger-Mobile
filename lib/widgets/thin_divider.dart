import 'package:flutter/material.dart';

import '../../core/theme.dart';

class ThinDivider extends StatelessWidget {
  const ThinDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 16,
      endIndent: 16,
      color: AppTheme.isDark(context)
          ? Colors.white.withValues(alpha: 0.05)
          : const Color(0xFFE8EAF1),
    );
  }
}
