import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'models.dart';
import 'theme.dart';
import 'screens/auth.dart';
import 'screens/feed_home.dart';
import 'screens/discover.dart';
import 'screens/message.dart';
import 'screens/channel.dart';
import 'screens/profile.dart';
import 'screens/note_detail.dart';
import 'screens/publish.dart';
import 'screens/chat.dart';
import 'screens/notify.dart';
import 'screens/search.dart';
import 'screens/topic.dart';
import 'screens/ai_settings.dart';
import 'screens/settings.dart';
import 'screens/edit_profile.dart';
import 'screens/account_security.dart';
import 'screens/admin.dart';
import 'screens/app_view.dart';
import 'screens/legal.dart';
import 'screens/site_blocked.dart';
import 'screens/storage_cleanup.dart';
import 'screens/lan_share.dart';
import 'screens/lan_connect.dart';
import 'site_guard.dart';
import 'config.dart';
import 'kv.dart';

/// 根外壳：根据会话状态切换 登录 / 引导 / 主框架。
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  /// 同时监听会话与站点白名单（白名单在后台改完即时生效）。
  static final Listenable _listeners = Listenable.merge([
    appState,
    SiteGuard.instance,
  ]);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _listeners,
      builder: (context, _) {
        // 域名不在白名单：直接拦截，不加载任何内容
        if (!SiteGuard.instance.allowed) return const SiteBlockedScreen();
        // 自绘导航栈：系统返回键与页面内返回保持一致（登录页可退回原页面）
        return PopScope(
          canPop: !appState.canGoBack,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) appState.pop();
          },
          child: switch (appState.step) {
            'onboarding' => const OnboardingScreen(),
            'loading' => const QBootSplash(),
            // 登录页不再占据首屏：未登录进游客首页，需要时由导航栈压入
            _ => const HomeShell(),
          },
        );
      },
    );
  }
}

Widget _buildPage(PageState p) {
  switch (p.id) {
    case 'feed':
      return const FeedHome();
    case 'login':
      // 按需压栈的登录页：取消可退回触发登录的页面
      return const LoginScreen();
    case 'discover':
      return const Discover();
    case 'message':
      return const MessageScreen();
    case 'profile':
      return const ProfileScreen();
    case 'noteDetail':
      return NoteDetail(p.args as String);
    case 'channelDetail':
      return ChannelDetailScreen(p.args as Channel);
    case 'channelProfile':
      return ChannelProfileScreen(p.args as Channel);
    case 'publish':
      return Publish(
        edit: p.args is Note ? p.args as Note : null,
        initialKind: p.args is String ? p.args as String : null,
      );
    case 'admin':
      return const AdminScreen();
    case 'chat':
      return Chat(p.args as String);
    case 'notify':
      return const NotifyScreen();
    case 'search':
      return const SearchScreen();
    case 'topic':
      return TopicScreen(p.args as String);
    case 'settings':
      return const Settings();
    case 'aiSettings':
      return const AiSettings();
    case 'editProfile':
      return const EditProfile();
    case 'accountSecurity':
      return const AccountSecurity();
    case 'storageCleanup':
      return const StorageCleanupScreen();
    case 'lanShare':
      return const LanShareScreen();
    case 'lanConnect':
      return const LanConnectScreen();
    case 'appView':
      return AppView(p.args as dynamic);
    case 'legal':
      return LegalScreen(p.args is String ? p.args as String : 'terms');
    default:
      return const FeedHome();
  }
}

