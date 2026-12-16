import 'package:flutter/material.dart';
import '../theme.dart';

/// 协议查看页：登录页的《用户协议》《隐私政策》入口。
/// 传 'terms' 显示用户协议，传 'privacy' 显示隐私政策。
class LegalScreen extends StatelessWidget {
  final String kind;
  const LegalScreen(this.kind, {super.key});

  bool get _privacy => kind == 'privacy';

  @override
  Widget build(BuildContext context) {
    final title = _privacy ? '隐私政策' : '用户协议';
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, title, showBack: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(kSpace6, kSpace4, kSpace6, kSpace8),
        children: [
          Text(
            title,
            style: const TextStyle(
                fontSize: kFontXl, fontWeight: FontWeight.bold, color: kText),
          ),
          const SizedBox(height: kSpace2),
          const Text('更新日期：2026 年 11 月 30 日',
              style: TextStyle(fontSize: 12, color: kSub)),
          const SizedBox(height: kSpace5),
          for (final s in (_privacy ? _privacySections : _termsSections))
            _section(s.$1, s.$2),
          const SizedBox(height: kSpace5),
          const Text(
            '如对本协议有疑问，可通过应用内「我 · 设置 · 意见反馈」联系我们。',
            style: TextStyle(fontSize: 12.5, color: kSub, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _section(String heading, String body) => Padding(
        padding: const EdgeInsets.only(bottom: kSpace5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(heading,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.bold, color: kText)),
            const SizedBox(height: kSpace2),
            Text(body,
                style: const TextStyle(
                    fontSize: 13.5, color: kSub, height: 1.75)),
          ],
        ),
      );
}

const List<(String, String)> _termsSections = [
  ('一、服务说明',
      '生活笔记是一个兴趣社区，供用户浏览、发布笔记、关注同好与使用应用内工具。你需保证发布内容真实、合法，不侵犯他人权益。'),
  ('二、账号与登录',
      '我们使用邮箱验证码、微信或 WorkBuddy 账号完成登录，不保存你的明文密码。你应妥善保管账号，因个人原因导致的账号风险由你自行承担。'),
  ('三、内容规范',
      '禁止发布违法、色情、暴力、欺诈、侵权或干扰他人使用的内容。违规内容可能被下架，账号可能被限制使用。'),
  ('四、知识产权',
      '你发布内容的著作权归你所有；你授权生活笔记在社区范围内展示、传播这些内容。应用内的标识、设计与代码归我们所有。'),
  ('五、免责与变更',
      '服务可能因维护、网络或不可抗力中断。我们可因业务调整修改本协议，更新后继续使用即视为接受。'),
];

const List<(String, String)> _privacySections = [
  ('一、我们收集的信息',
      '为实现登录与社区功能，我们会处理你提供的邮箱、昵称、头像、发布的笔记与图片，以及必要的登录标识。'),
  ('二、信息的使用',
      '收集的信息仅用于账号登录、内容展示、兴趣推荐与安全风控，不会用于本协议未说明的其他目的。'),
  ('三、存储与安全',
      '数据存储在云端服务中，并通过权限与访问校验保护。我们会采取合理措施防止数据泄露、篡改或丢失。'),
  ('四、共享与披露',
      '除法律法规要求或取得你的同意外，我们不会向第三方出售或披露你的个人信息。'),
  ('五、你的权利',
      '你可以随时在应用内修改个人资料；如需查询、更正或删除个人信息，可通过意见反馈渠道提出请求。'),
];
