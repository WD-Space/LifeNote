import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'models.dart';
import 'widgets/local_image.dart';

// —— 品牌色 ——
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

/// 圆形头像：渐变底 + 居中文字（与原型一致的「文字头像」风格）。
class Avatar extends StatelessWidget {
  final String text;
  final String grad;
  final double size;

  /// 是否加白色描边（用于压在浅色/图片背景上时更立体）。
  final bool ring;

  const Avatar(
    this.text,
    this.grad, {
    this.size = 40,
    this.ring = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradColor(grad), gradColor(grad).withValues(alpha: 0.72)],
        ),
        borderRadius: BorderRadius.circular(size / 2),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.4,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    if (!ring) return body;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size / 2 + 2.5),
        boxShadow: kCardShadow,
      ),
      child: body,
    );
  }
}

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
  return AppBar(
    backgroundColor: transparent ? Colors.transparent : Colors.white,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    elevation: 0,
    toolbarHeight: 52,
    leading: showBack
        ? IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: kText),
            onPressed: () => appState.pop(),
          )
        : leading,
    title: Text(
      title,
      style: const TextStyle(
        color: kText,
        fontSize: 17,
        fontWeight: FontWeight.bold,
      ),
    ),
    centerTitle: true,
    actions: actions,
    bottom: bottom,
  );
}

/// 通用白卡片：统一圆角与阴影，页面上所有「块」都走它。
class QCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color color;
  final bool shadow;
  final bool border;
  final VoidCallback? onTap;

  const QCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = kRadius,
    this.color = Colors.white,
    this.shadow = true,
    this.border = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow ? kCardShadow : null,
        border: border ? Border.all(color: kLine) : null,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return GestureDetector(onTap: onTap, child: box);
  }
}

/// 品牌渐变胶囊主按钮（替代各页零散的 FilledButton 样式）。
class QPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final double height;
  final bool expand;
  final bool loading;

  const QPrimaryButton(
    this.label, {
    super.key,
    this.onTap,
    this.icon,
    this.height = 48,
    this.expand = true,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !loading;
    final btn = Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Container(
        height: height,
        padding: expand ? null : const EdgeInsets.symmetric(horizontal: 26),
        decoration: BoxDecoration(
          gradient: kBrandGradient,
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: [
            BoxShadow(
              color: kBrand.withValues(alpha: 0.30),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(height / 2),
            onTap: enabled ? onTap : null,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, color: Colors.white, size: 18),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    // 非撑满模式：由内容决定宽度（否则 Material 会吃掉整行）
    return expand ? btn : IntrinsicWidth(child: btn);
  }
}

/// 次级胶囊按钮（浅灰底，用于「编辑资料」这类弱操作）。
class QGhostButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final double height;

  const QGhostButton(
    this.label, {
    super.key,
    this.onTap,
    this.icon,
    this.height = 34,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: kField,
      borderRadius: BorderRadius.circular(height / 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(height / 2),
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: kText),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: kText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 内容标签胶囊（#话题 / 分类），淡底无边框更轻。
class QTag extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback? onTap;
  const QTag(this.label, {super.key, this.active = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active ? kBrandSoft : const Color(0xFFEFEFF2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: active ? kBrand : const Color(0xFF6B6B6B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// 统一空状态：图标淡底圆 + 标题 + 说明 + 可选按钮。
class QEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? desc;
  final String? actionText;
  final VoidCallback? onAction;
  final double vertical;

  const QEmpty({
    super.key,
    required this.icon,
    required this.title,
    this.desc,
    this.actionText,
    this.onAction,
    this.vertical = 64,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: vertical, horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: const BoxDecoration(
              color: kBrandSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: kBrand),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: kText,
            ),
          ),
          if (desc != null) ...[
            const SizedBox(height: 7),
            Text(
              desc!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: kSub, height: 1.6),
            ),
          ],
          if (actionText != null) ...[
            const SizedBox(height: 18),
            QPrimaryButton(
              actionText!,
              onTap: onAction,
              height: 40,
              expand: false,
            ),
          ],
        ],
      ),
    );
  }
}

/// 列表行：统一 54 高、图标方底、右侧箭头，设置类页面共用。
class QListTile extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool divider;

  const QListTile({
    super.key,
    this.icon,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.danger = false,
    this.divider = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? kBrand2 : kText;
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: danger
                          ? kBrand2.withValues(alpha: 0.08)
                          : kBrandSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      icon,
                      size: 17,
                      color: danger ? kBrand2 : kBrand,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(fontSize: 14.5, color: color),
                  ),
                ),
                if (value != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      value!,
                      style: const TextStyle(fontSize: 13, color: kSub),
                    ),
                  ),
                trailing ??
                    const Icon(Icons.chevron_right, size: 18, color: kSub),
              ],
            ),
          ),
        ),
        if (divider)
          const Padding(
            padding: EdgeInsets.only(left: 58),
            child: Divider(height: 1, thickness: 0.6, color: kLine),
          ),
      ],
    );
  }
}

