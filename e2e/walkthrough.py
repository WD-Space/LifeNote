#!/usr/bin/env python3
"""可复用浏览器走查：CanvasKit 无法用文本定位，统一用坐标 + 截图 + console/网络断言。"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import shutil
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPORTS = ROOT / "e2e" / "reports"
BASELINE = ROOT / "e2e" / "baseline"
SESSION = "qz-auto"


def cli(args: list[str], *, raw: bool = False, check: bool = True) -> subprocess.CompletedProcess:
    cmd = ["playwright-cli"]
    if raw:
        cmd.append("--raw")
    cmd += [f"-s={SESSION}", *args]
    p = subprocess.run(cmd, cwd=ROOT, text=True, capture_output=True)
    if check and p.returncode != 0:
        raise RuntimeError(f"cli failed: {' '.join(cmd)}\n{p.stdout}\n{p.stderr}")
    return p


def run_code(code: str) -> str:
    return cli(["run-code", code]).stdout.strip()


def screenshot(out_dir: pathlib.Path, name: str) -> str:
    path = out_dir / f"{name}.png"
    cli(["screenshot", f"--filename={path}", "--type=png"])
    return str(path.relative_to(ROOT))


def tap(x: int, y: int) -> None:
    run_code(f"async (page) => {{ await page.mouse.click({x}, {y}); }}")


def wait_boot() -> None:
    run_code(
        "async (page) => { await page.waitForFunction("
        "() => !document.getElementById('boot-loader'), null, {timeout: 45000}); }"
    )


def filtered_findings(text: str, whitelist: list[str]) -> list[str]:
    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    # playwright-cli 的 console 命令会输出统计行，它不是应用日志。
    lines = [ln for ln in lines if not re.match(r"^Total messages:", ln)]
    lines = [ln for ln in lines if not re.match(r"^Returning 0 messages", ln)]
    return [ln for ln in lines if not any(w.lower() in ln.lower() for w in whitelist)]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://127.0.0.1:8787")
    ap.add_argument("--round", default="current")
    ap.add_argument("--promote", action="store_true", help="把本轮截图复制为基线")
    args = ap.parse_args()

    out_dir = REPORTS / args.round
    out_dir.mkdir(parents=True, exist_ok=True)
    checks = json.loads((BASELINE / "checks.json").read_text(encoding="utf-8"))
    whitelist = checks.get("console_whitelist", [])

    url = args.url if "?" in args.url else args.url + "?demo=1"
    report: dict = {
        "round": args.round,
        "url": url,
        "viewport": [390, 844],
        "steps": [],
        "console_errors": [],
        "network_errors": [],
        "fatal": [],
    }

    def step(name: str, fn) -> None:
        item = {"name": name, "ok": True}
        try:
            item["detail"] = fn()
        except Exception as e:
            item["ok"] = False
            item["error"] = str(e)
            report["fatal"].append(f"{name}: {e}")
        report["steps"].append(item)

    cli(["close"], check=False)
    cli(["open", url])
    cli(["resize", "390", "844"])
    step("boot", lambda: (wait_boot(), time.sleep(1.0), screenshot(out_dir, "01_boot"))[-1])

    # demo=1 首次启动会进兴趣引导；先跳过，否则后续坐标全部落在引导页上。
    step("onboarding_skip", lambda: (tap(345, 20), time.sleep(0.8), screenshot(out_dir, "02_home"))[-1])

    step("search", lambda: (tap(195, 128), time.sleep(0.5), screenshot(out_dir, "03_search"))[-1])
    step("search_back", lambda: (tap(28, 26), time.sleep(0.4))[-1])

    def detail_flow():
        tap(105, 340)
        time.sleep(0.8)
        first = screenshot(out_dir, "04_detail")
        tap(120, 812)
        run_code("async (page) => { await page.keyboard.type('丝滑'); }")
        time.sleep(0.1)
        typing = screenshot(out_dir, "05_detail_typing_100ms")
        time.sleep(0.5)
        settled = screenshot(out_dir, "06_detail_typing_600ms")
        run_code("async (page) => { await page.keyboard.press('Backspace'); await page.keyboard.press('Backspace'); }")
        return {"first": first, "typing": typing, "settled": settled}

    step("detail_typing", detail_flow)
    step("detail_back", lambda: (tap(28, 26), time.sleep(0.4))[-1])

    def tab_flow():
        cli(["mousemove", "195", "500"])
        cli(["mousewheel", "0", "700"])
        time.sleep(0.4)
        before = screenshot(out_dir, "07_home_scrolled")
        tap(117, 814)
        time.sleep(0.5)
        discover = screenshot(out_dir, "08_discover")
        tap(39, 814)
        time.sleep(0.5)
        after = screenshot(out_dir, "09_home_return")
        return {"before": before, "discover": discover, "after": after}

    step("tab_roundtrip", tab_flow)
    step("message_tab", lambda: (tap(273, 814), time.sleep(0.5), screenshot(out_dir, "10_message"))[-1])
    step("profile_tab", lambda: (tap(351, 814), time.sleep(0.5), screenshot(out_dir, "11_profile"))[-1])
    step("publish", lambda: (tap(195, 814), time.sleep(0.6), screenshot(out_dir, "12_publish"))[-1])
    step("publish_back", lambda: (tap(28, 26), time.sleep(0.4))[-1])

    console = cli(["console", "error"], raw=True, check=False).stdout
    report["console_errors"] = filtered_findings(console, whitelist)
    requests = cli(["requests"], raw=True, check=False).stdout
    report["network_errors"] = [ln for ln in requests.splitlines() if re.search(r"\b(4\d{2}|5\d{2})\b", ln)]

    if report["console_errors"]:
        report["fatal"].append(f"console errors: {len(report['console_errors'])}")
    if report["network_errors"]:
        report["fatal"].append(f"network errors: {len(report['network_errors'])}")

    if args.promote:
        for p in out_dir.glob("*.png"):
            shutil.copy2(p, BASELINE / p.name)
        shutil.copy2(BASELINE / "checks.json", out_dir / "checks_snapshot.json")

    report_path = out_dir / "report.json"
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 1 if report["fatal"] else 0


if __name__ == "__main__":
    sys.exit(main())
