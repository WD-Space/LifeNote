/// Web / 无原生库时的演示桩：内嵌与 Rust 内核同源的完整种子数据
/// （由 rust_core 的 dump_seed 工具导出为 seed_data.dart），并在内存中
/// 实现与 Rust store 相同的状态机（登录流 / 点赞 / 报名 / 私信自动回复…），
/// 保证 H5 演示与原生端行为一致。原生端走 bridge_native.dart，由 Rust 计算。
library;

import 'dart:convert';

import 'bridge_base.dart';
import 'seed_data.dart';
import '../config.dart';

class StubBridge implements Bridge {
  late final Map<String, dynamic> _seed =
      jsonDecode(kSeed) as Map<String, dynamic>;

  /// 正式包关掉演示种子后，所有样例内容都读不到；本机内容由 localNoteStore 提供。
  List<dynamic> _seedList(String key) => demoSeedEnabled
      ? (_seed[key] as List<dynamic>? ?? const <dynamic>[])
      : const <dynamic>[];
  Map<String, dynamic> _seedMap(String key) => demoSeedEnabled
      ? ((_seed[key] as Map?) ?? const <String, dynamic>{}).cast<String, dynamic>()
      : const <String, dynamic>{};

  /// 运行时可写入：浏览器演示发布会 insert，正式包从空列表开始。
  late final List<dynamic> _notes = demoSeedEnabled
      ? List<dynamic>.from(_seed['notes'] as List<dynamic>)
      : <dynamic>[];
  List<dynamic> get _users => _seedList('users');
  List<dynamic> get _events => _seedList('events');
  List<dynamic> get _buddies => _seedList('buddies');
  List<dynamic> get _nearby => _seedList('nearby');
  List<dynamic> get _convs => _seedList('conversations');
  Map<String, dynamic> get _messages => _seedMap('messages');
  List<dynamic> get _topics => _seedList('topics');
  List<dynamic> get _hot => _seedList('hotSearch');
  List<dynamic> get _history => _seedList('searchHistory');

  // —— 会话态（与 AppStore 字段一一对应）——
  bool _loggedIn = false;
  String _step = 'login';
  bool _incognito = false;
  final List<String> _joinedEvents = [];
  final List<String> _publishedEvents = [];
  List<String> _interests = [];
  final List<String> _followed = [];
  int _noteSeq = 0;
  int _eventSeq = 0;

  int get _unread =>
      _convs.fold(0, (s, c) => s + ((c['unread'] as num?) ?? 0).toInt());

  String _stateJson() => jsonEncode({
        'loggedIn': _loggedIn,
        'step': _step,
        'incognito': _incognito,
        'joinedEvents': _joinedEvents,
        'publishedEvents': _publishedEvents,
        'interests': _interests,
        'unread': _unread,
      });

  /* ============ 会话 / 引导 ============ */
  @override
  String state() => _stateJson();
  @override
  String login() {
    _loggedIn = true;
    _step = 'onboarding';
    return '{}';
  }

  @override
  String onboarding(String interestsJson) {
    try {
      _interests = (jsonDecode(interestsJson) as List).cast<String>();
    } catch (_) {/* 忽略非法输入 */}
    _step = 'home';
    return '{}';
  }

  @override
  String logout() {
    _loggedIn = false;
    _step = 'login';
    return '{}';
  }

  /* ============ 信息流 ============ */
  @override
  String feed(String tab) {
    List<dynamic> notes;
    switch (tab) {
      case 'follow':
        final mine = _notes
            .where((n) =>
                n['author_id'] == 'u_me' || _followed.contains(n['author_id']))
            .toList();
        // 对齐原型：无关注内容时兜底展示前 6 篇他人笔记，避免空白。
        notes = mine.isNotEmpty
            ? mine
            : _notes.where((n) => n['author_id'] != 'u_me').take(6).toList();
        break;
      case 'samecity':
        notes = _notes.where((n) => n['scope'] == 'samecity').toList();
        break;
      default:
        notes = _notes.where((n) => n['scope'] == 'discover').toList();
    }
    return jsonEncode(notes);
  }

  @override
  String comments(String id) {
    final list = (_seed['comments'] as Map?)?[id] as List?;
    return jsonEncode(list ?? []);
  }

