import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import '../users.dart';
import 'emoji_icon.dart';

/// 瀑布流笔记卡片，支持三种形态（对齐小红书式错落感）：
/// - 图文：真实封面图（云端）/ 大 emoji 渐变头图，头图高度按 id 稳定错落
/// - 视频：深色头图 + 居中播放角标
/// - 应用：浅色头图 + 圆角应用图标 + 域名胶囊 + 「应用」角标
class NoteCard extends StatelessWidget {
  final Note note;
  final VoidCallback? onOpen;
  final VoidCallback? onLike;
  final VoidCallback? onLongPress;
  /// 左上角自定义角标（如「仅本机」「待发布」），null 不显示。
  final String? badgeText;
  const NoteCard(this.note,
      {this.onOpen, this.onLike, this.onLongPress, this.badgeText, super.key});

  static const double _appHeader = 108;

  /// 卡片外边距（上下左右一致，与瀑布流估高保持一致）。
  static const double cardGap = kSpace1;

  /// 头图高度上下限：低于 120 会被压扁（主体看不清），高于 340 会破坏瀑布流节奏。
  static const double _minHeader = 120;
  static const double _maxHeader = 340;

  /// 头图高度：**按封面原图比例计算**，图片完整显示不裁切。
  ///
  /// 参照小红书信息流的做法——卡片高度跟着图片比例走，而不是把图片塞进固定扁框：
  /// 固定扁框会把竖版截图横着裁掉一大半，看着「拉扯」；按比例排则每张图都完整，
  /// 瀑布流的错落自然来自不同占位与文字高度。
  /// 没有尺寸信息时（老数据 / 渐变 emoji 头图）回退三档固定高度。
  double _headerFor(double cardW) {
    final cw = note.coverWidth;
    final ch = note.coverHeight;
    if (cw > 0 && ch > 0) {
      return (cardW * ch / cw).clamp(_minHeader, _maxHeader);
    }
    if (note.isApp) return _appHeader;
    final c = note.id.isEmpty ? 0 : note.id.codeUnitAt(note.id.length - 1);
    return [100.0, 130.0, 158.0][c % 3];
  }

