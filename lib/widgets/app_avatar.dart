import 'package:flutter/material.dart';

import '../core/utils.dart';

const List<List<Color>> _avatarGradients = [
  [Color(0xFF6C5CE7), Color(0xFF9B8CFF)],
  [Color(0xFF2F80ED), Color(0xFF56CCF2)],
  [Color(0xFF11998E), Color(0xFF38EF7D)],
  [Color(0xFFF2994A), Color(0xFFF2C94C)],
  [Color(0xFFEB5757), Color(0xFFF2994A)],
  [Color(0xFFBB6BD9), Color(0xFFE86FC4)],
  [Color(0xFF1F6FEB), Color(0xFF6EA8FE)],
  [Color(0xFF0F9B8E), Color(0xFF6EE7B7)],
];

LinearGradient avatarGradientFor(String name) {
  final index = stableHash(name) % _avatarGradients.length;
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: _avatarGradients[index],
  );
}

Color avatarColorFor(String name) {
  final index = stableHash(name) % _avatarGradients.length;
  return _avatarGradients[index].first;
}

class AppAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double size;
  final bool online;
  final bool showOnline;
  final bool isFavorites;
  final Color? borderColor;
  final double onlineDotSize;

  const AppAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 48,
    this.online = false,
    this.showOnline = false,
    this.isFavorites = false,
    this.borderColor,
    this.onlineDotSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = isFavorites
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF6B93B), Color(0xFFE58E26)],
          )
        : avatarGradientFor(name);

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: gradient,
      ),
      child: ClipOval(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: isFavorites
                  ? Icon(
                      Icons.star_rounded,
                      color: Colors.white,
                      size: size * 0.52,
                    )
                  : Text(
                      initialOf(name),
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: size * 0.38,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            if (imageUrl != null && imageUrl!.isNotEmpty)
              Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );

    if (!showOnline) return avatar;

    final dot = clampDouble(size * 0.26, 10, 16);
    final border = borderColor ?? Theme.of(context).scaffoldBackgroundColor;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: dot,
                height: dot,
                decoration: BoxDecoration(
                  color: const Color(0xFF35D07F),
                  shape: BoxShape.circle,
                  border: Border.all(color: border, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
