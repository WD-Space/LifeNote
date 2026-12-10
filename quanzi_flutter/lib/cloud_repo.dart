/// 云端帖子仓库：notes / comments / note_likes 三张表的业务封装。
/// 行 ↔ Note 模型映射、点赞计数（触发器维护）、图片签名地址等都在这里。
library;

import 'dart:convert';

import 'app_state.dart';
import 'cloud_data.dart';
import 'cloud_health.dart';
import 'models.dart';
import 'review_service.dart';

class CloudRepo {
  CloudRepo._();

  /// 云端是否可用（已登录云会话、非演示模式）。
  /// 云服务可用即走云端读路径（公开内容游客也能读），写操作另需登录。
  static bool get available =>
      !appState.demoMode && appState.cloudReady && appState.cloudUid != null;

  /// 只读场景（首页/发现/详情）在游客态下同样走云端公开数据。
  ///
  /// 云端不可达时（Origin 未被授权 / 网络故障）返回 false，页面自动降级到
  /// 本地种子数据：局域网 IP、自有域名等未授权入口也能完整浏览。
  static bool get readable =>
      !appState.demoMode &&
      appState.cloudReady &&
      !CloudHealth.unreachable;

  /// 当前登录身份对应的账号组（含自身；未绑定时只有自己）。
  static Set<String> get _group =>
      appState.groupUids.isEmpty || appState.cloudUid == null
          ? {appState.cloudUid ?? ''}
          : appState.groupUids.toSet();

  static const _grads = [
    'linear-gradient(135deg,#FF9A56,#FF6B35)',
    'linear-gradient(135deg,#FF6B6B,#FF2442)',
    'linear-gradient(135deg,#A18CD1,#FBC2EB)',
    'linear-gradient(135deg,#84FAB0,#8FD3F4)',
    'linear-gradient(135deg,#FCCB90,#D57EEB)',
    'linear-gradient(135deg,#5EE7DF,#B490CA)',
  ];

  static String gradForSeed(String seed) =>
      _grads[seed.hashCode.abs() % _grads.length];

  static String emojiForKind(String kind) =>
      kind == 'app' ? '🚀' : (kind == 'video' ? '🎬' : '📝');