/// 主框架：窄屏（手机/平板）底部导航，宽屏（桌面）左侧导航。
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  /// 桌面侧栏显隐：顶栏按钮切换，重启后保持上次选择。
  static final ValueNotifier<bool> sidebarVisible =
      ValueNotifier(kvGet('qz_sidebar_visible') != '0');
  static final Listenable _listeners =
      Listenable.merge([appState, sidebarVisible]);

  static void _toggleSidebar() {
    final next = !sidebarVisible.value;
    sidebarVisible.value = next;
    kvSet('qz_sidebar_visible', next ? '1' : '0');
  }

  /// 主 Tab 常驻：切回时保留滚动位置与已加载数据，不再重新走骨架/网络。
  /// key 用于 PageStorage，滚动容器自身仍会另设 PageStorageKey。
  static const List<Widget> _tabPages = [
    FeedHome(key: PageStorageKey('tab_feed')),
    Discover(key: PageStorageKey('tab_discover')),
    MessageScreen(key: PageStorageKey('tab_message')),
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
    // 对齐原型：首页 / 发现 / [中央发布圆钮] / 消息(红点) / 我
    final items = cloudSocialEnabled
        ? [
            ('feed', Icons.home_outlined, Icons.home, '首页'),
            ('discover', Icons.explore_outlined, Icons.explore, '发现'),
            ('message', Icons.chat_bubble_outline, Icons.chat_bubble, '消息'),
            ('profile', Icons.person_outline, Icons.person, '我'),
          ]
        : [
            ('feed', Icons.home_outlined, Icons.home, '首页'),
            ('profile', Icons.person_outline, Icons.person, '我'),
          ];
    Widget slot(int index) {
      if (index == (cloudSocialEnabled ? 2 : 1)) return _publishSlot();
      final it = items[index < 2 ? index : index - 1];
      final on = appState.current.id == it.$1;
      return Center(
        child: _NavItem(
          id: it.$1,
          icon: on ? it.$3 : it.$2,
          label: it.$4,
          selected: on,
          badge: it.$1 == 'message' ? appState.unread : 0,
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
          children: List.generate(
            cloudSocialEnabled ? 5 : 3,
            (i) => Expanded(child: slot(i)),
          ),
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

  /// 桌面顶栏：品牌 Logo + 全站搜索 + 右侧发布/登录/头像。
  Widget _desktopTopBar() {
    final name = appState.cloudName ?? '';
    final authed = appState.authed;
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
          const SizedBox(width: kSpace8),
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
                      '搜索笔记、用户、话题',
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
          if (authed)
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
            )
          else
            QPressable(
              onTap: () => appState.openLogin('登录后可以点赞、评论、发布内容'),
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: kSpace5),
                decoration: BoxDecoration(
                  color: kBrand,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: const Text(
                  '登录',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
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
              '找到同频的人，分享生活与小应用',
              style: TextStyle(fontSize: 11, color: kSub, height: 1.6),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              _sideLink('关于', 'about'),
              _sideLink('用户协议', 'terms'),
              _sideLink('隐私政策', 'privacy'),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _sideLink(String label, String key) {
    return QPressable(
      onTap: () {
        if (key == 'about') {
          appState.push('settings');
        } else {
          appState.push('legal', key);
        }
      },
      child: Text(label, style: const TextStyle(fontSize: 11, color: kSub)),
    );
  }

  List<Widget> _navColumn() {
    final items = [
      ('feed', Icons.home_outlined, Icons.home, '首页'),
      ('profile', Icons.person_outline, Icons.person, '我'),
      if (cloudSocialEnabled)
        ('discover', Icons.explore_outlined, Icons.explore, '发现'),
      if (cloudSocialEnabled)
        ('message', Icons.chat_bubble_outline, Icons.chat_bubble, '消息'),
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
          badge: it.$1 == 'message' ? appState.unread : 0,
          vertical: true,
        ),
      );
    }).toList();
  }
}

class _NavItem extends StatelessWidget {
  final String id;
  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final bool vertical;
  const _NavItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.selected,
    this.badge = 0,
    this.vertical = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? kBrand : kSub;
    final iconW = Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedScale(
          scale: selected ? 1.08 : 1.0,
          duration: kDurFast,
          curve: Curves.easeOutCubic,
          child: Icon(icon, color: color, size: 24),
        ),
        if (badge > 0)
          Positioned(
            right: -6,
            top: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: kBrand2,
                borderRadius: BorderRadius.circular(8),
              ),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              child: Text(
                '$badge',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
            ),
          ),
      ],
    );

    void onTap() {
      HapticFeedback.selectionClick();
      if (id == 'profile' && !appState.showNav) {
        // 从子页面返回主 Tab
        appState.goTab(id);
        return;
      }
      appState.goTab(id);
    }

    if (vertical) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? kBrand.withValues(alpha: 0.08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              iconW,
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  height: 1.2,
                  decoration: TextDecoration.none,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          iconW,
          const SizedBox(height: kSpace1),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: kFontXs,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// 主 Tab 淡入：child 是常驻 IndexedStack，切换只播放透明度，不替换 child。
/// 这样既保留 tab 状态，也不会丢掉之前 tab 之间淡入的手感。
class _TabFade extends StatefulWidget {
  final String tabId;
  final Widget child;
  const _TabFade({required this.tabId, required this.child});

  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: kDurFast,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _controller.value = 1;
  }

  @override
  void didUpdateWidget(covariant _TabFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabId != widget.tabId) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _curve, child: widget.child);
}

/// 页面转场器。
///
/// `appState` 用的是自定义栈（非 Navigator），所以转场在这里自己做：
/// 记住上一次页面是否为根 Tab，据此判断本次是「进入子页」还是「返回」，
/// 主 Tab 之间切换只做淡入，避免每次切 Tab 都整屏左右滑动。
class _PageTransition extends StatefulWidget {
  final String pageKey;
  final bool isRoot;
  final Widget child;

  const _PageTransition({
    required this.pageKey,
    required this.isRoot,
    required this.child,
  });

  @override
  State<_PageTransition> createState() => _PageTransitionState();
}

class _PageTransitionState extends State<_PageTransition> {
  bool _lastRoot = true;
  bool _forward = true;
  bool _slide = false;

  @override
  void initState() {
    super.initState();
    _lastRoot = widget.isRoot;
  }

  @override
  void didUpdateWidget(covariant _PageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageKey != widget.pageKey) {
      final fromRoot = _lastRoot;
      final toRoot = widget.isRoot;
      // Tab 之间切换只淡入；涉及子页的前进/返回都滑动。
      _slide = !(fromRoot && toRoot);
      // 从子页回到根 Tab = 返回（左侧滑出），其余为前进。
      _forward = !(toRoot && !fromRoot);
      _lastRoot = toRoot;
    }
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slide;
    return AnimatedSwitcher(
      duration: kDurNormal,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: [...previousChildren, ?currentChild],
      ),
      transitionBuilder: (child, anim) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        if (!slide) {
          return FadeTransition(opacity: curved, child: child);
        }
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(_forward ? 0.12 : -0.12, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(widget.pageKey), child: widget.child),
    );
  }
}

/// 启动加载态：品牌化占位，替代裸转圈。
class QBootSplash extends StatelessWidget {
  const QBootSplash({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                gradient: kBrandGradient,
                borderRadius: BorderRadius.circular(kRadiusLg),
                boxShadow: [
                  BoxShadow(
                    color: kBrand.withValues(alpha: 0.28),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: Colors.white,
                size: 36,
              ),
            ),
            const SizedBox(height: kSpace5),
            const Text(
              '生活笔记',
              style: TextStyle(
                fontSize: kFontXl,
                fontWeight: FontWeight.bold,
                color: kText,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: kSpace2),
            const Text(
              '找到同频的人，分享真实生活',
              style: TextStyle(fontSize: kFontSm, color: kSub),
            ),
            const SizedBox(height: kSpace8),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: kBrand),
            ),
          ],
        ),
      ),
    );
  }
}
