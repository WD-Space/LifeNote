part of '../theme.dart';

// ============================================================
// 产品级通用组件：骨架屏 / 按压态 / 点赞动效 / 状态视图 / 渐入图片
// 全部用 Flutter 原生实现，不引入任何第三方包。
// ============================================================

/// 骨架基块：灰底 + 一条循环扫过的高亮（shimmer）。
class QSkeleton extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const QSkeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = kRadiusXs,
  });

  @override
  State<QSkeleton> createState() => _QSkeletonState();
}

/// 全站共享的 shimmer 时钟。
/// 旧版每个 QSkeleton 都持有自己的 AnimationController..repeat()，首屏二十多个
/// 骨架会同时起 ticker；这里改成单例 30fps Timer，并按引用计数自动启停。
class QShimmerTicker {
  QShimmerTicker._();

  static final QShimmerTicker instance = QShimmerTicker._();

  final ValueNotifier<double> value = ValueNotifier<double>(0);
  Timer? _timer;
  int _users = 0;

  void acquire() {
    _users++;
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      value.value = (value.value + 0.026) % 1.0;
    });
  }

  void release() {
    if (_users > 0) _users--;
    if (_users == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

class _QSkeletonState extends State<QSkeleton> {
  @override
  void initState() {
    super.initState();
    QShimmerTicker.instance.acquire();
  }

  @override
  void dispose() {
    QShimmerTicker.instance.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: QShimmerTicker.instance.value,
      builder: (context, _) {
        final t = QShimmerTicker.instance.value.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(2 * t - 2, 0),
            end: Alignment(2 * t, 0),
            colors: const [
              Color(0xFFECECF0),
              Color(0xFFF8F8FB),
              Color(0xFFECECF0),
            ],
            stops: const [0.38, 0.5, 0.62],
          ).createShader(bounds),
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: const Color(0xFFECECF0),
              borderRadius: BorderRadius.circular(widget.radius),
            ),
          ),
        );
      },
    );
  }
}

/// 双列瀑布流骨架：还原真实卡片的错落高度。
class QSkeletonFeed extends StatelessWidget {
  final double horizontalPadding;
  const QSkeletonFeed({super.key, this.horizontalPadding = kSpace3});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding, vertical: kSpace2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _col([132.0, 108.0, 158.0])),
          const SizedBox(width: kSpace2),
          Expanded(child: _col([108.0, 158.0, 132.0])),
        ],
      ),
    );
  }

  Widget _col(List<double> heights) => Column(
        children: [
          for (final h in heights)
            Padding(
              padding: const EdgeInsets.only(bottom: kSpace2),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(kRadiusMd),
                  boxShadow: kCardShadow,
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    QSkeleton(height: h, radius: 0),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          kSpace2, kSpace2, kSpace2, kSpace3),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const QSkeleton(height: 13),
                          const SizedBox(height: kSpace2),
                          QSkeleton(width: 120, height: 11),
                          const SizedBox(height: kSpace3),
                          Row(
                            children: [
                              QSkeleton(width: 20, height: 20, radius: 10),
                              const SizedBox(width: kSpace2),
                              QSkeleton(width: 62, height: 10),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
}

/// 通用列表骨架（消息 / 通知 / 评论等行式内容）。
class QSkeletonList extends StatelessWidget {
  final int count;
  final double itemHeight;
  const QSkeletonList({super.key, this.count = 6, this.itemHeight = 68});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: kSpace2),
      itemCount: count,
      itemBuilder: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: kSpace4, vertical: kSpace2),
        child: Row(
          children: [
            QSkeleton(width: 44, height: 44, radius: 22),
            const SizedBox(width: kSpace3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QSkeleton(width: double.infinity, height: 13),
                  const SizedBox(height: kSpace2),
                  QSkeleton(width: 150, height: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 按压态包装：按下缩放 0.98 + 轻微降透明度，松手回弹。
/// 让所有可点区域（卡片、列表行、按钮）拥有一致的触感反馈。
class QPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final Duration duration;
  final HitTestBehavior behavior;

  const QPressable({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.98,
    this.duration = kDurFast,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<QPressable> createState() => _QPressableState();
}

class _QPressableState extends State<QPressable> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: widget.onTap == null ? null : (_) => _set(false),
      onTapCancel: widget.onTap == null ? null : () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _down ? 0.9 : 1.0,
          duration: widget.duration,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 点赞按钮：心跳弹跳 + 轻触感。onChanged 回传期望的新状态，由调用方落库。
class QLikeButton extends StatefulWidget {
  final bool liked;
  final int count;
  final ValueChanged<bool>? onChanged;
  final double iconSize;
  final Color inactiveColor;

  const QLikeButton({
    super.key,
    required this.liked,
    required this.count,
    this.onChanged,
    this.iconSize = 18,
    this.inactiveColor = kSub,
  });

  @override
  State<QLikeButton> createState() => _QLikeButtonState();
}

class _QLikeButtonState extends State<QLikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 1, end: 1.35)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.35, end: 1)
          .chain(CurveTween(curve: Curves.elasticOut)),
      weight: 60,
    ),
  ]).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _tap() {
    final cb = widget.onChanged;
    if (cb == null) return;
    HapticFeedback.lightImpact();
    _c.forward(from: 0);
    cb(!widget.liked);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: ScaleTransition(
        scale: _scale,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.liked ? Icons.favorite : Icons.favorite_border,
              size: widget.iconSize,
              color: widget.liked ? kBrand2 : widget.inactiveColor,
            ),
            const SizedBox(width: kSpace1),
            Text(
              '${widget.count}',
              style: TextStyle(fontSize: kFontXs, color: widget.inactiveColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// 纯图标弹跳按钮：点击心跳放大回弹 + 轻触感，用于点赞/收藏等即时反馈。
class QIconBounce extends StatefulWidget {
  final IconData icon;
  final Color color;
  final double iconSize;
  final double width;
  final double height;
  final VoidCallback? onTap;

  const QIconBounce({
    super.key,
    required this.icon,
    required this.onTap,
    this.color = kSub,
    this.iconSize = 21,
    this.width = 38,
    this.height = 40,
  });

  @override
  State<QIconBounce> createState() => _QIconBounceState();
}

class _QIconBounceState extends State<QIconBounce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 1, end: 1.3)
          .chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.3, end: 1)
          .chain(CurveTween(curve: Curves.elasticOut)),
      weight: 60,
    ),
  ]).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              _c.forward(from: 0);
              widget.onTap!();
            },
      child: ScaleTransition(
        scale: _scale,
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Icon(widget.icon, size: widget.iconSize, color: widget.color),
        ),
      ),
    );
  }
}
