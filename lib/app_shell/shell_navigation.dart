part of '../app_shell.dart';

class _NavItem extends StatelessWidget {
  final String id;
  final IconData icon;
  final String label;
  final bool selected;
  final bool vertical;
  const _NavItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.selected,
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
