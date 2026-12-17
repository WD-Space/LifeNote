import 'package:flutter/material.dart';

import '../theme.dart';

/// 全站统一弹窗样式。
///
/// 设计约定：
/// - 圆角 22、白底、最大宽 340，居中；遮罩统一 40% 黑
/// - 顶部可带一枚品牌色圆底图标，标题 17 加粗居中，正文 13.5 灰色行高 1.7
/// - 按钮统一「次要靠左描边 / 主要靠右渐变」，高度 44，危险操作用红色渐变
/// 所有确认、提示、输入、成功弹窗都走这里的函数，避免各页面风格不一。

const Color _kBarrier = Color(0x66000000);

Future<T?> showQDialog<T>(
  BuildContext context,
  Widget child, {
  bool dismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierColor: _kBarrier,
    builder: (ctx) {
      // 键盘弹起时整体上移，输入类弹窗不被遮挡
      final inset = MediaQuery.of(ctx).viewInsets.bottom;
      return AnimatedPadding(
        duration: kDurFast,
        padding: EdgeInsets.only(bottom: inset > 0 ? inset * 0.6 : 0),
        // 弹层入场：轻微放大 + 淡入，避免硬弹出
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: kDurNormal,
          curve: Curves.easeOutCubic,
          builder: (context, t, dialogChild) => Opacity(
            opacity: t,
            child: Transform.scale(
              scale: 0.92 + 0.08 * t,
              child: dialogChild,
            ),
          ),
          child: Dialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: kSpace8, vertical: kSpace6),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kRadiusLg)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: child,
            ),
          ),
        ),
      );
    },
  );
}

/// 弹窗骨架：图标 + 标题 + 正文 + 任意内容 + 按钮区。
class QDialogCard extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  /// 图标用品牌渐变实心圆 + 白色图标（用于「成功」这类需要强调的弹窗）。
  final bool heroIcon;
  final String? title;
  final String? message;
  final Widget? body;
  final List<Widget> actions;

  const QDialogCard({
    super.key,
    this.icon,
    this.iconColor,
    this.heroIcon = false,
    this.title,
    this.message,
    this.body,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final color = iconColor ?? kBrand;
    final iconBox = heroIcon
        ? Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [kBrand, kBrand2]),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                    color: kBrand.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8)),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          )
        : Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 26),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSpace6, kSpace6, kSpace6, kSpace5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            iconBox,
            const SizedBox(height: kSpace4),
          ],
          if (title != null)
            Text(
              title!,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: heroIcon ? 19 : 17,
                  fontWeight: FontWeight.bold,
                  color: kText),
            ),
          if (message != null) ...[
            const SizedBox(height: kSpace3),
            // 多段文案按 \n 拆开，各自居中，避免整段折行后参差不齐
            ...message!.split('\n').map(
                  (line) => Padding(
                    padding: const EdgeInsets.only(bottom: kSpace1),
                    child: Text(
                      line,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: kFontSm, color: kSub, height: 1.65),
                    ),
                  ),
                ),
          ],
          if (body != null) ...[
            const SizedBox(height: kSpace4),
            body!,
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: kSpace6),
            Row(children: actions),
          ],
        ],
      ),
    );
  }
}

