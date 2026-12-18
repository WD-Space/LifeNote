import Cocoa
import WebKit
import CryptoKit
import Network
import UniformTypeIdentifiers
import ImageIO
import AVFoundation
import SQLite3
import Darwin

/// 本地资源 scheme：把 site_publish 当成站点根目录，避开 file:// 的资源限制。
/// 仅用于离线演示（QZ_LOCAL=1）；默认桌面壳加载线上正式域名，云登录才可用。
/// 另服务本地媒体：lifenote://media/<ref> → Application Support/LifeNote/media/<ref>。
final class LocalSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root: URL
    /// 单机媒体目录（Application Support/LifeNote/media），壳启动时创建。
    static var mediaDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("LifeNote/media", isDirectory: true)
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

        // 单机媒体：lifenote://media/<ref> 直读本地磁盘，图片/视频组件零改动。
        // 注意：壳默认加载 https 线上地址，页面以 https 源跑，fetch lifenote://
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
        NSError(domain: "LifeNoteLocalScheme", code: code, userInfo: [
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
        case "mp3": return "audio/mpeg"
        case "m4a": return "audio/mp4"
        case "aac": return "audio/aac"
        case "wav": return "audio/wav"
        case "ogg": return "audio/ogg"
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

/// 单机模式本地桥：JS 侧 window.LifeNoteBridge.call(method, payloadJson)
/// → 本类收到消息 → 执行 → __qzDeliver 回传 JSON。
/// 提供：选文件（NSOpenPanel，拷贝进本地媒体目录）、笔记 JSON 原子读写、
/// 媒体字节读取（发件箱补传云端用）、网络状态。
final class BridgeMediator: NSObject, WKScriptMessageHandler {
    static let notesFile = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LifeNote/notes.json")
    static let draftFile = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LifeNote/draft.json")
    static let libraryDB = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LifeNote/library.sqlite")
    static let lanTokenFile = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LifeNote/lan_token.txt")
    static let lanScopeFile = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("LifeNote/lan_scope.json")
    static let mediaDir = LocalSchemeHandler.mediaDir

    weak var webView: WKWebView?

    /// AI 请求取消：桥调用 id 与请求 id 分离，停止消息先到时也能拦住请求。
    private let aiRequestLock = NSLock()
    private var aiTasks: [String: URLSessionDataTask] = [:]
    private var aiCancelledIds: Set<String> = []
    private let lanDiscovery = LanDiscovery()

    private lazy var lanHost: LocalHostServer = {
        LocalHostServer(
            mediaDir: Self.mediaDir,
            tokenFile: Self.lanTokenFile,
            scopeFile: Self.lanScopeFile,
            jsonProvider: { try? Self.readLibraryJSON() },
            jsonWriter: { json in
                do {
                    try Self.writeLibraryJSON(json)
                    return true
                } catch {
                    return false
                }
            },
            onLibraryChanged: { [weak self] in
                self?.notifyLibraryChanged()
            }
        )
    }()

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
        case "saveDraft":
            deliver(id: id, result: saveJSON(Self.draftFile, payload))
        case "readDraft":
            deliver(id: id, result: readJSON(Self.draftFile))
        case "deleteDraft":
            try? FileManager.default.removeItem(at: Self.draftFile)
            deliver(id: id, result: ["ok": true])
        case "pickAudioLocal":
            pickAudioLocal(id: id)
        case "deleteMedia":
            deliver(id: id, result: deleteMedia(payload))
        case "listMediaFiles":
            deliver(id: id, result: listMediaFiles())
        case "lanHostStart":
            startLanHost(id: id)
        case "lanHostStop":
            lanHost.stop()
            deliver(id: id, result: lanHost.status())
        case "lanHostStatus":
            deliver(id: id, result: lanHost.status())
        case "lanHostRotateToken":
            rotateLanHostToken(id: id)
        case "lanHostSetScope":
            setLanHostScope(id: id, payload: payload)
        case "lanDiscoverHosts":
            discoverLanHosts(id: id)
        case "netStatus":
            deliver(id: id, result: ["online": AppDelegate.isOnline])
        case "httpRequest":
            httpRequest(id: id, payload: payload)
        case "cancelHttpRequest":
            cancelHttpRequest(id: id, payload: payload)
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

    private func pickAudioLocal(id: String) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.audio]
        panel.message = "选择要作为背景音乐导入的音频"
        guard let window = webView?.window else {
            deliverError(id: id, message: "窗口未就绪")
            return
        }
        panel.beginSheetModal(for: window) { [weak self] resp in
            guard let self, resp == .OK, let url = panel.url else {
                self?.deliver(id: id, result: ["items": []])
                return
            }
            if let item = Self.importAudio(url: url) {
                self.deliver(id: id, result: ["items": [item]])
            } else {
                self.deliverError(id: id, message: "音频导入失败")
            }
        }
    }

    static func importAudio(url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let ext = url.pathExtension.lowercased()
        let digest = SHA256.hash(data: data)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let ref = "\(hex).\(ext.isEmpty ? "mp3" : ext)"
        let dest = mediaDir.appendingPathComponent(ref)
        if !FileManager.default.fileExists(atPath: dest.path) {
            do {
                try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
                try data.write(to: dest, options: .atomic)
            } catch {
                return nil
            }
        }
        let ct: String
        switch ext {
        case "m4a", "aac": ct = "audio/mp4"
        case "wav": ct = "audio/wav"
        case "ogg": ct = "audio/ogg"
        default: ct = "audio/mpeg"
        }
        return [
            "ref": ref,
            "name": url.lastPathComponent,
            "contentType": ct,
            "sizeBytes": data.count,
            "isVideo": false,
            "w": 0,
            "h": 0,
        ]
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
        let sourceData = data0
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
        // 新导入媒体使用完整 SHA-256 作为稳定文件名；旧版本的短 SHA-1
        // 引用继续保留并可正常读取，避免升级时破坏已有笔记。
        let digest = SHA256.hash(data: data)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let ref = "\(hex).\(ext.isEmpty ? "bin" : ext)"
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
        var capturedAt: String? = nil
        var latitude: Double? = nil
        var longitude: Double? = nil
        let isVideo = videoExts.contains(ext)
        if let img = NSImage(contentsOf: dest),
           let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            w = cg.width
            h = cg.height
        }
        if !isVideo, let source = CGImageSourceCreateWithData(sourceData as CFData, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
            if let raw = exif?[kCGImagePropertyExifDateTimeOriginal] as? String {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
                capturedAt = formatter.date(from: raw)?.ISO8601Format()
            }
            if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
               let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
               let lon = gps[kCGImagePropertyGPSLongitude] as? Double {
                let latRef = (gps[kCGImagePropertyGPSLatitudeRef] as? String) ?? "N"
                let lonRef = (gps[kCGImagePropertyGPSLongitudeRef] as? String) ?? "E"
                latitude = latRef == "S" ? -lat : lat
                longitude = lonRef == "W" ? -lon : lon
            }
        }
        if isVideo {
            let asset = AVURLAsset(url: mediaDir.appendingPathComponent(ref))
            if let date = asset.creationDate?.dateValue {
                capturedAt = date.ISO8601Format()
            }
            if let location = asset.metadata.first(where: { $0.commonKey?.rawValue == "location" })?.stringValue,
               let coord = Self.parseIso6709(location) {
                latitude = coord.0
                longitude = coord.1
            }
        }
        var result: [String: Any] = [
            "ref": ref,
            "name": name,
            "contentType": isVideo ? "video/\(ext == "mov" ? "quicktime" : ext)"
                                   : "image/\(ext == "jpg" ? "jpeg" : (ext.isEmpty ? "jpeg" : ext))",
            "sizeBytes": data.count,
            "isVideo": isVideo,
            "w": w,
            "h": h
        ]
        if let capturedAt { result["capturedAt"] = capturedAt }
        if let latitude { result["latitude"] = latitude }
        if let longitude { result["longitude"] = longitude }
        return result
    }

    private static func parseIso6709(_ value: String) -> (Double, Double)? {
        let pattern = #"^([+-][0-9]{2}(?:\.[0-9]+)?)([+-][0-9]{3}(?:\.[0-9]+)?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              let latRange = Range(match.range(at: 1), in: value),
              let lonRange = Range(match.range(at: 2), in: value),
              let lat = Double(value[latRange]), let lon = Double(value[lonRange]) else { return nil }
        return (lat, lon)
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
    /// 全部走原生 AVFoundation，绕开 WKWebView 无法解 lifenote:// 视频的限制。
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
        guard let json = payload["json"] as? String else { return ["error": "缺 json"] }
        do {
            try Self.writeLibraryJSON(json)
            return ["ok": true]
        } catch {
            return ["error": "SQLite 保存失败: \(error.localizedDescription)"]
        }
    }

    private func readNotes() -> [String: Any] {
        do {
            if let json = try Self.readLibraryJSON() { return ["json": json] }
            // 首次启动导入旧 JSON。旧文件保留不动，作为迁移回滚副本。
            if let data = try? Data(contentsOf: Self.notesFile),
               let legacy = String(data: data, encoding: .utf8) {
                try Self.writeLibraryJSON(legacy)
                return ["json": legacy]
            }
            return ["json": ""]
        } catch {
            return ["error": "SQLite 读取失败: \(error.localizedDescription)"]
        }
    }

    private static func withLibraryDB<T>(_ body: (OpaquePointer) throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: libraryDB.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(libraryDB.path, &handle) == SQLITE_OK, let db = handle else {
            throw NSError(domain: "LifeNoteSQLite", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法打开本机数据库"])
        }
        defer { sqlite3_close(db) }
        let schema = """
        PRAGMA journal_mode=WAL;
        PRAGMA foreign_keys=ON;
        CREATE TABLE IF NOT EXISTS library_state (id INTEGER PRIMARY KEY CHECK(id=1), payload TEXT NOT NULL, updated_at TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY, applied_at TEXT NOT NULL);
        INSERT OR IGNORE INTO schema_migrations(version, applied_at) VALUES(1, strftime('%Y-%m-%dT%H:%M:%fZ','now'));
        INSERT OR IGNORE INTO schema_migrations(version, applied_at) VALUES(2, strftime('%Y-%m-%dT%H:%M:%fZ','now'));
        CREATE TABLE IF NOT EXISTS channels (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            cover_media_id TEXT,
            visibility TEXT NOT NULL DEFAULT 'private',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS posts (
            id TEXT PRIMARY KEY,
            kind TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            body TEXT NOT NULL DEFAULT '',
            url TEXT,
            channel_id TEXT,
            scope TEXT NOT NULL DEFAULT 'local',
            status TEXT NOT NULL DEFAULT 'local',
            cover_ref TEXT,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS media (
            ref TEXT PRIMARY KEY,
            name TEXT NOT NULL DEFAULT '',
            content_type TEXT,
            is_video INTEGER NOT NULL DEFAULT 0,
            width INTEGER NOT NULL DEFAULT 0,
            height INTEGER NOT NULL DEFAULT 0,
            size_bytes INTEGER NOT NULL DEFAULT 0,
            captured_at TEXT,
            latitude REAL,
            longitude REAL
        );
        CREATE TABLE IF NOT EXISTS post_media (
            post_id TEXT NOT NULL,
            media_ref TEXT NOT NULL,
            position INTEGER NOT NULL,
            PRIMARY KEY(post_id, position)
        );
        CREATE TABLE IF NOT EXISTS tags (
            name TEXT PRIMARY KEY
        );
        CREATE TABLE IF NOT EXISTS post_tags (
            post_id TEXT NOT NULL,
            tag_name TEXT NOT NULL,
            PRIMARY KEY(post_id, tag_name)
        );
        CREATE TABLE IF NOT EXISTS post_attachments (
            post_id TEXT NOT NULL,
            attachment_id TEXT NOT NULL,
            name TEXT NOT NULL DEFAULT '',
            mime_type TEXT NOT NULL DEFAULT 'application/octet-stream',
            size_bytes INTEGER NOT NULL DEFAULT 0,
            media_ref TEXT,
            url TEXT,
            position INTEGER NOT NULL,
            PRIMARY KEY(post_id, attachment_id)
        );
        CREATE INDEX IF NOT EXISTS idx_posts_channel ON posts(channel_id);
        CREATE INDEX IF NOT EXISTS idx_posts_created ON posts(created_at DESC);
        CREATE INDEX IF NOT EXISTS idx_post_media_ref ON post_media(media_ref);
        CREATE INDEX IF NOT EXISTS idx_post_tags_tag ON post_tags(tag_name);
        CREATE INDEX IF NOT EXISTS idx_post_attachments_post ON post_attachments(post_id, position);
        """
        guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK else {
            throw NSError(domain: "LifeNoteSQLite", code: 2, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
        }
        return try body(db)
    }

    static func readLibraryJSON() throws -> String? {
        try withLibraryDB { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "SELECT payload FROM library_state WHERE id=1", -1, &statement, nil) == SQLITE_OK else {
                throw NSError(domain: "LifeNoteSQLite", code: 3, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
            }
            guard sqlite3_step(statement) == SQLITE_ROW,
                  let text = sqlite3_column_text(statement, 0) else { return nil }
            return String(cString: text)
        }
    }

    private static func writeLibraryJSON(_ json: String) throws {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else {
            throw NSError(domain: "LifeNoteSQLite", code: 4, userInfo: [NSLocalizedDescriptionKey: "笔记 JSON 格式无效"])
        }
        try withLibraryDB { db in
            guard sqlite3_exec(db, "BEGIN IMMEDIATE TRANSACTION", nil, nil, nil) == SQLITE_OK else {
                throw NSError(domain: "LifeNoteSQLite", code: 5, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
            }
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            let sql = "INSERT INTO library_state(id,payload,updated_at) VALUES(1,?,strftime('%Y-%m-%dT%H:%M:%fZ','now')) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload,updated_at=excluded.updated_at"
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
                throw NSError(domain: "LifeNoteSQLite", code: 6, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
            }
            let bindResult = json.withCString { sqlite3_bind_text(statement, 1, $0, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
            guard bindResult == SQLITE_OK, sqlite3_step(statement) == SQLITE_DONE else {
                sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
                throw NSError(domain: "LifeNoteSQLite", code: 7, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
            }
            do {
                try replaceNormalizedTables(db, root: root)
                guard sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
                    throw NSError(domain: "LifeNoteSQLite", code: 8, userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
                }
            } catch {
                sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
                throw error
            }
        }
    }

    /// 将当前 JSON 快照投影到可查询的本机表。
    /// JSON 仍是兼容层，规范化表是后续局域网服务和媒体检索的稳定基础。
    private static func replaceNormalizedTables(_ db: OpaquePointer, root: [String: Any]) throws {
        let clear = "DELETE FROM post_attachments; DELETE FROM post_tags; DELETE FROM tags; DELETE FROM post_media; DELETE FROM posts; DELETE FROM channels; DELETE FROM media;"
        guard sqlite3_exec(db, clear, nil, nil, nil) == SQLITE_OK else {
            throw sqliteError(db, code: 9, message: "清理本地索引失败")
        }

        let channels = (root["channels"] as? [[String: Any]]) ?? []
        for row in channels {
            let id = string(row["id"]) ?? ""
            guard !id.isEmpty else { continue }
            try insertChannel(db, row: row)
        }

        let notes = (root["notes"] as? [[String: Any]]) ?? []
        for note in notes {
            let id = string(note["id"]) ?? ""
            guard !id.isEmpty else { continue }
            try insertPost(db, row: note)
            let mediaRows = (note["media"] as? [[String: Any]]) ?? []
            for (position, media) in mediaRows.enumerated() {
                let ref = string(media["ref"]) ?? ""
                guard !ref.isEmpty else { continue }
                try insertMedia(db, row: media)
                try insertPostMedia(db, postID: id, mediaRef: ref, position: position)
            }
            let tags = (note["tags"] as? [Any]) ?? []
            for value in tags {
                guard let tag = string(value), !tag.isEmpty else { continue }
                try insertTag(db, postID: id, tag: tag)
            }
            let attachments = (note["attachments"] as? [[String: Any]]) ?? []
            for (position, attachment) in attachments.enumerated() {
                try insertAttachment(db, postID: id, row: attachment, position: position)
            }
        }
    }

    private static func sqliteError(_ db: OpaquePointer, code: Int, message: String) -> NSError {
        NSError(domain: "LifeNoteSQLite", code: code, userInfo: [
            NSLocalizedDescriptionKey: "\(message)：\(String(cString: sqlite3_errmsg(db)))"
        ])
    }

    private static func string(_ value: Any?) -> String? {
        if let value = value as? String { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
    }

    private static func int(_ value: Any?) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        return 0
    }

    private static func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }

    private static func bindText(_ statement: OpaquePointer?, _ index: Int32, _ value: String?) -> Int32 {
        guard let value else { return sqlite3_bind_null(statement, index) }
        return value.withCString {
            sqlite3_bind_text(statement, index, $0, -1,
                              unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
    }

    private static func bindInt(_ statement: OpaquePointer?, _ index: Int32, _ value: Int) -> Int32 {
        sqlite3_bind_int64(statement, index, sqlite3_int64(value))
    }

    private static func bindDouble(_ statement: OpaquePointer?, _ index: Int32, _ value: Double?) -> Int32 {
        guard let value else { return sqlite3_bind_null(statement, index) }
        return sqlite3_bind_double(statement, index, value)
    }

    private static func run(_ db: OpaquePointer, sql: String,
                            bind: ((OpaquePointer?) -> Void)? = nil) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw sqliteError(db, code: 10, message: "准备本地索引语句失败")
        }
        defer { sqlite3_finalize(statement) }
        bind?(statement)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw sqliteError(db, code: 11, message: "写入本地索引失败")
        }
    }

    private static func insertChannel(_ db: OpaquePointer, row: [String: Any]) throws {
        try run(db, sql: "INSERT INTO channels(id,name,description,cover_media_id,visibility,created_at,updated_at) VALUES(?,?,?,?,?,?,?)") { statement in
            _ = bindText(statement, 1, string(row["id"]))
            _ = bindText(statement, 2, string(row["name"]) ?? "")
            _ = bindText(statement, 3, string(row["description"]) ?? "")
            _ = bindText(statement, 4, string(row["coverMediaId"]))
            _ = bindText(statement, 5, string(row["visibility"]) ?? "private")
            _ = bindText(statement, 6, string(row["createdAt"]) ?? "")
            _ = bindText(statement, 7, string(row["updatedAt"]) ?? string(row["createdAt"]) ?? "")
        }
    }

    private static func insertPost(_ db: OpaquePointer, row: [String: Any]) throws {
        try run(db, sql: "INSERT INTO posts(id,kind,title,body,url,channel_id,scope,status,cover_ref,created_at,updated_at) VALUES(?,?,?,?,?,?,?,?,?,?,?)") { statement in
            _ = bindText(statement, 1, string(row["id"]))
            _ = bindText(statement, 2, string(row["kind"]) ?? "image_text")
            _ = bindText(statement, 3, string(row["title"]) ?? "")
            _ = bindText(statement, 4, string(row["content"]) ?? "")
            _ = bindText(statement, 5, string(row["url"]))
            _ = bindText(statement, 6, string(row["channelId"]))
            _ = bindText(statement, 7, string(row["scope"]) ?? "local")
            _ = bindText(statement, 8, string(row["status"]) ?? "local")
            _ = bindText(statement, 9, string(row["coverRef"]))
            _ = bindText(statement, 10, string(row["createdAt"]) ?? "")
            _ = bindText(statement, 11, string(row["updatedAt"]) ?? string(row["createdAt"]) ?? "")
        }
    }

    private static func insertMedia(_ db: OpaquePointer, row: [String: Any]) throws {
        try run(db, sql: "INSERT OR REPLACE INTO media(ref,name,content_type,is_video,width,height,size_bytes,captured_at,latitude,longitude) VALUES(?,?,?,?,?,?,?,?,?,?)") { statement in
            _ = bindText(statement, 1, string(row["ref"]))
            _ = bindText(statement, 2, string(row["name"]) ?? "")
            _ = bindText(statement, 3, string(row["contentType"]))
            _ = bindInt(statement, 4, (row["isVideo"] as? Bool) == true ? 1 : 0)
            _ = bindInt(statement, 5, int(row["w"]))
            _ = bindInt(statement, 6, int(row["h"]))
            _ = bindInt(statement, 7, int(row["sizeBytes"]))
            _ = bindText(statement, 8, string(row["capturedAt"]))
            _ = bindDouble(statement, 9, double(row["latitude"]))
            _ = bindDouble(statement, 10, double(row["longitude"]))
        }
    }

    private static func insertPostMedia(_ db: OpaquePointer, postID: String, mediaRef: String, position: Int) throws {
        try run(db, sql: "INSERT INTO post_media(post_id,media_ref,position) VALUES(?,?,?)") { statement in
            _ = bindText(statement, 1, postID)
            _ = bindText(statement, 2, mediaRef)
            _ = bindInt(statement, 3, position)
        }
    }

    private static func insertTag(_ db: OpaquePointer, postID: String, tag: String) throws {
        try run(db, sql: "INSERT OR IGNORE INTO tags(name) VALUES(?)") { statement in
            _ = bindText(statement, 1, tag)
        }
        try run(db, sql: "INSERT OR IGNORE INTO post_tags(post_id,tag_name) VALUES(?,?)") { statement in
            _ = bindText(statement, 1, postID)
            _ = bindText(statement, 2, tag)
        }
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

    private func listMediaFiles() -> [String: Any] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: Self.mediaDir, includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles])) ?? []
        let rows: [[String: Any]] = files.compactMap { url in
            guard isValidRef(url.lastPathComponent),
                  let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
                  let size = values.fileSize else { return nil }
            return ["ref": url.lastPathComponent, "sizeBytes": size]
        }
        return ["files": rows]
    }

    private func startLanHost(id: String) {
        lanHost.start { [weak self] result in
            guard let self else { return }
            DispatchQueue.main.async {
                switch result {
                case .success(let value): self.deliver(id: id, result: value)
                case .failure(let error): self.deliver(id: id, result: ["error": "局域网服务启动失败: \(error.localizedDescription)"])
                }
            }
        }
    }

    private func rotateLanHostToken(id: String) {
        lanHost.rotateToken { [weak self] result in
            guard let self else { return }
            DispatchQueue.main.async {
                switch result {
                case .success(let value): self.deliver(id: id, result: value)
                case .failure(let error): self.deliver(id: id, result: ["error": "令牌生成失败: \(error.localizedDescription)"])
                }
            }
        }
    }

    private func discoverLanHosts(id: String) {
        lanDiscovery.discover { [weak self] hosts in
            self?.deliver(id: id, result: ["hosts": hosts])
        }
    }

    private func setLanHostScope(id: String, payload: [String: Any]) {
        let mode = (payload["mode"] as? String) == "channels" ? "channels" : "all"
        let channels = (payload["channels"] as? [Any] ?? []).compactMap { $0 as? String }
        deliver(id: id, result: lanHost.setScope(mode: mode, channels: channels))
    }

    /// 远程发布写入本机空间后通知 Web 页面重新读取，避免主屏幕停留在旧列表。
    private func notifyLibraryChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(
                "window.__qzLibraryChanged && window.__qzLibraryChanged()",
                completionHandler: nil)
        }
    }

    /// ref 只允许 [0-9a-z_.]，防路径穿越。
    private func isValidRef(_ ref: String) -> Bool {
        !ref.isEmpty && ref.count <= 128 &&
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

        // 停止消息可能先于请求到达：记下 id，请求真正发出前就拦掉。
        let requestId = (payload["requestId"] as? String) ?? id
        aiRequestLock.lock()
        let alreadyCancelled = aiCancelledIds.remove(requestId) != nil
        aiRequestLock.unlock()
        if alreadyCancelled {
            deliverError(id: id, message: "已停止生成")
            return
        }

        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            self.aiRequestLock.lock()
            let cancelled = self.aiCancelledIds.remove(requestId) != nil
            self.aiTasks.removeValue(forKey: requestId)
            self.aiRequestLock.unlock()
            if cancelled || (error as NSError?)?.code == NSURLErrorCancelled {
                self.deliverError(id: id, message: "已停止生成")
                return
            }
            if let error = error {
                self.deliverError(id: id, message: "网络请求失败：\(error.localizedDescription)")
                return
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            self.deliver(id: id, result: ["status": status, "body": body])
        }
        aiRequestLock.lock()
        aiTasks[requestId] = task
        aiRequestLock.unlock()
        task.resume()
    }

    /// 停止指定 AI 请求；请求已结束时是空操作。
    private func cancelHttpRequest(id: String, payload: [String: Any]) {
        guard let requestId = payload["requestId"] as? String else {
            deliver(id: id, result: ["ok": false])
            return
        }
        aiRequestLock.lock()
        let task = aiTasks.removeValue(forKey: requestId)
        if task == nil { aiCancelledIds.insert(requestId) }
        aiRequestLock.unlock()
        task?.cancel()
        deliver(id: id, result: ["ok": true])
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

    private static func insertAttachment(_ db: OpaquePointer, postID: String,
                                         row: [String: Any], position: Int) throws {
        let attachmentID = string(row["id"])?.isEmpty == false
            ? string(row["id"])!
            : "\(postID)-attachment-\(position)"
        try run(db, sql: "INSERT INTO post_attachments(post_id,attachment_id,name,mime_type,size_bytes,media_ref,url,position) VALUES(?,?,?,?,?,?,?,?)") { statement in
            _ = bindText(statement, 1, postID)
            _ = bindText(statement, 2, attachmentID)
            _ = bindText(statement, 3, string(row["name"]) ?? "")
            _ = bindText(statement, 4, string(row["mimeType"]) ?? string(row["mime_type"]) ?? "application/octet-stream")
            _ = bindInt(statement, 5, int(row["sizeBytes"] ?? row["size_bytes"]))
            _ = bindText(statement, 6, string(row["ref"]) ?? string(row["mediaRef"]))
            _ = bindText(statement, 7, string(row["url"]))
            _ = bindInt(statement, 8, position)
        }
    }
}

