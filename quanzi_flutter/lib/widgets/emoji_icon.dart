import 'package:flutter/material.dart';

/// emoji → 图标映射。
///
/// 为什么不用 emoji 文本：Web release 下 emoji 依赖 CanvasKit 现场下载
/// Noto Color Emoji（fonts.gstatic.com），国内网络常常拉不到 → 页面上所有
/// emoji 变成豆腐块方框；本地 CJK 字体子集里也不含这些 emoji 字形。
/// Material 图标是随应用打包的本地字体，零网络依赖、永不豆腐。
const Map<String, IconData> kEmojiIcons = {
  '🍜': Icons.ramen_dining_rounded,
  '🍝': Icons.ramen_dining_rounded,
  '🍢': Icons.ramen_dining_rounded,
  '🍰': Icons.cake_rounded,
  '🥗': Icons.eco_rounded,
  '☕': Icons.local_cafe_rounded,
  '🍺': Icons.local_bar_rounded,
  '🎨': Icons.palette_rounded,
  '🎬': Icons.movie_rounded,
  '🎲': Icons.casino_rounded,
  '🎧': Icons.headphones_rounded,
  '🎵': Icons.music_note_rounded,
  '📚': Icons.menu_book_rounded,
  '📝': Icons.edit_note_rounded,
  '📌': Icons.push_pin_rounded,
  '📷': Icons.photo_camera_rounded,
  '📸': Icons.photo_camera_back_rounded,
  '🔗': Icons.link_rounded,
  '🔥': Icons.local_fire_department_rounded,
  '💪': Icons.fitness_center_rounded,
  '💰': Icons.savings_rounded,
  '🏙': Icons.location_city_rounded,
  '🏕': Icons.cabin_rounded,
  '⛺': Icons.cabin_rounded,
  '⛰': Icons.terrain_rounded,
  '🌅': Icons.wb_twilight_rounded,
  '🌿': Icons.grass_rounded,
  '🌙': Icons.dark_mode_rounded,
  '☀️': Icons.wb_sunny_rounded,
  '⭐': Icons.star_rounded,
  '❤️': Icons.favorite_rounded,
  '✅': Icons.check_circle_rounded,
  '🤖': Icons.smart_toy_rounded,
  '🧭': Icons.explore_rounded,
  '🚲': Icons.pedal_bike_rounded,
  '🚴': Icons.directions_bike_rounded,
  '🚀': Icons.rocket_launch_rounded,
  '🐱': Icons.pets_rounded,
  '🍎': Icons.apple_rounded,
};

/// 内容封面上的 emoji 展示：有图标映射用图标，否则取标题首字兜底。
///
/// 兜底很关键：内容里的 emoji 可能是任意字符（用户自己写的），
/// 映射表不可能穷尽，此时用标题首字（中文一定有字形）代替，
/// 至少不会在页面上留一个方框。
class EmojiIcon extends StatelessWidget {
  final String emoji;
  final String title;
  final double size;
  final Color? color;

  const EmojiIcon({
    super.key,
    required this.emoji,
    required this.title,
    this.size = 40,
    this.color,
  });

  /// 取标题首个非空白字符（优先中文/字母数字）
  String get _fallback {
    final t = title.trim();
    for (final r in t.runes) {
      if (r > 0x2000) return String.fromCharCode(r);
    }
    return t.isEmpty ? '·' : String.fromCharCode(t.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final icon = kEmojiIcons[emoji.trim()];
    if (icon != null) {
      return Icon(icon, size: size, color: color);
    }
    return Text(
      _fallback,
      style: TextStyle(
        fontSize: size * 0.86,
        height: 1.1,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}
