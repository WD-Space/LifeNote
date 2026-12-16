import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/iframe_box.dart';

/// 应用内打开一个 Agent 开发的网站（类小程序 / H5 壳）。
class AppView extends StatelessWidget {
  final Note note;
  const AppView(this.note, {super.key});

  bool get _offline => note.url == null || note.url!.isEmpty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 52,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: kText, size: 22),
          onPressed: () => appState.pop(),
        ),
        titleSpacing: 0,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: kBrandSoft,
                borderRadius: BorderRadius.circular(kRadiusXs),
              ),
              alignment: Alignment.center,
              child: Text(note.emoji, style: const TextStyle(fontSize: kFontMd)),
            ),
            const SizedBox(width: kSpace2),
            Flexible(
              child: Text(note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: kFontMd,
                      fontWeight: FontWeight.bold,
                      color: kText)),
            ),
          ],
        ),
        actions: [
          if (!_offline)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_horiz_rounded, color: kText),
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shadowColor: const Color(0x33000000),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusMd)),
              constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  enabled: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('页面地址',
                          style: TextStyle(fontSize: kFontXs, color: kSub)),
                      const SizedBox(height: 4),
                      Text(
                        note.url!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: kFontSm,
                            color: kText,
                            height: 1.35),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: 'copy',
                  child: Row(
                    children: [
                      Icon(Icons.copy_all_outlined,
                          size: 18, color: kText),
                      SizedBox(width: kSpace2),
                      Text('复制页面地址',
                          style:
                              TextStyle(fontSize: kFontMd, color: kText)),
                    ],
                  ),
                ),
              ],
              onSelected: (value) async {
                if (value != 'copy' || note.url == null) return;
                await Clipboard.setData(ClipboardData(text: note.url!));
                if (context.mounted) appState.showToast('页面地址已复制');
              },
            ),
          const SizedBox(width: kSpace1),
        ],
      ),
      body: _offline
          ? ListView(
              padding: const EdgeInsets.all(kSpace4),
              children: [
                const QEmpty(
                  icon: Icons.cloud_off_rounded,
                  title: '该应用尚未上线',
                  desc: '作者还在加紧开发中，上线后就能直接打开',
                  vertical: 40,
                ),
                if (note.content.trim().isNotEmpty)
                  QCard(
                    padding: const EdgeInsets.all(kSpace4),
                    child: Text(note.content,
                        style: const TextStyle(
                            fontSize: kFontSm, color: kSub, height: 1.65)),
                  ),
              ],
            )
          // 显式撑满剩余高度，避免 HtmlElementView 在嵌套 Scaffold 里拿不到紧约束
          // 导致内嵌站点只渲染一部分（用户看到「展示不全」）。
          : SizedBox.expand(child: IframeBox(url: note.url!)),
    );
  }
}