/// 家庭 Wi-Fi 主机：用户在家庭页主动开启后才监听端口。
/// 允许受令牌保护的文字/链接与媒体发布；令牌持久化，可重新生成失效。
final class LocalHostServer {
    /// 传输单个图片的上限。请求先经过长度校验，超限立即断开，避免无界内存占用。
    private static let maxRequestBodyBytes = 16 * 1024 * 1024
    /// 固定端口让主机重启后客户端仍能复用保存的地址；仅用户主动开启共享时才监听。
    private static let preferredPort: UInt16 = 49152
    private let queue = DispatchQueue(label: "lifenote.lan-host")
    private let mediaDir: URL
    private let tokenFile: URL
    private let scopeFile: URL
    private let jsonProvider: () -> String?
    private let jsonWriter: (String) -> Bool
    private let onLibraryChanged: () -> Void
    private var listener: NWListener?
    private var bonjourService: NetService?
    private var scopeMode = "all"
    private var scopeChannels: [String] = []
    private(set) var token: String?
    private(set) var port: UInt16?

    init(mediaDir: URL, tokenFile: URL, scopeFile: URL,
         jsonProvider: @escaping () -> String?,
         jsonWriter: @escaping (String) -> Bool,
         onLibraryChanged: @escaping () -> Void = {}) {
        self.mediaDir = mediaDir
        self.tokenFile = tokenFile
        self.scopeFile = scopeFile
        self.jsonProvider = jsonProvider
        self.jsonWriter = jsonWriter
        self.onLibraryChanged = onLibraryChanged
        loadScope()
    }

