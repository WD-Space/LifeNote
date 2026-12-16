import 'package:flutter/material.dart';
import '../app_state.dart';
import '../cloud_data.dart';
import '../cloud_repo.dart';
import '../theme.dart';

/// 编辑资料：昵称与个人简介保存到云端 user_profiles。
class EditProfile extends StatefulWidget {
  const EditProfile({super.key});
  @override
  State<EditProfile> createState() => _EditProfileState();
}

class _EditProfileState extends State<EditProfile> {
  final _nameCtl = TextEditingController();
  final _bioCtl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  /// 进入页面时的昵称，用于判断是否真的改名（没改名就不回填）。
  String _oldName = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    _bioCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _nameCtl.text = appState.cloudName ?? '';
    _bioCtl.text = '一个热爱生活的人';
    // 绑定方式登录时展示主账号资料
    final uid = appState.displayUid;
    if (uid != null && uid.isNotEmpty) {
      try {
        final r = await CloudData.dbSelect({
          'table': 'user_profiles',
          'eq': {'uid': uid},
          'single': true,
        });
        final d = r['data'];
        if (d is Map) {
          final n = (d['nickname'] ?? '').toString();
          final b = (d['bio'] ?? '').toString();
          if (n.isNotEmpty) _nameCtl.text = n;
          if (b.isNotEmpty) _bioCtl.text = b;
        }
      } catch (_) {/* 读不到就用默认值 */}
    }
    _oldName = _nameCtl.text;
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    // RLS 只允许写自己 uid 的资料行：绑定方式登录时无法改主账号资料
    if (appState.isLinkedLogin) {
      appState.showToast('绑定方式登录暂不支持编辑资料，请用主账号登录');
      return;
    }
    final name = _nameCtl.text.trim();
    final bio = _bioCtl.text.trim();
    if (name.isEmpty) {
      appState.showToast('昵称不能为空');
      return;
    }
    setState(() => _saving = true);
    var ok = false;
    final uid = appState.cloudUid;
    if (uid != null && uid.isNotEmpty) {
      try {
        final r = await CloudData.dbUpsert({
          'table': 'user_profiles',
          'row': {
            'uid': uid,
            'nickname': name,
            'bio': bio,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          'conflict': 'uid',
        });
        ok = r['error'] == null;
      } catch (_) {
        ok = false;
      }
    }
    if (mounted) setState(() => _saving = false);
    if (!ok) {
      appState.showToast('保存失败，请稍后重试');
      return;
    }
    appState.cloudName = name;
    // 昵称是账号级属性：改名后回填自己已发布的作品与评论署名，
    // 避免「自己叫新名、作品还是旧名」的分裂（对齐小红书逻辑）。
    if (name != _oldName) await CloudRepo.renameOwnerName(name);
    appState.notifyChanged();
    appState.showToast('资料已更新');
    appState.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '编辑资料', showBack: true, actions: [
        QPressable(
          onTap: _saving ? null : _save,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: kSpace4, vertical: kSpace2),
            child: Text(_saving ? '保存中…' : '保存',
                style: const TextStyle(
                    color: kBrand,
                    fontSize: kFontSm,
                    fontWeight: FontWeight.bold)),
          ),
        ),
      ]),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(kSpace4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: QSkeleton(width: 76, height: 76, radius: 38)),
                  SizedBox(height: kSpace6),
                  QSkeleton(width: double.infinity, height: 56),
                  SizedBox(height: kSpace3),
                  QSkeleton(width: double.infinity, height: 96),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(kSpace4),
              children: [
                const SizedBox(height: kSpace2),
                Center(
                  child: Avatar(
                    _nameCtl.text.trim().isEmpty
                        ? '我'
                        : _nameCtl.text.trim().substring(0, 1),
                    CloudRepo.gradForSeed(appState.displayUid ?? 'me'),
                    size: 76,
                    ring: true,
                  ),
                ),
                const SizedBox(height: kSpace3),
                const Center(
                  child: Text('头像由昵称首字生成',
                      style: TextStyle(fontSize: kFontXs, color: kSub)),
                ),
                const SizedBox(height: 22),
                QCard(
                  padding: const EdgeInsets.symmetric(horizontal: kSpace4),
                  child: Column(
                    children: [
                      TextField(
                        controller: _nameCtl,
                        maxLength: 16,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: kFontMd, color: kText),
                        decoration: const InputDecoration(
                          labelText: '昵称',
                          labelStyle:
                              TextStyle(fontSize: kFontSm, color: kSub),
                          floatingLabelBehavior:
                              FloatingLabelBehavior.always,
                          border: InputBorder.none,
                          counterText: '',
                          contentPadding:
                              EdgeInsets.only(top: 4, bottom: 10),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 3),
                        child: Divider(height: 1, color: kLine),
                      ),
                      TextField(
                        controller: _bioCtl,
                        maxLines: 3,
                        minLines: 2,
                        maxLength: 60,
                        style: const TextStyle(
                            fontSize: kFontBody, height: 1.6, color: kText),
                        decoration: const InputDecoration(
                          labelText: '简介',
                          labelStyle:
                              TextStyle(fontSize: kFontSm, color: kSub),
                          floatingLabelBehavior:
                              FloatingLabelBehavior.always,
                          hintText: '介绍一下自己，让别人更了解你',
                          hintStyle:
                              TextStyle(fontSize: kFontSm, color: kSub),
                          border: InputBorder.none,
                          counterStyle:
                              TextStyle(fontSize: kFontXs, color: kSub),
                          contentPadding:
                              EdgeInsets.only(top: 4, bottom: 2),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: kSpace4),
                const Center(
                  child: Text('昵称与简介会展示在你的主页和内容下方',
                      style: TextStyle(fontSize: kFontXs, color: kSub)),
                ),
              ],
            ),
    );
  }
}
