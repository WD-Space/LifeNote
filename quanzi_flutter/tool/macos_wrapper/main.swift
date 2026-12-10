import Cocoa
import WebKit
import CryptoKit
import Network
import UniformTypeIdentifiers
import ImageIO
import AVFoundation

/// 本地资源 scheme：把 site_publish 当成站点根目录，避开 file:// 的资源限制。
/// 仅用于离线演示（QZ_LOCAL=1）；默认桌面壳加载线上正式域名，云登录才可用。
/// 另服务本地媒体：quanzi://media/<ref> → Application Support/Quanzi/media/<ref>。
final class LocalSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root: URL
    /// 单机媒体目录（Application Support/Quanzi/media），壳启动时创建。
    static var mediaDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Quanzi/media", isDirectory: true)
    }()

    init(root: URL) {
        self.root = root
        super.init()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(Self.error(400))
            return
        }

        // 单机媒体：quanzi://media/<ref> 直读本地磁盘，图片/视频组件零改动。
        // 注意：壳默认加载 https 线上地址，页面以 https 源跑，fetch quanzi://
        // 属跨源——必须带 Access-Control-Allow-Origin，否则图片回显全被浏览器拦。
        if url.host == "media" {
            let name = url.lastPathComponent
            // 只允许纯文件名，防路径穿越。
            guard !name.isEmpty, name == URL(fileURLWithPath: name).lastPathComponent,
                  let data = try? Data(contentsOf: Self.mediaDir.appendingPathComponent(name)) else {
                urlSchemeTask.didFailWithError(Self.error(404))
                return
            }
            let cors = ["Access-Control-Allow-Origin": "*"]
            // 迁移过的文件扩展名可能是 .heic 但内容已是 JPEG，
            // 按文件内容嗅探真实类型，别信扩展名。
            let mime = BridgeMediator.sniffMime(data)
                ?? Self.mimeType(for: (name as NSString).pathExtension)

            // Range 请求（视频 seek）：返回 206 + Content-Range。
            if let range = urlSchemeTask.request.value(forHTTPHeaderField: "Range"),
               range.hasPrefix("bytes=") {
                let spec = range.dropFirst("bytes=".count)
                let parts = spec.split(separator: "-")
                var start = 0
                var end = data.count - 1
                if let s = parts.first, let v = Int(s) { start = v }
                if parts.count > 1, let v = Int(parts[1]) { end = min(v, data.count - 1) }
                guard start >= 0, start <= end, end >= 0 else {
                    let resp = HTTPURLResponse(url: url, statusCode: 416,
                                               httpVersion: "HTTP/1.1", headerFields: cors)!
                    urlSchemeTask.didReceive(resp)
                    urlSchemeTask.didFinish()
                    return
                }
                let slice = data.subdata(in: start..<(end + 1))
                var headers = cors
                headers["Content-Type"] = mime
                headers["Content-Length"] = String(slice.count)
                headers["Content-Range"] = "bytes \(start)-\(end)/\(data.count)"
                headers["Accept-Ranges"] = "bytes"
                headers["Cache-Control"] = "no-store"
                let resp = HTTPURLResponse(url: url, statusCode: 206,
                                           httpVersion: "HTTP/1.1", headerFields: headers)!
                urlSchemeTask.didReceive(resp)
                urlSchemeTask.didReceive(slice)
                urlSchemeTask.didFinish()
                return
            }

            var headers = cors
            headers["Content-Type"] = mime
            headers["Content-Length"] = String(data.count)
            headers["Accept-Ranges"] = "bytes"
            headers["Cache-Control"] = "no-store"
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: headers)!
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
            return
        }

        var path = url.path
        if path.isEmpty || path == "/" {
            path = "/index.html"
        }

        var file = root.appendingPathComponent(String(path.dropFirst()))
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory) {
            if isDirectory.boolValue {
                file = file.appendingPathComponent("index.html")
            }
        } else {
            // SPA 回退：未知路径一律交给 Flutter 路由。
            file = root.appendingPathComponent("index.html")
        }

        guard let data = try? Data(contentsOf: file) else {
            urlSchemeTask.didFailWithError(Self.error(404))
            return
        }

        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": Self.mimeType(for: file.pathExtension),
                "Cache-Control": "no-store",
                "Accept-Ranges": "bytes"
            ]
        )!

        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private static func error(_ code: Int) -> NSError {
        NSError(domain: "QuanziLocalScheme", code: code, userInfo: [
            NSLocalizedDescriptionKey: "本地资源不存在"
        ])
    }

    private static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "txt": return "text/plain; charset=utf-8"
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "svg": return "image/svg+xml"
        case "webp": return "image/webp"
        case "heic": return "image/heic"
        case "mp4": return "video/mp4"
        case "webm": return "video/webm"
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        case "otf": return "font/otf"
        case "wasm": return "application/wasm"
        case "ico": return "image/x-icon"
        default: return "application/octet-stream"
        }
    }
}

