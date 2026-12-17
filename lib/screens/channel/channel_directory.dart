part of '../channel.dart';

class ChannelScreen extends StatefulWidget {
  const ChannelScreen({super.key});

  @override
  State<ChannelScreen> createState() => _ChannelScreenState();
}

class _ChannelScreenState extends State<ChannelScreen> {
  List<Note> _notes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    appState.libraryRevision.addListener(_onLibraryChanged);
    _load();
  }

  void _onLibraryChanged() => _load();

  @override
  void dispose() {
    appState.libraryRevision.removeListener(_onLibraryChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_loading && mounted) setState(() => _loading = true);
    // 本机频道以 channelId 聚合；Note 没有 channelId 字段，复用 authorId 承载。
    final byChannel = <String, List<LocalNote>>{};
    for (final note
        in localNoteStore.notes.where((n) => !n.archived && !n.pendingLan)) {
      byChannel
          .putIfAbsent(note.channelId ?? 'local-default', () => [])
          .add(note);
    }
    _notes = byChannel.entries.expand((entry) {
      final channelId = entry.key;
      return entry.value.map(
        (n) => LocalNoteStore.toNote(
          n,
          authorName: _channelName(channelId),
          authorId: channelId,
        ),
      );
    }).toList();
    if (mounted) setState(() => _loading = false);
  }

  String _channelName(String id) {
    for (final c in localNoteStore.channels) {
      if (c.id == id) return c.name;
    }
    return '本机内容';
  }

  Future<void> _createChannel() => _editChannel(null);

  Future<void> _editChannelById(Channel channel) async {
    LibraryChannel? existing;
    for (final c in localNoteStore.channels) {
      if (c.id == channel.authorId) {
        existing = c;
        break;
      }
    }
    await _editChannel(existing);
  }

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
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const QStateView(
        status: QViewStatus.loading,
        skeleton: QSkeletonList(),
      );
    }
    final channels = _groupChannels(_notes);
    return RefreshIndicator(
      color: kBrand,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(kSpace3, kSpace2, kSpace3, kSpace6),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(kSpace1, 0, kSpace1, kSpace3),
            child: Row(
              children: [
                const Expanded(child: SpaceChip()),
                TextButton.icon(
                  onPressed: _createChannel,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('新建'),
                ),
              ],
            ),
          ),
          ChannelDirectory(
            channels: channels,
            onCreate: _createChannel,
            onEdit: _editChannelById,
          ),
        ],
      ),
    );
  }

  List<Channel> _groupChannels(List<Note> notes) {
    final grouped = <String, List<Note>>{};
    for (final note in notes) {
      grouped.putIfAbsent(note.authorId, () => []).add(note);
    }
    final channels = grouped.entries.map((entry) {
      final items = entry.value
        ..sort(
          (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
            a.createdAt?.millisecondsSinceEpoch ?? 0,
          ),
        );
      final name = _channelName(entry.key);
      return Channel(
        authorId: entry.key,
        name: name,
        avatar: name.isEmpty ? '频' : name.substring(0, 1),
        grad: '',
        notes: items,
        subscribers: 0,
      );
    }).toList();
    for (final c in localNoteStore.channels) {
      if (grouped.containsKey(c.id)) continue;
      channels.add(
        Channel(
          authorId: c.id,
          name: c.name,
          avatar: c.name.isEmpty ? '频' : c.name.substring(0, 1),
          grad: '',
          notes: const [],
          subscribers: 0,
        ),
      );
    }
    channels.sort(
      (a, b) => (b.notes.isEmpty ? 0 : b.notes.first.createdAt?.millisecondsSinceEpoch ?? 0)
          .compareTo(a.notes.isEmpty ? 0 : a.notes.first.createdAt?.millisecondsSinceEpoch ?? 0),
    );
    return channels;
  }
}

/// 首页频道目录：只展示频道身份、最新消息摘要和作品数量，不直接铺开频道消息。
class ChannelDirectory extends StatelessWidget {
  final List<Channel> channels;
  final VoidCallback? onCreate;
  final void Function(Channel)? onEdit;

  const ChannelDirectory({
    super.key,
    required this.channels,
    this.onCreate,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (channels.isEmpty) {
      return QStateView(
        status: QViewStatus.empty,
        icon: Icons.forum_outlined,
        title: '还没有频道',
        desc: '创建频道或发布内容后，会出现在这里',
        actionText: onCreate == null ? null : '新建频道',
        onAction: onCreate,
      );
    }
    return Column(
      children: channels.map((channel) {
        final latest = channel.notes.isEmpty ? null : channel.notes.first;
        return Padding(
          padding: const EdgeInsets.only(bottom: kSpace2),
          child: GestureDetector(
            onTap: () => appState.push('channelDetail', channel),
            onLongPress: onEdit == null ? null : () => onEdit!(channel),
            child: Container(
              padding: const EdgeInsets.all(kSpace3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(kRadiusMd),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Avatar(channel.avatar, channel.grad, size: 52),
                  const SizedBox(width: kSpace3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                channel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: kFontBody,
                                  fontWeight: FontWeight.w700,
                                  color: kText,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: kSub,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${channel.notes.length} 条消息${channel.subscribers > 0 ? ' · ${channel.subscribers} 位成员' : ''}',
                          style: const TextStyle(
                            fontSize: kFontXs,
                            color: kSub,
                          ),
                        ),
                        if (latest != null &&
                            (latest.title.isNotEmpty ||
                                latest.content.isNotEmpty)) ...[
                          const SizedBox(height: kSpace2),
                          Text(
                            latest.title.isNotEmpty
                                ? latest.title
                                : latest.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: kFontSm,
                              color: kText,
                              height: 1.45,
                            ),
                          ),
                        ],
                        if (latest != null && latest.mediaUrls.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.photo_library_outlined,
                                size: 14,
                                color: kBrand,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${latest.mediaUrls.length} 个媒体文件',
                                style: const TextStyle(
                                  fontSize: kFontXs,
                                  color: kBrand,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