  @override
  String note(String id) {
    for (final n in _notes) {
      if (n['id'] == id) return jsonEncode(n);
    }
    return 'null';
  }

  @override
  String toggleLike(String id) {
    for (final n in _notes) {
      if (n['id'] == id) {
        final liked = !(n['liked'] as bool? ?? false);
        n['liked'] = liked;
        n['likes'] = ((n['likes'] as num?) ?? 0).toInt() + (liked ? 1 : -1);
        return jsonEncode({'likes': n['likes'], 'liked': liked});
      }
    }
    return 'null';
  }

  @override
  String toggleCollect(String id) {
    for (final n in _notes) {
      if (n['id'] == id) {
        final on = !(n['collected_flag'] as bool? ?? false);
        n['collected_flag'] = on;
        return jsonEncode({'toast': on ? '已收藏' : '已取消收藏'});
      }
    }
    return '{"toast":"已收藏"}';
  }

  @override
  String toggleFollow(String authorId) {
    if (_followed.contains(authorId)) {
      _followed.remove(authorId);
      return jsonEncode({'following': false, 'toast': '已取消关注'});
    }
    _followed.add(authorId);
    return jsonEncode({'following': true, 'toast': '已关注'});
  }

  @override
  String isFollowing(String authorId) =>
      jsonEncode({'following': _followed.contains(authorId)});

  /* ============ 同城 / 活动 ============ */
  @override
  String events() => jsonEncode(_events);

  @override
  String event(String id) {
    for (final e in _events) {
      if (e['id'] == id) return jsonEncode(e);
    }
    return 'null';
  }

  @override
  String joinEvent(String id) {
    for (final e in _events) {
      if (e['id'] == id) {
        if (e['status'] == 'ended') return jsonEncode({'toast': '活动已结束'});
        if (e['status'] == 'full' ||
            (e['joined'] as num) >= (e['max_slots'] as num)) {
          return jsonEncode({'toast': '活动已满员'});
        }
        e['joined'] = (e['joined'] as num).toInt() + 1;
        if ((e['joined'] as num) >= (e['max_slots'] as num)) {
          e['status'] = 'full';
        }
        if (!_joinedEvents.contains(id)) _joinedEvents.add(id);
        return jsonEncode({'toast': '报名成功，已加入名单'});
      }
    }
    return '{"toast":"活动不存在"}';
  }

  @override
  String cancelEvent(String id) {
    var removed = false;
    for (var i = 0; i < _joinedEvents.length; i++) {
      if (_joinedEvents[i] == id) {
        _joinedEvents.removeAt(i);
        removed = true;
        break;
      }
    }
    for (final e in _events) {
      if (e['id'] == id && removed) {
        e['joined'] = (e['joined'] as num).toInt() - 1;
        if (e['status'] == 'full') e['status'] = 'open';
      }
    }
    return jsonEncode({'toast': '已取消报名'});
  }

  @override
  String applyBuddy(String id) {
    for (final b in _buddies) {
      if (b['id'] == id) {
        if ((b['joined'] as num) >= (b['max'] as num)) {
          return jsonEncode({'toast': '搭子已满'});
        }
        return jsonEncode({'toast': '已申请加入搭子，已私信发起人'});
      }
    }
    return jsonEncode({'toast': '已申请加入搭子，已私信发起人'});
  }

  @override
  String publishEvent(String payloadJson) {
    Map<String, dynamic> p;
    try {
      p = jsonDecode(payloadJson) as Map<String, dynamic>;
    } catch (_) {
      return '{"id":"e_err"}';
    }
    final id = 'e_me_${++_eventSeq}';
    _events.insert(0, {
      'id': id,
      'title': (p['title'] as String?) ?? '',
      'initiator_id': 'u_me',
      'emoji': '📌',
      'time': (p['time'] as String?) ?? '',
      'deadline': (p['time'] as String?) ?? '',
      'location': (p['location'] as String?) ?? '',
      'district': '',
      'max_slots': (p['maxSlots'] as num?) ?? 0,
      'joined': 0,
      'desc': (p['desc'] as String?) ?? '',
      'status': 'open',
      'tags': ['我的活动'],
      'grad': 'linear-gradient(135deg,#FF9A56,#FF6B35)',
    });
    _publishedEvents.add(id);
    return jsonEncode({'id': id});
  }