/// 分段 Tab（首页 / 我的共用）：选中加粗放大 + 短圆角下划线。
class QSegmentTab extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final bool centered;

  const QSegmentTab({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.centered = true,
  });

  @override
  Widget build(BuildContext context) {
    final children = List.generate(labels.length, (i) {
      final on = index == i;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(i),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: centered ? 14 : 16,
            vertical: 4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 160),
                style: TextStyle(
                  fontSize: on ? 17 : 15.5,
                  fontWeight: on ? FontWeight.bold : FontWeight.w500,
                  color: on ? kText : kSub,
                ),
                child: Text(labels[i]),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: on ? 20 : 0,
                height: 3,
                decoration: BoxDecoration(
                  gradient: on ? kBrandGradient : null,
                  color: on ? null : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      );
    });
    if (!centered) {
      return Row(children: children.map((e) => Expanded(child: e)).toList());
    }
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }
}

// ============================================================
// 产品级通用组件：骨架屏 / 按压态 / 点赞动效 / 状态视图 / 渐入图片
// 全部用 Flutter 原生实现，不引入任何第三方包。
// ============================================================

/// 骨架基块：灰底 + 一条循环扫过的高亮（shimmer）。
class QSkeleton extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const QSkeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = kRadiusXs,
  });

  @override
  State<QSkeleton> createState() => _QSkeletonState();
}

/// 全站共享的 shimmer 时钟。
/// 旧版每个 QSkeleton 都持有自己的 AnimationController..repeat()，首屏二十多个
/// 骨架会同时起 ticker；这里改成单例 30fps Timer，并按引用计数自动启停。
class QShimmerTicker {
  QShimmerTicker._();

  static final QShimmerTicker instance = QShimmerTicker._();

  final ValueNotifier<double> value = ValueNotifier<double>(0);
  Timer? _timer;
  int _users = 0;

  void acquire() {
    _users++;
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      value.value = (value.value + 0.026) % 1.0;
    });
  }

  void release() {
    if (_users > 0) _users--;
    if (_users == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

class _QSkeletonState extends State<QSkeleton> {
  @override
  void initState() {
    super.initState();
    QShimmerTicker.instance.acquire();
  }

  @override
  void dispose() {
    QShimmerTicker.instance.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: QShimmerTicker.instance.value,
      builder: (context, _) {
        final t = QShimmerTicker.instance.value.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(2 * t - 2, 0),
            end: Alignment(2 * t, 0),
            colors: const [
              Color(0xFFECECF0),
              Color(0xFFF8F8FB),
              Color(0xFFECECF0),
            ],
            stops: const [0.38, 0.5, 0.62],
          ).createShader(bounds),
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: const Color(0xFFECECF0),
              borderRadius: BorderRadius.circular(widget.radius),
            ),
          ),
        );
      },
    );
  }
}

