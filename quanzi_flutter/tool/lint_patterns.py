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
    index_html = read("web/index.html")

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
