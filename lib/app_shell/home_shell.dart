part of '../app_shell.dart';

/// 主框架：窄屏（手机/平板）底部导航，宽屏（桌面）左侧导航。
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  /// 桌面侧栏显隐：顶栏按钮切换，重启后保持上次选择。
  static final ValueNotifier<bool> sidebarVisible =
      ValueNotifier(kvGet('qz_sidebar_visible') != '0');
  static final Listenable _listeners =
      Listenable.merge([appState, sidebarVisible, LanSession.instance]);

  static void _toggleSidebar() {
    final next = !sidebarVisible.value;
    sidebarVisible.value = next;
    kvSet('qz_sidebar_visible', next ? '1' : '0');
  }

  /// 主 Tab 常驻：切回时保留滚动位置与已加载数据，不再重新走骨架/网络。
  /// key 用于 PageStorage，滚动容器自身仍会另设 PageStorageKey。
  static const List<Widget> _tabPages = [
    FeedHome(key: PageStorageKey('tab_feed')),
    ChannelScreen(key: PageStorageKey('tab_channel')),
    LanConnectScreen(key: PageStorageKey('tab_family')),
    ProfileScreen(key: PageStorageKey('tab_profile')),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _listeners,
      builder: (context, _) {
        final current = appState.current;
        final isRoot = AppState.tabs.contains(current.id);
        // Tab 之间只淡入、不换 child，避免销毁重建；子页继续走侧滑转场。
        final page = isRoot
            ? _TabFade(tabId: current.id, child: _rootTabs(current.id))
            : _animatedPage(current);
        final wide = MediaQuery.of(context).size.width >= 900;
        // 登录页是独立页面，宽屏下也不显示桌面框架
        final showDesktop = wide && current.id != 'login';

        Widget content;
        if (showDesktop) {
          // 桌面宽屏：顶栏 + 左侧导航 + 内容区（对齐小红书网页版信息架构）。
          // 内容区限宽居中，避免瀑布流在大屏被拉伸成 5~6 列巨卡。
          content = Material(
            color: Colors.white,
            child: Column(
            children: [
              _desktopTopBar(),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRect(
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeInOut,
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: sidebarVisible.value ? 224 : 0,
                          child: _sideNav(context),
                        ),
                      ),
                    ),
                    Expanded(child: Center(child: _constrained(page))),
                  ],
                ),
              ),
            ],
            ),
          );
        } else {
          content = Scaffold(
            body: page,
            bottomNavigationBar: appState.showNav ? _bottomNav() : null,
          );
        }

        return Stack(
          children: [
            content,
            // 轻提示：淡入上浮，最多两行，超出屏幕宽度时自适应
            Positioned(
              left: 24,
              right: 24,
              bottom: wide ? 32 : 100,
              child: IgnorePointer(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.35),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: appState.toast == null
                      ? const SizedBox.shrink()
                      : Center(
                          child: Container(
                            key: ValueKey(appState.toast),
                            constraints: const BoxConstraints(maxWidth: 330),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xF0202020),
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Text(
                              appState.toast!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 页面转场：主 Tab 之间淡入，进入子页面右侧滑入、返回左侧滑出。
  /// 底部导航/侧栏在外层 Scaffold，不参与动画，切换时保持稳定。
  Widget _animatedPage(PageState p) {
    final key =
        '${p.id}:${p.args is String ? p.args : (p.args?.hashCode ?? '')}';
    return _PageTransition(
      pageKey: key,
      isRoot: AppState.tabs.contains(p.id),
      child: _buildPage(p),
    );
  }

  Widget _rootTabs(String id) {
    final index = AppState.tabs.indexOf(id);
    return IndexedStack(index: index < 0 ? 0 : index, children: _tabPages);
  }

  Widget _bottomNav() {
    // 内容 / 频道 / [发布] / 家庭空间 / 我
    const items = [
      ('feed', Icons.grid_view_outlined, Icons.grid_view_rounded, '内容'),
      ('channel', Icons.forum_outlined, Icons.forum_rounded, '频道'),
      ('family', Icons.wifi_tethering_outlined, Icons.wifi_tethering_rounded, '家庭'),
      ('profile', Icons.person_outline, Icons.person, '我'),
    ];
    Widget slot(int index) {
      if (index == 2) return _publishSlot();
      final it = items[index < 2 ? index : index - 1];
      final on = appState.current.id == it.$1;
      return Center(
        child: _NavItem(
          id: it.$1,
          icon: on ? it.$3 : it.$2,
          label: it.$4,
          selected: on,
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF0F0F0))),
        boxShadow: [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, -4),
          ),
        ],
      ),
      height: 60,
      child: SafeArea(
        top: false,
        child: Row(
          children: List.generate(5, (i) => Expanded(child: slot(i))),
        ),
      ),
    );
  }

  /// 底部导航中央的发布圆钮（对齐原型，带按压回弹与轻触感）。
  Widget _publishSlot() {
    return Center(
      child: QPressable(
        pressedScale: 0.9,
        onTap: () {
          HapticFeedback.lightImpact();
          appState.push('publish');
        },
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            gradient: kBrandGradient,
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: kBrand.withValues(alpha: 0.38),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  /// 桌面顶栏：品牌 Logo + 全站搜索 + 右侧发布 / 我的。
  Widget _desktopTopBar() {
    final name = appState.displayName;
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: kLine)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: kSpace6),
      child: Row(
        children: [
          // 侧栏开关：和 PhotoOrganizer 一样放在内容区左上角，收起后内容区变宽。
          Tooltip(
            message: sidebarVisible.value ? '收起侧栏' : '展开侧栏',
            child: QPressable(
              onTap: _toggleSidebar,
              child: Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.only(right: kSpace2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sidebarVisible.value ? kBrandSoft : kField,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  sidebarVisible.value
                      ? Icons.menu_open_rounded
                      : Icons.menu_rounded,
                  size: 18,
                  color: sidebarVisible.value ? kBrand : kSub,
                ),
              ),
            ),
          ),
          // 品牌
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: kBrandGradient,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 17,
                ),
              ),
              const SizedBox(width: kSpace2),
              const Text(
                '生活笔记',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kBrandDeep,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(width: kSpace4),
          const SpaceChip(),
          const SizedBox(width: kSpace4),
          // 全站搜索
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: QPressable(
              onTap: () => appState.push('search'),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: kSpace4),
                decoration: BoxDecoration(
                  color: kField,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.search, size: 18, color: kSub),
                    SizedBox(width: kSpace2),
                    Text(
                      '搜索本机内容、话题',
                      style: TextStyle(fontSize: 13, color: kSub),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          QPressable(
            onTap: () {
              // 已在发布页时不要再压一层：否则用户选好的图片会被清空。
              if (appState.current.id == 'publish') {
                appState.showToast('已经在发布页了');
                return;
              }
              appState.push('publish');
            },
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: kSpace5),
              decoration: BoxDecoration(
                gradient: kBrandGradient,
                borderRadius: BorderRadius.circular(19),
              ),
              child: const Row(
                children: [
                  Icon(Icons.add_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 6),
                  Text(
                    '发布笔记',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: kSpace4),
          QPressable(
            onTap: () => appState.goTab('profile'),
            child: CircleAvatar(
              radius: 17,
              backgroundColor: kBrandSoft,
              child: Text(
                name.isEmpty ? '我' : name.substring(0, 1),
                style: const TextStyle(
                  color: kBrandDeep,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 宽屏内容区限宽：让各页在 1100px 内布局，瀑布流据此算列数。
  Widget _constrained(Widget child) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1160),
      child: child,
    );
  }

  Widget _sideNav(BuildContext context) {
    return Container(
      width: 224,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: kLine)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._navColumn(),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              '本机空间 · 家庭空间\n你的内容始终由你掌控',
              style: TextStyle(fontSize: 11, color: kSub, height: 1.6),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              _sideLink('关于', 'about'),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _sideLink(String label, String key) {
    return QPressable(
      onTap: () => appState.push('settings'),
      child: Text(label, style: const TextStyle(fontSize: 11, color: kSub)),
    );
  }

  List<Widget> _navColumn() {
    const items = [
      ('feed', Icons.grid_view_outlined, Icons.grid_view_rounded, '内容'),
      ('channel', Icons.forum_outlined, Icons.forum_rounded, '频道'),
      ('family', Icons.wifi_tethering_outlined, Icons.wifi_tethering_rounded, '家庭空间'),
      ('profile', Icons.person_outline, Icons.person, '我'),
    ];
    return items.map((it) {
      final on = appState.current.id == it.$1;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: _NavItem(
          id: it.$1,
          icon: on ? it.$3 : it.$2,
          label: it.$4,
          selected: on,
          vertical: true,
        ),
      );
    }).toList();
  }
}
