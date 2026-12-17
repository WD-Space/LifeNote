/// 个人中心：本机空间的内容、频道管理、设置入口。无账号、无社交数据。
library;

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../domain/entities.dart';
import '../local/local_note_store.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/channel_editor.dart'
    show showChannelEditor, showChannelPicker;
import '../widgets/q_dialog.dart' show qConfirm;
import '../widgets/waterfall.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? _selectedChannelId;
  String? _selectedTag;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  List<String> get _allTags {
    final tags = <String>{};
    for (final n in localNoteStore.notes) {
      tags.addAll(n.tags);
    }
    final list = tags.toList()..sort();
    return list;
  }

  List<Note> get _localNotes => localNoteStore.notes
      .where(
        (n) =>
            (_selectedChannelId == null ||
                n.channelId == _selectedChannelId) &&
            (_selectedTag == null || n.tags.contains(_selectedTag)),
      )
      .map((n) => LocalNoteStore.toNote(n, authorName: appState.displayName))
      .toList();

  String? _localBadge(Note n) {
    if (_selectionMode) return _selectedIds.contains(n.id) ? '✓ 已选择' : '选择';
    final raw = localNoteStore.byId(n.id);
    if (raw == null) return null;
    if (raw.pendingLan) return '待提交家庭';
    if (raw.archived) return '已归档';
    return '本机';
  }

  void _toggleSelected(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    appState.libraryRevision.addListener(_onLibraryChanged);
    localNoteStore.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _onLibraryChanged() => setState(() {});

  @override
  void dispose() {
    appState.libraryRevision.removeListener(_onLibraryChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = _localNotes;
    final mediaCount = notes.fold<int>(
      0,
      (sum, n) => sum + n.mediaPaths.length,
    );
    final name = appState.displayName;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 52,
        title: const Text(
          '我',
          style: TextStyle(
            fontSize: kFontLg,
            fontWeight: FontWeight.bold,
            color: kText,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: kText, size: 22),
            onPressed: () => appState.push('settings'),
          ),
          const SizedBox(width: kSpace1),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header(name),
          _statBar(notes.length, mediaCount, localNoteStore.channels.length),
          const SizedBox(height: kSpace3),
          _channelStrip(),
          if (_allTags.isNotEmpty) ...[
            const SizedBox(height: kSpace2),
            _tagStrip(),
          ],
          const SizedBox(height: kSpace3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: kSpace4),
            child: Row(
              children: [
                const Text(
                  '我的内容',
                  style: TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _selectionMode
                      ? () => setState(() {
                          _selectionMode = false;
                          _selectedIds.clear();
                        })
                      : () => setState(() {
                          _selectionMode = true;
                          _selectedIds.clear();
                        }),
                  icon: Icon(
                    _selectionMode ? Icons.close_rounded : Icons.select_all_rounded,
                  ),
                  label: Text(_selectionMode ? '取消选择' : '批量'),
                ),
                if (!_selectionMode)
                  TextButton.icon(
                    onPressed: () => appState.push('publish'),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('发布'),
                  ),
              ],
            ),
          ),
          notes.isEmpty
              ? QEmpty(
                  icon: Icons.auto_awesome_outlined,
                  title: '还没有内容',
                  desc: '发布你的第一条内容吧',
                  actionText: '去发布',
                  onAction: () => appState.push('publish'),
                  vertical: 40,
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: kSpace3),
                  child: Waterfall(
                    notes: notes,
                    onOpen: (n) {
                      if (_selectionMode) {
                        _toggleSelected(n.id);
                      } else {
                        appState.push('noteDetail', n.id);
                      }
                    },
                    onLongPress: _selectionMode
                        ? (n) => _toggleSelected(n.id)
                        : _localMenu,
                    badgeFor: _localBadge,
                  ),
                ),
          const SizedBox(height: kSpace8),
        ],
            ),
          ),
          if (_selectionMode) _batchBar(),
        ],
      ),
    );
  }

  Widget _batchBar() {
    final count = _selectedIds.length;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: kLine)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: kSpace3,
        vertical: kSpace2,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Text('已选 $count', style: const TextStyle(fontSize: kFontSm)),
            const Spacer(),
            TextButton(
              onPressed: count == 0 ? null : _batchArchive,
              child: const Text('归档'),
            ),
            TextButton(
              onPressed: count == 0 ? null : _batchMove,
              child: const Text('移动频道'),
            ),
            TextButton(
              onPressed: count == 0 ? null : _batchDelete,
              style: TextButton.styleFrom(foregroundColor: kBrand2),
              child: const Text('删除'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(String name) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF1E9), Colors.white],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(kSpace4, kSpace5, kSpace4, kSpace4),
      child: Column(
        children: [
          Avatar(name.isEmpty ? '我' : name.substring(0, 1), '', size: 76, ring: true),
          const SizedBox(height: kSpace3),
          Text(
            name,
            style: const TextStyle(
              fontSize: kFontXl,
              fontWeight: FontWeight.bold,
              color: kText,
            ),
          ),
          const SizedBox(height: kSpace1),
          const Text(
            '本机空间 · 内容只保存在你的设备',
            style: TextStyle(fontSize: kFontXs, color: kSub),
          ),
          const SizedBox(height: kSpace3),
          TextButton.icon(
            onPressed: _editDisplayName,
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: const Text('编辑昵称'),
          ),
        ],
      ),
    );
  }

  Future<void> _editDisplayName() async {
    final controller = TextEditingController(text: appState.displayName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('编辑昵称'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 20,
          decoration: const InputDecoration(
            labelText: '本机昵称',
            hintText: '只用于内容署名',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, controller.text.trim().isNotEmpty),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    appState.setDisplayName(controller.text.trim());
    if (mounted) setState(() {});
  }

  Widget _statBar(int notes, int media, int channels) {
    Widget cell(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: kFontXl,
              fontWeight: FontWeight.bold,
              color: kText,
            ),
          ),
          const SizedBox(height: kSpace1),
          Text(label, style: const TextStyle(fontSize: kFontXs, color: kSub)),
        ],
      ),
    );
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: kSpace4),
      child: Row(
        children: [
          cell('$notes', '内容'),
          cell('$media', '媒体'),
          cell('$channels', '频道'),
        ],
      ),
    );
  }

  Widget _channelStrip() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kSpace4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '我的频道',
                  style: TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _createChannel,
                icon: const Icon(Icons.add_rounded),
                label: const Text('新建'),
              ),
            ],
          ),
        ),
        if (localNoteStore.channels.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: kSpace4),
            child: Text(
              '创建主题频道，把自己的内容按主题收好。',
              style: TextStyle(fontSize: kFontXs, color: kSub),
            ),
          )
        else
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: kSpace4),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: kSpace2),
                  child: ChoiceChip(
                    label: const Text('全部'),
                    selected: _selectedChannelId == null,
                    onSelected: (_) => setState(() => _selectedChannelId = null),
                  ),
                ),
                ...localNoteStore.channels.map((c) {
                  final count = localNoteStore.notes
                      .where((n) => n.channelId == c.id)
                      .length;
                  return Padding(
                    padding: const EdgeInsets.only(right: kSpace2),
                    child: GestureDetector(
                      onLongPress: () => _editChannel(c),
                      child: ChoiceChip(
                        selected: _selectedChannelId == c.id,
                        onSelected: (selected) => setState(
                          () => _selectedChannelId = selected ? c.id : null,
                        ),
                        avatar: const Icon(Icons.tag_rounded, size: 16),
                        label: Text('${c.name} · $count'),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }

  Widget _tagStrip() {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: kSpace4),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: kSpace2),
            child: ChoiceChip(
              label: const Text('全部标签'),
              selected: _selectedTag == null,
              onSelected: (_) => setState(() => _selectedTag = null),
            ),
          ),
          ..._allTags.map((tag) {
            final count = localNoteStore.notes
                .where((n) => n.tags.contains(tag))
                .length;
            return Padding(
              padding: const EdgeInsets.only(right: kSpace2),
              child: ChoiceChip(
                label: Text('#$tag · $count'),
                selected: _selectedTag == tag,
                onSelected: (selected) => setState(
                  () => _selectedTag = selected ? tag : null,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _createChannel() => _editChannel(null);

  Future<void> _editChannel(LibraryChannel? existing) async {
    final channel = await showChannelEditor(context, existing: existing);
    if (channel == null) return;

    final index = localNoteStore.channels.indexWhere((c) => c.id == channel.id);
    if (index < 0) {
      localNoteStore.channels.add(channel);
    } else {
      localNoteStore.channels[index] = channel;
    }
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (mounted) setState(() {});
  }

  Future<void> _localMenu(Note n) async {
    final raw = localNoteStore.byId(n.id);
    if (raw == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusLg)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: kSpace3),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outlined, color: kBrand),
              title: const Text('移动到频道'),
              onTap: () {
                Navigator.of(ctx).pop();
                _moveToChannel(raw);
              },
            ),
            ListTile(
              leading: Icon(
                raw.archived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
                color: kBrand,
              ),
              title: Text(raw.archived ? '取消归档' : '归档'),
              onTap: () {
                Navigator.of(ctx).pop();
                _toggleArchive(raw);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: kText),
              title: const Text('删除内容记录（保留本机媒体）'),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteLocal(raw);
              },
            ),
            const SizedBox(height: kSpace3),
          ],
        ),
      ),
    );
  }

  List<LocalNote> get _selectedNotes => localNoteStore.notes
      .where((n) => _selectedIds.contains(n.id))
      .toList(growable: false);

  void _exitSelection() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  Future<void> _batchArchive() async {
    final notes = _selectedNotes;
    if (notes.isEmpty) return;
    final now = DateTime.now();
    for (final n in notes) {
      n.archived = true;
      n.updatedAt = now;
    }
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (!mounted) return;
    appState.showToast('已归档 ${notes.length} 条');
    _exitSelection();
  }

  Future<void> _batchMove() async {
    final notes = _selectedNotes;
    if (notes.isEmpty) return;
    final pick = await showChannelPicker(
      context,
      channels: localNoteStore.channels,
    );
    if (pick.cancelled) return;
    final now = DateTime.now();
    for (final n in notes) {
      n.channelId = pick.channelId;
      n.updatedAt = now;
    }
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (!mounted) return;
    appState.showToast('已移动 ${notes.length} 条');
    _exitSelection();
  }

  Future<void> _batchDelete() async {
    final notes = _selectedNotes;
    if (notes.isEmpty) return;
    final ok = await qConfirm(
      context,
      title: '删除 ${notes.length} 条内容',
      message: '只删除内容记录，媒体原件会保留在空间里。',
      confirmText: '删除',
      danger: true,
      icon: Icons.delete_sweep_outlined,
    );
    if (!ok) return;
    for (final n in notes) {
      await localNoteStore.remove(n.id);
    }
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (!mounted) return;
    appState.showToast('已删除 ${notes.length} 条记录');
    _exitSelection();
  }

  Future<void> _moveToChannel(LocalNote raw) async {
    final pick = await showChannelPicker(
      context,
      channels: localNoteStore.channels,
      currentId: raw.channelId,
    );
    if (pick.cancelled) return;
    raw.channelId = pick.channelId;
    raw.updatedAt = DateTime.now();
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (mounted) {
      setState(() {});
      appState.showToast(
        pick.channelId == null ? '已移出频道' : '已移动到频道',
      );
    }
  }

  Future<void> _toggleArchive(LocalNote raw) async {
    raw.archived = !raw.archived;
    raw.updatedAt = DateTime.now();
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (mounted) {
      setState(() {});
      appState.showToast(raw.archived ? '已归档' : '已取消归档');
    }
  }

  Future<void> _deleteLocal(LocalNote raw) async {
    await localNoteStore.remove(raw.id);
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (!mounted) return;
    setState(() {});
    appState.showToast('内容记录已删除，媒体原件已保留');
  }
}
