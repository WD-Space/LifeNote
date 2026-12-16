/// 云服务 publicConfig —— 构建时通过 --dart-define 注入。
///
/// 值的唯一来源是 `workbuddy_cloud_service` activate 返回的 publicConfig；
/// 源码不保存任何字面量，重新发布时以最新 publicConfig 重新构建即可。
library;

const String kCloudEndpoint = String.fromEnvironment('WB_ENDPOINT');
const String kCloudPublishableKey = String.fromEnvironment(
  'WB_PUBLISHABLE_KEY',
);
const String kOauthRelayBaseUrl = String.fromEnvironment('WB_OAUTH_RELAY');

/// 站点域名「基础放行名单」（逗号分隔，构建时注入）。
///
/// 为什么需要编译期名单：云端 REST 接口本身按 Origin 做 CORS 白名单，
/// 未授权域名连 settings 都读不到，光靠云端配置无法在第一时间拦住。
/// 所以把自有域名在构建期固化，自有域名不依赖任何网络请求即可访问；
/// 其余域名仍以云端白名单（管理端可动态增删）为准。
const String kSiteBaseAllowlist = String.fromEnvironment('WB_SITE_ALLOWLIST');

/// 云社交入口默认关闭；需要云端社区版本时显式设置 QZ_CLOUD_SOCIAL=1。
const bool cloudSocialEnabled = bool.fromEnvironment('QZ_CLOUD_SOCIAL');

/// 演示种子数据：测试默认保留；正式打包显式 QZ_DEMO=0 关掉，
/// 未登录时不再看到样例笔记，离线只读本机空间的真实内容。
const bool demoSeedEnabled =
    bool.fromEnvironment('QZ_DEMO', defaultValue: true);

bool get cloudConfigured =>
    kCloudEndpoint.isNotEmpty && kCloudPublishableKey.isNotEmpty;