    var isRunning: Bool { listener != nil && port != nil }

    private func loadScope() {
        guard let data = try? Data(contentsOf: scopeFile),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        scopeMode = (object["mode"] as? String) == "channels" ? "channels" : "all"
        scopeChannels = (object["channels"] as? [Any] ?? []).compactMap { $0 as? String }
    }

    private func persistScope() {
        let object: [String: Any] = ["mode": scopeMode, "channels": scopeChannels]
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        let dir = scopeFile.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: scopeFile, options: .atomic)
    }

    func setScope(mode: String, channels: [String]) -> [String: Any] {
        scopeMode = mode == "channels" ? "channels" : "all"
        scopeChannels = Array(Set(channels.filter { !$0.isEmpty })).sorted()
        persistScope()
        return status()
    }

    private func noteChannelId(_ note: [String: Any]) -> String {
        (note["channelId"] as? String) ?? ""
    }

    private func sharedNotes(_ notes: [[String: Any]]) -> [[String: Any]] {
        if scopeMode == "all" { return notes }
        return notes.filter { scopeChannels.contains(noteChannelId($0)) }
    }

    private func sharedChannels(_ channels: [[String: Any]]) -> [[String: Any]] {
        if scopeMode == "all" { return channels }
        return channels.filter { scopeChannels.contains(($0["id"] as? String) ?? "") }
    }

    /// 令牌持久化到应用私有目录，避免每次开启共享都让所有设备重新配对。
    private func loadOrCreateToken() -> String {
        if let raw = try? String(contentsOf: tokenFile, encoding: .utf8) {
            let saved = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !saved.isEmpty { return saved }
        }
        let fresh = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let dir = tokenFile.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? Data(fresh.utf8).write(to: tokenFile, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tokenFile.path)
        return fresh
    }

    func rotateToken(completion: @escaping (Result<[String: Any], Error>) -> Void) {
        let wasRunning = isRunning
        stop()
        try? FileManager.default.removeItem(at: tokenFile)
        if wasRunning {
            start(completion: completion)
        } else {
            completion(.success(status()))
        }
    }

    func start(completion: @escaping (Result<[String: Any], Error>) -> Void) {
        if isRunning {
            completion(.success(status()))
            return
        }
        do {
            let newListener = try NWListener(
                using: .tcp, on: NWEndpoint.Port(rawValue: Self.preferredPort)!)
            let newToken = loadOrCreateToken()
            token = newToken
            newListener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.port = newListener.port?.rawValue
                    if let port = self.port { self.publishBonjour(port: port) }
                    completion(.success(self.status()))
                case .failed(let error):
                    self.listener = nil
                    self.port = nil
                    self.token = nil
                    self.stopBonjour()
                    completion(.failure(error))
                case .cancelled:
                    self.listener = nil
                    self.port = nil
                default:
                    break
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            listener = newListener
            newListener.start(queue: queue)
        } catch {
            completion(.failure(error))
        }
    }

    func stop() {
        listener?.cancel()
        stopBonjour()
        listener = nil
        port = nil
        token = nil
    }

    func status() -> [String: Any] {
        [
            "running": isRunning,
            "port": port ?? 0,
            "token": token ?? "",
            "bonjour": bonjourService != nil,
            "addresses": Self.localIPv4Addresses(),
            "scopeMode": scopeMode,
            "scopeChannels": scopeChannels
        ]
    }

    private func publishBonjour(port: UInt16) {
        stopBonjour()
        let service = NetService(
            domain: "local.", type: "_lifenote._tcp.", name: "生活笔记", port: Int32(port))
        service.includesPeerToPeer = true
        let txt: [String: Data] = [
            "name": Data("生活笔记".utf8),
            "version": Data("1".utf8)
        ]
        service.setTXTRecord(NetService.data(fromTXTRecord: txt))
        service.schedule(in: .main, forMode: .default)
        service.publish()
        bonjourService = service
    }

    private func stopBonjour() {
        bonjourService?.stop()
        bonjourService?.remove(from: .main, forMode: .default)
        bonjourService = nil
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 128 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self else { connection.cancel(); return }
            var request = buffer
            if let data { request.append(data) }
            if let end = request.range(of: Data("\r\n\r\n".utf8)) {
                let header = request.subdata(in: 0..<end.lowerBound)
                let bodyStart = end.upperBound
                guard let bodyLength = Self.contentLength(header),
                      bodyLength <= Self.maxRequestBodyBytes else {
                    let response = self.jsonResponse(["error": "请求体超过 16 MB 限制"], status: 413)
                    connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
                    return
                }
                if Self.requestPath(header) == "/api/v1/media",
                   Self.requestMethod(header) == "POST" {
                    self.receiveUpload(connection, header: header,
                                       initialBody: request.subdata(in: bodyStart..<request.count),
                                       expectedBytes: bodyLength)
                    return
                }
                if request.count < bodyStart + bodyLength {
                    if request.count >= Self.maxRequestBodyBytes + 128 * 1024 {
                        connection.cancel()
                        return
                    }
                    self.receive(connection, buffer: request)
                    return
                }
                let body = request.subdata(in: bodyStart..<(bodyStart + bodyLength))
                let response = self.respond(header, body: body)
                connection.send(content: response, completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }
            if request.count >= 128 * 1024 || isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(connection, buffer: request)
        }
    }

    /// 媒体请求按 Network.framework 数据块写入临时文件，内存只保留当前网络块。
    private func receiveUpload(_ connection: NWConnection, header: Data,
                               initialBody: Data, expectedBytes: Int) {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("lifenote-upload-\(UUID().uuidString).tmp")
        var hasher = SHA256()
        hasher.update(data: initialBody)
        do {
            try initialBody.write(to: temp, options: .atomic)
        } catch {
            sendUploadResponse(connection, response: jsonResponse(["error": "无法创建上传临时文件"], status: 500), temp: temp)
            return
        }
        receiveUploadChunk(connection, header: header, temp: temp,
                           received: initialBody.count, expected: expectedBytes,
                           hasher: hasher)
    }

    private func receiveUploadChunk(_ connection: NWConnection, header: Data,
                                    temp: URL, received: Int, expected: Int,
                                    hasher: SHA256) {
        if received >= expected {
            let response = finishUpload(header: header, temp: temp, expected: expected,
                                        digest: hasher.finalize())
            sendUploadResponse(connection, response: response, temp: temp)
            return
        }
        connection.receive(minimumIncompleteLength: 1, maximumLength: min(128 * 1024, expected - received)) {
            [weak self] data, _, complete, error in
            guard let self else { connection.cancel(); try? FileManager.default.removeItem(at: temp); return }
            guard let data, !data.isEmpty, !complete || received + data.count >= expected,
                  error == nil else {
                self.sendUploadResponse(connection, response: self.jsonResponse(["error": "上传中断"], status: 400), temp: temp)
                return
            }
            do {
                let handle = try FileHandle(forWritingTo: temp)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } catch {
                self.sendUploadResponse(connection, response: self.jsonResponse(["error": "写入上传临时文件失败"], status: 500), temp: temp)
                return
            }
            var nextHasher = hasher
            nextHasher.update(data: data)
            self.receiveUploadChunk(connection, header: header, temp: temp,
                                    received: received + data.count, expected: expected,
                                    hasher: nextHasher)
        }
    }

    private func finishUpload(header: Data, temp: URL, expected: Int,
                              digest: SHA256.Digest) -> Data {
        guard let request = String(data: header, encoding: .utf8) else {
            return jsonResponse(["error": "请求头无效"], status: 400)
        }
        let lines = request.components(separatedBy: "\r\n")
        var authorization = ""
        var name = "media.bin"
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1).map(String.init)
            guard pair.count == 2 else { continue }
            if pair[0].lowercased() == "authorization" { authorization = pair[1].trimmingCharacters(in: .whitespaces) }
            if pair[0].lowercased() == "x-file-name" { name = (pair[1].removingPercentEncoding ?? pair[1]).components(separatedBy: "/").last ?? "media.bin" }
        }
        guard let token, authorization == "Bearer \(token)" else {
            return jsonResponse(["error": "需要配对令牌"], status: 401)
        }
        let ext = (name as NSString).pathExtension.lowercased()
        guard expected > 0, expected <= Self.maxRequestBodyBytes,
              (try? temp.resourceValues(forKeys: [.fileSizeKey]).fileSize) == expected,
              ["jpg", "jpeg", "png", "gif", "webp", "heic", "mp4", "mov", "m4v",
               "mp3", "m4a", "aac", "wav", "ogg"].contains(ext),
              Self.matchesMediaSignature(temp, ext: ext) else {
            return jsonResponse(["error": "媒体为空、格式无效或大小不符"], status: 415)
        }
        let hash = digest.map { String(format: "%02x", $0) }.joined()
        let ref = "\(hash).\(ext)"
        do {
            try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
            let destination = mediaDir.appendingPathComponent(ref)
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.moveItem(at: temp, to: destination)
            }
        } catch {
            return jsonResponse(["error": "媒体写入空间失败"], status: 500)
        }
        return jsonResponse(["ref": ref, "name": name, "sizeBytes": expected,
                             "isVideo": ["mp4", "mov", "m4v"].contains(ext)], status: 201)
    }

    private func sendUploadResponse(_ connection: NWConnection, response: Data, temp: URL) {
        try? FileManager.default.removeItem(at: temp)
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func matchesMediaSignature(_ url: URL, ext: String) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let bytes = (try? handle.read(upToCount: 16)) ?? Data()
        guard bytes.count >= 4 else { return false }
        switch ext {
        case "jpg", "jpeg":
            return bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF
        case "png":
            return bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        case "gif":
            return String(data: bytes.prefix(6), encoding: .ascii)?.hasPrefix("GIF8") == true
        case "webp":
            return bytes.count >= 12 && String(data: bytes[0..<4], encoding: .ascii) == "RIFF"
                && String(data: bytes[8..<12], encoding: .ascii) == "WEBP"
        case "heic":
            return bytes.count >= 12 && String(data: bytes[4..<8], encoding: .ascii) == "ftyp"
        case "mp4", "mov", "m4v", "m4a":
            return bytes.count >= 12 && String(data: bytes[4..<8], encoding: .ascii) == "ftyp"
        case "mp3":
            return bytes.starts(with: [0x49, 0x44, 0x33]) || (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0)
        case "aac":
            return bytes[0] == 0xFF && (bytes[1] & 0xF0) == 0xF0
        case "wav":
            return bytes.count >= 12 && String(data: bytes[0..<4], encoding: .ascii) == "RIFF"
                && String(data: bytes[8..<12], encoding: .ascii) == "WAVE"
        case "ogg":
            return bytes.starts(with: [0x4F, 0x67, 0x67, 0x53])
        default:
            return false
        }
    }

    private static func requestPath(_ header: Data) -> String {
        guard let line = String(data: header, encoding: .utf8)?.components(separatedBy: "\r\n").first else { return "" }
        return line.split(separator: " ").dropFirst().first.map(String.init)?.split(separator: "?").first.map(String.init) ?? ""
    }

    private static func requestMethod(_ header: Data) -> String {
        String(data: header, encoding: .utf8)?.components(separatedBy: " ").first ?? ""
    }

    private func respond(_ data: Data, body: Data = Data()) -> Data {
        guard let request = String(data: data, encoding: .utf8) else {
            return response(status: 400, mime: "text/plain; charset=utf-8", body: Data("Bad Request".utf8))
        }
        let lines = request.components(separatedBy: "\r\n")
        guard let first = lines.first else {
            return response(status: 400, mime: "text/plain; charset=utf-8", body: Data("Bad Request".utf8))
        }
        let parts = first.split(separator: " ", maxSplits: 2).map(String.init)
        guard parts.count >= 2, parts[0] == "GET" || parts[0] == "POST" else {
            return response(status: 405, mime: "text/plain; charset=utf-8", body: Data("Only GET and POST are supported".utf8), extra: ["Allow": "GET, POST"])
        }
        let method = parts[0]
        var authorization: String?
        var rangeHeader: String?
        var ifNoneMatch: String?
        var uploadName = "media.bin"
        var contentType = "application/octet-stream"
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1).map(String.init)
            if pair.count == 2, pair[0].lowercased() == "authorization" {
                authorization = pair[1].trimmingCharacters(in: .whitespaces)
            }
            if pair.count == 2, pair[0].lowercased() == "range" {
                rangeHeader = pair[1].trimmingCharacters(in: .whitespaces)
            }
            if pair.count == 2, pair[0].lowercased() == "if-none-match" {
                ifNoneMatch = pair[1].trimmingCharacters(in: .whitespaces)
            }
            if pair.count == 2, pair[0].lowercased() == "x-file-name" {
                uploadName = (pair[1].removingPercentEncoding ?? pair[1])
                    .components(separatedBy: "/").last ?? "media.bin"
            }
            if pair.count == 2, pair[0].lowercased() == "content-type" {
                contentType = pair[1].split(separator: ";").first.map(String.init) ?? "application/octet-stream"
            }
        }
        let path = parts[1].split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"
        if path == "/api/v1/health" {
            return jsonResponse(["ok": true, "service": "lifenote-lan", "auth": "bearer"])
        }
        guard let token, authorization == "Bearer \(token)" else {
            return jsonResponse(["error": "需要配对令牌"], status: 401, extra: ["WWW-Authenticate": "Bearer"])
        }
        if method == "POST" && path == "/api/v1/media" {
            guard !body.isEmpty, body.count <= Self.maxRequestBodyBytes else {
                return jsonResponse(["error": "媒体为空或超过 16 MB"], status: 413)
            }
            let ext = (uploadName as NSString).pathExtension.lowercased()
            let allowed = ["jpg", "jpeg", "png", "gif", "webp", "heic", "mp4", "mov", "m4v",
                           "mp3", "m4a", "aac", "wav", "ogg"]
            guard allowed.contains(ext) else {
                return jsonResponse(["error": "不支持的媒体格式"], status: 415)
            }
            let hash = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
            let ref = "\(hash).\(ext)"
            let destination = mediaDir.appendingPathComponent(ref)
            do {
                try FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
                if !FileManager.default.fileExists(atPath: destination.path) {
                    try body.write(to: destination, options: .atomic)
                }
            } catch {
                return jsonResponse(["error": "媒体写入失败"], status: 500)
            }
            return jsonResponse(["ref": ref, "name": uploadName, "contentType": contentType,
                                 "sizeBytes": body.count,
                                 "isVideo": ["mp4", "mov", "m4v"].contains(ext)], status: 201)
        }
        if method == "POST" && path == "/api/v1/posts" {
            guard body.count <= 512 * 1024,
                  let payload = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
                return jsonResponse(["error": "发布内容格式无效"], status: 400)
            }
            let title = (payload["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let content = (payload["content"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let submittedURL = (payload["url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !submittedURL.isEmpty {
                guard let parsedURL = URLComponents(string: submittedURL),
                      ["http", "https"].contains(parsedURL.scheme?.lowercased() ?? ""),
                      parsedURL.host?.isEmpty == false else {
                    return jsonResponse(["error": "链接必须是有效的 http 或 https 地址"], status: 422)
                }
            }
            let mediaRows = payload["media"] as? [[String: Any]] ?? []
            guard !title.isEmpty || !content.isEmpty || !mediaRows.isEmpty,
                  title.count <= 120, content.count <= 10000 else {
                return jsonResponse(["error": "标题或正文为空，或超过长度限制"], status: 422)
            }
            let postedChannelId = (payload["channelId"] as? String ?? "")
            if scopeMode == "channels" && !scopeChannels.contains(postedChannelId) {
                return jsonResponse(["error": "只能发布到已共享的频道"], status: 403)
            }
            let safeMediaRows = mediaRows.filter { row in
                guard let ref = row["ref"] as? String, Self.isValidRef(ref) else { return false }
                return FileManager.default.fileExists(atPath: mediaDir.appendingPathComponent(ref).path)
            }
            guard safeMediaRows.count == mediaRows.count else {
                return jsonResponse(["error": "帖子包含未上传或无效的媒体引用"], status: 422)
            }
            guard let raw = jsonProvider(), let data = raw.data(using: .utf8),
                  var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return jsonResponse(["error": "本机空间暂不可写"], status: 503)
            }
            var note: [String: Any] = [
                "id": "l_\(UUID().uuidString.lowercased())",
                "kind": ["link", "video", "image_text", "article", "thought"].contains(payload["kind"] as? String ?? "")
                    ? (payload["kind"] as? String ?? "thought") : "thought",
                "title": title,
                "content": content,
                "tags": (payload["tags"] as? [Any] ?? []).compactMap { $0 as? String },
                "attachments": [],
                "createdAt": ISO8601DateFormatter().string(from: Date()),
                "updatedAt": ISO8601DateFormatter().string(from: Date()),
                "scope": "local",
                "status": "local",
                "media": safeMediaRows,
                "coverRef": payload["coverRef"] as? String ?? NSNull(),
                "coverW": 0,
                "coverH": 0,
                "likes": 0,
                "commentsCount": 0,
                "pendingCloud": false
            ]
            if !postedChannelId.isEmpty {
                note["channelId"] = postedChannelId
            }
            if let audio = payload["audioRef"] as? String, Self.isValidRef(audio),
               FileManager.default.fileExists(atPath: mediaDir.appendingPathComponent(audio).path) {
                note["audioRef"] = audio
                note["audioName"] = payload["audioName"] as? String ?? "背景音乐"
            }
            if !submittedURL.isEmpty { note["url"] = submittedURL }
            var notes = root["notes"] as? [[String: Any]] ?? []
            notes.insert(note, at: 0)
            root["notes"] = notes
            guard let encoded = try? JSONSerialization.data(withJSONObject: root),
                  let json = String(data: encoded, encoding: .utf8), jsonWriter(json) else {
                return jsonResponse(["error": "本机空间写入失败"], status: 503)
            }
            onLibraryChanged()
            return jsonResponse(["note": note], status: 201)
        }
        if path == "/api/v1/space" || path == "/api/v1/posts" {
            guard let json = jsonProvider(), let raw = json.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else {
                return jsonResponse(["error": "本机空间暂不可读"], status: 503)
            }
            let allNotes = root["notes"] as? [[String: Any]] ?? []
            let allChannels = root["channels"] as? [[String: Any]] ?? []
            let notes = sharedNotes(allNotes)
            let channels = sharedChannels(allChannels)
            if path == "/api/v1/posts" {
                return jsonResponse(["notes": notes, "channels": channels])
            }
            return jsonResponse(["name": "生活笔记", "postCount": notes.count, "channelCount": channels.count])
        }
        if path.hasPrefix("/api/v1/media/") {
            let ref = String(path.dropFirst("/api/v1/media/".count)).removingPercentEncoding ?? ""
            guard Self.isValidRef(ref) else {
                return jsonResponse(["error": "非法媒体引用"], status: 400)
            }
            let url = mediaDir.appendingPathComponent(ref)
            guard let data = try? Data(contentsOf: url) else {
                return jsonResponse(["error": "媒体不存在"], status: 404)
            }
            let mime = Self.mime(for: ref)
            let etag = "\"\(ref)\""
            if ifNoneMatch == etag || ifNoneMatch == ref {
                return response(status: 304, mime: mime, body: Data(), extra: [
                    "ETag": etag,
                    "Cache-Control": "private, max-age=3600"
                ])
            }
            if let rangeHeader, let range = Self.parseRange(rangeHeader, count: data.count) {
                let slice = data.subdata(in: range.start..<range.end)
                return response(status: 206, mime: mime, body: slice, extra: [
                    "Accept-Ranges": "bytes",
                    "Content-Range": "bytes \(range.start)-\(range.end - 1)/\(data.count)",
                    "ETag": etag,
                    "Cache-Control": "private, max-age=3600"
                ])
            }
            return response(status: 200, mime: mime, body: data, extra: [
                "Accept-Ranges": "bytes",
                "ETag": etag,
                "Cache-Control": "private, max-age=3600"
            ])
        }
        return jsonResponse(["error": "未找到"], status: 404)
    }

    private static func contentLength(_ data: Data) -> Int? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: "\r\n") {
            let pair = line.split(separator: ":", maxSplits: 1).map(String.init)
            if pair.count == 2, pair[0].lowercased() == "content-length" {
                guard let length = Int(pair[1].trimmingCharacters(in: .whitespaces)), length >= 0 else { return nil }
                return length
            }
        }
        return 0
    }

    private func jsonResponse(_ value: [String: Any], status: Int = 200,
                              extra: [String: String] = [:]) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
        return response(status: status, mime: "application/json; charset=utf-8", body: body, extra: extra)
    }

    private func response(status: Int, mime: String, body: Data,
                          extra: [String: String] = [:]) -> Data {
        let phrases = [200: "OK", 206: "Partial Content", 304: "Not Modified", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed", 413: "Payload Too Large", 415: "Unsupported Media Type", 422: "Unprocessable Entity", 503: "Service Unavailable"]
        var headers = [
            "Content-Type": mime,
            "Content-Length": String(body.count),
            "Connection": "close",
            "Access-Control-Allow-Origin": "*"
        ]
        for (key, value) in extra { headers[key] = value }
        let headerText = headers.map { "\($0.key): \($0.value)" }.joined(separator: "\r\n")
        return Data("HTTP/1.1 \(status) \(phrases[status] ?? "Response")\r\n\(headerText)\r\n\r\n".utf8) + body
    }

    private static func isValidRef(_ ref: String) -> Bool {
        !ref.isEmpty && ref.count <= 128 && ref.allSatisfy {
            ($0.isLowercase && $0.isLetter) || $0.isNumber || $0 == "." || $0 == "_"
        }
    }

    private static func parseRange(_ value: String, count: Int) -> (start: Int, end: Int)? {
        guard value.lowercased().hasPrefix("bytes="), count > 0 else { return nil }
        let spec = value.dropFirst("bytes=".count).split(separator: "-", maxSplits: 1)
        guard let first = spec.first else { return nil }
        if first.isEmpty, let suffix = Int(spec.last ?? ""), suffix > 0 {
            let length = min(suffix, count)
            return (count - length, count)
        }
        guard let start = Int(first), start >= 0, start < count else { return nil }
        let endInclusive = spec.count > 1 && !spec[1].isEmpty
            ? min(Int(spec[1]) ?? (count - 1), count - 1)
            : count - 1
        guard endInclusive >= start else { return nil }
        return (start, endInclusive + 1)
    }

    private static func mime(for ref: String) -> String {
        switch (ref as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "heic": return "image/heic"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        case "webm": return "video/webm"
        default: return "application/octet-stream"
        }
    }

    private static func localIPv4Addresses() -> [String] {
        var result: [String] = []
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return result }
        defer { freeifaddrs(interfaces) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let address = pointer.pointee.ifa_addr
            guard let address, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(pointer.pointee.ifa_flags)
            guard flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            var socketAddress = address.pointee
            getnameinfo(&socketAddress, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            let value = String(cString: host)
            if !value.isEmpty { result.append(value) }
        }
        return Array(Set(result)).sorted()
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

/// 局域网主机发现：在 Mac 壳内用 Bonjour 搜索 `_lifenote._tcp` 并解析 IPv4。
/// WKWebView 里的 Web 构建没有 dart:io，无法自己跑 mDNS，所以走原生桥。
final class LanDiscovery: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private let browser = NetServiceBrowser()
    private var services: [NetService] = []
    private var hosts: [[String: Any]] = []
    private var seen = Set<String>()
    private var completion: (([[String: Any]]) -> Void)?
    private var timeoutWork: DispatchWorkItem?

    func discover(timeout seconds: TimeInterval = 2.5,
                  completion: @escaping ([[String: Any]]) -> Void) {
        self.completion = completion
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.browser.delegate = self
            self.browser.searchForServices(ofType: "_lifenote._tcp.", inDomain: "local.")
            let work = DispatchWorkItem { [weak self] in self?.finish() }
            self.timeoutWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        }
    }

    private func finish() {
        guard completion != nil else { return }
        timeoutWork?.cancel()
        timeoutWork = nil
        browser.stop()
        for service in services { service.stop() }
        services.removeAll()
        let result = hosts
        let done = completion
        completion = nil
        DispatchQueue.main.async { done?(result) }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService,
                           moreComing: Bool) {
        services.append(service)
        service.delegate = self
        service.schedule(in: .main, forMode: .common)
        service.resolve(withTimeout: 2.0)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        guard let host = Self.ipv4(from: sender.addresses), sender.port > 0 else { return }
        let key = "\(host):\(sender.port)"
        guard !seen.contains(key) else { return }
        seen.insert(key)
        hosts.append([
            "name": sender.name,
            "host": host,
            "port": sender.port
        ])
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {}

    func netServiceBrowser(_ browser: NetServiceBrowser,
                           didNotSearch errorDict: [String: NSNumber]) {
        finish()
    }

    private static func ipv4(from addresses: [Data]?) -> String? {
        guard let addresses else { return nil }
        for data in addresses {
            let ip: String? = data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return nil }
                let sa = base.assumingMemoryBound(to: sockaddr.self)
                guard Int32(sa.pointee.sa_family) == AF_INET else { return nil }
                let sin = base.assumingMemoryBound(to: sockaddr_in.self)
                var addr = sin.pointee.sin_addr
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                guard inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                    return nil
                }
                return String(cString: buffer)
            }
            if let ip { return ip }
        }
        return nil
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!
    private var uiDelegate: ShellUIDelegate?
    private let monitor = NWPathMonitor()
    static var isOnline = true
    private let mediator = BridgeMediator()

    /// 默认加载随 App 打包的本地页面：代码改完重新打包就能看到，离线也能用。
    private static let localURL = "lifenote://local/index.html"
    /// 线上正式域名：唯一被云端 CORS 与 OAuth 中转放行的来源。
    /// 需要验证码 / 微信 / WorkBuddy 云登录时，用 QZ_ONLINE=1 启动壳。
    private static let onlineURL =
        "https://2117573896260444160.app.workbuddy.host/?sharecode=GWQTTDIO2P"

    /// 旧数据目录 Application Support/Quanzi 首次迁移到 LifeNote。
    /// 目标目录已存在时不动旧目录（当作备份保留），避免合并冲突。
    static func migrateLegacyDataDir() {
        let fm = FileManager.default
        guard let base = fm.urls(for: .applicationSupportDirectory,
                                 in: .userDomainMask).first else { return }
        let legacy = base.appendingPathComponent("Quanzi", isDirectory: true)
        let target = base.appendingPathComponent("LifeNote", isDirectory: true)
        guard fm.fileExists(atPath: legacy.path),
              !fm.fileExists(atPath: target.path) else { return }
        do {
            try fm.moveItem(at: legacy, to: target)
        } catch {
            // 跨卷等场景 moveItem 失败时退回逐项复制。
            try? fm.createDirectory(at: target, withIntermediateDirectories: true)
            if let items = try? fm.contentsOfDirectory(
                at: legacy, includingPropertiesForKeys: nil) {
                for item in items {
                    let dest = target.appendingPathComponent(item.lastPathComponent)
                    if !fm.fileExists(atPath: dest.path) {
                        try? fm.copyItem(at: item, to: dest)
                    }
                }
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 改名前数据在 Application Support/Quanzi，首次启动原子迁移到 LifeNote，
        // 旧目录随之消失；两个目录都存在时保留两者，避免误删。
        AppDelegate.migrateLegacyDataDir()
        buildMainMenu()

        let root = Bundle.main.resourceURL!
            .appendingPathComponent("site_publish", isDirectory: true)

        // 单机目录：Application Support/LifeNote/{notes.json, media/}
        try? FileManager.default.createDirectory(
            at: BridgeMediator.mediaDir, withIntermediateDirectories: true)
        // 旧数据里的 HEIC 等转成 JPEG（引用名不变，老笔记直接恢复显示）
        BridgeMediator.migrateIncompatibleMedia()

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(
            LocalSchemeHandler(root: root),
            forURLScheme: "lifenote"
        )
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        // 本地桥 shim：定义 window.LifeNoteBridge（存在 = 原生壳，浏览器端无此对象）。
        let shim = """
        (function() {
          if (window.LifeNoteBridge) return;
          window.__qzSeq = 0;
          window.__qzCb = {};
          window.LifeNoteBridge = {
            available: true,
            call: function(method, payloadJson) {
              return new Promise(function(resolve, reject) {
                var id = 'r' + (++window.__qzSeq);
                var timer = setTimeout(function() {
                  if (window.__qzCb[id]) { delete window.__qzCb[id]; reject(new Error('bridge timeout')); }
                }, 60000);
                window.__qzCb[id] = { resolve: resolve, reject: reject, timer: timer };
                window.webkit.messageHandlers.lifeNoteBridge.postMessage(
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
          window.__qzLibraryChanged = function() {
            document.dispatchEvent(new CustomEvent('qz-library-changed'));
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
        config.userContentController.add(mediator, name: "lifeNoteBridge")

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

        // 默认加载本地包，确保每次打包后界面就是最新代码；云登录才切线上。
        let useOnline = ProcessInfo.processInfo.environment["QZ_ONLINE"] == "1"
        let url = URL(string: useOnline ? Self.onlineURL : Self.localURL)!
        // 主文档忽略缓存：线上模式避免旧 index.html 卡住构建号自愈；
        // 本地模式确保读到 App 包里刚替换的页面。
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
        monitor.start(queue: DispatchQueue(label: "lifenote.net"))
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
