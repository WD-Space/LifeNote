import 'package:flutter/material.dart';
import '../app_state.dart';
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
  void _openAiSettings() => appState.push('aiSettings');

  void _cycleTheme() {
    final next = switch (appState.themeMode) {
      ThemeMode.system => ThemeMode.light,
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
    };
    appState.setThemeMode(next);
    if (mounted) setState(() {});
  }

  void _about() {
    qAlert(
      context,
      title: '关于生活笔记',
      icon: Icons.favorite_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            '生活笔记 · 本机与家庭空间',
            style: TextStyle(fontSize: kFontBody, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: kSpace2),
          Text('版本 1.0.0', style: TextStyle(fontSize: kFontXs, color: kSub)),
          SizedBox(height: kSpace3),
          Text(
            '内容默认保存在本机；需要多设备共享时，在一台 Mac 上开启家庭空间，手机或另一台 Mac 通过同一 Wi-Fi 连接。',
            style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.7),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
                if (lb.lanHostAvailable)
                  QListTile(
                    icon: Icons.wifi_tethering_outlined,
                    title: '家庭 Wi-Fi 共享',
                    value: '把本机作为家庭主机开放给同一网络设备',
                    onTap: () => appState.push('lanShare'),
                  ),
                QListTile(
                  icon: Icons.link_rounded,
                  title: '连接家庭空间',
                  value: '连接 Mac 主机，或让本机作为主机',
                  onTap: () => appState.goTab('family'),
                ),
                QListTile(
                  icon: Icons.dark_mode_outlined,
                  title: '外观',
                  value: appState.themeModeLabel,
                  onTap: _cycleTheme,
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