/// 双列瀑布流骨架：还原真实卡片的错落高度。
class QSkeletonFeed extends StatelessWidget {
  final double horizontalPadding;
  const QSkeletonFeed({super.key, this.horizontalPadding = kSpace3});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding, vertical: kSpace2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _col([132.0, 108.0, 158.0])),
          const SizedBox(width: kSpace2),
          Expanded(child: _col([108.0, 158.0, 132.0])),
        ],
      ),
    );
  }

  Widget _col(List<double> heights) => Column(
        children: [
          for (final h in heights)
            Padding(
              padding: const EdgeInsets.only(bottom: kSpace2),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(kRadiusMd),
                  boxShadow: kCardShadow,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    QSkeleton(height: h, radius: 0),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          kSpace2, kSpace2, kSpace2, kSpace3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const QSkeleton(height: 13),
                          const SizedBox(height: kSpace2),
                          QSkeleton(width: 120, height: 11),
                          const SizedBox(height: kSpace3),
                          Row(
                            children: [
                              QSkeleton(width: 20, height: 20, radius: 10),
                              const SizedBox(width: kSpace2),
                              QSkeleton(width: 62, height: 10),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
}

/// 通用列表骨架（消息 / 通知 / 评论等行式内容）。
class QSkeletonList extends StatelessWidget {
  final int count;
  final double itemHeight;
  const QSkeletonList({super.key, this.count = 6, this.itemHeight = 68});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: kSpace2),
      itemCount: count,
      itemBuilder: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: kSpace4, vertical: kSpace2),
        child: Row(
          children: [
            QSkeleton(width: 44, height: 44, radius: 22),
            const SizedBox(width: kSpace3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QSkeleton(width: double.infinity, height: 13),
                  const SizedBox(height: kSpace2),
                  QSkeleton(width: 150, height: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 按压态包装：按下缩放 0.98 + 轻微降透明度，松手回弹。
/// 让所有可点区域（卡片、列表行、按钮）拥有一致的触感反馈。
class QPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final Duration duration;
  final HitTestBehavior behavior;

  const QPressable({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.98,
    this.duration = kDurFast,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<QPressable> createState() => _QPressableState();
}

class _QPressableState extends State<QPressable> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: widget.onTap == null ? null : (_) => _set(false),
      onTapCancel: widget.onTap == null ? null : () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _down ? 0.9 : 1.0,
          duration: widget.duration,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 点赞按钮：心跳弹跳 + 轻触感。onChanged 回传期望的新状态，由调用方落库。
class QLikeButton extends StatefulWidget {
  final bool liked;
  final int count;
  final ValueChanged<bool>? onChanged;
  final double iconSize;
  final Color inactiveColor;

  const QLikeButton({
    super.key,
    required this.liked,
    required this.count,
    this.onChanged,
    this.iconSize = 18,
    this.inactiveColor = kSub,
  });

  @override
  State<QLikeButton> createState() => _QLikeButtonState();
}

class _QLikeButtonState extends State<QLikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 1, end: 1.35)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.35, end: 1)
          .chain(CurveTween(curve: Curves.elasticOut)),
      weight: 60,
    ),
  ]).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _tap() {
    final cb = widget.onChanged;
    if (cb == null) return;
    HapticFeedback.lightImpact();
    _c.forward(from: 0);
    cb(!widget.liked);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: ScaleTransition(
        scale: _scale,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.liked ? Icons.favorite : Icons.favorite_border,
              size: widget.iconSize,
              color: widget.liked ? kBrand2 : widget.inactiveColor,
            ),
            const SizedBox(width: kSpace1),
            Text(
              '${widget.count}',
              style: TextStyle(fontSize: kFontXs, color: widget.inactiveColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// 纯图标弹跳按钮：点击心跳放大回弹 + 轻触感，用于点赞/收藏等即时反馈。
class QIconBounce extends StatefulWidget {
  final IconData icon;
  final Color color;
  final double iconSize;
  final double width;
  final double height;
  final VoidCallback? onTap;

  const QIconBounce({
    super.key,
    required this.icon,
    required this.onTap,
    this.color = kSub,
    this.iconSize = 21,
    this.width = 38,
    this.height = 40,
  });

  @override
  State<QIconBounce> createState() => _QIconBounceState();
}

class _QIconBounceState extends State<QIconBounce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 1, end: 1.3)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.3, end: 1)
          .chain(CurveTween(curve: Curves.elasticOut)),
      weight: 60,
    ),
  ]).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              _c.forward(from: 0);
              widget.onTap!();
            },
      child: ScaleTransition(
        scale: _scale,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Icon(widget.icon, size: widget.iconSize, color: widget.color),
        ),
      ),
    );
  }
}

/// 页面状态机：加载 / 空 / 错误 / 无权限四态统一入口。
/// 加载态默认给列表骨架，可用 skeleton 覆盖；错误态带重试。
enum QViewStatus { loading, empty, error, noAuth }

class QStateView extends StatelessWidget {
  final QViewStatus status;
  final Widget? skeleton;
  final IconData? icon;
  final String? title;
  final String? desc;
  final String? actionText;
  final VoidCallback? onAction;

