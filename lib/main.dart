import 'package:flutter/material.dart';
import 'app_state.dart';
import 'app_shell.dart';
import 'device_frame.dart';
import 'kv.dart';
import 'local/local_bridge.dart' as lb;
import 'local/local_note_store.dart';
import 'theme.dart';

/// 全局滚动行为：消除 Web 端默认的蓝色 overscroll 光晕（一眼"网页套壳"的破绽），
/// 并改用惯性/弹性滚动，贴近小红书式原生丝滑手感。
class LifeNoteScrollBehavior extends ScrollBehavior {
  const LifeNoteScrollBehavior();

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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  appState.step = 'loading';
  runApp(const LifeNoteApp());
  try {
    await initializeKv();
  } catch (_) {}
  appState.init();
  // 本机空间：手机原生落盘 / macOS 壳桥接 / 浏览器端空转。
  try {
    await lb.initializeLocalBridge();
    await localNoteStore.load();
    // 家庭空间客户端写入主机后，壳推送 qz-library-changed 事件，主机页面重新读盘。
    lb.libraryChangedStream().listen((_) async {
      await localNoteStore.load();
      appState.refreshLibrary();
    });
  } catch (_) {
    appState.showToast('本地空间加载失败，已进入临时模式');
  }
  appState.finishStartup();
}

class LifeNoteApp extends StatelessWidget {
  const LifeNoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) => MaterialApp(
        title: '生活笔记',
        debugShowCheckedModeBanner: false,
        themeMode: appState.themeMode,
        theme: _buildTheme(Brightness.light),
        darkTheme: _buildTheme(Brightness.dark),
        scrollBehavior: const LifeNoteScrollBehavior(),
        home: const DeviceFrame(child: AppShell()),
      ),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: kBrand,
      primary: kBrand,
      secondary: kBrand2,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'CJKFont',
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? const Color(0xFF141416) : kBg,
      canvasColor: dark ? const Color(0xFF1C1C1F) : Colors.white,
      cardColor: dark ? const Color(0xFF1C1C1F) : Colors.white,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF1C1C1F) : Colors.white,
        foregroundColor: dark ? Colors.white : kText,
        elevation: 0.5,
      ),
      dividerColor: dark ? const Color(0xFF333338) : kLine,
      textTheme: TextTheme(
        bodyMedium: TextStyle(color: dark ? Colors.white : kText),
        bodySmall: TextStyle(color: dark ? Color(0xFFB5B5BA) : kSub),
      ),
    );
  }
}
