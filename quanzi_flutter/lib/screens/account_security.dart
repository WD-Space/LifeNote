import 'package:flutter/material.dart';
import '../app_state.dart';
import '../theme.dart';
import '../widgets/q_dialog.dart';

/// 账号与安全：主账号信息 + 登录方式绑定管理（三号归一）。
class AccountSecurity extends StatefulWidget {
  const AccountSecurity({super.key});
  @override
  State<AccountSecurity> createState() => _AccountSecurityState();
}

class _AccountSecurityState extends State<AccountSecurity> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    await appState.refreshIdentities();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _bind(String provider) async {
    final providerName = AppState.providerLabel(provider);
    final ok = await qConfirm(
      context,
      title: '绑定$providerName登录',
      message: provider == 'email'
          ? '下一步到登录页完成邮箱验证。\n验证通过后，这个邮箱就能登录当前账号。\n每种方式只能绑一个，换绑请先解绑。'
          : '下一步去$providerName授权页。\n授权成功后，$providerName 就能登录当前账号。\n每种方式只能绑一个，换绑请先解绑。',
      confirmText: '继续',
      icon: _iconOf(provider),
    );
    if (ok && mounted) appState.startLinkAccount(provider);
  }

  Future<void> _unlink(_Ident it) async {
    final name = it.label.isEmpty
        ? AppState.providerLabel(it.provider)
        : it.label;
    final isAnchor = it.uid.isNotEmpty && it.uid == appState.displayUid;
    final ok = await qConfirm(
      context,
      title: '解绑${AppState.providerLabel(it.provider)}登录',
      message: isAnchor
          ? '「$name」目前是主账号本体。\n解绑后主账号会切到当前登录的这个账号，其他绑定方式一起跟过来。\n它名下的内容暂时不再合并显示，重新绑定后会恢复。'
          : '解绑后「$name」会变回独立账号。\n它名下发布的内容留在那边，不再合并到这里。\n想再用它登录时，可以在「添加新的绑定」里加回来。',
      confirmText: '解绑',
      danger: true,
      icon: Icons.link_off,
    );
    if (!ok || !mounted) return;
    await appState.unbindProvider(
      provider: it.provider,
      uid: it.uid,
      linkRow: _linkRowOf(it.uid),
    );
    if (mounted) setState(() {});
  }

  String _shortUid(String? uid) {
    if (uid == null || uid.isEmpty) return '-';
    return uid.length <= 18 ? uid : '${uid.substring(0, 18)}…';
  }

  String _linkedLabel(Map<String, dynamic> row) {
    final label = (row['label'] ?? '').toString();
    if (label.isNotEmpty) return label;
    return AppState.providerLabel((row['provider'] ?? '').toString());
  }

  /// 支持的登录方式（每种最多绑定一个身份）。
  static const _providers = ['email', 'wechat', 'workbuddy'];

  static IconData _iconOf(String provider) => switch (provider) {
        'wechat' => Icons.chat_bubble,
        'workbuddy' => Icons.account_circle,
        _ => Icons.mail_outline,
      };

  @override
  Widget build(BuildContext context) {
    final account = appState.cloudAccount ?? '未登录';
    final items = _collectIdentities();
    final addable = _providers
        .where((p) => !items.any((i) => i.provider == p))
        .toList(growable: false);
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '账号与安全', showBack: true),
      body: _loading
          ? const QSkeletonList(count: 5)
          : ListView(
              padding: const EdgeInsets.only(top: kSpace3, bottom: kSpace8),
              children: [
                QCard(
                  margin: const EdgeInsets.symmetric(horizontal: kSpace4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _infoRow('当前账号', account),
                      const SizedBox(height: kSpace3),
                      _infoRow('用户 ID', _shortUid(appState.displayUid)),
                      if (appState.isLinkedLogin) ...[
                        const SizedBox(height: kSpace3),
                        Row(
                          children: [
                            const Icon(Icons.info_outline_rounded,
                                size: 14, color: kBrand),
                            const SizedBox(width: 5),
                            const Expanded(
                              child: Text('当前为绑定方式登录，内容与消息已归入主账号。',
                                  style: TextStyle(
                                      fontSize: kFontXs, color: kBrand)),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: kSpace3),
                QCard(
                  margin: const EdgeInsets.symmetric(horizontal: kSpace4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text('已绑定的登录方式',
                            style: TextStyle(
                                fontSize: kFontMd, fontWeight: FontWeight.bold)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Text(
                          '以下任意方式登录的都是同一个账号',
                          style: TextStyle(fontSize: kFontXs, color: kSub),
                        ),
                      ),
                      ...items.map((it) {
                        // 当前登录方式不能解绑（解了自己就掉线了），
                        // 其余方式——包括主账号本体——都可以随时解绑。
                        final Widget trailing = it.isCurrent
                            ? const _Pill('当前登录方式', muted: true)
                            : TextButton(
                                onPressed: () => _unlink(it),
                                style: TextButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const _Pill('解绑', muted: false),
                              );
                        return _tile(
                          '${AppState.providerLabel(it.provider)}登录',
                          it.label.isEmpty ? '—' : it.label,
                          trailing: trailing,
                        );
                      }),
                      if (items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
                          child: Text('还没有记录到登录方式，重新登录一次即可看到。',
                              style: TextStyle(fontSize: kFontXs, color: kSub)),
                        ),
                      const Divider(height: 1, color: kLine),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 14, 16, 2),
                        child: Text('添加新的绑定',
                            style: TextStyle(
                                fontSize: kFontMd, fontWeight: FontWeight.bold)),
                      ),
                      // 每种登录方式只能绑定一个身份，已绑定的不再出现
                      ...addable.map((p) =>
                          _actionTile(AppState.providerLabel(p), _iconOf(p),
                              () => _bind(p))),
                      if (addable.isEmpty)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
                          child: Text('三种登录方式都已绑定。如需更换，请先解绑其中一种。',
                              style: TextStyle(fontSize: kFontXs, color: kSub)),
                        ),
                      const SizedBox(height: kSpace2),
                    ],
                  ),
                ),
                const SizedBox(height: kSpace4),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    '每种登录方式只能绑定一个账号，绑定后可用任一方式登录同一账号；内容、资料与消息按主账号聚合展示，发布内容统一显示主账号昵称。除当前正在使用的方式外，其余方式都可以解绑；解绑后该方式恢复为独立账号，想再用它登录时在「添加新的绑定」里加回来即可。',
                    style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.75),
                  ),
                ),
              ],
            ),
    );
  }

  /// 汇总「这个账号有哪些登录方式」。
  /// 数据来源：account_identities（每次登录都会记一条）+ 绑定关系兜底（老数据）。
  List<_Ident> _collectIdentities() {
    final currentUid = appState.cloudUid ?? '';
    final currentProvider = appState.loginProvider;
    final out = <_Ident>[];
    final seen = <String>{};
    for (final r in appState.identities) {
      final p = (r['provider'] ?? '').toString();
      if (p.isEmpty || seen.contains(p)) continue;
      seen.add(p);
      final uid = (r['uid'] ?? '').toString();
      out.add(_Ident(
        provider: p,
        label: (r['label'] ?? '').toString(),
        uid: uid,
        // 本次登录真正在用的那个账号：按 uid 判定，老会话拿不到登录方式也不会错判
        isCurrent: uid.isNotEmpty && uid == currentUid,
      ));
    }
    // 兜底一：当前登录方式（老会话还没留下身份记录，或记录写入失败）
    if (currentProvider != null && currentProvider.isNotEmpty) {
      if (!seen.contains(currentProvider)) {
        seen.add(currentProvider);
        out.add(_Ident(
          provider: currentProvider,
          label: _identityLabelOf(currentProvider),
          uid: currentUid,
          isCurrent: true,
        ));
      }
    }
    // 兜底二：绑定关系存在但对应身份没有记录
    for (final r in appState.identityRows) {
      final p = (r['provider'] ?? '').toString();
      if (p.isEmpty || seen.contains(p)) continue;
      seen.add(p);
      out.add(_Ident(
        provider: p,
        label: _linkedLabel(r),
        uid: (r['linked_uid'] ?? '').toString(),
        isCurrent: false,
      ));
    }
    out.sort((a, b) {
      if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
      final pa = _providers.indexOf(a.provider);
      final pb = _providers.indexOf(b.provider);
      return pa.compareTo(pb);
    });
    return out;
  }

  /// 某个 uid 对应的绑定关系行（决定能否解绑）。
  Map<String, dynamic>? _linkRowOf(String uid) {
    if (uid.isEmpty) return null;
    for (final r in appState.identityRows) {
      if ((r['linked_uid'] ?? '').toString() == uid) return r;
    }
    return null;
  }

  String _identityLabelOf(String provider) {
    if (provider == 'email') {
      final acct = appState.cloudAccount ?? '';
      if (acct.contains('@')) return acct;
    }
    return AppState.providerLabel(provider);
  }

  Widget _infoRow(String k, String v) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 78,
              child: Text(k, style: const TextStyle(fontSize: kFontSm, color: kSub))),
          Expanded(
            child: Text(v,
                style: const TextStyle(fontSize: kFontSm, color: kText),
                overflow: TextOverflow.ellipsis),
          ),
        ],
      );

  Widget _tile(String title, String subtitle,
      {bool bound = false, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 9, 12, 9),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: const BoxDecoration(
                color: kBrandSoft, shape: BoxShape.circle),
            child:
                const Icon(Icons.verified_rounded, color: kBrand, size: 17),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontSize: kFontBody, color: kText)),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: kFontXs, color: kSub)),
                ],
              ],
            ),
          ),
          trailing ??
              (bound
                  ? const Text('已绑定',
                      style: TextStyle(fontSize: kFontXs, color: kSub))
                  : const SizedBox.shrink()),
        ],
      ),
    );
  }

  Widget _actionTile(String name, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: kField,
                borderRadius: BorderRadius.circular(kRadiusXs),
              ),
              child: Icon(icon, color: kText, size: 17),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text('绑定$name登录',
                  style: const TextStyle(fontSize: kFontBody, color: kText)),
            ),
            const Icon(Icons.add_rounded, size: 18, color: kBrand),
          ],
        ),
      ),
    );
  }
}

/// 列表右侧的小标签：当前登录方式（灰） / 解绑（橙）。
class _Pill extends StatelessWidget {
  final String text;
  final bool muted;
  const _Pill(this.text, {required this.muted});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: muted ? const Color(0xFFF3F3F5) : kBrandSoft,
        borderRadius: BorderRadius.circular(kRadiusXs),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: kFontXs,
          color: muted ? kSub : kBrand,
          fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
        ),
      ),
    );
  }
}

/// 一条「登录身份」：某个 uid 用某种方式登录过。
class _Ident {
  final String provider;
  final String label;
  final String uid;
  /// 本次会话用的就是这种方式。
  final bool isCurrent;
  const _Ident({
    required this.provider,
    required this.label,
    required this.uid,
    required this.isCurrent,
  });
}
