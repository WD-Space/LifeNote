/// 空间状态胶囊：常驻显示当前空间，并直达家庭空间连接页。
library;

import 'package:flutter/material.dart';
import '../app_state.dart';
import '../lan/lan_session.dart';
import '../theme.dart';

class SpaceChip extends StatelessWidget {
  const SpaceChip({super.key});

  @override
  Widget build(BuildContext context) {
    final lan = LanSession.instance;
    final connected = lan.connected;
    return QPressable(
      onTap: () => appState.goTab('family'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: kSpace3, vertical: 6),
        decoration: BoxDecoration(
          color: connected ? kBrandSoft : kField,
          borderRadius: BorderRadius.circular(kRadiusLg),
          border: Border.all(
            color: connected
                ? kBrand.withValues(alpha: 0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              connected ? Icons.wifi_tethering_rounded : Icons.computer_outlined,
              size: 14,
              color: connected ? kBrand : kSub,
            ),
            const SizedBox(width: 5),
            Text(
              connected ? '${lan.spaceName} · 已连接' : '本机空间',
              style: TextStyle(
                fontSize: kFontXs,
                fontWeight: FontWeight.w600,
                color: connected ? kBrand : kSub,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
