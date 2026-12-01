import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'app_avatar.dart';

class PersonTile extends StatelessWidget {
  final String name;
  final String? subtitle;
  final String? imageUrl;
  final bool online;
  final bool showOnline;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  const PersonTile({
    super.key,
    required this.name,
    this.subtitle,
    this.imageUrl,
    this.online = false,
    this.showOnline = false,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final subtle = AppTheme.subtleText(context);
    return ListTile(
      onTap: onTap,
      onLongPress: onLongPress,
      selected: selected,
      selectedTileColor:
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
      leading: AppAvatar(
        name: name,
        imageUrl: imageUrl,
        size: 48,
        online: online,
        showOnline: showOnline,
      ),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
      ),
      subtitle: subtitle == null || subtitle!.isEmpty
          ? null
          : Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: subtle),
            ),
      trailing: trailing,
    );
  }
}