/// 单机模式本地桥：JS 侧 window.QuanziBridge.call(method, payloadJson)
/// → 本类收到消息 → 执行 → __qzDeliver 回传 JSON。
/// 提供：选文件（NSOpenPanel，拷贝进本地媒体目录）、笔记 JSON 原子读写、
/// 媒体字节读取（发件箱补传云端用）、网络状态。
final class BridgeMediator: NSObject, WKScriptMessageHandler {
    static let notesFile = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Quanzi/notes.json")
    static let outboxFile = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Quanzi/outbox.json")
    static let mediaDir = LocalSchemeHandler.mediaDir

    weak var webView: WKWebView?

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard webView != nil,
              let body = message.body as? String,
              let msg = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
              let id = msg["id"] as? String,
              let method = msg["method"] as? String else { return }
        let payload = (msg["payload"] as? String).flatMap {
            try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]
        } ?? [:]

        switch method {
        case "pickMediaLocal":
            pickMediaLocal(id: id, payload: payload)
        case "importMedia":
            deliver(id: id, result: Self.importMediaData(payload))
        case "readMediaBase64":
            deliver(id: id, result: readMediaBase64(payload))
        case "videoFrames":
            deliver(id: id, result: videoFrames(payload))
        case "saveNotes":
            deliver(id: id, result: saveNotes(payload))
        case "readNotes":
            deliver(id: id, result: readNotes())
        case "saveOutbox":
            deliver(id: id, result: saveJSON(Self.outboxFile, payload))
        case "readOutbox":
            deliver(id: id, result: readJSON(Self.outboxFile))
        case "deleteMedia":
            deliver(id: id, result: deleteMedia(payload))
        case "netStatus":
            deliver(id: id, result: ["online": AppDelegate.isOnline])
        case "httpRequest":
            httpRequest(id: id, payload: payload)
        default:
            deliverError(id: id, message: "未知桥方法: \(method)")
        }
    }

    // MARK: - 选文件（不经 input.click，直接弹原生面板并落盘）

    private func pickMediaLocal(id: String, payload: [String: Any]) {
        let allowVideo = (payload["allowVideo"] as? Bool) ?? true
        let videoOnly = (payload["videoOnly"] as? Bool) ?? false
        let maxCount = (payload["maxCount"] as? Int) ?? 9

        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        let kindLabel = videoOnly ? "视频" : (allowVideo ? "图片 / 视频" : "图片")
        panel.message = "选择要导入生活笔记的\(kindLabel)（最多 \(maxCount) 个，超出的不会导入）"
        if videoOnly {
            panel.allowedContentTypes = [.movie]
        } else if allowVideo {
            panel.allowedContentTypes = [.image, .movie]
        } else {
            panel.allowedContentTypes = [.image]
        }

        guard let window = webView?.window else {
            deliverError(id: id, message: "窗口未就绪")
            return
        }
        panel.beginSheetModal(for: window) { [weak self] resp in
            guard let self, resp == .OK else {
                self?.deliver(id: id, result: ["items": []])
                return
            }
            var items: [[String: Any]] = []
            for url in panel.urls where items.count < maxCount {
                if let item = Self.importMedia(url: url) {
                    items.append(item)
                }
            }
            self.deliver(id: id, result: ["items": items])
        }
    }

    /// 拷贝文件进本地媒体目录：内容 hash 命名（天然去重），返回元信息。
    static func importMedia(url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return importData(data, ext: url.pathExtension.lowercased(), name: url.lastPathComponent)
    }

    /// 字节直接落盘（如文字成图生成的 PNG）。
    static func importMediaData(_ payload: [String: Any]) -> [String: Any] {
        guard let b64 = payload["base64"] as? String,
              let data = Data(base64Encoded: b64) else {
            return ["error": "无效数据"]
        }
        let name = (payload["name"] as? String) ?? "media.bin"
        let ext = (name as NSString).pathExtension.lowercased()
        guard let item = importData(data, ext: ext, name: name) else {
            return ["error": "写入失败"]
        }
        return item
    }

    private static func importData(_ data0: Data, ext ext0: String, name: String) -> [String: Any]? {
        var data = data0
        var ext = ext0.lowercased()
        // WKWebView 解码不了 HEIC 等格式：统一转 JPEG（>2560px 先降采样）。
        // GIF 动图会被抽帧、PNG 可能丢透明，两者保留原格式。
        let videoExts = ["mp4", "mov", "m4v", "webm"]
        if !videoExts.contains(ext), ext != "gif", ext != "png",
           let jpeg = transcodeToJpeg(data) {
            let mustConvert = !["jpg", "jpeg"].contains(ext)
            if mustConvert || jpeg.count < data.count {
                data = jpeg
                ext = "jpg"
            }
        }
        let digest = Insecure.SHA1.hash(data: data)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let ref = "\(hex.prefix(12)).\(ext.isEmpty ? "bin" : ext)"
        let dest = mediaDir.appendingPathComponent(ref)
        if !FileManager.default.fileExists(atPath: dest.path) {
            do {
                try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
                try data.write(to: dest, options: .atomic)
            } catch {
                return nil
            }
        }
        var w = 0, h = 0
        let isVideo = videoExts.contains(ext)
        if let img = NSImage(contentsOf: dest),
           let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            w = cg.width
            h = cg.height
        }
        return [
            "ref": ref,
            "name": name,
            "contentType": isVideo ? "video/\(ext == "mov" ? "quicktime" : ext)"
                                   : "image/\(ext == "jpg" ? "jpeg" : (ext.isEmpty ? "jpeg" : ext))",
            "sizeBytes": data.count,
            "isVideo": isVideo,
            "w": w,
            "h": h
        ]
    }

    /// 浏览器（WKWebView）解码不了 HEIC：统一转 JPEG，超过 2560px 先降采样。
    /// GIF 动图会被抽帧（调用方排除）；失败返回 nil 保留原格式。
    private static func transcodeToJpeg(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        guard let uti = CGImageSourceGetType(src) as String? else { return nil }
        if uti.contains("gif") { return nil }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 2560
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, thumbOpts as CFDictionary) else {
            return nil
        }
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else {
            return nil
        }
        let jpgOpts: [CFString: Any] = ["kCGImageDestinationQuality" as CFString: 0.86]
        CGImageDestinationAddImage(dst, cg, jpgOpts as CFDictionary)
        guard CGImageDestinationFinalize(dst), out.length > 0 else { return nil }
        return out as Data
    }

    /// 一次性迁移：旧数据里的 HEIC/TIFF 转成 JPEG（覆盖同名文件、引用名不变），
    /// 已发布笔记无需改数据；响应头按文件内容嗅探 MIME。
    static func migrateIncompatibleMedia() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: mediaDir.path) else { return }
        for f in files where ["heic", "heif", "tif", "tiff"]
            .contains((f as NSString).pathExtension.lowercased()) {
            let url = mediaDir.appendingPathComponent(f)
            guard let data = try? Data(contentsOf: url),
                  let jpeg = transcodeToJpeg(data) else { continue }
            try? jpeg.write(to: url, options: .atomic)
        }
    }

    // MARK: - 媒体字节（发件箱补传云端用，支持分段）

    private func readMediaBase64(_ payload: [String: Any]) -> [String: Any] {
        let ref = (payload["ref"] as? String) ?? ""
        guard isValidRef(ref) else { return ["error": "非法引用"] }
        guard let data = try? Data(contentsOf: Self.mediaDir.appendingPathComponent(ref)) else {
            return ["error": "媒体不存在"]
        }
        let offset = (payload["offset"] as? Int) ?? 0
        let length = (payload["length"] as? Int) ?? 0
        guard offset >= 0, offset <= data.count else { return ["error": "偏移越界"] }
        let end = length <= 0 ? data.count : min(offset + length, data.count)
        let slice = data.subdata(in: offset..<end)
        return [
            "data": slice.base64EncodedString(),
            "total": data.count,
            "eof": end >= data.count
        ]
    }

    // MARK: - 视频抽帧（发布页封面设置）

    /// 从本地视频均匀抽 N 帧 JPEG base64（1~9 帧，缩略边 360px），供「设置封面」用。
    /// 全部走原生 AVFoundation，绕开 WKWebView 无法解 quanzi:// 视频的限制。
    private func videoFrames(_ payload: [String: Any]) -> [String: Any] {
        let ref = (payload["ref"] as? String) ?? ""
        guard isValidRef(ref) else { return ["error": "非法引用"] }
        let url = Self.mediaDir.appendingPathComponent(ref)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return ["error": "媒体不存在"]
        }
        let asset = AVAsset(url: url)
        let duration = CMTimeGetSeconds(asset.duration)
        guard duration.isFinite, duration > 0 else { return ["error": "视频时长无效"] }
        let wanted = min(max((payload["count"] as? Int) ?? 6, 1), 9)

        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 360, height: 360)
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)

        var frames: [String] = []
        for i in 0..<wanted {
            let ratio = (Double(i) + 0.5) / Double(wanted)
            let sec = min(max(duration * ratio, 0.05), max(duration - 0.05, 0.05))
            guard let cg = try? gen.copyCGImage(
                at: CMTime(seconds: sec, preferredTimescale: 600),
                actualTime: nil as UnsafeMutablePointer<CMTime>?) else {
                continue
            }
            let rep = NSBitmapImageRep(cgImage: cg)
            guard let jpeg = rep.representation(
                using: NSBitmapImageRep.FileType.jpeg,
                properties: [.compressionFactor: 0.82] as [NSBitmapImageRep.PropertyKey: Any]) else {
                continue
            }
            frames.append(jpeg.base64EncodedString())
        }
        return ["frames": frames, "duration": duration]
    }

    // MARK: - 笔记 JSON 读写（原子写）

    private func saveNotes(_ payload: [String: Any]) -> [String: Any] {
        saveJSON(Self.notesFile, payload)
    }

    private func readNotes() -> [String: Any] {
        readJSON(Self.notesFile)
    }

    /// 通用 JSON 落盘（notes / outbox 共用）。
    private func saveJSON(_ file: URL, _ payload: [String: Any]) -> [String: Any] {
        guard let json = payload["json"] as? String else { return ["error": "缺 json"] }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(json.utf8).write(to: file, options: .atomic)
            return ["ok": true]
        } catch {
            return ["error": "写入失败: \(error.localizedDescription)"]
        }
    }

    private func readJSON(_ file: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: file),
              let json = String(data: data, encoding: .utf8) else {
            return ["json": ""]
        }
        return ["json": json]
    }

    // MARK: - 删除媒体

    private func deleteMedia(_ payload: [String: Any]) -> [String: Any] {
        let ref = (payload["ref"] as? String) ?? ""
        guard isValidRef(ref) else { return ["error": "非法引用"] }
        try? FileManager.default.removeItem(at: Self.mediaDir.appendingPathComponent(ref))
        return ["ok": true]
    }

    /// ref 只允许 [0-9a-z_.]，防路径穿越。
    private func isValidRef(_ ref: String) -> Bool {
        !ref.isEmpty && ref.count <= 64 &&
            ref.allSatisfy { ($0.isLowercase && $0.isLetter) || $0.isNumber || $0 == "." || $0 == "_" }
    }

    /// 按文件内容（magic bytes）嗅探图片/视频类型。
    /// 迁移后 .heic 文件内容已是 JPEG，扩展名不可信。
    static func sniffMime(_ data: Data) -> String? {
        guard data.count >= 12 else { return nil }
        if data[data.startIndex] == 0xFF, data[data.startIndex + 1] == 0xD8 { return "image/jpeg" }
        if data[data.startIndex] == 0x89, data[data.startIndex + 1] == 0x50 { return "image/png" }
        if data[data.startIndex] == 0x47, data[data.startIndex + 1] == 0x49,
           data[data.startIndex + 2] == 0x46 { return "image/gif" }
        let b8 = String(bytes: data[data.startIndex + 8..<data.startIndex + 12], encoding: .ascii)
        if b8 == "WEBP" { return "image/webp" }
        let b4 = String(bytes: data[data.startIndex + 4..<data.startIndex + 8], encoding: .ascii)
        if b4 == "ftyp" {
            if b8?.contains("hei") == true || b8 == "mif1" || b8 == "msf1" { return "image/heic" }
            return "video/mp4"
        }
        return nil
    }

    // MARK: - 客户端自配置 AI 的 HTTP 通道
    /// WKWebView 直连第三方模型服务会被 CORS 拦；由原生 URLSession 代发。
    /// 只允许 https，http 仅放行本机模型（Ollama / LM Studio）。
    private func httpRequest(id: String, payload: [String: Any]) {
        guard let urlString = payload["url"] as? String,
              let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            deliverError(id: id, message: "AI 服务地址无效")
            return
        }
        let host = (url.host ?? "").lowercased()
        if scheme == "http" && !["localhost", "127.0.0.1", "::1"].contains(host) {
            deliverError(id: id, message: "明文 http 只允许本机地址，公网服务请用 https")
            return
        }
        let timeoutMs = (payload["timeoutMs"] as? Int) ?? 60000
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: max(5, Double(timeoutMs) / 1000))
        request.httpMethod = ((payload["method"] as? String) ?? "POST").uppercased()
        if let headers = payload["headers"] as? [String: String] {
            for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
        }
        request.httpBody = (payload["body"] as? String)?.data(using: .utf8)

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            if let error = error {
                self.deliverError(id: id, message: "网络请求失败：\(error.localizedDescription)")
                return
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            self.deliver(id: id, result: ["status": status, "body": body])
        }.resume()
    }

    private func deliver(id: String, result: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: result),
              let text = String(data: json, encoding: .utf8) else {
            deliverError(id: id, message: "结果序列化失败")
            return
        }
        // JSON 是合法的 JS 对象字面量，直接内插进表达式。
        webView?.evaluateJavaScript("window.__qzDeliver('\(id)', true, \(text))", completionHandler: nil)
    }

    private func deliverError(id: String, message: String) {
        // 用 JSON 字符串字面量，避免错误文案里的引号/换行破坏 JS 表达式。
        let data = try? JSONSerialization.data(
            withJSONObject: message, options: [.fragmentsAllowed])
        let literal = data.flatMap { String(data: $0, encoding: .utf8) } ?? "'桥错误'"
        webView?.evaluateJavaScript(
            "window.__qzDeliver('\(id)', false, \(literal))", completionHandler: nil)
    }
}

