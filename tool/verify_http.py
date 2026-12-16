#!/usr/bin/env python3
"""HTTP/静态资源门禁：gzip、ETag/304、SPA 回退、Range 206、构建号一致。"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
import pathlib
import re
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = ROOT / "site_publish"
BUILD_RE = re.compile(r"window\.__QZ_BUILD__\s*=\s*'([^']+)'")


def fetch(url: str, headers: dict | None = None) -> tuple[int, dict, bytes]:
    req = urllib.request.Request(url, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, dict(r.headers.items()), r.read()
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers.items()), e.read()


def body_bytes(headers: dict, data: bytes) -> bytes:
    if headers.get("Content-Encoding", "").lower() == "gzip":
        return gzip.decompress(data)
    return data


def expected_build_id() -> str:
    h = hashlib.sha1()
    h.update((SITE / "main.dart.js").read_bytes())
    # build_web.sh 对注入前的 index.html 取哈希；这里把已注入的构建号还原成占位符。
    index_bytes = (SITE / "index.html").read_bytes()
    index_bytes = re.sub(
        rb"window\.__QZ_BUILD__\s*=\s*'[^']+'",
        b"window.__QZ_BUILD__ = '__QZ_BUILD__'",
        index_bytes,
    )
    h.update(index_bytes)
    for d in ["covers", "media"]:
        for p in sorted((SITE / d).glob("*")):
            if p.is_file():
                h.update(p.name.encode())
                h.update(p.read_bytes())
    return h.hexdigest()[:12]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8787)
    ap.add_argument("--base-url", default=None)
    ap.add_argument("--json-out", default=None)
    args = ap.parse_args()
    base = args.base_url.rstrip("/") if args.base_url else f"http://127.0.0.1:{args.port}"

    checks: list[dict] = []

    def check(name: str, ok: bool, detail: str = "") -> None:
        checks.append({"name": name, "ok": bool(ok), "detail": detail})

    # 首页：200 + gzip + no-cache
    st, hd, body = fetch(base + "/", {"Accept-Encoding": "gzip"})
    html = body_bytes(hd, body).decode("utf-8", "ignore")
    check("index_status", st == 200, f"status={st}")
    check("index_gzip", hd.get("Content-Encoding", "").lower() == "gzip", hd.get("Content-Encoding", ""))
    cc = hd.get("Cache-Control", "")
    check("index_no_cache", "no-cache" in cc.lower() or "no-store" in cc.lower(), cc)

    # 构建号
    m = BUILD_RE.search(html)
    site_build = m.group(1) if m else ""
    exp_build = expected_build_id()
    check("build_id_present", bool(site_build), site_build)
    check("build_id_matches", site_build == exp_build, f"site={site_build} expected={exp_build}")

    # main.dart.js：gzip + ETag + 304
    st, hd, body = fetch(base + "/main.dart.js", {"Accept-Encoding": "gzip"})
    etag = hd.get("ETag", "")
    check("js_status", st == 200, f"status={st}")
    check("js_gzip", hd.get("Content-Encoding", "").lower() == "gzip", hd.get("Content-Encoding", ""))
    check("js_etag", bool(etag), etag)
    if etag:
        st2, _, _ = fetch(base + "/main.dart.js", {"Accept-Encoding": "gzip", "If-None-Match": etag})
        check("js_304", st2 == 304, f"status={st2}")

    # SPA 回退
    st, hd, body = fetch(base + "/__qz_spa_probe__", {"Accept-Encoding": "gzip"})
    fallback = body_bytes(hd, body).decode("utf-8", "ignore")
    check("spa_fallback", st == 200 and "__QZ_BUILD__" in fallback, f"status={st}")

    # 静态资源 200
    for rel in sorted([p.relative_to(SITE).as_posix() for d in ("covers", "media") for p in (SITE / d).glob("*") if p.is_file()]):
        st, hd, _ = fetch(base + "/" + rel, {"Accept-Encoding": "gzip"})
        check("asset:" + rel, st == 200, f"status={st} type={hd.get('Content-Type', '')}")

    # 视频 Range 206
    videos = sorted([p.relative_to(SITE).as_posix() for p in (SITE / "media").glob("*") if p.suffix.lower() in {".mp4", ".webm", ".mov", ".m4v", ".ogv"}])
    if videos:
        st, hd, body = fetch(base + "/" + videos[0], {"Range": "bytes=0-1023"})
        cr = hd.get("Content-Range", "")
        check("video_range", st == 206 and "bytes 0-1023/" in cr, f"status={st} range={cr}")
        check("video_accept_ranges", hd.get("Accept-Ranges", "").lower() == "bytes", hd.get("Accept-Ranges", ""))
        check("video_chunk", len(body) == 1024, f"bytes={len(body)}")
    else:
        check("video_range", False, "no video found in site_publish/media")

    failed = [c for c in checks if not c["ok"]]
    report = {"base": base, "checks": checks, "failed": failed, "build_id": site_build}
    text = json.dumps(report, ensure_ascii=False, indent=2)
    print(text)
    if args.json_out:
        pathlib.Path(args.json_out).write_text(text, encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