  /// 供瀑布流估高排版使用（头图 + 标题 + 可选审核态 + 作者行 + 内边距 + 外边距）。
  /// [cardW] 为卡片实际可用宽度；缺省按 375 屏双列（≈171）估算。
  static double estimateHeight(Note n, [double? cardW]) {
    final w = cardW ?? 171.5;
    final cw = n.coverWidth;
    final ch = n.coverHeight;
    final double header;
    if (cw > 0 && ch > 0) {
      header = (w * ch / cw).clamp(_minHeader, _maxHeader);
    } else if (n.isApp) {
      header = _appHeader;
    } else {
      final c = n.id.isEmpty ? 0 : n.id.codeUnitAt(n.id.length - 1);
      header = [100.0, 130.0, 158.0][c % 3];
    }

    // 标题实际可能一行或两行，审核态还会多一行；旧版固定 82 会让两列越排越歪。
    final titlePainter = TextPainter(
      text: TextSpan(
        text: n.title,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: kFontCardTitle,
          height: 1.34,
          letterSpacing: -0.2,
        ),
      ),
      maxLines: 2,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: (w - kSpace3 * 2).clamp(40.0, double.infinity));
    final lineCount = titlePainter.computeLineMetrics().length.clamp(1, 2);
    titlePainter.dispose();
    final titleH = lineCount * kFontCardTitle * 1.34;
    final statusH = (n.isPending || n.isRejected) ? kSpace1 + 16.0 : 0.0;
    final contentH = kSpace2 + titleH + statusH + kSpace2 + 20.0 + kSpace3;
    return header + contentH + cardGap * 2;
  }

  @override
  Widget build(BuildContext context) {
    // 用实际可用宽度算头图高度：图片比例决定高度，卡片宽度不同高度也不同
    return LayoutBuilder(builder: (context, constraints) {
      final headerH = _headerFor(constraints.maxWidth - cardGap * 2);
      return GestureDetector(
        onLongPress: onLongPress,
        child: QPressable(
        onTap: onOpen,
          child: Container(
            margin: const EdgeInsets.all(cardGap),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(kRadiusMd),
              boxShadow: kCardShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(headerH),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    kSpace3, kSpace2, kSpace3, kSpace3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: kFontCardTitle,
                        height: 1.34,
                        color: kText,
                        letterSpacing: -0.2,
                      ),
                    ),
                    // 审核状态角标（仅待审/被拒时出现，作者与管理员可见）
                    if (note.isPending || note.isRejected) ...[
                      const SizedBox(height: kSpace1),
                      Row(
                        children: [
                          Icon(
                            note.isPending
                                ? Icons.hourglass_top_rounded
                                : Icons.error_outline,
                            size: 12,
                            color: note.isPending
                                ? const Color(0xFFF59E0B)
                                : kBrand2,
                          ),
                          const SizedBox(width: kSpace1),
                          Expanded(
                            child: Text(
                              note.isPending
                                  ? '审核中，通过后对外展示'
                                  : '未通过${note.reviewNote == null ? '' : '：${note.reviewNote}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: kFontXs,
                                color: note.isPending ? kWarn : kBrand2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: kSpace2),
                    Row(
                      children: [
                        Avatar(
                          authorAvatarOf(note),
                          authorGradOf(note),
                          size: 20,
                        ),
                        const SizedBox(width: kSpace2),
                        Expanded(
                          child: Text(
                            authorNameOf(note),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: kFontXs, color: kSub),
                          ),
                        ),
                        if (note.hasAudio) ...[
                          const SizedBox(width: kSpace1),
                          Tooltip(
                            message: '含背景音乐',
                            child: Icon(
                              Icons.music_note_rounded,
                              size: 14,
                              color: kBrand,
                            ),
                          ),
                        ],
                        // 无点赞回调的页面（搜索结果/话题）显示静态计数，
                        // 避免出现「看着能点却没反应」的假交互。
                        onLike == null
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    note.liked
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                    size: 15,
                                    color: note.liked ? kBrand2 : kSub,
                                  ),
                                  const SizedBox(width: kSpace1),
                                  Text('${note.likes}',
                                      style: const TextStyle(
                                          fontSize: kFontXs, color: kSub)),
                                ],
                              )
                            : QLikeButton(
                                liked: note.liked,
                                count: note.likes,
                                onChanged: (_) => onLike?.call(),
                                iconSize: 15,
                              ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  });
  }

  Widget _header(double headerH) {
    final base = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          gradColor(note.grad),
          gradColor(note.grad).withValues(alpha: 0.62),
        ],
      ),
    );

    // 云端真实封面图（含应用介绍图；失败回退到渐变头图）
    if (note.coverUrl != null && note.coverUrl!.isNotEmpty) {
    return SizedBox(
      width: double.infinity,
      height: headerH,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: QAsyncImage(
              note.coverUrl!,
              width: double.infinity,
              height: headerH,
              fallback: _gradientHeader(base, headerH),
            ),
          ),
          if (badgeText != null)
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(kRadiusXs),
                ),
                child: Text(badgeText!,
                    style: const TextStyle(
                        color: Colors.white, fontSize: kFontBadge)),
              ),
            ),
            // 视频内容：封面上叠一个播放角标
            if (note.isVideo)
              Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            // 应用角标放右上角：封面品牌 logo/标题习惯在左上角
            // （ShortVideoFetch 封面的 VidFetch 就被旧角标压成「atch」），
            // 右上角通常是留白区，冲突概率最低。
            if (note.isApp)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: kSpace2,
                    vertical: kSpace1 / 2,
                  ),
                  decoration: BoxDecoration(
                    gradient: kBrandGradient,
                    borderRadius: BorderRadius.circular(kRadiusXs),
                    boxShadow: [
                      BoxShadow(
                        color: kBrand.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Text(
                    '应用',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: kFontBadge,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return _gradientHeader(base, headerH);
  }

  Widget _gradientHeader(BoxDecoration base, double headerH) {
    // 视频卡：深色头图 + 播放角标
    if (note.isVideo) {
      return Container(
        width: double.infinity,
        height: headerH,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFF2B2B33),
              gradColor(note.grad).withValues(alpha: 0.85),
            ],
          ),
        ),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            EmojiIcon(
              emoji: note.emoji,
              title: note.title,
              size: headerH > 120 ? 46 : 36,
            ),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 10),
                ],
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: kText,
                size: 24,
              ),
            ),
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: kSpace2,
                  vertical: kSpace1 / 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(kRadiusXs),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.videocam_rounded, color: Colors.white, size: 11),
                    SizedBox(width: kSpace1),
                    Text(
                      '视频',
                      style: TextStyle(color: Colors.white, fontSize: kFontBadge),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 应用卡：浅色渐变头图 + 圆角应用图标 + 域名胶囊
    if (note.isApp) {
      final offline = note.url == null || note.url!.isEmpty;
      return Container(
        width: double.infinity,
        height: headerH,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFFFFF6F1),
              gradColor(note.grad).withValues(alpha: 0.30),
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: kSpace2,
                  vertical: kSpace1 / 2,
                ),
                decoration: BoxDecoration(
                  gradient: kBrandGradient,
                  borderRadius: BorderRadius.circular(kRadiusXs),
                  boxShadow: [
                    BoxShadow(
                      color: kBrand.withValues(alpha: 0.25),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Text(
                  '应用',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: kFontBadge,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(kRadiusMd),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1A000000),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: EmojiIcon(
                      emoji: note.emoji,
                      title: note.title,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: kSpace2),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 116),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: offline
                          ? Colors.white.withValues(alpha: 0.7)
                          : Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(kRadiusXs),
                    ),
                    child: Text(
                      offline ? '待上线' : (note.shortHost ?? '应用'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: kFontXs,
                        color: offline ? kSub : kBrand,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 长文卡：书页质感 + 文章角标
    final isArticle = note.kind == 'article' || note.kind == 'text';
    return Container(
      width: double.infinity,
      height: headerH,
      decoration: isArticle
          ? BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFFFFF8EA),
                  gradColor(note.grad).withValues(alpha: 0.22),
                ],
              ),
            )
          : base,
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          EmojiIcon(
            emoji: note.emoji,
            title: note.title,
            size: headerH > 120 ? 60 : 46,
          ),
          if (isArticle)
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: kSpace2,
                  vertical: kSpace1 / 2,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(kRadiusXs),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.article_outlined,
                        color: Colors.white, size: 11),
                    SizedBox(width: kSpace1),
                    Text(
                      '长文',
                      style: TextStyle(color: Colors.white, fontSize: kFontBadge),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
