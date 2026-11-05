import 'package:flutter/material.dart';
import 'app_state.dart';
import 'app_shell.dart';
import 'device_frame.dart';
import 'site_guard.dart';
import 'theme.dart';

void main() {
  appState.init();
  // 站点域名白名单：与首屏并行加载，拉到配置后才判定放行与否
  SiteGuard.instance.load();
  appState.restoreCloudSession(); // 恢复云端会话 / 处理 OAuth 回调（异步，完成后自动刷新 UI）
  runApp(const QuanziApp());
}

class QuanziApp extends StatelessWidget {
  const QuanziApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '圈子',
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
      home: const DeviceFrame(child: AppShell()),
    );
  }
}