  @override
  String buddies() => jsonEncode(_buddies);
  @override
  String nearby() => jsonEncode(_nearby);

  @override
  String toggleIncognito() {
    _incognito = !_incognito;
    return jsonEncode({'toast': _incognito ? '已开启隐身模式' : '已关闭隐身模式'});
  }

  @override
  String toggleNearbyFollow(String id) {
    for (final u in _nearby) {
      if (u['id'] == id) {
        final on = !(u['followed'] as bool? ?? false);
        u['followed'] = on;
        return jsonEncode({'toast': on ? '已关注 ${u['name']}' : '已取消关注'});
      }
    }
    return '{"toast":"用户不存在"}';
  }

  /* ============ 消息 / 私信 ============ */
  @override
  String conversations() => jsonEncode(_convs);

  @override
  String messages(String convId) => jsonEncode(_messages[convId] ?? []);

  @override
  String sendMessage(String convId, String text) {
    final list = _messages.putIfAbsent(convId, () => []);
    list.add({'from': 'Me', 'text': text});
    list.add({'from': 'Them', 'text': '收到～（$text）'});
    for (final c in _convs) {
      if (c['id'] == convId) {
        c['last'] = text;
        c['unread'] = 0;
      }
    }
    return '{}';
  }

  @override
  String markRead(String convId) {
    for (final c in _convs) {
      if (c['id'] == convId) c['unread'] = 0;
    }
    return '{}';
  }

  /* ============ 发现 / 搜索 / 个人 ============ */
  @override
  String notifications() => jsonEncode(_seed['notifications']);
  @override
  String topics() => jsonEncode(_topics);
  @override
  String interests() => jsonEncode(_seed['interests']);
  @override
  String hotSearch() => jsonEncode(_hot);
  @override
  String searchHistory() => jsonEncode(_history);

  @override
  String search(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return '{"notes":[],"users":[],"topics":[]}';
    final notes = _notes.where((n) {
      final title = (n['title'] as String? ?? '').toLowerCase();
      final content = (n['content'] as String? ?? '').toLowerCase();
      final tags = ((n['tags'] as List?) ?? [])
          .map((e) => '$e'.toLowerCase())
          .any((tg) => tg.contains(t));
      return title.contains(t) || content.contains(t) || tags;
    }).toList();
    final users = _users.where((u) {
      final name = (u['name'] as String? ?? '').toLowerCase();
      final desc = (u['desc'] as String? ?? '').toLowerCase();
      return name.contains(t) || desc.contains(t);
    }).toList();
    final topics =
        _topics.where((tp) => (tp['name'] as String? ?? '').contains(q)).toList();
    return jsonEncode({'notes': notes, 'users': users, 'topics': topics});
  }

  @override
  String profile() => jsonEncode(_seed['profile']);
  @override
  String achievements() => jsonEncode(_seed['achievements']);
  @override
  String users() => jsonEncode(_users);

  /* ============ 发布笔记 ============ */
  @override
  String publishNote(String title, String body) =>
      publishEx('image_text', title, body, '');

  @override
  String publishEx(String kind, String title, String body, String url) {
    final emojis = ['🍜', '💪', '📷', '⛺', '🍰', '☕'];
    final id = 'n_me_${++_noteSeq}';
    final isApp = kind == 'app';
    final isVideo = kind == 'video';
    _notes.insert(0, {
      'id': id,
      'author_id': 'u_me',
      'emoji': isApp ? '🧩' : (isVideo ? '🎬' : emojis[_noteSeq % emojis.length]),
      'title': title.isEmpty ? '无标题笔记' : title,
      'likes': 0,
      'collected': 0,
      'comments': 0,
      'tags': isApp ? ['应用', 'Agent'] : ['我的生活'],
      'content': body.isEmpty ? '分享了一些瞬间～' : body,
      'scope': 'discover',
      'grad': 'linear-gradient(135deg,#FF9A56,#FF6B35)',
      'liked': false,
      'collected_flag': false,
      'kind': isApp ? 'app' : (isVideo ? 'video' : 'image_text'),
      'url': url.isEmpty ? null : url,
    });
    return jsonEncode({'id': id});
  }

  @override
  String apps() {
    final list =
        _notes.where((n) => (n['kind'] ?? 'image_text') == 'app').toList();
    return jsonEncode(list);
  }
}

final Bridge bridge = StubBridge();
