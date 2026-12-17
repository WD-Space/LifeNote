part of '../theme.dart';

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

/// 通用白卡片：统一圆角与阴影，页面上所有「块」都走它。
class QCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color? color;
  final bool shadow;
  final bool border;
  final VoidCallback? onTap;

  const QCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = kRadius,
    this.color,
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
        color: color ?? Theme.of(context).colorScheme.surface,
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