  const QStateView({
    super.key,
    required this.status,
    this.skeleton,
    this.icon,
    this.title,
    this.desc,
    this.actionText,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    if (status == QViewStatus.loading) {
      return skeleton ?? const QSkeletonList();
    }
    late final IconData ic;
    late final String ttl;
    late final String dsc;
    switch (status) {
      case QViewStatus.error:
        ic = Icons.wifi_off_rounded;
        ttl = '加载失败';
        dsc = '网络似乎不太给力，稍后再试试';
        break;
      case QViewStatus.noAuth:
        ic = Icons.lock_outline_rounded;
        ttl = '登录后即可查看';
        dsc = '登录后，这里的内容会为你呈现';
        break;
      default:
        ic = Icons.inbox_outlined;
        ttl = '暂时还没有内容';
        dsc = '去逛逛，发现更多有意思的人和事';
        break;
    }
    return Center(
      child: SingleChildScrollView(
        child: QEmpty(
          icon: icon ?? ic,
          title: title ?? ttl,
          desc: desc ?? dsc,
          actionText: actionText ??
              (status == QViewStatus.error ? '重新加载' : null),
          onAction: onAction,
          vertical: 40,
        ),
      ),
    );
  }
}

/// 图片：加载骨架占位 → 淡入 → 失败回退（渐变 / 自定义）。
///
/// 网络图走 Image.network；`quanzi://media/` 本机图走 JS 桥读字节 +
/// Image.memory——Flutter Web(CanvasKit) 的 JS 层 fetch 无法加载自定义 scheme，
/// 必须绕开（CORS 头也救不了）。所有调用点无需区分两种来源。
class QAsyncImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final Widget? fallback;
  /// 图片未加载时的占位高度。正文图没有固定 height 时必须给非零值，
  /// 否则图片解码完成后会把下方内容整块下推（CLS）。
  final double? skeletonHeight;
  final int? cacheWidth;
  final int? cacheHeight;

  const QAsyncImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.fallback,
    this.skeletonHeight,
    this.cacheWidth,
    this.cacheHeight,
  });

  @override
  State<QAsyncImage> createState() => _QAsyncImageState();
}

class _QAsyncImageState extends State<QAsyncImage> {
  Uint8List? _localBytes;
  bool _localFailed = false;

  bool get _isLocal => isLocalMediaUrl(widget.url);

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  @override
  void didUpdateWidget(covariant QAsyncImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _localBytes = null;
      _localFailed = false;
      _loadLocal();
    }
  }

  Future<void> _loadLocal() async {
    if (!_isLocal) return;
    final bytes = await localMediaBytes(widget.url);
    if (!mounted) return;
    setState(() {
      _localBytes = bytes;
      _localFailed = bytes == null;
    });
  }

  Widget _error(BuildContext context, Object? error, StackTrace? stack) {
    return widget.fallback ??
        Container(
          width: widget.width,
          height: widget.height,
          decoration: const BoxDecoration(gradient: kBrandGradient),
        );
  }

  @override
  Widget build(BuildContext context) {
    // 本地图：桥字节未就绪时占位，失败回退，成功走 Image.memory。
    if (_isLocal) {
      if (_localFailed) {
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: _error(context, null, null),
        );
      }
      final bytes = _localBytes;
      if (bytes == null) {
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: QSkeleton(
            width: widget.width ?? double.infinity,
            height: widget.height ?? widget.skeletonHeight ?? 0,
            radius: 0,
          ),
        );
      }
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: Image.memory(
          bytes,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: _error,
        ),
      );
    }

    // 网络图：原逻辑不变。
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Image.network(
        widget.url,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: widget.cacheWidth,
        cacheHeight: widget.cacheHeight,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronous) {
          if (wasSynchronous) return child;
          return AnimatedSwitcher(
            duration: kDurNormal,
            switchInCurve: Curves.easeOut,
            child: frame == null
                ? QSkeleton(
                    key: const ValueKey('q_skeleton'),
                    width: widget.width ?? double.infinity,
                    height: widget.height ?? widget.skeletonHeight ?? 0,
                    radius: 0,
                  )
                : SizedBox(
                    key: const ValueKey('q_image'),
                    width: widget.width,
                    height: widget.height,
                    child: child,
                  ),
          );
        },
        errorBuilder: _error,
      ),
    );
  }
}
