#!/usr/bin/env bash
# 构建 Web 发布版并同步到 site_publish/。
# 云服务配置只在这里维护：publishableKey 手抄过一次前缀（wbpk_）漏字符，
# 会导致云客户端 init 失败、登录与授权按钮全部静默无响应。
set -euo pipefail
cd "$(dirname "$0")/.."

flutter build web --release \
  --dart-define=QZ_DEMO=0 \
  --dart-define=WB_ENDPOINT=https://lifenote-community.app.workbuddy.host \
  --dart-define=WB_PUBLISHABLE_KEY=wbpk_GwpOmmAmFBxUNFE6QRN5MI_AqsyndUR7tyE2cfljn82maP24kR7c5BE \
  --dart-define=WB_OAUTH_RELAY=https://www.workbuddy.cn/v2/as/genie-baas/oauth \
  --dart-define=WB_SITE_ALLOWLIST='lifenote-community.app.workbuddy.host,2117573896260444160.app.workbuddy.host,*.workbuddy.host,*.com,*.cn'

rsync -a --delete build/web/ site_publish/

# —— 瘦身：本项目固定 canvaskit + dart2js，其余渲染器变体与调试符号永远不会被请求 ——
rm -f site_publish/canvaskit/*.symbols
rm -rf site_publish/canvaskit/webparagraph
rm -f site_publish/canvaskit/wimp.wasm site_publish/canvaskit/wimp.js \
      site_publish/canvaskit/skwasm.wasm site_publish/canvaskit/skwasm.js \
      site_publish/canvaskit/skwasm_heavy.wasm site_publish/canvaskit/skwasm_heavy.js

# —— 带 gzip 的静态服务：平台默认的 http.server 不压缩，首屏平白多传 6MB 以上 ——
cp tool/web_server.py site_publish/web_server.py

# —— 注入构建号：index.html 里的 __QZ_BUILD__ 换成「代码 + 启动页 + 封面 + 媒体」的联合哈希。
# 前端靠它判断「发版了」并主动清掉旧 Service Worker，否则用户刷新也还是旧界面。
# 注意必须覆盖静态资源：只算 main.dart.js 时，改了 index.html 或换封面构建号不变，
# 老用户命中 SW 缓存会拿不到修复（本次就踩到：字体落位修复 + LinkTrack 换封面都不触发更新）。
# 哈希取注入前（__QZ_BUILD__ 还是占位符）的 index.html，避免自指循环。
BUILD_ID=$(python3 - <<'PY'
import hashlib, pathlib
h = hashlib.sha1()
for p in [pathlib.Path('site_publish/main.dart.js'),
          pathlib.Path('site_publish/index.html')]:
    h.update(p.read_bytes())
for d in ['covers', 'media']:
    for p in sorted(pathlib.Path('site_publish', d).glob('*')):
        if p.is_file():
            h.update(p.name.encode())
            h.update(p.read_bytes())
print(h.hexdigest()[:12])
PY
)
python3 - "$BUILD_ID" <<'PY'
import pathlib, sys
bid = sys.argv[1]
p = pathlib.Path('site_publish/index.html')
s = p.read_text(encoding='utf-8')
if "'__QZ_BUILD__'" not in s:
    raise SystemExit('index.html 缺少 __QZ_BUILD__ 占位符')
p.write_text(s.replace("'__QZ_BUILD__'", "'%s'" % bid), encoding='utf-8')
print('构建号', bid)
PY

echo "构建完成 → site_publish/（$(du -sh site_publish | cut -f1)）"
