/// 云端可达性标记。
///
/// 独立成文件，避免 app_state ↔ cloud_data 的循环依赖。
///
/// 背景：云服务对 Origin 做**精确匹配**——应用只绑定一个预留域名，
/// 其他域名（局域网 IP、自己的 .com 域名）访问时，云端 REST 接口会被浏览器
/// 按 CORS 拦掉，读请求直接失败。此时页面若只等云端数据，就会一直停在空骨架屏。
/// 标记为「不可达」后，前端自动降级到本地种子数据：界面完整可逛，
/// 只是内容来自本地、登录与发布不可用。
library;

class CloudHealth {
  CloudHealth._();

  /// 最近一次读请求是否因网络/CORS 失败
  static bool unreachable = false;
}
