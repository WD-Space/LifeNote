import 'package:flutter/material.dart';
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
            IconButton(
              icon: const Icon(Icons.more_horiz_rounded, color: kText),
              onPressed: () =>
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text('地址：${note.url}',
                          style: const TextStyle(color: Colors.white)))),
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
          : IframeBox(url: note.url!),
    );
  }
}
