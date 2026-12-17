/// 全局应用状态：轻量导航栈、当前空间身份与 toast。
///
/// 本机空间与家庭空间都不需要账号体系；这里不再持有任何云端会话状态。
library;

import 'dart:async';
import 'package:flutter/material.dart';
import 'kv.dart';

class PageState {
  final String id;
  final dynamic args;
  PageState(this.id, [this.args]);
}

class AppState extends ChangeNotifier {
  String step = 'home';

  /// 本机空间展示名（仅用于内容署名与头像首字）。
  String displayName = '我';

  /// 主题模式：跟随系统 / 浅色 / 深色，保存在本机。
  ThemeMode themeMode = ThemeMode.system;

  /// 本机资料库版本号：任何写入本机内容/频道后 +1，列表页据此刷新。
  final ValueNotifier<int> libraryRevision = ValueNotifier(0);

  void refreshLibrary() => libraryRevision.value++;

  String? _toast;
  String? get toast => _toast;
  Timer? _toastTimer;

  final List<PageState> _stack = [];

  bool get canGoBack => _stack.length > 1;

  static const List<String> tabs = ['feed', 'channel', 'family', 'profile'];

  bool get inHome => step == 'home';
  PageState get current => _stack.isEmpty ? PageState('feed') : _stack.last;
  bool get showNav => inHome && tabs.contains(current.id);

  void init() {
    displayName = kvGet('qz_display_name')?.trim().isNotEmpty == true
        ? kvGet('qz_display_name')!
        : '我';
    themeMode = _themeModeFromString(kvGet('qz_theme_mode'));
    if (_stack.isEmpty) _stack.add(PageState('feed'));
    notifyListeners();
  }

  void finishStartup() {
    step = 'home';
    notifyListeners();
  }

  ThemeMode _themeModeFromString(String? value) => switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    kvSet(
      'qz_theme_mode',
      switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      },
    );
    notifyListeners();
  }

  String get themeModeLabel => switch (themeMode) {
    ThemeMode.light => '浅色',
    ThemeMode.dark => '深色',
    ThemeMode.system => '跟随系统',
  };

  void setDisplayName(String name) {
    final value = name.trim();
    if (value.isEmpty) return;
    displayName = value;
    kvSet('qz_display_name', value);
    refreshLibrary();
    notifyListeners();
  }

  // —— 兼容既有测试的空实现：无账号、无未读概念 ——
  bool get authed => true;
  bool get demoMode => false;
  bool get cloudReady => false;
  String? get cloudUid => null;
  List<String> get groupUids => const [];
  int unread = 0;
  void browseAsGuest() {}
  bool requireAuth([String hint = '', String? target]) => true;
  void openLogin([String? hint]) => showToast('本机空间不需要账号');

  // —— 导航 ——
  void goTab(String id) {
    while (_stack.isNotEmpty && !tabs.contains(_stack.last.id)) {
      _stack.removeLast();
    }
    if (_stack.isEmpty || _stack.last.id != id) {
      _stack.removeWhere((p) => tabs.contains(p.id));
      _stack.add(PageState(id));
    }
    notifyListeners();
  }

  void push(String id, [dynamic args]) {
    _stack.add(PageState(id, args));
    notifyListeners();
  }

  void pop() {
    if (_stack.length > 1) {
      _stack.removeLast();
      notifyListeners();
    }
  }

  // —— toast ——
  void showToast(String msg) {
    _toast = msg;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 2), () {
      _toast = null;
      notifyListeners();
    });
    notifyListeners();
  }
}

final AppState appState = AppState();
