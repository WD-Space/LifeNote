import 'dart:convert';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_repo.dart';
import '../models.dart';
import '../theme.dart';

/// 消息页：云端登录后显示真实互动流（谁赞了/评论了我的作品），
/// 未登录或演示模式回退到演示会话数据。
class MessageScreen extends StatefulWidget {
  const MessageScreen({super.key});
  @override
  State<MessageScreen> createState() => _MessageScreenState();
}

class _MessageScreenState extends State<MessageScreen> {
  bool _cloud = false;
  List<Map<String, dynamic>> _items = [];
  List<Conversation> _convs = [];
  bool _loading = false;

  /// 演示态/游客态不算真正登录：不展示任何假会话，也不亮未读角标。
  bool get _needLogin =>
      !appState.loggedIn || appState.guest || appState.demoMode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_needLogin) {
      _cloud = false;
      _items = [];
      _convs = [];
      if (appState.unread != 0) {
        appState.unread = 0;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          appState.notifyChanged();
        });
      }
      if (mounted) setState(() {});
      return;
    }
    if (CloudRepo.available) {
      setState(() => _loading = true);
      _items = await CloudRepo.interactions();
      _cloud = true;
      // 云端互动流没有未读概念，清掉演示假角标
      appState.unread = 0;
      appState.notifyChanged();
      _loading = false;
    } else {
      try {
        _convs = (jsonDecode(bridge.conversations()) as List)
            .map((e) => Conversation.fromJson(e))
            .toList();
      } catch (_) {
        _convs = [];
      }
      _cloud = false;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 52,
        title: Text(
          _cloud ? '互动消息' : '消息',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: kText,
            fontSize: 17,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.notifications_none_rounded,
              color: kText,
              size: 22,
            ),
            onPressed: () => appState.push('notify'),
          ),
          const SizedBox(width: kSpace1),
        ],
      ),
      body: _needLogin
          ? QStateView(
              status: QViewStatus.noAuth,
              icon: Icons.chat_bubble_outline_rounded,
              title: '登录后查看消息',
              desc: '登录生活笔记后，私信和互动会显示在这里',
              actionText: '去登录',
              onAction: () => appState.push('login'),
            )
          : _loading
          ? QStateView(
              status: QViewStatus.loading,
              skeleton: const QSkeletonList(),
            )
          : _cloud
          ? _cloudBody()
          : _demoBody(),
    );
  }

  // —— 云端互动流 ——
  Widget _cloudBody() {
    if (_items.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.favorite_border_rounded,
        title: '还没有互动',
        desc: '别人赞或评论你的内容时，会出现在这里',
        actionText: null,
      );
    }
    return RefreshIndicator(
      color: kBrand,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: kSpace2),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: kSpace2),
        itemBuilder: (_, i) {
          final it = _items[i];
          final isLike = it['type'] == 'like';
          return QPressable(
            onTap: () => appState.push('noteDetail', it['noteId']),
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(kSpace4, kSpace3, kSpace4, kSpace3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isLike
                          ? const Color(0xFFFFECE6)
                          : const Color(0xFFE9F2FF),
                      borderRadius: BorderRadius.circular(kRadiusMd),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      isLike
                          ? Icons.favorite_rounded
                          : Icons.chat_bubble_rounded,
                      size: 20,
                      color: isLike ? kBrand2 : const Color(0xFF3B82F6),
                    ),
                  ),
                  const SizedBox(width: kSpace3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            style: const TextStyle(
                              fontSize: kFontBody,
                              color: kText,
                              height: 1.45,
                            ),
                            children: [
                              TextSpan(
                                text: '${it['name']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: ' ${it['text']}',
                                style: const TextStyle(
                                  color: Color(0xFF5C5C5C),
                                  fontSize: kFontSm,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: kSpace1),
                        Text(
                          it['time'] as String,
                          style: const TextStyle(color: kSub, fontSize: kFontXs),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: kSpace2),
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Icon(Icons.chevron_right, size: 18, color: kSub),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // —— 演示会话（仅演示模式 / 未登录） ——
  Widget _demoBody() {
    if (_convs.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.chat_bubble_outline_rounded,
        title: '暂无消息',
        desc: '和朋友的聊天会出现在这里',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: kSpace2),
      itemCount: _convs.length,
      separatorBuilder: (_, _) => const SizedBox(height: kSpace2),
      itemBuilder: (_, i) {
        final c = _convs[i];
        return QPressable(
          onTap: () => appState.push('chat', c.id),
          child: Container(
            color: Colors.white,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: kSpace4,
                vertical: kSpace1,
              ),
              leading: Avatar(c.name[0], c.grad, size: 46),
              title: Text(
                c.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: kFontBody,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: kSpace1),
                child: Text(
                  c.last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: kFontXs, color: kSub),
                ),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    c.time,
                    style: const TextStyle(color: kSub, fontSize: kFontXs),
                  ),
                  // 未读数出现/消失带弹性缩放，避免生硬跳变
                  AnimatedScale(
                    scale: c.unread > 0 ? 1 : 0,
                    duration: kDurNormal,
                    curve: Curves.elasticOut,
                    child: c.unread > 0
                        ? Container(
                            margin: const EdgeInsets.only(top: kSpace1),
                            padding: const EdgeInsets.symmetric(
                              horizontal: kSpace2,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: kBrand2,
                              borderRadius: BorderRadius.circular(kRadiusXs),
                            ),
                            child: Text(
                              '${c.unread}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: kFontXs,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
