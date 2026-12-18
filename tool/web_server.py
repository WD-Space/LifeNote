#!/usr/bin/env python3
"""带 gzip 的静态站点服务。

平台默认用 `python3 -m http.server` 托管静态目录，它不做任何压缩：
Flutter Web 的 main.dart.js(2.9MB) + canvaskit.wasm(6.8MB) + 中文字体(2.6MB)
会原样传输，弱网下首屏要等十几二十秒甚至超时。

这个服务在启动时把可压缩的资源预压成 gzip 常驻内存，命中 Accept-Encoding
时直接吐压缩体，首屏传输量约降 60%~70%；同时给 ETag 让二次访问走 304。
"""

import gzip
import hashlib
import mimetypes
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get("PORT", "3000"))

# 值得压缩的扩展名（wasm/ttf 压缩率都在 60% 以上）
COMPRESSIBLE = {
    ".js", ".mjs", ".wasm", ".ttf", ".otf", ".woff", ".woff2",
    ".json", ".css", ".html", ".htm", ".bin", ".svg", ".txt", ".map",
}
# 这些文件优先在启动时预压缩，避免首个访客等压缩
PRELOAD = ["main.dart.js", "canvaskit/canvaskit.wasm", "canvaskit/chromium/canvaskit.wasm"]

mimetypes.add_type("application/wasm", ".wasm")
mimetypes.add_type("application/javascript", ".js")
mimetypes.add_type("font/ttf", ".ttf")
mimetypes.add_type("application/octet-stream", ".bin")

_cache = {}  # 相对路径 -> (etag, gz_bytes)
_cache_lock = threading.Lock()


def _etag(data_len, mtime):
    return '"%x-%x"' % (data_len, int(mtime))


def _gz(full_path, rel):
    """返回 (etag, gz_bytes)；文件不存在返回 (None, None)。"""
    with _cache_lock:
        hit = _cache.get(rel)
    mtime = os.path.getmtime(full_path)
    size = os.path.getsize(full_path)
    etag = _etag(size, mtime)
    if hit and hit[0] == etag:
        return hit
    with open(full_path, "rb") as f:
        raw = f.read()
    data = gzip.compress(raw, compresslevel=9)
    with _cache_lock:
        _cache[rel] = (etag, data)
    return etag, data