/// 网页文件选择框（<input type=file>）依赖 WKUIDelegate 的 runOpenPanel。
/// 不实现它时 input.click() 永久挂起——「添加图片没反应」的根因。
final class ShellUIDelegate: NSObject, WKUIDelegate {
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.allowedContentTypes = [.image, .movie]
        panel.begin { resp in
            completionHandler(resp == .OK ? panel.urls : nil)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!
    private var uiDelegate: ShellUIDelegate?
    private let monitor = NWPathMonitor()
    static var isOnline = true
    private let mediator = BridgeMediator()

    /// 线上正式域名：唯一被云端 CORS 与 OAuth 中转放行的来源。
    /// 桌面壳必须加载它，验证码 / 微信 / WorkBuddy 登录才可用。
    private static let onlineURL =
        "https://2117573896260444160.app.workbuddy.host/?sharecode=GWQTTDIO2P"
    /// 离线演示入口：仅本地验证用，云登录会被云端拦截。
    private static let localURL = "quanzi://local/index.html?demo=1&skip=1"

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()

        let root = Bundle.main.resourceURL!
            .appendingPathComponent("site_publish", isDirectory: true)

        // 单机目录：Application Support/Quanzi/{notes.json, media/}
        try? FileManager.default.createDirectory(
            at: BridgeMediator.mediaDir, withIntermediateDirectories: true)
        // 旧数据里的 HEIC 等转成 JPEG（引用名不变，老笔记直接恢复显示）
        BridgeMediator.migrateIncompatibleMedia()

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(
            LocalSchemeHandler(root: root),
            forURLScheme: "quanzi"
        )
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        // 本地桥 shim：定义 window.QuanziBridge（存在 = 原生壳，浏览器端无此对象）。
        let shim = """
        (function() {
          if (window.QuanziBridge) return;
          window.__qzSeq = 0;
          window.__qzCb = {};
          window.QuanziBridge = {
            available: true,
            call: function(method, payloadJson) {
              return new Promise(function(resolve, reject) {
                var id = 'r' + (++window.__qzSeq);
                var timer = setTimeout(function() {
                  if (window.__qzCb[id]) { delete window.__qzCb[id]; reject(new Error('bridge timeout')); }
                }, 60000);
                window.__qzCb[id] = { resolve: resolve, reject: reject, timer: timer };
                window.webkit.messageHandlers.quanziBridge.postMessage(
                  JSON.stringify({ id: id, method: method, payload: payloadJson }));
              });
            }
          };
          window.__qzDeliver = function(id, ok, result) {
            var c = window.__qzCb[id]; if (!c) return;
            clearTimeout(c.timer); delete window.__qzCb[id];
            var s = (typeof result === 'string') ? result : JSON.stringify(result);
            if (ok) c.resolve(s); else c.reject(new Error(s || 'bridge error'));
          };
          window.__qzNet = function(online) {
            document.dispatchEvent(new CustomEvent('qz-net', { detail: online }));
          };
        })();
        """
        config.userContentController.addUserScript(
            WKUserScript(source: shim, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // 每次启动清一次 service worker：线上发新版后，旧 SW 会继续把缓存的旧 JS
        // 喂给壳（表现为改了代码界面不变）。unregister + 刷一次，按启动纪元防循环。
        let swReset = """
        (function() {
          try {
            if (!navigator.serviceWorker || !navigator.serviceWorker.getRegistrations) return;
            var K = 'qzLaunchEpoch';
            if (sessionStorage.getItem(K) === '\(UUID().uuidString)') return;
            navigator.serviceWorker.getRegistrations().then(function(rs) {
              if (!rs || rs.length === 0) return;
              for (var i = 0; i < rs.length; i++) rs[i].unregister();
              location.reload();
            });
          } catch (e) {}
        })();
        """
        config.userContentController.addUserScript(
            WKUserScript(source: swReset, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        config.userContentController.add(mediator, name: "quanziBridge")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.setValue(false, forKey: "drawsBackground")
        let shellUIDelegate = ShellUIDelegate()
        webView.uiDelegate = shellUIDelegate
        uiDelegate = shellUIDelegate
        mediator.webView = webView

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "生活笔记"
        window.center()
        window.contentView = webView
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        let useLocal = ProcessInfo.processInfo.environment["QZ_LOCAL"] == "1"
        let url = URL(string: useLocal ? Self.localURL : Self.onlineURL)!
        // 主文档必须拿线上最新的 index.html：默认 cachePolicy 会命中 WKWebView 的
        // HTTP 缓存，把旧构建号的页面喂回来，页面里的「构建号变了就自愈」脚本
        // 也就没机会跑（表现正是改了代码界面不变）。只影响这一次主文档请求，
        // 不动 cookie / 云登录态；后续子资源仍走页面自身的 SW + Cache Storage 自愈。
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData,
                                timeoutInterval: 30))

        startNetworkMonitor()
    }

    /// 网络监听：状态变化推给页面（window.__qzNet），发件箱补传靠它触发。
    private func startNetworkMonitor() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let changed = online != AppDelegate.isOnline
            AppDelegate.isOnline = online
            guard changed, let self, let webView = self.webView else { return }
            DispatchQueue.main.async {
                webView.evaluateJavaScript("window.__qzNet(\(online ? "true" : "false"))",
                                           completionHandler: nil)
            }
        }
        monitor.start(queue: DispatchQueue(label: "quanzi.net"))
    }

    /// Cmd+C / Cmd+V / Cmd+A 靠系统主菜单派发到第一响应者（WKWebView 内的输入框）。
    /// 纯代码创建的窗口没有主菜单时，右键菜单能粘但快捷键失效。
    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出生活笔记",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "编辑")
        // target 为 nil，action 沿第一响应者链派发到 WKWebView 内的输入框。
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        NSApp.mainMenu = main
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
