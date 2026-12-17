import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'models.dart';
import 'widgets/local_image.dart';


part 'theme/theme_basic.dart';
part 'theme/theme_feedback.dart';
part 'theme/theme_state_image.dart';

const Color kBrand = Color(0xFFFF6B35);
const Color kBrand2 = Color(0xFFFF2442);
const Color kBrandSoft = Color(0xFFFFF2EC);
/// 品牌深橙红：白底上的文字/图标用它，比亮橙对比度更高、更高级。
const Color kBrandDeep = Color(0xFFE8471C);

// —— 中性色 ——
const Color kLine = Color(0xFFEDEDED);
const Color kText = Color(0xFF1F1F1F);
const Color kSub = Color(0xFF8A8A8A);
const Color kBg = Color(0xFFF5F5F7);
const Color kField = Color(0xFFF4F4F6);

// —— 尺寸与阴影令牌（全站共用，避免各页各写一套）——
const double kRadius = 16;
const double kRadiusSm = 12;

/// 卡片阴影：双层（近处轻定位 + 远处柔扩散），比单层更贴合、更有浮起感。
const List<BoxShadow> kCardShadow = [
  BoxShadow(
    color: Color(0x0A000000),
    blurRadius: 6,
    offset: Offset(0, 2),
  ),
  BoxShadow(
    color: Color(0x08000000),
    blurRadius: 20,
    offset: Offset(0, 8),
    spreadRadius: -4,
  ),
];

const List<BoxShadow> kFloatShadow = [
  BoxShadow(color: Color(0x1F000000), blurRadius: 18, offset: Offset(0, 6)),
];

// —— 间距令牌（8 倍数体系，统一收口各处魔法数）——
const double kSpace1 = 4;
const double kSpace2 = 8;
const double kSpace3 = 12;
const double kSpace4 = 16;
const double kSpace5 = 20;
const double kSpace6 = 24;
const double kSpace8 = 32;

// —— 圆角细分（小 / 中 / 大 / 胶囊）——
const double kRadiusXs = 8;
const double kRadiusMd = 16; // 同 kRadius
const double kRadiusLg = 24;

// —— 语义色（功能状态）——
const Color kSuccess = Color(0xFF16A34A);
const Color kWarn = Color(0xFFF59E0B);
const Color kPlaceholder = Color(0xFFB5B5B5);
const Color kInputFill = Color(0xFFF4F4F6);
const double kInputRadius = 14;

// —— 字号阶梯（逻辑 pt；正文下限 12，仅角标允许 10）——
const double kFontDisplay = 28; // 首启/营销大标题
const double kFontXl = 22; // 页面大标题
const double kFontLg = 18; // 导航栏标题 / 段落标题（从 17 提一级，拉开层级）
const double kFontCardTitle = 15; // 卡片标题：明显大于正文，撑起信息层级
const double kFontMd = 15; // 副标题 / 按钮
const double kFontBody = 14; // 正文
const double kFontSm = 13; // 次要说明
const double kFontXs = 12; // 辅助信息（下限）
const double kFontBadge = 10; // 仅角标/徽标

// —— 动效时长（统一节奏）——
const Duration kDurFast = Duration(milliseconds: 160);
const Duration kDurNormal = Duration(milliseconds: 240);
const Duration kDurSlow = Duration(milliseconds: 320);

/// 品牌渐变（按钮、强调块共用）。
const LinearGradient kBrandGradient = LinearGradient(colors: [kBrand, kBrand2]);

Color gradColor(String grad) =>
    Color(int.parse('FF${firstHexFromGrad(grad)}', radix: 16));


/// 顶部栏（替代原生 AppBar，保持统一风格）。
AppBar qAppBar(
  BuildContext context,
  String title, {
  bool showBack = false,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  Widget? leading,
  bool transparent = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  return AppBar(
    backgroundColor: transparent ? Colors.transparent : scheme.surface,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    elevation: 0,
    toolbarHeight: 52,
    leading: showBack
        ? IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new,
              size: 18,
              color: scheme.onSurface,
            ),
            onPressed: () => appState.pop(),
          )
        : leading,
    title: Text(
      title,
      style: TextStyle(
        color: scheme.onSurface,
        fontSize: 17,
        fontWeight: FontWeight.bold,
      ),
    ),
    centerTitle: true,
    actions: actions,
    bottom: bottom,
  );
}
