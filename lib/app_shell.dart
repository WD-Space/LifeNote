import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'models.dart';
import 'theme.dart';
import 'screens/feed_home.dart';
import 'screens/channel.dart';
import 'screens/profile.dart';
import 'screens/note_detail.dart';
import 'screens/publish.dart';
import 'screens/search.dart';
import 'screens/topic.dart';
import 'screens/ai_settings.dart';
import 'screens/settings.dart';
import 'screens/app_view.dart';
import 'screens/legal.dart';
import 'screens/storage_cleanup.dart';
import 'screens/lan_share.dart';
import 'screens/lan_connect.dart';
import 'lan/lan_session.dart';
import 'widgets/space_chip.dart';
import 'kv.dart';

/// 根外壳：根据会话状态切换 登录 / 引导 / 主框架。

part 'app_shell/app_router.dart';
part 'app_shell/home_shell.dart';
part 'app_shell/shell_navigation.dart';
part 'app_shell/boot_splash.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  static final Listenable _listeners = appState;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _listeners,
      builder: (context, _) {
        // 自绘导航栈：系统返回键与页面内返回保持一致
        return PopScope(
          canPop: !appState.canGoBack,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) appState.pop();
          },
          child: appState.step == 'loading'
              ? const QBootSplash()
              : const HomeShell(),
        );
      },
    );
  }
}