/// 次要按钮：浅灰底、深色字（比纯描边更轻，和主要按钮同高）。
/// 注意：本身不撑开宽度，放在 Row 里由外层 Expanded 控制。
class QDialogSecondaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const QDialogSecondaryButton(this.label, {required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      width: double.infinity,
      child: Material(
        color: kField,
        borderRadius: BorderRadius.circular(kRadiusLg),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusLg),
          onTap: onTap,
          child: Center(
            child: Text(label,
                style: const TextStyle(
                    fontSize: kFontMd, color: kText, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}

/// 主要按钮：品牌渐变底、白字；[danger] 用警示红渐变。
class QDialogPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool danger;
  const QDialogPrimaryButton(this.label,
      {required this.onTap, this.danger = false, super.key});

  @override
  Widget build(BuildContext context) {
    final colors = danger
        ? const [Color(0xFFFF5A5F), Color(0xFFFF2D55)]
        : const [kBrand, kBrand2];
    return SizedBox(
      height: 44,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(kRadiusLg),
          boxShadow: [
            BoxShadow(
                color: colors.first.withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 4)),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(kRadiusLg),
            onTap: onTap,
            child: Center(
              child: Text(label,
                  style: const TextStyle(
                      fontSize: kFontMd,
                      color: Colors.white,
                      fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ),
    );
  }
}

/// 单个全宽主按钮（只有「知道了」这类单按钮弹窗用）。
class QDialogFullButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const QDialogFullButton(this.label, {required this.onTap, super.key});

  @override
  Widget build(BuildContext context) =>
      Expanded(child: QDialogPrimaryButton(label, onTap: onTap));
}

/// 确认弹窗：返回 true 表示点了确认（点遮罩/返回键为 false）。
Future<bool> qConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmText = '确定',
  String cancelText = '取消',
  bool danger = false,
  IconData? icon,
}) async {
  final r = await showQDialog<bool>(
    context,
    Builder(
      builder: (ctx) => QDialogCard(
        icon: icon,
        iconColor: danger ? const Color(0xFFFF2D55) : kBrand,
        title: title,
        message: message,
        actions: [
          Expanded(
            child: QDialogSecondaryButton(cancelText,
                onTap: () => Navigator.of(ctx).pop(false)),
          ),
          const SizedBox(width: kSpace3),
          Expanded(
            child: QDialogPrimaryButton(
              confirmText,
              danger: danger,
              onTap: () => Navigator.of(ctx).pop(true),
            ),
          ),
        ],
      ),
    ),
  );
  return r ?? false;
}

/// 提示弹窗（只有一个确认按钮）。
Future<void> qAlert(
  BuildContext context, {
  required String title,
  String? message,
  Widget? body,
  String confirmText = '知道了',
  IconData? icon,
}) {
  return showQDialog<void>(
    context,
    Builder(
      builder: (ctx) => QDialogCard(
        icon: icon,
        title: title,
        message: message,
        body: body,
        actions: [
          QDialogFullButton(confirmText,
              onTap: () => Navigator.of(ctx).pop()),
        ],
      ),
    ),
  );
}

/// 文本输入弹窗：返回输入内容，取消返回 null。
Future<String?> qPrompt(
  BuildContext context, {
  required String title,
  String? message,
  String? hint,
  String initial = '',
  String confirmText = '提交',
  int maxLines = 2,
}) {
  final ctl = TextEditingController(text: initial);
  final future = showQDialog<String>(
    context,
    StatefulBuilder(
      builder: (ctx, setState) => QDialogCard(
        title: title,
        message: message,
        body: TextField(
          controller: ctl,
          autofocus: true,
          maxLines: maxLines,
          minLines: 1,
          style: const TextStyle(fontSize: kFontBody, height: 1.6),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(fontSize: kFontSm, color: kSub),
            filled: true,
            fillColor: const Color(0xFFF6F6F8),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: kSpace3, vertical: kSpace3),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kRadiusXs),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kRadiusXs),
              borderSide: const BorderSide(color: kBrand, width: 1.2),
            ),
          ),
        ),
        actions: [
          Expanded(
            child: QDialogSecondaryButton(
                '取消', onTap: () => Navigator.of(ctx).pop()),
          ),
          const SizedBox(width: kSpace3),
          Expanded(
            child: QDialogPrimaryButton(
              confirmText,
              onTap: () {
                final t = ctl.text.trim();
                if (t.isEmpty) return;
                Navigator.of(ctx).pop(t);
              },
            ),
          ),
        ],
      ),
    ),
  );
  return future.whenComplete(ctl.dispose);
}
