import 'package:flutter/material.dart';
import '../app_state.dart';
import '../review_service.dart';
import '../services/ai_config.dart';
import '../theme.dart';
import '../local/local_bridge.dart' as lb;
import '../widgets/q_dialog.dart';

class Settings extends StatefulWidget {
  const Settings({super.key});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  bool _notify = true;

  /// 管理后台是管理员专属入口：仅当前账号在 admin_uids 时显示（个性化）。
  bool _isAdmin = false;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    try {
      final ok = await ReviewService.isCurrentUserAdmin();
      if (ok && mounted) setState(() => _isAdmin = true);
    } catch (_) {}
  }

  /// AI 由客户端自己配置：设置页直接进配置页，不再指向平台云服务面板。
  void _openAiSettings() => appState.push('aiSettings');

  void _about() {
    qAlert(
      context,
      title: '关于生活笔记',
      icon: Icons.favorite_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '生活笔记 · 找到同频的人',
            style: TextStyle(fontSize: kFontBody, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: kSpace2),
          const Text(
            '版本 1.0.0',
            style: TextStyle(fontSize: kFontXs, color: kSub),
          ),
          const SizedBox(height: kSpace3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: kField,
              borderRadius: BorderRadius.circular(kRadiusXs),
            ),
            child: const Text(
              '在这里分享生活，也发现别人做的 AI 小应用：点开即用，不用安装。',
              style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.7),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final ok = await qConfirm(
      context,
      title: '退出登录',
      message: '退出后需要重新验证才能继续发布和互动。',
      confirmText: '退出',
      cancelText: '再想想',
      danger: true,
      icon: Icons.logout_rounded,
    );
    if (ok) appState.logout();
  }

  @override
  Widget build(BuildContext context) {
    final account = appState.cloudAccount ?? '';
    final signedIn = appState.authed;
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '设置', showBack: true),
      body: ListView(
        padding: const EdgeInsets.only(top: kSpace3, bottom: kSpace8),
        children: [
          QCard(
            margin: const EdgeInsets.symmetric(horizontal: kSpace4),
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (lb.localBridgeAvailable)
                  QListTile(
                    icon: Icons.storage_outlined,
                    title: '存储与清理',
                    value: '管理本机媒体文件',
                    onTap: () => appState.push('storageCleanup'),
                  ),
                if (lb.localBridgeAvailable)
                  QListTile(
                    icon: Icons.wifi_tethering_outlined,
                    title: '家庭 Wi-Fi 共享',
                    value: '让同一网络的手机只读浏览',
                    onTap: () => appState.push('lanShare'),
                  ),
                QListTile(
                  icon: Icons.link_rounded,
                  title: '连接家庭空间',
                  value: '从手机或另一台电脑浏览',
                  onTap: () => appState.push('lanConnect'),
                ),
                QListTile(
                  icon: Icons.shield_outlined,
                  title: '账号与安全',
                  value: appState.loginProvider == null
                      ? null
                      : '${AppState.providerLabel(appState.loginProvider!)}登录',
                  onTap: () => appState.push('accountSecurity'),
                ),
                // 与上下行图标对齐的通知开关行
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    kSpace4,
                    kSpace2,
                    kSpace3,
                    kSpace2,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: kBrandSoft,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.notifications_none_rounded,
                          size: 17,
                          color: kBrand,
                        ),
                      ),
                      const SizedBox(width: kSpace3),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '消息通知',
                              style: TextStyle(
                                fontSize: kFontBody,
                                color: kText,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '有人点赞、评论或关注你时提醒',
                              style: TextStyle(fontSize: kFontXs, color: kSub),
                            ),
                          ],
                        ),
                      ),
                      Transform.scale(
                        scale: 0.86,
                        child: Switch(
                          value: _notify,
                          activeThumbColor: Colors.white,
                          activeTrackColor: kBrand,
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor: const Color(0xFFE3E3E6),
                          onChanged: (v) => setState(() => _notify = v),
                        ),
                      ),
                    ],
                  ),
                ),
                QListTile(
                  icon: Icons.auto_awesome_rounded,
                  title: 'AI 能力',
                  value: () {
                    final cfg = AiConfig.load();
                    return cfg.configured ? cfg.displayName : '未配置 · 点此设置';
                  }(),
                  divider: false,
                  onTap: _openAiSettings,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    kSpace8,
                    0,
                    kSpace4,
                    kSpace3,
                  ),
                  child: Text(
                    '用自己的模型，密钥只存本机；平台不提供也不代管 AI。',
                    style: const TextStyle(fontSize: kFontXs, color: kSub),
                  ),
                ),
                QListTile(
                  icon: Icons.info_outline_rounded,
                  title: '关于生活笔记',
                  divider: false,
                  onTap: _about,
                ),
              ],
            ),
          ),
          // 管理员个性化入口：仅 admin_uids 中的账号可见，收进设置页，
          // 保持「我」主页是干净的内容流（对齐小红书的信息架构）。
          if (_isAdmin) ...[
            const SizedBox(height: kSpace3),
            QCard(
              margin: const EdgeInsets.symmetric(horizontal: kSpace4),
              padding: EdgeInsets.zero,
              child: QListTile(
                icon: Icons.admin_panel_settings_outlined,
                title: '管理后台',
                value: '内容审核与站点配置',
                divider: false,
                onTap: () => appState.push('admin'),
              ),
            ),
          ],
          if (signedIn && account.isEmpty) ...[
            const SizedBox(height: kSpace3),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 22),
              child: Text(
                '当前为游客浏览，登录后可发布内容与互动。',
                style: TextStyle(fontSize: kFontXs, color: kSub),
              ),
            ),
          ],
          const SizedBox(height: kSpace4),
          QCard(
            margin: const EdgeInsets.symmetric(horizontal: kSpace4),
            padding: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(kRadius),
              onTap: _logout,
              child: const SizedBox(
                height: 50,
                child: Center(
                  child: Text(
                    '退出登录',
                    style: TextStyle(
                      fontSize: kFontBody,
                      fontWeight: FontWeight.w600,
                      color: kBrand2,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text(
              '生活笔记 v1.0.0',
              style: TextStyle(fontSize: kFontXs, color: kSub),
            ),
          ),
        ],
      ),
    );
  }
}
