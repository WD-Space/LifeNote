/// 设备画布：与原型一致，应用始终按 430px 手机宽度布局。
/// 宽屏（桌面 / 平板 / 预览面板）下居中显示带圆角阴影的「手机壳」，
/// 外部为灰色背景；手机视口则铺满全屏。
/// 通过覆盖 MediaQuery.size，让内部所有页面都以为自己运行在 430px 宽的设备上，
/// 从而避免卡片、按钮、输入框在宽屏被无限拉伸。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

class DeviceFrame extends StatelessWidget {
  final Widget child;
  const DeviceFrame({super.key, required this.child});

  static const double deviceWidth = 430;
  static const double deviceMaxHeight = 900;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final screenH = mq.size.height;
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
