/// 桥接层抽象契约：所有方法均以 JSON 字符串为出入参，
/// 与原生端 Rust 的 C-ABI（rpc_* 函数）以及 Web 演示桩保持一致。
///
/// 之所以统一用 JSON 字符串而非强类型，是为了让原生（dart:ffi 直接读 C 字符串）
/// 与 Web（演示桩）走同一条简单、可验证的通道。Dart 上层再把 JSON 解析成模型。
abstract class Bridge {
  String state();
  String login();
  String onboarding(String interestsJson);
  String logout();
  String feed(String tab);
  String note(String id);
  String comments(String id);
  String toggleLike(String id);
  String toggleCollect(String id);
  String toggleFollow(String authorId);
  String isFollowing(String authorId);

  String events();
  String event(String id);
  String joinEvent(String id);
  String cancelEvent(String id);
  String applyBuddy(String id);
  String publishEvent(String payloadJson);
  String buddies();
  String nearby();
  String toggleIncognito();
  String toggleNearbyFollow(String id);

  String conversations();
  String messages(String convId);
  String sendMessage(String convId, String text);
  String markRead(String convId);

  String notifications();
  String topics();
  String interests();
  String hotSearch();
  String searchHistory();
  String search(String q);
  String profile();
  String achievements();
  String users();
  String publishNote(String title, String body);
  /// 扩展发布：kind = image_text | video | app；app 时 url 为站点地址。
  String publishEx(String kind, String title, String body, String url);
  /// 应用集市：全部类型为 app 的笔记。
  String apps();
}
