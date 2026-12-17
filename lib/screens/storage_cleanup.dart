import 'package:flutter/material.dart';

import '../app_state.dart';
import '../lan/lan_media_cache.dart';
import '../local/local_bridge.dart' as lb;
import '../local/local_note_store.dart';
import '../space/space_backup.dart';
import '../theme.dart';
import '../widgets/local_image.dart';
import '../widgets/q_dialog.dart';

class StorageCleanupScreen extends StatefulWidget {
  const StorageCleanupScreen({super.key});

  @override
  State<StorageCleanupScreen> createState() => _StorageCleanupScreenState();
}

class _StorageCleanupScreenState extends State<StorageCleanupScreen> {
  List<Map<String, dynamic>> _files = [];
  List<Map<String, dynamic>> _cachedFiles = [];
  bool _loading = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await localNoteStore.load();
    final results = await Future.wait([
      lb.listLocalMediaFiles(),
      listCachedMedia(),
    ]);
    final files = results[0];
    final cachedFiles = results[1];
    if (!mounted) return;
    setState(() {
      _files = files;
      _cachedFiles = cachedFiles;
      _loading = false;
    });
  }

  String _size(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).toStringAsFixed(0)} KB';

  Future<void> _clean() async {
    final candidates = _unreferencedFiles;
    if (candidates.isEmpty) {
      appState.showToast('没有可清理的未引用媒体');
      return;
    }
    final bytes = candidates.fold<int>(
      0,
      (s, f) => s + ((f['sizeBytes'] as num?)?.toInt() ?? 0),
    );
    final ok = await qConfirm(
      context,
      title: '清理未引用媒体',
      message:
          '将永久删除 ${candidates.length} 个文件（${_size(bytes)}）。这些文件未被现有内容引用。此操作无法撤销。',
      confirmText: '删除文件',
      cancelText: '取消',
      danger: true,
      icon: Icons.delete_sweep_outlined,
    );
    if (!ok) return;
    await localNoteStore.pruneUnreferencedMedia(
      candidates.map((f) => (f['ref'] ?? '').toString()),
    );
    await _load();
    if (mounted) appState.showToast('已清理 ${candidates.length} 个文件');
  }

  Future<void> _cleanCache() async {
    if (_cachedFiles.isEmpty) {
      appState.showToast('没有离线缓存');
      return;
    }
    final bytes = _cachedFiles.fold<int>(
      0,
      (s, f) => s + ((f['sizeBytes'] as num?)?.toInt() ?? 0),
    );
    final ok = await qConfirm(
      context,
      title: '清理离线缓存',
      message:
          '将删除 ${_cachedFiles.length} 个缓存文件（${_size(bytes)}）。不会影响 Mac 主机或本机原始媒体。',
      confirmText: '清理缓存',
      cancelText: '取消',
      danger: true,
      icon: Icons.delete_sweep_outlined,
    );
    if (!ok) return;
    final count = await clearCachedMedia();
    clearLocalImageCache();
    appState.refreshLibrary();
    await _load();
    if (mounted) appState.showToast('已清理 $count 个离线缓存文件');
  }

  Future<void> _exportBackup() async {
    setState(() => _exporting = true);
    final result = await exportSpaceBackup();
    if (!mounted) return;
    setState(() => _exporting = false);
    if (!result.isSuccess) {
      appState.showToast(result.error ?? '备份失败');
      return;
    }
    final missing = result.missingRefs.isEmpty
        ? ''
        : '，${result.missingRefs.length} 个媒体未能写入';
    appState.showToast('备份已保存到本机$missing');
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('空间备份已完成'),
        content: SelectableText(
          '${result.path}\n\n文件数：${result.fileCount}\n大小：${_size(result.byteSize)}${missing.isEmpty ? '' : '\n\n注意：$missing'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> _importBackup() async {
    final ok = await qConfirm(
      context,
      title: '恢复空间备份',
      message: '恢复会用备份中的内容替换当前本机笔记记录，并把备份媒体导入媒体库。建议先导出当前空间备份。',
      confirmText: '选择备份文件',
      cancelText: '取消',
      danger: true,
      icon: Icons.restore_rounded,
    );
    if (!ok) return;
    final result = await importSpaceBackup();
    if (!mounted) return;
    if (!result.isSuccess) {
      appState.showToast(result.error ?? '恢复失败');
      return;
    }
    await _load();
    if (mounted) appState.showToast('备份已恢复，请返回首页查看内容');
  }

  @override
  Widget build(BuildContext context) {
    final candidates = _unreferencedFiles;
    final total = _files.fold<int>(
      0,
      (s, f) => s + ((f['sizeBytes'] as num?)?.toInt() ?? 0),
    );
    final cacheTotal = _cachedFiles.fold<int>(
      0,
      (s, f) => s + ((f['sizeBytes'] as num?)?.toInt() ?? 0),
    );
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '存储与清理', showBack: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(kSpace4),
              children: [
                QCard(
                  padding: const EdgeInsets.all(kSpace4),
                  child: Row(
                    children: [
                      const Icon(Icons.archive_outlined, color: kBrand),
                      const SizedBox(width: kSpace3),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '导出空间备份',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            SizedBox(height: 3),
                            Text(
                              '生成可离线保存的 .qzspace 文件',
                              style: TextStyle(color: kSub, fontSize: kFontXs),
                            ),
                          ],
                        ),
                      ),
                      Wrap(
                        spacing: kSpace2,
                        children: [
                          FilledButton(
                            onPressed: _exporting ? null : _exportBackup,
                            child: _exporting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('导出'),
                          ),
                          OutlinedButton(
                            onPressed: _exporting ? null : _importBackup,
                            child: const Text('恢复'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: kSpace4),
                Text(
                  '本机媒体库 · ${_size(total)}',
                  style: const TextStyle(
                    fontSize: kFontLg,
                    fontWeight: FontWeight.w700,
                    color: kText,
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '删除内容只会移除内容记录。媒体原件会保留在本机，只有在这里确认后才会清理。',
                  style: TextStyle(fontSize: kFontSm, height: 1.5, color: kSub),
                ),
                const SizedBox(height: kSpace4),
                Text(
                  '未引用文件 · ${candidates.length}',
                  style: const TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w600,
                    color: kText,
                  ),
                ),
                const SizedBox(height: kSpace2),
                if (candidates.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text('没有待清理文件', style: TextStyle(color: kSub)),
                    ),
                  )
                else
                  ...candidates.map(
                    (f) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.insert_drive_file_outlined),
                      title: Text(
                        (f['ref'] ?? '').toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        _size((f['sizeBytes'] as num?)?.toInt() ?? 0),
                      ),
                    ),
                  ),
                if (candidates.isNotEmpty) ...[
                  const SizedBox(height: kSpace3),
                  FilledButton.icon(
                    onPressed: _clean,
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('清理未引用文件'),
                  ),
                ],
                const SizedBox(height: kSpace6),
                Text(
                  '手机离线缓存 · ${_size(cacheTotal)}',
                  style: const TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w600,
                    color: kText,
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '这里是从家庭空间主动下载的副本，清理后仍可重新下载，不会删除主机原件。',
                  style: TextStyle(fontSize: kFontSm, height: 1.5, color: kSub),
                ),
                const SizedBox(height: kSpace3),
                if (_cachedFiles.isEmpty)
                  const Text('没有离线缓存', style: TextStyle(color: kSub))
                else
                  FilledButton.tonalIcon(
                    onPressed: _cleanCache,
                    icon: const Icon(Icons.offline_bolt_outlined),
                    label: Text('清理 ${_cachedFiles.length} 个缓存文件'),
                  ),
              ],
            ),
    );
  }

  List<Map<String, dynamic>> get _unreferencedFiles {
    final refs = localNoteStore.unreferencedFrom(
      _files.map((f) => (f['ref'] ?? '').toString()),
    );
    return _files
        .where((f) => refs.contains((f['ref'] ?? '').toString()))
        .toList();
  }
}
