import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_health.dart';
import '../cloud_repo.dart';
import '../models.dart';
import '../theme.dart';
import '../users.dart';

/// 发现页 = Agent 应用集市：集市 banner、分类筛选、精选应用、应用列表。
/// 有别于搜索页，这里只展示「可打开的 Agent 应用」。
class Discover extends StatefulWidget {
  const Discover({super.key});
  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  List<Note> _apps = [];
  String _cat = '全部';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (CloudRepo.readable) {
      final apps = await CloudRepo.feed(kind: 'app');
      // 云端不可达时读回来是空的 → 落到本地数据，页面不至于空白
      if (apps.isNotEmpty || !CloudHealth.unreachable) {
        _apps = apps;
        if (mounted) setState(() {});
        return;
      }
    }
    try {
      _apps = (jsonDecode(bridge.apps()) as List)
          .map((e) => Note.fromJson(e))
          .toList();
    } catch (_) {
      _apps = [];
    }
    if (mounted) setState(() {});
  }

  List<String> get _categories {
    final set = <String>{};
    for (final a in _apps) {
      final t = a.tags.where((t) => t != '应用' && t != 'Agent').toList();
      set.addAll(t.isEmpty ? ['其他'] : t);
    }
    return ['全部', ...set];
  }

  List<Note> get _filtered {
    if (_cat == '全部') return _apps;
    return _apps
        .where((a) => a.tags.contains(_cat) || (_cat == '其他' && a.tags.length <= 1))
        .toList();
  }

  void _open(Note n) {
    if (n.url == null || n.url!.isEmpty) {
      appState.showToast('该应用尚未上线，敬请期待');
      return;
    }
    appState.push('appView', n);
  }

  @override
  Widget build(BuildContext context) {
    final featured = _apps.where((a) => a.url != null && a.url!.isNotEmpty).toList();
    final list = _filtered;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 52,
        title: const Text('发现应用',
            style: TextStyle(
                fontWeight: FontWeight.bold, color: kText, fontSize: kFontLg)),
        actions: [
          IconButton(
              icon: const Icon(Icons.search_rounded, color: kText, size: 24),
              onPressed: () => appState.push('search')),
          const SizedBox(width: kSpace1),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: kSpace5),
        children: [
          // —— 集市 banner ——
          Container(
            margin: const EdgeInsets.all(kSpace3),
            padding: const EdgeInsets.all(kSpace5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [kBrand, kBrand2]),
              borderRadius: BorderRadius.circular(kRadiusMd),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x33FF6B35),
                    blurRadius: 14,
                    offset: Offset(0, 6))
              ],
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Agent 应用集市',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: kFontXl,
                              fontWeight: FontWeight.bold)),
                      SizedBox(height: 6),
                      Text('AI 开发的小应用，点开即用',
                          style: TextStyle(color: Colors.white70, fontSize: kFontSm)),
                    ],
                  ),
                ),
                QPressable(
                  onTap: () => appState.push('publish'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: kSpace3, vertical: kSpace2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(kRadiusLg),
                    ),
                    child: const Text('+ 发布应用',
                        style: TextStyle(
                            color: kBrand,
                            fontSize: kFontXs,
                            fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
          // —— 分类 chips ——
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: kSpace3),
              children: _categories
                  .map((c) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: QPressable(
                          onTap: () {
                            if (_cat == c) return;
                            HapticFeedback.selectionClick();
                            setState(() => _cat = c);
                          },
                          child: AnimatedContainer(
                            duration: kDurFast,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 15, vertical: 8),
                            decoration: BoxDecoration(
                              gradient: _cat == c ? kBrandGradient : null,
                              color: _cat == c ? null : Colors.white,
                              borderRadius: BorderRadius.circular(kRadiusLg),
                              border: Border.all(
                                  color:
                                      _cat == c ? Colors.transparent : kLine),
                            ),
                            child: Text(c,
                                style: TextStyle(
                                    fontSize: kFontSm,
                                    color:
                                        _cat == c ? Colors.white : kText,
                                    fontWeight: _cat == c
                                        ? FontWeight.bold
                                        : FontWeight.w500)),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: kSpace4),
          // —— 精选（已上线）横滑 ——
          if (featured.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Text('🔥 精选 · 点开即用',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: kFontLg, color: kText)),
            ),
            SizedBox(
              height: 150,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: kSpace3),
                children: featured.map(_featuredCard).toList(),
              ),
            ),
            const SizedBox(height: kSpace4),
          ],
          // —— 全部应用列表 ——
          Padding(
            padding: const EdgeInsets.fromLTRB(kSpace4, 0, kSpace4, kSpace2),
            child: Text(_cat == '全部' ? '全部应用' : '「$_cat」应用',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: kFontLg, color: kText)),
          ),
          if (list.isEmpty)
            const SizedBox(
              height: 200,
              child: QEmpty(
                icon: Icons.grid_view_outlined,
                title: '这个分类还没有应用',
                desc: '换个分类看看，或点右上角发布一个',
                vertical: 24,
              ),
            )
          else
            ...list.map(_appRow),
        ],
      ),
    );
  }

  /// 精选横滑大卡
  Widget _featuredCard(Note a) {
    final offline = a.url == null || a.url!.isEmpty;
    return QPressable(
      onTap: () => _open(a),
      child: Container(
        width: 210,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.all(kSpace4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kRadiusMd),
          border: Border.all(color: kLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [kBrand, kBrand2]),
                    borderRadius: BorderRadius.circular(kRadiusXs),
                  ),
                  alignment: Alignment.center,
                  child: Text(a.emoji,
                      style: const TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: kSpace3),
                Expanded(
                  child: Text(a.title.split('｜').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: kFontBody)),
                ),
              ],
            ),
            const SizedBox(height: kSpace2),
            Expanded(
              child: Text(a.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kSub, fontSize: kFontXs, height: 1.4)),
            ),
            Row(
              children: [
                Avatar(authorAvatarOf(a), authorGradOf(a), size: 16),
                const SizedBox(width: kSpace1),
                Expanded(
                    child: Text(authorNameOf(a),
                        style: const TextStyle(fontSize: kFontXs, color: kSub))),
                Text(offline ? '待上线' : '立即打开 →',
                    style: TextStyle(
                        fontSize: kFontXs,
                        fontWeight: FontWeight.bold,
                        color: offline ? kSub : kBrand)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 应用列表行
  Widget _appRow(Note a) {
    final offline = a.url == null || a.url!.isEmpty;
    return QPressable(
      onTap: () => _open(a),
      child: Container(
        margin: const EdgeInsets.fromLTRB(kSpace3, 0, kSpace3, kSpace3),
        padding: const EdgeInsets.all(kSpace4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kRadius),
          boxShadow: kCardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: kBrandSoft,
                borderRadius: BorderRadius.circular(kRadiusXs),
              ),
              alignment: Alignment.center,
              child: Text(a.emoji, style: const TextStyle(fontSize: 28)),
            ),
            const SizedBox(width: kSpace3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(a.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: kFontMd)),
                      ),
                      const SizedBox(width: kSpace2),
                      if (offline)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: kBg,
                            borderRadius: BorderRadius.circular(kRadiusXs),
                          ),
                          child: const Text('待上线',
                              style:
                                  TextStyle(fontSize: kFontBadge, color: kSub)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(a.content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: kSub, fontSize: kFontXs, height: 1.4)),
                  const SizedBox(height: kSpace2),
                  Row(
                    children: [
                      Avatar(authorAvatarOf(a), authorGradOf(a), size: 16),
                      const SizedBox(width: kSpace1),
                      Text(authorNameOf(a),
                          style: const TextStyle(fontSize: kFontXs, color: kSub)),
                      const SizedBox(width: kSpace3),
                      const Icon(Icons.favorite_border,
                          size: 12, color: kSub),
                      const SizedBox(width: kSpace1),
                      Text('${a.likes}',
                          style: const TextStyle(fontSize: kFontXs, color: kSub)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: kSpace2),
            // 整行已可点，这里只做状态标识，不再嵌套第二层手势
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: kSpace4, vertical: kSpace2),
              decoration: BoxDecoration(
                gradient: offline
                    ? null
                    : const LinearGradient(colors: [kBrand, kBrand2]),
                color: offline ? kBg : null,
                borderRadius: BorderRadius.circular(kRadiusLg),
              ),
              child: Text(offline ? '提醒我' : '打开',
                  style: TextStyle(
                      fontSize: kFontXs,
                      fontWeight: FontWeight.bold,
                      color: offline ? kSub : Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
