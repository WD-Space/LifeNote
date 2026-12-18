import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/lan_host_panel.dart';

/// 设置里的「家庭 Wi-Fi 共享」独立页，复用家庭主页的主机面板。
class LanShareScreen extends StatelessWidget {
  const LanShareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '家庭 Wi-Fi 共享', showBack: true),
      body: ListView(
        padding: const EdgeInsets.all(kSpace4),
        children: const [LanHostPanel()],
      ),
    );
  }
}
