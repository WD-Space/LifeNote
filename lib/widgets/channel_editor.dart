/// 频道创建/编辑弹窗：频道页与个人中心共用，避免两处维护。
library;

import 'package:flutter/material.dart';
import '../domain/entities.dart';

class ChannelPick {
  final bool cancelled;
  final String? channelId;
  const ChannelPick(this.cancelled, this.channelId);
}

/// 选择内容归入的频道。返回 cancelled=true 表示用户取消。
Future<ChannelPick> showChannelPicker(
  BuildContext context, {
  required List<LibraryChannel> channels,
  String? currentId,
}) async {
  const none = '__none__';
  final picked = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('移动到频道'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, none),
          child: Text(
            '暂不归入频道',
            style: TextStyle(
              fontWeight: currentId == null ? FontWeight.bold : null,
            ),
          ),
        ),
        ...channels.map(
          (c) => SimpleDialogOption(
            onPressed: () => Navigator.pop(context, c.id),
            child: Text(
              c.name,
              style: TextStyle(
                fontWeight: currentId == c.id ? FontWeight.bold : null,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  if (picked == null) return const ChannelPick(true, null);
  if (picked == none) return const ChannelPick(false, null);
  return ChannelPick(false, picked);
}

Future<LibraryChannel?> showChannelEditor(
  BuildContext context, {
  LibraryChannel? existing,
}) async {
  final nameController = TextEditingController(text: existing?.name ?? '');
  final descController = TextEditingController(
    text: existing?.description ?? '',
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(existing == null ? '新建私人频道' : '编辑私人频道'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: '频道名称'),
          ),
          TextField(
            controller: descController,
            decoration: const InputDecoration(labelText: '简介（可选）'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, nameController.text.trim().isNotEmpty),
          child: Text(existing == null ? '创建' : '保存'),
        ),
      ],
    ),
  );
  final name = nameController.text.trim();
  final desc = descController.text.trim();
  nameController.dispose();
  descController.dispose();
  if (ok != true || name.isEmpty) return null;
  final now = DateTime.now();
  return LibraryChannel(
    id: existing?.id ?? 'ch_${now.microsecondsSinceEpoch}',
    name: name,
    description: desc,
    createdAt: existing?.createdAt ?? now,
    updatedAt: now,
  );
}
