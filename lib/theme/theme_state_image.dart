part of '../theme.dart';

/// 页面状态机：加载 / 空 / 错误 / 无权限四态统一入口。
/// 加载态默认给列表骨架，可用 skeleton 覆盖；错误态带重试。
enum QViewStatus { loading, empty, error, noAuth }

class QStateView extends StatelessWidget {
  final QViewStatus status;
  final Widget? skeleton;
  final IconData? icon;
  final String? title;
  final String? desc;
  final String? actionText;
  final VoidCallback? onAction;

  const QStateView({
    super.key,
    required this.status,
    this.skeleton,
    this.icon,
    this.title,
    this.desc,
    this.actionText,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    if (status == QViewStatus.loading) {
      return skeleton ?? const QSkeletonList();
    }
    late final IconData ic;
    late final String ttl;
    late final String dsc;
    switch (status) {
      case QViewStatus.error:
        ic = Icons.wifi_off_rounded;
        ttl = '加载失败';
        dsc = '网络似乎不太给力，稍后再试试';
        break;
      case QViewStatus.noAuth:
        ic = Icons.lock_outline_rounded;
        ttl = '登录后即可查看';
        dsc = '登录后，这里的内容会为你呈现';
        break;
      default:
        ic = Icons.inbox_outlined;
        ttl = '暂时还没有内容';
        dsc = '去逛逛，发现更多有意思的人和事';
        break;
    }
    return Center(
      child: SingleChildScrollView(
        child: QEmpty(
          icon: icon ?? ic,
          title: title ?? ttl,
          desc: desc ?? dsc,
          actionText: actionText ??
              (status == QViewStatus.error ? '重新加载' : null),
          onAction: onAction,
          vertical: 40,
        ),
      ),
    );
  }
}

/// 图片：加载骨架占位 → 淡入 → 失败回退（渐变 / 自定义）。
///
/// 网络图走 Image.network；`lifenote://media/` 本机图走 JS 桥读字节 +
/// Image.memory——Flutter Web(CanvasKit) 的 JS 层 fetch 无法加载自定义 scheme，
/// 必须绕开（CORS 头也救不了）。所有调用点无需区分两种来源。
class QAsyncImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final Widget? fallback;
  /// 图片未加载时的占位高度。正文图没有固定 height 时必须给非零值，
  /// 否则图片解码完成后会把下方内容整块下推（CLS）。
  final double? skeletonHeight;
  final int? cacheWidth;
  final int? cacheHeight;

  const QAsyncImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = BorderRadius.zero,
    this.fallback,
    this.skeletonHeight,
    this.cacheWidth,
    this.cacheHeight,
  });

  @override
  State<QAsyncImage> createState() => _QAsyncImageState();
}

class _QAsyncImageState extends State<QAsyncImage> {
  Uint8List? _localBytes;
  bool _localFailed = false;

  bool get _isLocal => isLocalMediaUrl(widget.url);

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  @override
  void didUpdateWidget(covariant QAsyncImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _localBytes = null;
      _localFailed = false;
      _loadLocal();
    }
  }

  Future<void> _loadLocal() async {
    if (!_isLocal) return;
    final bytes = await localMediaBytes(widget.url);
    if (!mounted) return;
    setState(() {
      _localBytes = bytes;
      _localFailed = bytes == null;
    });
  }

  Widget _error(BuildContext context, Object? error, StackTrace? stack) {
    return widget.fallback ??
        Container(
          width: widget.width,
          height: widget.height,
          decoration: const BoxDecoration(gradient: kBrandGradient),
        );
  }

  @override
  Widget build(BuildContext context) {
    // 本地图：桥字节未就绪时占位，失败回退，成功走 Image.memory。
    if (_isLocal) {
      if (_localFailed) {
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: _error(context, null, null),
        );
      }
      final bytes = _localBytes;
      if (bytes == null) {
        return ClipRRect(
          borderRadius: widget.borderRadius,
          child: QSkeleton(
            width: widget.width ?? double.infinity,
            height: widget.height ?? widget.skeletonHeight ?? 0,
            radius: 0,
          ),
        );
      }
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: Image.memory(
          bytes,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: _error,
        ),
      );
    }

    // 网络图：原逻辑不变。
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Image.network(
        widget.url,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: widget.cacheWidth,
        cacheHeight: widget.cacheHeight,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronous) {
          if (wasSynchronous) return child;
          return AnimatedSwitcher(
            duration: kDurNormal,
            switchInCurve: Curves.easeOut,
            child: frame == null
                ? QSkeleton(
                    key: const ValueKey('q_skeleton'),
                    width: widget.width ?? double.infinity,
                    height: widget.height ?? widget.skeletonHeight ?? 0,
                    radius: 0,
                  )
                : SizedBox(
                    key: const ValueKey('q_image'),
                    width: widget.width,
                    height: widget.height,
                    child: child,
                  ),
          );
        },
        errorBuilder: _error,
      ),
    );
  }
}