  /// 数据库行 → Note.fromJson 兼容的 JSON。
  static Map<String, dynamic> rowToNoteJson(Map<String, dynamic> r) {
    final kind = (r['kind'] ?? 'image_text').toString();
    final id = r['id'].toString();
    final tags = (r['tags'] as List?)?.map((e) => e.toString()).toList() ?? [];
    return {
      'id': id,
      'author_id': (r['owner_id'] ?? '').toString(),
      'author_name': (r['owner_name'] ?? '').toString(),
      'emoji': emojiForKind(kind),
      'title': (r['title'] ?? '').toString(),
      'content': (r['content'] ?? '').toString(),
      'likes': r['likes_count'] ?? 0,
      'collected': 0,
      'comments': r['comments_count'] ?? 0,
      'tags': tags,
      'scope': (r['scope'] ?? 'discover').toString(),
      'grad': gradForSeed(id),
      'liked': false,
      'collected_flag': false,
      'kind': kind,
      'url': r['url']?.toString(),
      'cover_url': r['cover_url']?.toString(),
      'cover_w': r['cover_w'] ?? 0,
      'cover_h': r['cover_h'] ?? 0,
      'media': (r['media'] as List? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList(),
      'status': (r['status'] ?? 'approved').toString(),
      'review_note': r['review_note']?.toString(),
      'created_at': r['created_at']?.toString(),
    };
  }

  static Note _rowToNote(Map<String, dynamic> r) =>
      Note.fromJson(rowToNoteJson(r));

  /// 时间列 → 友好短文本（今天/昨天/M-d）。
  static String friendlyTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    final now = DateTime.now();
    final diff = now.difference(t);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays == 1) return '昨天';
    return '${t.month}-${t.day}';
  }

  /// 帖子流：全部帖子 + 我的点赞标记 + 图片签名地址。
  /// [kind] 过滤类型；[mineOnly] 只看自己的；[followingOnly] 只看关注的人；
  /// [recommended] 按「热度 + 新鲜度」混排（首页推荐流），否则按时间倒序。
  static Future<List<Note>> feed(
      {String? kind,
      bool mineOnly = false,
      bool followingOnly = false,
      bool recommended = false}) async {
    final res = await CloudData.dbSelect({
      'table': 'notes',
      'order': 'created_at',
      'asc': false,
      'limit': 100,
    });
    if (res['error'] != null) return [];
    var rows = (res['data'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (kind != null) {
      rows = rows.where((r) => r['kind'] == kind).toList();
    }
    if (mineOnly) {
      // 账号组聚合：绑定过其他登录方式时，组内所有身份的内容都算「我的」
      final group = _group;
      rows = rows.where((r) => group.contains((r['owner_id'] ?? '').toString())).toList();
    }
    if (followingOnly) {
      final followees = await followingUids();
      rows = rows
          .where((r) => followees.contains((r['owner_id'] ?? '').toString()))
          .toList();
    }
    if (recommended) {
      // 推荐流：热度（赞 + 评论加权）叠加新鲜度衰减，新内容有先天曝光。
      // 应用类内容整体降权，让「推荐」以笔记为主、与「发现」的应用集市区分开；
      // 站内还没有笔记时它们仍会自然出现在列表里，不至于空白。
      double score(Map<String, dynamic> r) {
        final likes = (r['likes_count'] as num?)?.toDouble() ?? 0;
        final cmts = (r['comments_count'] as num?)?.toDouble() ?? 0;
        var recency = 0.0;
        final t = DateTime.tryParse((r['created_at'] ?? '').toString());
        if (t != null) {
          final hours = DateTime.now().difference(t).inMinutes / 60.0;
          recency = (72 - hours).clamp(0, 72) / 3.0; // 0 ~ 24 分，3 天内线性衰减
        }
        final appPenalty = (r['kind'] ?? '') == 'app' ? 40.0 : 0.0;
        return likes * 2 + cmts * 3 + recency - appPenalty;
      }

      final scored = rows.toList()
        ..sort((a, b) => score(b).compareTo(score(a)));
      rows = scored;
    }
    // 我的点赞集合（只统计账号组自己的点赞，排除他人）
    final likedIds = <String>{};
    final likesRes = await CloudData.dbSelect({'table': 'note_likes'});
    if (likesRes['error'] == null) {
      final group = _group;
      for (final e in (likesRes['data'] as List? ?? [])) {
        final m = Map<String, dynamic>.from(e as Map);
        if (group.contains((m['owner_id'] ?? '').toString())) {
          likedIds.add(m['note_id'].toString());
        }
      }
    }
    // 封面签名地址
    final paths = rows
        .map((r) => (r['cover_path'] ?? '').toString())
        .where((p) => p.isNotEmpty)
        .toList();
    final urlMap = await _signedUrlMap(paths);
    for (final r in rows) {
      final p = (r['cover_path'] ?? '').toString();
      r['cover_url'] = urlMap[p];
    }
    return rows.map(_rowToNote).map((n) {
      if (likedIds.contains(n.id)) n.liked = true;
      return n;
    }).toList();
  }

  static Future<Map<String, String>> _signedUrlMap(List<String> paths) async {
    if (paths.isEmpty) return {};
    final map = <String, String>{};
    // 站点静态资源（/covers/x.jpg 或 http(s) 直链）不需要存储签名，
    // 直接当 URL 用：随站点发布、改域名不失效，也省一次签名请求。
    final cloudPaths = <String>[];
    for (final p in paths) {
      if (p.startsWith('quanzi://')) {
        // 单机媒体：壳内 LocalSchemeHandler 直读磁盘，原样当 URL 用。
        map[p] = p;
        continue;
      }
      if (p.startsWith('/')) {
        final origin = _siteOrigin();
        if (origin != null) {
          map[p] = '$origin$p';
          continue;
        }
      } else if (p.startsWith('http://') || p.startsWith('https://')) {
        map[p] = p;
        continue;
      }
      cloudPaths.add(p);
    }
    if (cloudPaths.isEmpty) return map;
    final res = await CloudData.storageSignedUrls({'paths': cloudPaths, 'ttl': 3600});
    if (res['error'] != null) return map;
    final data = res['data'];
    if (data is! Map) return map;
    for (final e in data.entries) {
      map[e.key.toString()] = e.value?.toString() ?? '';
    }
    return map;
  }

  /// 当前站点来源（Web 为页面 origin；App 端无此概念，返回 null）。
  static String? _siteOrigin() {
    try {
      final o = Uri.base.origin;
      if (o == 'null' || o.isEmpty) return null;
      if (!o.startsWith('http')) return null; // file:// 等非 Web 环境
      return o;
    } catch (_) {
      return null;
    }
  }

  static Future<Note?> noteById(int id) async {
    final res = await CloudData.dbSelect({
      'table': 'notes',
      'eq': {'id': id},
      'single': true,
    });
    if (res['error'] != null || res['data'] is! Map) return null;
    final row = Map<String, dynamic>.from(res['data'] as Map);
    final cp = (row['cover_path'] ?? '').toString();
    final media = (row['media'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final paths = <String>[
      if (cp.isNotEmpty) cp,
      ...media,
    ];
    final urls = await _signedUrlMap(paths);
    if (cp.isNotEmpty) row['cover_url'] = urls[cp];
    row['media_urls'] =
        media.map((p) => urls[p] ?? '').where((u) => u.isNotEmpty).toList();
    final n = _rowToNote(row);
    // 我的点赞状态（feed 有，详情页也不能丢；只统计账号组自己的点赞）
    final likesRes = await CloudData.dbSelect({'table': 'note_likes'});
    if (likesRes['error'] == null) {
      final group = _group;
      for (final e in (likesRes['data'] as List? ?? [])) {
        final m = Map<String, dynamic>.from(e as Map);
        if (m['note_id'].toString() == n.id &&
            group.contains((m['owner_id'] ?? '').toString())) {
          n.liked = true;
        }
      }
    }
    return n;
  }

  /// 点赞 / 取消点赞。返回更新后的 (likes, liked)。
  static Future<(int?, bool)> setLike(int noteId, bool like) async {
    final uid = appState.cloudUid ?? '';
    if (like) {
      final r = await CloudData.dbInsert(
          {'table': 'note_likes', 'row': {'note_id': noteId}});
      if (r['error'] != null) return (null, false);
    } else {
      final r = await CloudData.dbDelete({
        'table': 'note_likes',
        'match': {'note_id': noteId, 'owner_id': uid},
      });
      if (r['error'] != null) return (null, false);
    }
    final n = await CloudData.dbSelect({
      'table': 'notes',
      'columns': 'likes_count',
      'eq': {'id': noteId},
      'single': true,
    });
    final likes = n['data'] is Map
        ? ((n['data'] as Map)['likes_count'] ?? 0) as int
        : null;
    return (likes, like);
  }

  /// —— 关注关系（follows 表）——
  /// 关注关系按账号组聚合：绑定过的多个登录方式共用一份关注列表。

  /// 我关注的作者 uid 集合（未登录返回空）。
  static Future<Set<String>> followingUids() async {
    final uid = appState.cloudUid ?? '';
    if (uid.isEmpty) return {};
    final group = _group.where((e) => e.isNotEmpty).toList();
    if (group.isEmpty) return {};
    final res = await CloudData.dbSelect({
      'table': 'follows',
      'columns': 'target_uid',
      if (group.length == 1)
        'eq': {'owner_id': group.first}
      else
        'inList': {'col': 'owner_id', 'arr': group},
    });
    if (res['error'] != null) return {};
    return (res['data'] as List? ?? [])
        .map((e) => ((e as Map)['target_uid'] ?? '').toString())
        .where((s) => s.isNotEmpty)
        .toSet();
  }

  /// 关注 / 取关。[follow] 为目标状态，返回实际生效状态。
  static Future<bool> setFollow(String targetUid, bool follow) async {
    final uid = appState.cloudUid ?? '';
    if (uid.isEmpty || targetUid.isEmpty || targetUid == uid) return false;
    if (follow) {
      final r = await CloudData.dbInsert({
        'table': 'follows',
        'row': {'target_uid': targetUid},
      });
      return r['error'] == null;
    }
    final r = await CloudData.dbDelete({
      'table': 'follows',
      'match': {'target_uid': targetUid, 'owner_id': uid},
    });
    return r['error'] == null;
  }

  /// 关注数 / 粉丝数（按账号组统计）。
  static Future<(int, int)> followCounts() async {
    final uid = appState.cloudUid ?? '';
    if (uid.isEmpty) return (0, 0);
    final group = _group.where((e) => e.isNotEmpty).toList();
    if (group.isEmpty) return (0, 0);
    final res = await CloudData.dbSelect({'table': 'follows'});
    if (res['error'] != null) return (0, 0);
    var following = 0;
    var followers = 0;
    for (final e in (res['data'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(e as Map);
      final owner = (m['owner_id'] ?? '').toString();
      final target = (m['target_uid'] ?? '').toString();
      if (group.contains(owner)) following++;
      if (group.contains(target)) followers++;
    }
    return (following, followers);
  }

  /// 评论列表（倒序取回后按时间正序展示）。
  static Future<List<Comment>> comments(int noteId) async {    final res = await CloudData.dbSelect({
      'table': 'comments',
      'eq': {'note_id': noteId},
      'order': 'created_at',
      'asc': true,
      'limit': 100,
    });
    if (res['error'] != null) return [];
    return (res['data'] as List? ?? []).map((e) {
      final r = Map<String, dynamic>.from(e as Map);
      final uid = (r['owner_id'] ?? '').toString();
      final name = ((r['owner_name'] ?? '') as String).isEmpty
          ? '用户'
          : (r['owner_name'] as String);
      return Comment.fromJson({
        'uid': uid,
        'name': name,
        'text': (r['content'] ?? '').toString(),
        'time': friendlyTime(r['created_at']?.toString()),
      });
    }).toList();
  }

  /// 改名后回填自己所有作品与评论的署名快照。
  /// 昵称是账号级属性（小红书式）：一处改名，全站署名跟随。
  /// notes/comments 都有 owner_id = auth.uid() 的本人 UPDATE 策略，可安全批量改。
  static Future<void> renameOwnerName(String name) async {
    final uid = appState.cloudUid;
    if (uid == null || uid.isEmpty || name.isEmpty) return;
    await Future.wait([
      CloudData.dbUpdateWhere({
        'table': 'notes',
        'match': {'owner_id': uid},
        'patch': {'owner_name': name},
      }),
      CloudData.dbUpdateWhere({
        'table': 'comments',
        'match': {'owner_id': uid},
        'patch': {'owner_name': name},
      }),
    ]);
  }

  static Future<bool> addComment(int noteId, String text) async {
    final r = await CloudData.dbInsert({
      'table': 'comments',
      'row': {
        'note_id': noteId,
        'content': text,
        'owner_name': appState.displayName,
      },
    });
    return r['error'] == null;
  }

  /// 删除自己的评论。
  static Future<bool> deleteComment(int commentId) async {
    final r = await CloudData.dbDelete(
        {'table': 'comments', 'id': commentId});
    return r['error'] == null;
  }

  /// 发布。返回新帖 id（失败 null）。
  /// 审核流：AI 托管开 → 先 pending，插入后异步 AI 审；
  /// AI 关 → 直接 approved。
  static Future<int?> publish({
    required String kind,
    required String title,
    required String content,
    String? url,
    String? coverPath,
    List<String> mediaPaths = const [],
    List<String> tags = const [],
  }) async {
    final r = await CloudData.dbInsert({
      'table': 'notes',
      'row': {
        'kind': kind,
        'title': title,
        'content': content,
        'owner_name': appState.displayName,
        'status': 'pending',
        if (url != null && url.isNotEmpty) 'url': url,
        if (coverPath != null) 'cover_path': coverPath,
        if (mediaPaths.isNotEmpty) 'media': mediaPaths,
        if (tags.isNotEmpty) 'tags': tags,
      },
    });
    if (r['error'] != null) return null;
    final rows = r['data'] as List?;
    if (rows == null || rows.isEmpty) return null;
    final id = (Map<String, dynamic>.from(rows.first as Map))['id'] as int;
    // 异步审核（不阻塞发布 UI；AI 关闭时秒变 approved）
    ReviewService.reviewAfterPublish(id, title, content);
    return id;
  }

  /// 编辑自己的帖子（RLS 只允许本人）。
  /// 编辑后内容重审：AI 开 → pending 重新审；AI 关 → 直接放行。
  static Future<bool> updateNote(int id,
      {required String title,
      required String content,
      String? kind,
      String? url,
      String? coverPath,
      List<String>? mediaPaths}) async {
    final r = await CloudData.dbUpdate({
      'table': 'notes',
      'id': id,
      'patch': {
        'title': title,
        'content': content,
        'status': 'pending',
        if (kind != null) 'kind': kind,
        if (url != null) 'url': url,
        if (coverPath != null) 'cover_path': coverPath,
        if (mediaPaths != null) 'media': mediaPaths,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    });
    if (r['error'] != null) return false;
    final rows = r['data'] as List?;
    final ok = rows != null && rows.isNotEmpty;
    if (ok) ReviewService.reviewAfterPublish(id, title, content);
    return ok;
  }

  /// 删除自己的帖子（评论/点赞级联）。
  static Future<bool> deleteNote(int id) async {
    final r = await CloudData.dbDelete({'table': 'notes', 'id': id});
    if (r['error'] != null) return false;
    final rows = r['data'] as List?;
    return rows != null && rows.isNotEmpty;
  }

  /// 上传媒体文件，返回存储路径（失败 null）。
  ///
  /// [idemKey] 非空时（发件箱补传），路径由幂等键决定：重传覆盖同一对象，
  /// 断网重试不会产生重复副本。
  static Future<String?> uploadMedia(List<int> bytes, String name,
      String contentType,
      {String? idemKey, int index = 0}) async {
    final uid = appState.cloudUid ?? 'anon';
    final ext = name.contains('.') ? name.split('.').last : 'jpg';
    final String path;
    if (idemKey != null && idemKey.isNotEmpty) {
      path = 'shared/$uid/notes/${idemKey}_$index.$ext';
    } else {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final rand = (bytes.length ^ ts) & 0xFFFF;
      path = 'shared/$uid/notes/${ts}_$rand.$ext';
    }
    final r = await CloudData.storageUpload({
      'path': path,
      'bytes': bytes,
      'contentType': contentType,
    });
    if (r['error'] != null) return null;
    return path;
  }

  /// 发件箱防重复插入：查我名下是否已有媒体路径以 [idemKey]_ 开头的帖子。
  /// 断网补传中途崩溃后重启，命中即视为已发布，直接绑定该帖 id。
  static Future<int?> findPublishedByIdemKey(String idemKey) async {
    if (idemKey.isEmpty) return null;
    final res = await CloudData.dbSelect({
      'table': 'notes',
      'columns': 'id,media',
      'inList': {'col': 'owner_id', 'arr': _group.toList()},
      'limit': 200,
    });
    if (res['error'] != null) return null;
    for (final e in (res['data'] as List? ?? [])) {
      final r = Map<String, dynamic>.from(e as Map);
      final media = (r['media'] as List? ?? const [])
          .map((x) => x.toString())
          .where((x) => x.contains('${idemKey}_'))
          .toList();
      if (media.isNotEmpty) {
        final id = int.tryParse(r['id'].toString());
        if (id != null) return id;
      }
    }
    return null;
  }

  /// 便捷：把 Note 列表转 JSON（调试用）。
  static String debugJson(List<Note> notes) =>
      jsonEncode(notes.map((n) => n.id).toList());

  /// 消息页互动流：别人对我作品的点赞与评论，时间倒序。
  /// 项结构：{type: like|comment, name, text, noteId, noteTitle, time}
  static Future<List<Map<String, dynamic>>> interactions() async {
    final uid = appState.cloudUid ?? '';
    if (uid.isEmpty) return [];
    // 我的作品（账号组聚合：绑定身份名下的内容也算我的）
    final mine = await CloudData.dbSelect({
      'table': 'notes',
      'columns': 'id,title,owner_name',
      'inList': {'col': 'owner_id', 'arr': _group.toList()},
      'limit': 100,
    });
    if (mine['error'] != null) return [];
    final mineRows = (mine['data'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (mineRows.isEmpty) return [];
    final titleOf = <String, String>{};
    final selfNames = <String>{};
    for (final r in mineRows) {
      titleOf[r['id'].toString()] = (r['title'] ?? '').toString();
      selfNames.add(((r['owner_name'] ?? '')).toString());
    }
    final myIds = titleOf.keys.toSet();
    final group = _group;

    // 他人点赞
    final items = <Map<String, dynamic>>[];
    final likes = await CloudData.dbSelect({
      'table': 'note_likes',
      'order': 'created_at',
      'asc': false,
      'limit': 200,
    });
    if (likes['error'] == null) {
      for (final e in (likes['data'] as List? ?? [])) {
        final r = Map<String, dynamic>.from(e as Map);
        final nid = r['note_id'].toString();
        if (!myIds.contains(nid) || group.contains((r['owner_id'] ?? '').toString())) {
          continue;
        }
        items.add({
          'type': 'like',
          'name': ((r['owner_name'] ?? '') as String?)?.isNotEmpty == true
              ? r['owner_name']
              : '圈友',
          'text': '赞了你的作品「${titleOf[nid]}」',
          'noteId': nid,
          'noteTitle': titleOf[nid] ?? '',
          'time': friendlyTime(r['created_at']?.toString()),
          'at': (r['created_at'] ?? '').toString(),
        });
      }
    }
    // 他人评论
    final comments = await CloudData.dbSelect({
      'table': 'comments',
      'order': 'created_at',
      'asc': false,
      'limit': 200,
    });
    if (comments['error'] == null) {
      for (final e in (comments['data'] as List? ?? [])) {
        final r = Map<String, dynamic>.from(e as Map);
        final nid = r['note_id'].toString();
        if (!myIds.contains(nid) || group.contains((r['owner_id'] ?? '').toString())) {
          continue;
        }
        items.add({
          'type': 'comment',
          'name': ((r['owner_name'] ?? '') as String?)?.isNotEmpty == true
              ? r['owner_name']
              : '圈友',
          'text': '评论了你的作品「${titleOf[nid]}」：${r['content'] ?? ''}',
          'noteId': nid,
          'noteTitle': titleOf[nid] ?? '',
          'time': friendlyTime(r['created_at']?.toString()),
          'at': (r['created_at'] ?? '').toString(),
        });
      }
    }
    items.sort((a, b) => (b['at'] as String).compareTo(a['at'] as String));
    if (items.length > 100) items.removeRange(100, items.length);
    return items;
  }
}
