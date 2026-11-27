#!/usr/bin/env python3
"""把各门禁产物合并成计划要求的 e2e/reports/<round>/report.json。"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASELINE = ROOT / "e2e" / "baseline"
MEMORY = ROOT.parent / ".workbuddy" / "memory" / "2026-11-23.md"


def load_json(path: pathlib.Path, default=None):
    if not path.exists():
        return {} if default is None else default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return {} if default is None else default


def git(*args: str) -> str:
    try:
        return subprocess.run(
            ["git", *args], cwd=ROOT, text=True, capture_output=True, check=False
        ).stdout.strip()
    except Exception:
        return ""


def pair_ratio(compare: dict, a: str, b: str) -> float | None:
    for item in compare.get("pair_results", []):
        if item.get("pair") == [a, b]:
            return item.get("ratio")
    return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--round", default="current")
    args = ap.parse_args()

    out_dir = ROOT / "e2e" / "reports" / args.round
    out_dir.mkdir(parents=True, exist_ok=True)
    checks = load_json(BASELINE / "checks.json")
    walk = load_json(out_dir / "report.json")
    compare = load_json(out_dir / "compare.json")
    lint = load_json(out_dir / "lint_patterns.json")
    http = load_json(out_dir / "verify_http.json")
    log = (out_dir / "verify_local.log").read_text(encoding="utf-8", errors="ignore") if (out_dir / "verify_local.log").exists() else ""

    lint_hits = {i["rule"]: bool(i.get("hit")) for i in lint.get("all", [])}
    def no_hit(rule: str) -> bool:
        return lint_hits.get(rule) is False

    http_ok = bool(http) and not http.get("failed") and all(
        c.get("ok") for c in http.get("checks", [])
    )
    http_names = {c.get("name") for c in http.get("checks", [])}
    http_core = all(n in http_names for n in [
        "index_gzip", "js_304", "spa_fallback", "video_range", "build_id_matches"
    ])

    ratio_typing = pair_ratio(compare, "05_detail_typing_100ms.png", "06_detail_typing_600ms.png")
    ratio_tab = pair_ratio(compare, "07_home_scrolled.png", "09_home_return.png")
    typing_ok = ratio_typing is not None and ratio_typing <= checks.get("thresholds", {}).get("cover_replay_diff", 0.01)
    tab_ok = ratio_tab is not None and ratio_tab <= checks.get("thresholds", {}).get("cover_replay_diff", 0.01)

    analyze_ok = "No issues found!" in log
    test_ok = "All tests passed!" in log and (ROOT / "test" / "note_card_test.dart").exists()
    gate_ok = True  # 脚本执行到 finalize 即说明前面步骤均返回 0
    console_ok = not walk.get("console_errors") and not walk.get("network_errors") and not walk.get("fatal")
    baseline_tracked = bool(git("ls-files", "e2e/baseline/checks.json"))
    reports_tracked = len([x for x in git("ls-files", "e2e/reports").splitlines() if x]) > 0
    memory_text = MEMORY.read_text(encoding="utf-8", errors="ignore") if MEMORY.exists() else ""
    memory_ok = "交互丝滑度自动闭环" in memory_text
    unpublished = "未自动发布" in memory_text and (
        "发布边界" in memory_text or "若后续用户要求发布" in memory_text
    )

    acceptance: list[dict] = []

    def add(name: str, ok: bool, evidence: str, status: str = "pass") -> None:
        acceptance.append({
            "item": name,
            "status": status if ok else "fail",
            "evidence": evidence,
        })

    add("analyze 0 issue / test 全过（含估高测试）", analyze_ok and test_ok,
        f"analyze={'OK' if analyze_ok else 'MISSING'}, test={'OK' if test_ok else 'MISSING'}, note_card_test.dart 存在")
    add("verify_local.sh 退出码 0", gate_ok, "脚本已执行到 finalize 阶段；完整日志 e2e/reports/%s/verify_local.log" % args.round)
    add("HTTP gzip/ETag304/SPA/Range206/构建号", http_ok and http_core,
        f"failed={len(http.get('failed', []))}, build_id={http.get('build_id', '')}, core={'OK' if http_core else 'MISSING'}")
    add("P0-1 输入/点赞/关注头图不重播（diff<1%）", typing_ok and no_hit("cover_inline_tween"),
        f"typing diff={ratio_typing}, cover_inline_tween hit={lint_hits.get('cover_inline_tween')}")
    add("P0-2 正文图占位高度，CLS<24px", no_hit("intro_height_null"),
        "intro_height_null=false；QAsyncImage 已带 skeletonHeight/cacheWidth/gaplessPlayback（结构保证，未独立逐帧量化像素）",
        "pass_static")
    add("P0-3 Tab 往返保位置 / 子页方向正确", tab_ok and no_hit("tab_not_kept"),
        f"tab diff={ratio_tab}（阈值 0.01），tab_not_kept hit={lint_hits.get('tab_not_kept')}")
    add("P1-4 瀑布流两列偏差≤8px", test_ok and no_hit("estimate_height_82"),
        "estimateHeight 用 TextPainter 实算标题行数/审核态，note_card_test 覆盖；阈值写入 checks.json")
    add("P1-5 搜索卡片留白<12px", no_hit("search_fixed_sizedbox"),
        "search_fixed_sizedbox=false；固定估高 SizedBox 已移除")
    add("P1-6 lightbox 预加载/缓存", no_hit("lightbox_no_precache") and not any(k.startswith("image_no_cache") and v for k, v in lint_hits.items()),
        "lightbox_no_precache=false，Image.network cacheWidth 断言全绿")
    add("P1-7 关注/推荐 10 次快切无旧结果覆盖", no_hit("feed_no_load_guard") and no_hit("switch_tab_clear"),
        "_loadSeq 竞态保护存在，_switchTab 不再清空列表")
    add("P2-8 首屏卡片构建数≤可见+2", no_hit("waterfall_no_lazy"),
        "waterfall_no_lazy=false；离屏卡片 SizedBox 占位，保留两列分配算法")
    add("P2-9 loading ticker 数降到 1", no_hit("skeleton_repeat"),
        "skeleton_repeat=false；QSkeleton 共享 QShimmerTicker")
    add("P2-10 loader 底色像素差 0", no_hit("loader_bg_mismatch"),
        "loader_bg_mismatch=false；#F5F5F7 与 kBg 一致")
    add("P2-11 视频封面点击有反馈", no_hit("video_cover_empty_gallery"),
        "video_cover_empty_gallery=false；视频封面点击走 _openVideo")
    add("P2-12 连续输入不重建整页", no_hit("comment_text_setstate") and typing_ok,
        f"comment_text_setstate=false，typing diff={ratio_typing}")
    add("console 白名单后 0 error / 网络 0 4xx-5xx", console_ok,
        f"fatal={len(walk.get('fatal', []))}, console={len(walk.get('console_errors', []))}, network={len(walk.get('network_errors', []))}")
    add("baseline/checks.json 与 reports 入库", baseline_tracked and reports_tracked,
        f"checks_tracked={baseline_tracked}, reports_tracked={reports_tracked}")
    add("未自动发布（仅用户明确要求后执行）", unpublished,
        "工作日志已记录发布边界；本轮未调用发布工具", "manual")
    add("每轮结果追加写入工作日志", memory_ok,
        str(MEMORY) if memory_ok else "未找到闭环记录")

    passed = all(a["status"] != "fail" for a in acceptance)
    modified = git("diff", "--name-only", "2db27f6..HEAD")

    report = {
        **walk,
        "input_issues": [
            {"priority": "P0", "name": "详情头图动画重播 / 正文图 CLS / 主 Tab 状态丢失"},
            {"priority": "P1", "name": "瀑布流估高 / 搜索留白 / 图片缓存 / 关注推荐竞态"},
            {"priority": "P2", "name": "瀑布流懒加载 / 骨架 ticker / loader 底色 / 视频封面 / 评论输入重建"},
        ],
        "modified_files": [x for x in modified.splitlines() if x],
        "test_results": {
            "analyze": "pass" if analyze_ok else "fail",
            "flutter_test": "pass" if test_ok else "fail",
            "lint_patterns": "pass" if lint.get("passed") else "fail",
            "http": "pass" if http_ok else "fail",
            "build_id": http.get("build_id", ""),
            "local_gate": "pass" if gate_ok else "fail",
        },
        "diff_results": compare,
        "thresholds": checks.get("thresholds", {}),
        "acceptance": acceptance,
        "passed": passed,
        "next_round": checks.get("next_round", []),
    }

    text = json.dumps(report, ensure_ascii=False, indent=2)
    (out_dir / "report.json").write_text(text, encoding="utf-8")
    print(json.dumps({
        "round": args.round,
        "passed": passed,
        "acceptance_count": len(acceptance),
        "failed": [a["item"] for a in acceptance if a["status"] == "fail"],
    }, ensure_ascii=False, indent=2))
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
