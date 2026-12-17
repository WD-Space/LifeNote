// 本机状态：无账号、无未读、导航栈与 toast 可用。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';

void main() {
  test('本机状态不需要账号，也不产生未读角标', () {
    appState.init();
    expect(appState.authed, isTrue);
    expect(appState.unread, 0);
    expect(appState.displayName, isNotEmpty);
  });

  test('主题模式可切换并生成标签', () {
    appState.init();
    appState.setThemeMode(ThemeMode.dark);
    expect(appState.themeMode, ThemeMode.dark);
    expect(appState.themeModeLabel, '深色');
    appState.setThemeMode(ThemeMode.system);
  });

  test('资料库刷新信号会递增', () {
    appState.init();
    final before = appState.libraryRevision.value;
    appState.refreshLibrary();
    expect(appState.libraryRevision.value, before + 1);
  });

  test('导航栈可以前进与返回', () {
    appState.init();
    appState.goTab('feed');
    appState.push('publish');
    expect(appState.current.id, 'publish');
    expect(appState.canGoBack, isTrue);
    appState.pop();
    expect(appState.current.id, 'feed');
  });
}
