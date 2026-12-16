/// 设备画布 / 响应式外壳：
/// - 手机窄屏（< 900）：按 430px 手机宽度铺满，内部页面拿到手机尺寸。
/// - 桌面宽屏（>= 900）：不再套 430px 手机壳，放行真实屏幕宽度，
///   由 AppShell 切换成「顶栏 + 左侧导航 + 多列瀑布流」的宽屏信息架构
///   （对齐小红书网页版），把大屏空间利用起来。
///
/// 关键：宽屏时绝对不能覆盖 MediaQuery.size，否则 AppShell 里
/// `width >= 900` 的宽屏判断永远为 false——这就是过去桌面一直套壳的根因。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

class DeviceFrame extends StatelessWidget {
  final Widget child;
  const DeviceFrame({super.key, required this.child});

  static const double deviceWidth = 430;
  static const double desktopBreakpoint = 900;
  static const double deviceMaxHeight = 900;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final screenH = mq.size.height;

    // 宽屏：直通真实尺寸，交给 AppShell 做桌面布局
    if (screenW >= desktopBreakpoint) {
      return SizedBox.expand(child: child);
    }

    // 窄屏：保持手机壳预览；仅在比 430 更宽时（平板）居中留边
    final framed = screenW > deviceWidth;
    final w = math.min(screenW, deviceWidth);
    final h = framed
        ? math.min(screenH - 40, deviceMaxHeight).clamp(400.0, deviceMaxHeight)
        : screenH;

    final phone = SizedBox(
      width: w,
      height: h,
      child: MediaQuery(
        data: mq.copyWith(size: Size(w, h)),
        child: child,
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: framed ? const Color(0xFFE9E9EC) : Colors.white,
      ),
      child: Center(
        child: framed
            ? Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 32,
                        offset: Offset(0, 12))
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: phone,
              )
            : phone,
      ),
    );
  }
}
