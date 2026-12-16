import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../bridge/bridge.dart';
import '../models.dart';
import '../theme.dart';

class Chat extends StatefulWidget {
  final String convId;
  const Chat(this.convId, {super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  List<Message> msgs = [];
  final ctl = TextEditingController();

  void _load() {
    try {
      bridge.markRead(widget.convId);
      msgs = (jsonDecode(bridge.messages(widget.convId)) as List)
          .map((e) => Message.fromJson(e))
          .toList();
    } catch (_) {
      msgs = [];
    }
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    ctl.addListener(_onTextChanged);
    _load();
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ctl.removeListener(_onTextChanged);
    ctl.dispose();
    super.dispose();
  }

  void _send() {
    final t = ctl.text.trim();
    if (t.isEmpty) return;
    HapticFeedback.lightImpact();
    bridge.sendMessage(widget.convId, t);
    ctl.clear();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = ctl.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '私信', showBack: true),
      body: Column(
        children: [
          Expanded(
            child: msgs.isEmpty
                ? const QStateView(
                    status: QViewStatus.empty,
                    icon: Icons.chat_bubble_outline_rounded,
                    title: '还没有消息',
                    desc: '打个招呼，开始你们的对话吧',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(kSpace4),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) => _bubble(msgs[i], i),
                  ),
          ),
          Container(
            padding:
                const EdgeInsets.fromLTRB(kSpace3, kSpace2, kSpace3, kSpace2),
            decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: kLine))),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: kSpace4),
                      decoration: BoxDecoration(
                        color: kField,
                        borderRadius: BorderRadius.circular(kRadiusLg),
                      ),
                      child: Center(
                        child: TextField(
                          controller: ctl,
                          style: const TextStyle(fontSize: kFontSm),
                          decoration: const InputDecoration(
                              hintText: '说点什么…',
                              hintStyle:
                                  TextStyle(fontSize: kFontSm, color: kSub),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: kSpace2),
                  QPressable(
                    pressedScale: 0.88,
                    onTap: hasText ? _send : null,
                    child: AnimatedContainer(
                      duration: kDurFast,
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: hasText ? kBrandGradient : null,
                        color: hasText ? null : kField,
                        shape: BoxShape.circle,
                        boxShadow: hasText
                            ? [
                                BoxShadow(
                                    color: kBrand.withValues(alpha: 0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3))
                              ]
                            : null,
                      ),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 20,
                        color: hasText ? Colors.white : kSub,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 气泡：新消息淡入上移；旧消息 key 不变，不会重复播放动画。
  Widget _bubble(Message m, int i) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('chat_${i}_${m.text.hashCode}'),
      tween: Tween(begin: 0, end: 1),
      duration: kDurNormal,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - t)),
          child: child,
        ),
      ),
      child: Align(
        alignment: m.isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: kSpace1),
          constraints: const BoxConstraints(maxWidth: 280),
          padding: const EdgeInsets.symmetric(
              horizontal: kSpace4, vertical: kSpace3),
          decoration: BoxDecoration(
            gradient: m.isMe ? kBrandGradient : null,
            color: m.isMe ? null : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(kRadiusMd),
              topRight: const Radius.circular(kRadiusMd),
              bottomLeft: Radius.circular(m.isMe ? kRadiusMd : kRadiusXs / 2),
              bottomRight: Radius.circular(m.isMe ? kRadiusXs / 2 : kRadiusMd),
            ),
            boxShadow: kCardShadow,
          ),
          child: Text(
            m.text,
            style: TextStyle(
                fontSize: kFontBody,
                height: 1.45,
                color: m.isMe ? Colors.white : kText),
          ),
        ),
      ),
    );
  }
}
