import 'dart:convert';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../models.dart';
import '../theme.dart';

class NotifyScreen extends StatelessWidget {
  const NotifyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final needLogin =
        !appState.loggedIn || appState.guest || appState.demoMode;
    List<NotificationItem> items = [];
    if (!needLogin) {
      try {
        items = (jsonDecode(bridge.notifications()) as List)
            .map((e) => NotificationItem.fromJson(e))
            .toList();
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '通知', showBack: true),
      body: needLogin
          ? QStateView(
              status: QViewStatus.noAuth,
              icon: Icons.notifications_none_rounded,
              title: '登录后查看通知',
              desc: '有人点赞、评论或关注你时会出现在这里',
              actionText: '去登录',
              onAction: () => appState.push('login'),
            )
          : items.isEmpty
          ? const QStateView(
              status: QViewStatus.empty,
              icon: Icons.notifications_none_rounded,
              title: '暂无通知',
              desc: '有人点赞、评论或关注你时会出现在这里',
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: kSpace2),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: kSpace2),
              itemBuilder: (_, i) {
                final n = items[i];
                final icon = n.type == 'like'
                    ? Icons.favorite_rounded
                    : n.type == 'comment'
                        ? Icons.chat_bubble_rounded
                        : Icons.person_add_alt_1_rounded;
                final tint = n.type == 'like'
                    ? kBrand2
                    : n.type == 'comment'
                        ? const Color(0xFF3B82F6)
                        : kSuccess;
                return Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: kSpace4,
                    vertical: kSpace3,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(kRadiusMd),
                        ),
                        child: Icon(icon, size: 18, color: tint),
                      ),
                      const SizedBox(width: kSpace3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              n.text,
                              style: const TextStyle(
                                fontSize: kFontBody,
                                color: kText,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: kSpace1),
                            Text(
                              n.time,
                              style: const TextStyle(
                                fontSize: kFontXs,
                                color: kSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
