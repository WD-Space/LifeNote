#!/usr/bin/env python3
"""截图 diff：对基线输出差异率和 top-N 区域，作为继续发现的输入。"""
from __future__ import annotations

import argparse
import json
import pathlib
import sys

from PIL import Image, ImageChops, ImageStat

ROOT = pathlib.Path(__file__).resolve().parent.parent


def display(p: pathlib.Path) -> str:
    try:
        return str(p.resolve().relative_to(ROOT))
    except ValueError:
        return str(p)


def diff_one(base_path: pathlib.Path, cur_path: pathlib.Path, threshold: int = 20) -> dict:
    base = Image.open(base_path).convert("RGB")
    cur = Image.open(cur_path).convert("RGB")
    if cur.size != base.size:
        cur = cur.resize(base.size)
    diff = ImageChops.difference(base, cur)
    gray = diff.convert("L").point(lambda v: 255 if v > threshold else 0)
    hist = gray.histogram()
    changed = hist[255]
    total = base.width * base.height
    ratio = changed / total if total else 0

    regions = []
    gw, gh = 8, 8
    cw, ch = base.width // gw, base.height // gh
    for gy in range(gh):
        for gx in range(gw):
            box = (gx * cw, gy * ch, (gx + 1) * cw, (gy + 1) * ch)
            part = gray.crop(box)
            p = part.histogram()[255] / max(1, part.width * part.height)
            regions.append({"x": gx * cw, "y": gy * ch, "ratio": round(p, 4)})
    regions.sort(key=lambda r: r["ratio"], reverse=True)
    return {
        "name": base_path.name,
        "changed_ratio": round(ratio, 4),
        "bbox": diff.getbbox(),
        "mean_diff": round(sum(ImageStat.Stat(diff).mean) / 3, 2),
        "top_regions": regions[:6],
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--baseline", default=str(ROOT / "e2e" / "baseline"))
    ap.add_argument("--current", required=True)
    ap.add_argument("--out", default=None)
    ap.add_argument("--max-ratio", type=float, default=0.25)
    args = ap.parse_args()

    base_dir = pathlib.Path(args.baseline)
    cur_dir = pathlib.Path(args.current)
    checks_path = base_dir / "checks.json"
    checks = json.loads(checks_path.read_text(encoding="utf-8")) if checks_path.exists() else {}
    results = []
    failures = []
    for p in sorted(base_dir.glob("*.png")):
        cur = cur_dir / p.name
        if not cur.exists():
            failures.append({"name": p.name, "error": "missing current screenshot"})
            continue
        r = diff_one(p, cur)
        results.append(r)
        if r["changed_ratio"] > args.max_ratio:
            failures.append({"name": p.name, "error": f"ratio {r['changed_ratio']} > {args.max_ratio}"})

    # 关键行为断言：这些截图对必须几乎一致（动画不重播 / Tab 往返保留位置）。
    pair_results = []
    for pair in checks.get("expect_equal_pairs", []):
        a, b = pair[0], pair[1]
        limit = pair[2] if len(pair) > 2 else 0.01
        pa, pb = cur_dir / a, cur_dir / b
        if not pa.exists() or not pb.exists():
            pair_results.append({"pair": [a, b], "ok": False, "error": "missing screenshot"})
            failures.append({"pair": [a, b], "error": "missing screenshot"})
            continue
        r = diff_one(pa, pb)
        ok = r["changed_ratio"] <= limit
        pair_results.append({"pair": [a, b], "ratio": r["changed_ratio"], "limit": limit, "ok": ok})
        if not ok:
            failures.append({"pair": [a, b], "error": f"ratio {r['changed_ratio']} > {limit}"})

    report = {
        "baseline": display(base_dir),
        "current": display(cur_dir),
        "max_ratio": args.max_ratio,
        "results": results,
        "pair_results": pair_results,
        "failures": failures,
        "passed": not failures,
    }
    text = json.dumps(report, ensure_ascii=False, indent=2)
    print(text)
    if args.out:
        pathlib.Path(args.out).parent.mkdir(parents=True, exist_ok=True)
        pathlib.Path(args.out).write_text(text, encoding="utf-8")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