def _preload():
    for rel in PRELOAD:
        p = os.path.join(ROOT, rel)
        if os.path.isfile(p):
            try:
                _gz(p, rel)
                print("[gzip] preloaded %s" % rel, flush=True)
            except Exception as e:  # 预压失败不影响正常服务
                print("[gzip] preload failed %s: %s" % (rel, e), flush=True)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "lifenote-static/1.0"

    def log_message(self, fmt, *args):  # 安静一些的日志
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    def do_HEAD(self):
        self._serve(head=True)

    def do_GET(self):
        self._serve(head=False)

    def _resolve(self):
        path = self.path.split("?", 1)[0].split("#", 1)[0]
        path = path.replace("%20", " ").lstrip("/")
        full = os.path.normpath(os.path.join(ROOT, path))
        if not full.startswith(ROOT):
            return None, None  # 越界访问
        if os.path.isdir(full):
            full = os.path.join(full, "index.html")
        if not os.path.isfile(full):
            # Flutter 单页应用：未知路径统一回退到 index.html
            full = os.path.join(ROOT, "index.html")
            if not os.path.isfile(full):
                return None, None
        rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
        return full, rel

    def _serve_range(self, full, ext, head):
        """处理媒体文件的 Range 请求；无 Range 头返回 False 走常规流程。"""
        rng = self.headers.get("Range")
        total = os.path.getsize(full)
        ctype = mimetypes.guess_type(full)[0] or "application/octet-stream"
        if not rng:
            # 即便无 Range，也要声明接受字节范围，浏览器才会发起 Range 请求
            self.send_response(200)
            self.send_header("Content-Type", ctype)
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Length", str(total))
            self.end_headers()
            if not head:
                with open(full, "rb") as f:
                    while True:
                        chunk = f.read(64 * 1024)
                        if not chunk:
                            break
                        try:
                            self.wfile.write(chunk)
                        except (BrokenPipeError, ConnectionResetError):
                            break
            return True

        # 只支持单区间 bytes=start-end
        try:
            unit, _, spec = rng.strip().partition("=")
            if unit != "bytes" or "-" not in spec:
                return False
            s, _, e = spec.partition("-")
            start = int(s) if s else 0
            end = int(e) if e else total - 1
            if start < 0 or end >= total or start > end:
                self.send_response(416)
                self.send_header("Content-Range", "bytes */%d" % total)
                self.end_headers()
                return True
        except (ValueError, AttributeError):
            return False

        length = end - start + 1
        self.send_response(206)
        self.send_header("Content-Type", ctype)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, total))
        self.send_header("Content-Length", str(length))
        self.end_headers()
        if not head:
            with open(full, "rb") as f:
                f.seek(start)
                remaining = length
                while remaining > 0:
                    chunk = f.read(min(64 * 1024, remaining))
                    if not chunk:
                        break
                    try:
                        self.wfile.write(chunk)
                    except (BrokenPipeError, ConnectionResetError):
                        break
                    remaining -= len(chunk)
        return True

    def _serve(self, head=False):
        full, rel = self._resolve()
        if full is None:
            self.send_error(404, "Not Found")
            return

        ext = os.path.splitext(full)[1].lower()
        is_html = ext in (".html", ".htm")

        # 视频/音频必须支持 HTTP Range，否则浏览器 <video> 无法拖动进度条、
        # 部分浏览器甚至拒绝播放。命中 Range 时只回指定字节区间（206）。
        if ext in (".mp4", ".webm", ".m4v", ".ogv", ".mp3", ".m4a"):
            if self._serve_range(full, ext, head):
                return

        accepts_gzip = "gzip" in self.headers.get("Accept-Encoding", "")
        etag = _etag(os.path.getsize(full), os.path.getmtime(full))

        if self.headers.get("If-None-Match") == etag and not is_html:
            self.send_response(304)
            self.send_header("ETag", etag)
            self.end_headers()
            return

        use_gzip = accepts_gzip and ext in COMPRESSIBLE
        if use_gzip:
            try:
                _, body = _gz(full, rel)
            except Exception:
                use_gzip = False
                with open(full, "rb") as f:
                    body = f.read()
        else:
            with open(full, "rb") as f:
                body = f.read()

        ctype = mimetypes.guess_type(full)[0] or "application/octet-stream"
        if ctype.startswith("text/") or ctype in ("application/javascript", "application/json"):
            if "charset" not in ctype:
                ctype += "; charset=utf-8"

        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        if use_gzip:
            self.send_header("Content-Encoding", "gzip")
            self.send_header("Vary", "Accept-Encoding")
        self.send_header("ETag", etag)
        # 可选的嵌入限制：SITE_FRAME_ANCESTORS 形如 "https://a.com,https://b.com"，
        # 只有这些来源能把本站嵌进 iframe。不设则不加该头（与客户端白名单行为一致）。
        frame_ancestors = os.environ.get("SITE_FRAME_ANCESTORS", "").strip()
        if frame_ancestors:
            self.send_header(
                "Content-Security-Policy",
                "frame-ancestors %s" % frame_ancestors)
        # 入口 HTML 不缓存，避免发版后拿到旧壳子；
        # CanvasKit / 字体这类跨版本不变的大文件长缓存，二次访问不再下载；
        # main.dart.js 文件名固定，必须协商，否则发版后仍跑旧代码。
        if is_html:
            cache = "no-cache, must-revalidate"
        elif rel.startswith("canvaskit/") or ext in (".ttf", ".otf", ".woff", ".woff2"):
            cache = "public, max-age=604800"  # 大文件 7 天，避免频繁回源
        else:
            cache = "public, max-age=600, must-revalidate"
        self.send_header("Cache-Control", cache)
        self.end_headers()
        if not head:
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass


def main():
    _preload()
    httpd = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    httpd.daemon_threads = True
    print("serving %s on 0.0.0.0:%d" % (ROOT, PORT), flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()
