import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';

/// Кастомизация интерфейса: порядок кнопок нижней панели навигации.
class CustomizationScreen extends StatelessWidget {
  const CustomizationScreen({super.key});

  static String _labelFor(String id) {
    if (id == Session.navContacts) return 'Контакты';
    if (id == Session.navChats) return 'Чаты';
    if (id == Session.navSettings) return 'Настройки';
    return id;
  }

  static IconData _iconFor(String id) {
    if (id == Session.navContacts) return Icons.people_outline_rounded;
    if (id == Session.navChats) return Icons.chat_bubble_outline_rounded;
    if (id == Session.navSettings) return Icons.settings_outlined;
    return Icons.widgets_outlined;
  }

  static void _move(Session session, int index, int shift) {
    final order = List<String>.from(session.navOrder);
    final target = index + shift;
    if (target < 0 || target >= order.length) return;
    final item = order.removeAt(index);
    order.insert(target, item);
    session.setNavOrder(order);
  }

  static bool _isDefaultOrder(List<String> order) {
    if (order.length != Session.defaultNavOrder.length) return false;
    for (var index = 0; index < order.length; index++) {
      if (order[index] != Session.defaultNavOrder[index]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final order = session.navOrder;
    final subtle = AppTheme.subtleText(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Кастомизация')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Text(
            'Настройте интерфейс под себя. Изменения применяются сразу '
            'и сохраняются на этом устройстве.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: subtle),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceCard(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Панель навигации',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Меняйте порядок кнопок «Контакты», «Чаты» и «Настройки» '
                  'на нижней панели.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: subtle),
                ),
                const SizedBox(height: 12),
                for (var index = 0; index < order.length; index++) ...[
                  _NavOrderRow(
                    key: ValueKey<String>('nav-order-${order[index]}'),
                    label: _labelFor(order[index]),
                    icon: _iconFor(order[index]),
                    onMoveUp: index == 0
                        ? null
                        : () => _move(session, index, -1),
                    onMoveDown: index == order.length - 1
                        ? null
                        : () => _move(session, index, 1),
                  ),
                  if (index != order.length - 1) const SizedBox(height: 8),
                ],
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: _isDefaultOrder(order)
                      ? null
                      : () => session.resetNavOrder(),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Сбросить порядок'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavOrderRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  const _NavOrderRow({
    super.key,
    required this.label,
    required this.icon,
    this.onMoveUp,
    this.onMoveDown,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: AppTheme.inputFill(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 19, color: scheme.primary),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: 'Переместить «$label» выше',
            onPressed: onMoveUp,
            icon: const Icon(Icons.keyboard_arrow_up_rounded),
          ),
          IconButton(
            tooltip: 'Переместить «$label» ниже',
            onPressed: onMoveDown,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
        ],
      ),
    );
  }
}
