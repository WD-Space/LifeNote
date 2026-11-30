import Cocoa
import WebKit

/// 本地资源 scheme：把 site_publish 当成站点根目录，避开 file:// 的资源限制。
/// 仅用于离线演示（QZ_LOCAL=1）；默认桌面壳加载线上正式域名，云登录才可用。
final class LocalSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root: URL

    init(root: URL) {
        self.root = root
        super.init()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(Self.error(400))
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
        case "mp4": return "video/mp4"
        case "webm": return "video/webm"
        case "mov": return "video/quicktime"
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!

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

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(
            LocalSchemeHandler(root: root),
            forURLScheme: "quanzi"
        )
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.setValue(false, forKey: "drawsBackground")

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "圈子"
        window.center()
        window.contentView = webView
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        let useLocal = ProcessInfo.processInfo.environment["QZ_LOCAL"] == "1"
        let url = URL(string: useLocal ? Self.localURL : Self.onlineURL)!
        webView.load(URLRequest(url: url))
    }

    /// Cmd+C / Cmd+V / Cmd+A 靠系统主菜单派发到第一响应者（WKWebView 内的输入框）。
    /// 纯代码创建的窗口没有主菜单时，右键菜单能粘但快捷键失效。
    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出圈子",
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
