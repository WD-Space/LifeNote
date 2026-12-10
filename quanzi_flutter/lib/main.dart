import 'package:flutter/material.dart';
import 'app_state.dart';
import 'app_shell.dart';
import 'device_frame.dart';
import 'local/outbox.dart';
import 'site_guard.dart';
import 'theme.dart';

/// 全局滚动行为：消除 Web 端默认的蓝色 overscroll 光晕（一眼"网页套壳"的破绽），
/// 并改用惯性/弹性滚动，贴近小红书式原生丝滑手感。
class QuanziScrollBehavior extends ScrollBehavior {
  const QuanziScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
      BuildContext context, Widget child, ScrollableDetails details) {
    // 直接返回 child，去掉 GlowingOverscrollIndicator 蓝色光晕
    return child;
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    // 惯性/弹性滚动：越界有回弹、松手有惯性，更接近原生 App
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }
}

void main() {
  appState.init();
  // 临时走查入口：?demo=1 进入演示模式（走查后评估是否保留）
  // skip=1 直接跳过兴趣引导，供 macOS/Web 壳预览与自动化走查使用。
  if (Uri.base.queryParameters['demo'] == '1') {
    appState.demoLogin();
    if (Uri.base.queryParameters['skip'] == '1') {
      appState.finishOnboarding(const []);
    }
    final tab = Uri.base.queryParameters['tab'];
    if (tab != null && AppState.tabs.contains(tab)) appState.goTab(tab);
  }
  // 站点域名白名单：与首屏并行加载，拉到配置后才判定放行与否
  SiteGuard.instance.load();
  // 单机库：本机笔记 + 发件箱（壳内生效；浏览器端自动空转）
  initLocalLibrary();
  appState.restoreCloudSession(); // 恢复云端会话 / 处理 OAuth 回调（异步，完成后自动刷新 UI）
  runApp(const QuanziApp());
}

class QuanziApp extends StatelessWidget {
  const QuanziApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '生活笔记',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'CJKFont',
        colorScheme: ColorScheme.fromSeed(
            seedColor: kBrand, primary: kBrand, secondary: kBrand2),
        scaffoldBackgroundColor: kBg,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: kText,
          elevation: 0.5,
        ),
      ),
      scrollBehavior: const QuanziScrollBehavior(),
      home: const DeviceFrame(child: AppShell()),
    );
  }
}
