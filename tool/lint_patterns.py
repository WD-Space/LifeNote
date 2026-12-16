#!/usr/bin/env python3
"""反模式扫描：把已踩过的丝滑坑固化成可重复检查。"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASELINE = ROOT / "e2e" / "baseline" / "checks.json"


def read(path: str) -> str:
    p = ROOT / path
    return p.read_text(encoding="utf-8") if p.exists() else ""


def block(text: str, start_marker: str) -> str:
    i = text.find(start_marker)
    if i < 0:
        return ""
    j = text.find("\n  }", i)
    return text[i : j + 5 if j >= 0 else len(text)]


def rule(name: str, hit: bool, detail: str = "") -> dict:
    return {"rule": name, "hit": bool(hit), "detail": detail}


def collect() -> list[dict]:
    detail = read("lib/screens/note_detail.dart")
    theme = read("lib/theme.dart")
    lightbox = read("lib/widgets/image_lightbox.dart")
    feed = read("lib/screens/feed_home.dart")
    card = read("lib/widgets/note_card.dart")
    shell = read("lib/app_shell.dart")
    cloud_web = read("lib/cloud_platform_web.dart")
    app_view = read("lib/screens/app_view.dart")
    message = read("lib/screens/message.dart")
    notify = read("lib/screens/notify.dart")
    profile = read("lib/screens/profile.dart")
    search = read("lib/screens/search.dart")
    waterfall = read("lib/widgets/waterfall.dart")
    index_html = read("web/index.html")
    auth = read("lib/screens/auth.dart")
    app_shell_src = read("lib/app_shell.dart")
    mac_shell = read("tool/macos_wrapper/main.swift")
    app_state_src = read("lib/app_state.dart")
    device_frame = read("lib/device_frame.dart")
    settings = read("lib/screens/settings.dart")
    publish_src = read("lib/screens/publish.dart")
    cloud_repo_src = read("lib/cloud_repo.dart")
    bridge_web = read("lib/local/local_bridge_web.dart")
    outbox_src = read("lib/local/outbox.dart")
    ai_settings = read("lib/screens/ai_settings.dart")
    channel_src = read("lib/screens/channel.dart")
    app_shell_src = read("lib/app_shell.dart")
    message_src = read("lib/screens/message.dart")
    discover_src = read("lib/screens/discover.dart")
    collage_src = read("lib/widgets/media_collage.dart")
    ai_writing = read("lib/services/ai_writing_service.dart")
    ai_client = read("lib/services/ai_client.dart")
    ai_config_src = read("lib/services/ai_config.dart")
    brand_src = "\n".join(read(p) for p in (
        "pubspec.yaml", "web/index.html", "web/manifest.json",
        "lib/main.dart", "lib/app_shell.dart", "lib/screens/settings.dart",
        "lib/screens/auth.dart", "lib/screens/ai_settings.dart",
        "lib/screens/message.dart", "lib/screens/site_blocked.dart",
        "lib/screens/legal.dart", "lib/widgets/text_card_canvas.dart",
        "lib/services/ai_writing_service.dart",
        "tool/macos_wrapper/Info.plist", "tool/macos_wrapper/main.swift",
    ))

    out: list[dict] = []
    out.append(rule(
        "cover_inline_tween",
        bool(re.search(r"TweenAnimationBuilder<double>\([\s\S]{0,500}?Tween\(", detail)),
        "详情页头图内联 Tween，rebuild 会重播动画",
    ))
    height_null_hits = []
    for m in re.finditer(r"QAsyncImage\([\s\S]{0,800}?height:\s*null", detail):
        window = detail[m.start() : m.start() + 1400]
        if "skeletonHeight" not in window:
            height_null_hits.append(m)
    out.append(rule(
        "intro_height_null",
        bool(height_null_hits),
        "正文图无占位高度，加载后 CLS",
    ))

    for label, text in (("theme", theme), ("lightbox", lightbox)):
        for m in re.finditer(r"Image\.network\(", text):
            window = text[m.start() : m.start() + 700]
            if "cacheWidth" not in window:
                out.append(rule(f"image_no_cache:{label}", True, "Image.network 未设置 cacheWidth"))
                break

    sw = block(feed, "void _switchTab(int i)")
    out.append(rule("switch_tab_clear", "_notes = []" in sw, "切换关注/推荐时立即清空列表"))

    eh = block(card, "static double estimateHeight(")
    out.append(rule("estimate_height_82", "+ 82" in eh, "瀑布流估高写死 82"))

    ot = block(detail, "void _onTextChanged()")
    out.append(rule(
        "comment_text_setstate",
        "setState(() {})" in ot or "setState(() {});" in ot,
        "评论输入每字符无条件 setState 整页",
    ))

    out.append(rule("tab_not_kept", "IndexedStack" not in shell, "主 Tab 未常驻，往返会重建"))

    sk = block(theme, "class _QSkeletonState")
    out.append(rule("skeleton_repeat", "..repeat()" in sk, "每个骨架独立 repeat ticker"))

    out.append(rule("loader_bg_mismatch", "background:#F7F7F9" in index_html, "启动 loader 底色与 kBg 不一致"))

    # P1 / P2 的固化断言：确保后续改动不把这些修复退回去。
    out.append(rule(
        "search_fixed_sizedbox",
        bool(re.search(r"SizedBox\([\s\S]{0,200}?height:\s*NoteCard\.estimateHeight", search)),
        "搜索结果外层固定估高 SizedBox，卡片底部留白",
    ))
    out.append(rule("lightbox_no_precache", "precacheImage" not in lightbox, "lightbox 未预加载相邻图"))
    out.append(rule("feed_no_load_guard", "_loadSeq" not in feed, "关注/推荐快切无竞态保护"))
    out.append(rule("waterfall_no_lazy", "SizedBox(height: h)" not in waterfall, "瀑布流未做离屏占位"))
    out.append(rule(
        "video_cover_empty_gallery",
        "videoCover" in detail and "_openVideo" not in detail,
        "视频封面点击仍走图片画廊（gallery 排除视频会落空），应直接弹播放器 _openVideo",
    ))
    out.append(rule(
        "app_view_bottom_address",
        "地址：" in app_view and "SnackBar" in app_view,
        "应用内页用底部 SnackBar 展示地址，遮挡内嵌页面",
    ))
    out.append(rule(
        "app_view_iframe_unbounded",
        "SizedBox.expand(child: IframeBox" not in app_view,
        "iframe 未显式撑满剩余高度，内嵌页面展示不全",
    ))
    out.append(rule(
        "guest_message_leak",
        "_needLogin" not in message,
        "未登录/演示态仍展示假会话或假未读角标",
    ))
    out.append(rule(
        "guest_notify_leak",
        "needLogin" not in notify,
        "未登录/演示态仍展示假通知",
    ))
    out.append(rule(
        "guest_profile_leak",
        "_needLogin" not in profile,
        "未登录/演示态仍展示假获赞、假粉丝或个人笔记",
    ))
    out.append(rule(
        "oauth_local_deadend",
        "origin.startsWith('https://')" not in cloud_web,
        "本地/自定义 scheme 仍会跳 OAuth，落到无返回的平台错误页",
    ))
    # 协议入口：《用户协议》《隐私政策》必须可点击并路由到协议页
    out.append(rule(
        "legal_links_not_clickable",
        "const Text('《用户协议》'" in auth or "const Text('《隐私政策》'" in auth,
        "协议文字仍是纯 Text，点击无响应",
    ))
    out.append(rule(
        "legal_route_missing",
        "case 'legal'" not in app_shell_src,
        "协议页未注册路由，点击协议会落到首页",
    ))
    # 桌面壳：默认必须加载线上正式域名，否则验证码/OAuth 被 CORS 拦截
    out.append(rule(
        "mac_shell_local_by_default",
        'let url = URL(string: Self.localURL)' in mac_shell
        or 'URL(string: "quanzi://local/index.html' in mac_shell,
        "macOS 壳默认加载自定义 scheme，云登录会被 CORS 拦截",
    ))
    out.append(rule(
        "mac_shell_no_edit_menu",
        '#selector(NSText.paste(_:))' not in mac_shell,
        "macOS 壳缺主菜单粘贴项，Cmd+V 失效",
    ))
    out.append(rule(
        "guest_unread_leak",
        "unread = demoMode ? 0 : (m['unread'] ?? 0)" in app_state_src,
        "游客 init 会读 mock 假未读数，消息角标显示虚假消息",
    ))
    # 桌面宽屏：DeviceFrame 必须放行真实宽度，否则 AppShell 的宽屏判断永远 false
    out.append(rule(
        "desktop_phone_frame",
        "SizedBox.expand(child: child)" not in device_frame
        or "screenW >= desktopBreakpoint" not in device_frame,
        "桌面宽屏仍套 430px 手机壳，大屏空间被浪费",
    ))
    # 桌面顶栏：AppShell 宽屏分支必须有顶栏，否则宽屏缺全局导航
    out.append(rule(
        "desktop_no_topbar",
        "_desktopTopBar()" not in shell,
        "桌面宽屏缺顶栏，信息架构不完整",
    ))
    # 瀑布流列数：必须按宽度动态算，不能写死 2 列
    out.append(rule(
        "waterfall_fixed_2col",
        "final cols = <List<Widget>>[[], []];" in waterfall,
        "瀑布流写死两列，宽屏无法利用空间",
    ))
    # 管理后台：入口必须在设置页，且不残留在「我」主页
    out.append(rule(
        "admin_entry_on_profile",
        "onTap: () => appState.push('admin')" in profile,
        "管理后台入口仍在「我」主页，应只留在设置页且管理员可见",
    ))

    # —— 单机优先（P0-P3）——
    # macOS 壳必须实现 runOpenPanel：否则网页 <input type=file> 永久挂起，
    # 发布页「添加图片」点击没反应。
    out.append(rule(
        "mac_shell_no_open_panel",
        "runOpenPanelWith" not in mac_shell or "uiDelegate" not in mac_shell,
        "macOS 壳缺 runOpenPanel/uiDelegate，网页选图永久挂起（添加图片没反应）",
    ))
    # 本地桥必须注册：单机能力（选文件/本地笔记/发件箱）全靠它
    out.append(rule(
        "mac_shell_no_bridge",
        'quanziBridge' not in mac_shell,
        "macOS 壳缺本地桥 quanziBridge，单机模式失效",
    ))
    # quanzi://media 响应必须带 CORS 头：壳默认加载 https 页面，
    # fetch quanzi:// 属跨源，缺 Access-Control-Allow-Origin 图片全回显失败
    out.append(rule(
        "mac_shell_media_no_cors",
        "Access-Control-Allow-Origin" not in mac_shell,
        "macOS 壳 quanzi://media 响应缺 CORS 头，https 页面 fetch 本地媒体被浏览器拦截",
    ))
    # 媒体选择空结果不许静默
    out.append(rule(
        "pick_media_silent_null",
        "没有选择文件，或当前环境不支持选图" not in publish_src,
        "选图为空时静默返回，用户点了没反应",
    ))
    # AI 标题假文案不得回归
    out.append(rule(
        "fake_ai_title",
        "藏在巷子里的宝藏小店" in publish_src,
        "AI 标题仍是本地随机假文案，应走客户端自配置模型",
    ))
    # —— AI 能力必须是客户端自配置，不得回退到平台托管 AI ——
    out.append(rule(
        "ai_platform_managed",
        any(s in settings + ai_writing + publish_src for s in (
            "WorkBuddy 平台提供", "免密钥大模型，无需自己申请", "未开通 AI 能力")),
        "AI 文案又写成平台提供/免密钥，应改回用户自己的模型配置",
    ))
    out.append(rule(
        "ai_client_config_missing",
        not ai_settings or "aiSettings" not in app_state_src or
        "aiSettings" not in app_shell_src,
        "设置页缺 AI 配置入口或路由，用户无法填自己的模型",
    ))
    out.append(rule(
        "ai_no_native_http",
        'case "httpRequest"' not in mac_shell or "httpRequest" not in bridge_web,
        "macOS 壳缺原生 HTTP 桥，配置第三方模型会被 CORS 拦死",
    ))
    out.append(rule(
        "ai_key_uploaded",
        "CloudData" in ai_config_src or "CloudData" in ai_client,
        "AI 配置/请求又接回云端，用户密钥可能离开本机",
    ))
    out.append(rule(
        "ai_publish_no_redirect",
        "_ensureAiReady" not in publish_src or
        "appState.push('aiSettings')" not in publish_src,
        "发布页 AI 未配置时没引导到设置页，用户不知道去哪配置",
    ))
    # 用户可见品牌必须统一为「生活笔记」，旧名只允许留在内部标识/数据目录
    out.append(rule(
        "old_brand_visible",
        "圈子" in brand_src,
        "用户可见位置仍残留旧品牌「圈子」，应统一为「生活笔记」",
    ))
    # 上传路径必须支持幂等键：断网补传去重
    out.append(rule(
        "upload_not_idempotent",
        "idemKey" not in cloud_repo_src,
        "uploadMedia 未用幂等键命名，发件箱重试会重复上传副本",
    ))
    # Web 桥实现不得 import dart:io（壳内跑的是 Web 构建）
    out.append(rule(
        "bridge_web_import_io",
        "dart:io" in bridge_web,
        "local_bridge_web 误引 dart:io，Web 构建会编译失败",
    ))
    # 发件箱必须有失败退避与防重复插入
    out.append(rule(
        "outbox_no_backoff",
        "nextAttemptAt" not in outbox_src or "findPublished" not in outbox_src,
        "发件箱缺退避或防重复插入，断网补传不可靠",
    ))

    # —— 发布页媒体区（小红书式）——
    # 默认必须是一行横滑 + 拖拽排序，不能回退成整片平铺网格
    out.append(rule(
        "publish_media_no_horizontal_reorder",
        "ReorderableListView.builder" not in publish_src or
        "scrollDirection: Axis.horizontal" not in publish_src,
        "发布页媒体区回退成平铺网格：缺一行横滑与拖拽排序",
    ))
    # 媒体区必须在标题/正文之前，话题入口才不会被图片墙顶到很下面
    out.append(rule(
        "publish_media_after_text",
        publish_src.find("_mediaSection(),") > publish_src.find("hintText: _kind ==") > 0,
        "媒体区又排到标题正文之后，加话题要翻过整片图片墙",
    ))
    # 视频封面能力：壳抽帧 + 发布页封面入口，缺一不可
    out.append(rule(
        "video_cover_picker_missing",
        'case "videoFrames"' not in mac_shell or
        "_openCoverPicker" not in publish_src,
        "视频封面设置链路缺失：壳抽帧或发布页封面入口被删",
    ))
    # 小红书式分开入口：上传视频 / 上传图文不能合并回一个「生活」
    out.append(rule(
        "publish_entries_merged",
        not re.search(r"_kindChip\(\s*'上传视频'", publish_src) or
        not re.search(r"_kindChip\(\s*'上传图文'", publish_src),
        "上传视频与上传图文入口又合并了，应像小红书分开",
    ))
    # 视频发布必须有显式的「设置封面」卡片，不能只藏在缩略图角标里
    out.append(rule(
        "publish_video_cover_card_missing",
        "Widget _videoCoverCard()" not in publish_src,
        "视频发布页缺显式设置封面卡片（默认第一帧 + 抽帧横滑）",
    ))
    # 单机优先：仅本机发布入口不得丢
    out.append(rule(
        "publish_local_scope_lost",
        "_setScope('local')" not in publish_src,
        "仅本机发布入口被删，单机优先能力丢失",
    ))
    # 小红书创作平台：空状态大卡片 + 预览双 tab + 智能标题紧贴标题行
    out.append(rule(
        "publish_xhs_details_lost",
        "文字配图" not in publish_src or
        "_previewTabButton('cover'" not in publish_src or
        "智能标题" not in publish_src,
        "小红书式发布细节回退：空状态文字配图 / 封面预览 tab / 智能标题入口被删",
    ))

    # 频道式布局：首页「关注」位已升级为「频道」tab（对齐 TG 的订阅源信息流）
    out.append(rule(
        "channel_tab_lost",
        "labels: const ['频道', '推荐']" not in feed or
        "return const ChannelScreen();" not in feed,
        "首页「频道」tab 被删或没有渲染频道流，订阅源入口丢失",
    ))
    out.append(rule(
        "channel_follow_lost",
        "_toggleFollow(" not in channel_src or
        "CloudRepo.setFollow(" not in channel_src,
        "频道关注动作被删，应写真实 follows 表",
    ))
    out.append(rule(
        "channel_duplicate_in_discover",
        "ChannelScreen" in discover_src,
        "频道重复出现在发现页：发现应专注 Agent 应用，频道只在首页",
    ))
    out.append(rule(
        "message_focus_lost",
        "const ChannelScreen()" in message_src,
        "频道混入了消息页：消息应专注人与人的对话与通知",
    ))
    out.append(rule(
        "channel_collage_lost",
        "class MediaCollage" not in collage_src or
        "MediaCollage(" not in channel_src,
        "频道媒体拼贴网格被删",
    ))
    out.append(rule(
        "channel_date_pill_lost",
        "_datePill(" not in channel_src,
        "频道日期胶囊分组被删",
    ))
    # 频道资料页（媒体库）：频道头可点入、路由注册、密集网格、三 Tab 不得回归。
    out.append(rule(
        "channel_profile_lost",
        "class ChannelProfileScreen" not in channel_src or
        "MediaLibraryGrid(" not in channel_src,
        "频道资料页媒体库被删",
    ))
    out.append(rule(
        "channel_profile_route_lost",
        "case 'channelProfile'" not in app_shell_src,
        "频道资料页路由未注册",
    ))
    out.append(rule(
        "channel_profile_header_lost",
        "'channelProfile', c" not in channel_src,
        "频道详情顶部频道头无法进入资料页",
    ))
    out.append(rule(
        "channel_media_duration_fabricated",
        "00:00" in channel_src or "'00:" in channel_src,
        "频道媒体库时长角标疑似写死假数据，应读真实时长",
    ))
    # 首页频道 tab 只展示频道目录；频道内部才展开消息流。
    out.append(rule(
        "channel_feed_not_author_list",
        "ChannelDirectory(channels: channels)" not in channel_src or
        "ChannelFeed(notes: c.notes, showChannelIdentity: false)" not in channel_src,
        "首页频道 tab 应是频道目录，进入频道后才展开消息流",
    ))

    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json-out", default=None)
    args = ap.parse_args()

    issues = collect()
    known: list[str] = []
    if BASELINE.exists():
        try:
            known = json.loads(BASELINE.read_text(encoding="utf-8")).get("known_patterns", [])
        except Exception:
            known = []

    for item in issues:
        item["known"] = item["rule"] in known
    fresh = [i for i in issues if i["hit"] and not i["known"]]

    report = {
        "all": issues,
        "known": [i for i in issues if i["hit"] and i["known"]],
        "fresh": fresh,
        "passed": not fresh,
    }
    text = json.dumps(report, ensure_ascii=False, indent=2)
    print(text)
    if args.json_out:
        pathlib.Path(args.json_out).write_text(text, encoding="utf-8")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
