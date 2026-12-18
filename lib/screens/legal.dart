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
      '生活笔记是一个本地优先的私人内容空间，用于整理照片、视频、链接和文字，并可通过家庭网络在自有设备间共享。本应用不提供公开社区、账号关注或云端发布。'),
  ('二、数据归属',
      '内容默认保存在你当前设备的本机空间；家庭空间内容保存在你自行部署的 Mac 主机（NAS 主机形态后续支持）。应用不会自动把你的内容上传到任何外部服务器。'),
  ('三、内容规范',
      '请仅保存你有权使用的照片、视频和文字。你需对自己的内容负责，并自行管理家庭共享的访问设备与令牌。'),
  ('四、知识产权',
      '你保存内容的著作权归你所有。应用内的标识、设计与代码归各自权利人所有。'),
  ('五、免责与变更',
      '家庭空间依赖你自己的设备与网络环境，主机关机或断网时未缓存内容可能暂时不可用。'),
];

const List<(String, String)> _privacySections = [
  ('一、我们收集的信息',
      '本机空间不需要账号，不收集邮箱、手机号或社交身份。家庭空间仅在你的设备之间传输内容；访问令牌只保存在会话内存。'),
  ('二、信息的使用',
      '应用仅在本地处理你的笔记、媒体和标签。可选的 AI 能力由你自行配置，密钥只保存在本机。'),
  ('三、存储与安全',
      '本机内容保存在应用私有目录；家庭内容由你部署的主机保存。请自行做好设备、磁盘与备份的安全防护。'),
  ('四、共享与披露',
      '应用不会向第三方出售或披露你的个人信息。家庭共享需要你主动开启，并由配对令牌控制访问。'),
  ('五、你的权利',
      '你可以随时导出、删除本机内容，或通过备份迁移到另一台设备。删除内容记录默认不删除磁盘上的媒体原件。'),
];
