/// 原生端桥接：通过 dart:ffi 直接调用 Rust 编译出的 C-ABI 动态库。
/// 安卓打包后会随 APK 提供 libquanzi_core.so；iOS 静态链接进 App；
/// 桌面端（macOS/Linux/Windows）运行时需把对应动态库放到可执行文件同目录。
library;

import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'bridge_base.dart';
import 'bridge_stub.dart' show StubBridge;

/// 对外暴露的桥接实例：原生库加载失败时自动降级为演示桩（开发/测试环境友好）。
Bridge _makeBridge() {
  try {
    return _FfiBridge();
  } catch (_) {
    return StubBridge();
  }
}

final Bridge bridge = _makeBridge();

class _FfiBridge implements Bridge {
  late ffi.DynamicLibrary _lib;
  late void Function(ffi.Pointer<Utf8>) _free;
  late ffi.Pointer<Utf8> Function() _fState;
  late ffi.Pointer<Utf8> Function() _fLogin;
  late void Function(ffi.Pointer<Utf8>) _fOnboarding;
  late ffi.Pointer<Utf8> Function() _fLogout;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fFeed;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fNote;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fComments;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fToggleLike;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fToggleCollect;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fToggleFollow;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fIsFollowing;
  late ffi.Pointer<Utf8> Function() _fEvents;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fEvent;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fJoinEvent;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fCancelEvent;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fApplyBuddy;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fPublishEvent;
  late ffi.Pointer<Utf8> Function() _fBuddies;
  late ffi.Pointer<Utf8> Function() _fNearby;
  late ffi.Pointer<Utf8> Function() _fToggleIncognito;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fToggleNearbyFollow;
  late ffi.Pointer<Utf8> Function() _fConversations;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fMessages;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>) _fSendMessage;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fMarkRead;
  late ffi.Pointer<Utf8> Function() _fNotifications;
  late ffi.Pointer<Utf8> Function() _fTopics;
  late ffi.Pointer<Utf8> Function() _fInterests;
  late ffi.Pointer<Utf8> Function() _fHotSearch;
  late ffi.Pointer<Utf8> Function() _fSearchHistory;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) _fSearch;
  late ffi.Pointer<Utf8> Function() _fProfile;
  late ffi.Pointer<Utf8> Function() _fAchievements;
  late ffi.Pointer<Utf8> Function() _fUsers;
  late ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>) _fPublishNote;
  late ffi.Pointer<Utf8>
      Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>,
          ffi.Pointer<Utf8>) _fPublishEx;
  late ffi.Pointer<Utf8> Function() _fApps;

  _FfiBridge() {
    _lib = _open();
    _free = _lib.lookupFunction<ffi.Void Function(ffi.Pointer<Utf8>),
        void Function(ffi.Pointer<Utf8>)>('rpc_free');
    _fState = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_state');
    _fLogin = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_login');
    _fOnboarding = _lib
        .lookupFunction<OnboardingNative, OnboardingDart>('rpc_onboarding');
    _fLogout = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_logout');
    _fFeed = _lib.lookupFunction<StrStr, StrStr>('rpc_feed');
    _fNote = _lib.lookupFunction<StrStr, StrStr>('rpc_note');
    _fComments = _lib.lookupFunction<StrStr, StrStr>('rpc_comments');
    _fToggleLike = _lib.lookupFunction<StrStr, StrStr>('rpc_toggle_like');
    _fToggleCollect = _lib.lookupFunction<StrStr, StrStr>('rpc_toggle_collect');
    _fToggleFollow = _lib.lookupFunction<StrStr, StrStr>('rpc_toggle_follow');
    _fIsFollowing = _lib.lookupFunction<StrStr, StrStr>('rpc_is_following');
    _fEvents = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_events');
    _fEvent = _lib.lookupFunction<StrStr, StrStr>('rpc_event');
    _fJoinEvent = _lib.lookupFunction<StrStr, StrStr>('rpc_join_event');
    _fCancelEvent = _lib.lookupFunction<StrStr, StrStr>('rpc_cancel_event');
    _fApplyBuddy = _lib.lookupFunction<StrStr, StrStr>('rpc_apply_buddy');
    _fPublishEvent = _lib.lookupFunction<StrStr, StrStr>('rpc_publish_event');
    _fBuddies = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_buddies');
    _fNearby = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_nearby');
    _fToggleIncognito = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_toggle_incognito');
    _fToggleNearbyFollow = _lib.lookupFunction<StrStr, StrStr>('rpc_toggle_nearby_follow');
    _fConversations = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_conversations');
    _fMessages = _lib.lookupFunction<StrStr, StrStr>('rpc_messages');
    _fSendMessage = _lib.lookupFunction<StrStr2, StrStr2>('rpc_send_message');
    _fMarkRead = _lib.lookupFunction<StrStr, StrStr>('rpc_mark_read');
    _fNotifications = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_notifications');
    _fTopics = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_topics');
    _fInterests = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_interests');
    _fHotSearch = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_hot_search');
    _fSearchHistory = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_search_history');
    _fSearch = _lib.lookupFunction<StrStr, StrStr>('rpc_search');
    _fProfile = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_profile');
    _fAchievements = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_achievements');
    _fUsers = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_users');
    _fPublishNote = _lib.lookupFunction<StrStr2, StrStr2>('rpc_publish_note');
    _fPublishEx = _lib.lookupFunction<StrStr4, StrStr4>('rpc_publish_ex');
    _fApps = _lib.lookupFunction<ffi.Pointer<Utf8> Function(),
        ffi.Pointer<Utf8> Function()>('rpc_apps');
  }

  static ffi.DynamicLibrary _open() {
    if (Platform.isAndroid) {
      return ffi.DynamicLibrary.open('libquanzi_core.so');
    }
    if (Platform.isIOS) {
      return ffi.DynamicLibrary.process();
    }
    if (Platform.isMacOS) {
      return ffi.DynamicLibrary.open('libquanzi_core.dylib');
    }
    if (Platform.isLinux) {
      return ffi.DynamicLibrary.open('libquanzi_core.so');
    }
    if (Platform.isWindows) {
      return ffi.DynamicLibrary.open('quanzi_core.dll');
    }
    return ffi.DynamicLibrary.process();
  }

  // 调用无参函数并取回字符串（自动释放 C 字符串）
  String _s0(ffi.Pointer<Utf8> Function() f) {
    final p = f();
    final s = p.toDartString();
    _free(p);
    return s;
  }

  // 调用单参函数
  String _s1(ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>) f, String a) {
    final ca = a.toNativeUtf8();
    final p = f(ca);
    malloc.free(ca);
    final s = p.toDartString();
    _free(p);
    return s;
  }

  // 调用双参函数
  String _s2(
      ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>) f,
      String a,
      String b) {
    final ca = a.toNativeUtf8();
    final cb = b.toNativeUtf8();
    final p = f(ca, cb);
    malloc.free(ca);
    malloc.free(cb);
    final s = p.toDartString();
    _free(p);
    return s;
  }

  @override
  String state() => _s0(_fState);
  @override
  String login() => _s0(_fLogin);
  @override
  String logout() => _s0(_fLogout);
  @override
  String feed(String tab) => _s1(_fFeed, tab);
  @override
  String note(String id) => _s1(_fNote, id);
  @override
  String comments(String id) => _s1(_fComments, id);
  @override
  String toggleLike(String id) => _s1(_fToggleLike, id);
  @override
  String toggleCollect(String id) => _s1(_fToggleCollect, id);
  @override
  String toggleFollow(String authorId) => _s1(_fToggleFollow, authorId);
  @override
  String isFollowing(String authorId) => _s1(_fIsFollowing, authorId);
  @override
  String events() => _s0(_fEvents);
  @override
  String event(String id) => _s1(_fEvent, id);
  @override
  String joinEvent(String id) => _s1(_fJoinEvent, id);
  @override
  String cancelEvent(String id) => _s1(_fCancelEvent, id);
  @override
  String applyBuddy(String id) => _s1(_fApplyBuddy, id);
  @override
  String publishEvent(String payloadJson) => _s1(_fPublishEvent, payloadJson);
  @override
  String buddies() => _s0(_fBuddies);
  @override
  String nearby() => _s0(_fNearby);
  @override
  String toggleIncognito() => _s0(_fToggleIncognito);
  @override
  String toggleNearbyFollow(String id) => _s1(_fToggleNearbyFollow, id);
  @override
  String conversations() => _s0(_fConversations);
  @override
  String messages(String convId) => _s1(_fMessages, convId);
  @override
  String sendMessage(String convId, String text) =>
      _s2(_fSendMessage, convId, text);
  @override
  String markRead(String convId) => _s1(_fMarkRead, convId);
  @override
  String notifications() => _s0(_fNotifications);
  @override
  String topics() => _s0(_fTopics);
  @override
  String interests() => _s0(_fInterests);
  @override
  String hotSearch() => _s0(_fHotSearch);
  @override
  String searchHistory() => _s0(_fSearchHistory);
  @override
  String search(String q) => _s1(_fSearch, q);
  @override
  String profile() => _s0(_fProfile);
  @override
  String achievements() => _s0(_fAchievements);
  @override
  String users() => _s0(_fUsers);
  @override
  String publishNote(String title, String body) =>
      _s2(_fPublishNote, title, body);

  @override
  String publishEx(String kind, String title, String body, String url) {
    final a = kind.toNativeUtf8();
    final b = title.toNativeUtf8();
    final c = body.toNativeUtf8();
    final d = url.toNativeUtf8();
    final p = _fPublishEx(a, b, c, d);
    malloc.free(a);
    malloc.free(b);
    malloc.free(c);
    malloc.free(d);
    final s = p.toDartString();
    _free(p);
    return s;
  }

  @override
  String apps() => _s0(_fApps);

  @override
  String onboarding(String interestsJson) {
    final ca = interestsJson.toNativeUtf8();
    _fOnboarding(ca);
    malloc.free(ca);
    return '{}';
  }
}

typedef StrStr = ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>);
typedef StrStr2 = ffi.Pointer<Utf8> Function(
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef StrStr4 = ffi.Pointer<Utf8> Function(ffi.Pointer<Utf8>,
    ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, ffi.Pointer<Utf8>);
typedef OnboardingNative = ffi.Void Function(ffi.Pointer<Utf8>);
typedef OnboardingDart = void Function(ffi.Pointer<Utf8>);
