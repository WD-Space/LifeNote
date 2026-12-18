# DailyNote（生活笔记）

本地优先的私人内容空间：照片、视频和文字整理成内容流，按频道沉淀；可由 Mac 托管家庭空间（NAS 主机形态后续支持），同一 Wi-Fi 下多设备访问。云端是可选能力，不是前置条件。

- 产品定位与阶段规划：[PRODUCT_DIRECTION.md](PRODUCT_DIRECTION.md)
- 数据模型、目录格式与 API：[ARCHITECTURE.md](ARCHITECTURE.md)

## 目录

```
lib/             Flutter 应用代码（Dart 包名 lifenote）
tool/            构建、打包、校验脚本
test/            单元与 widget 测试
macos/ios/...    各平台工程
web/             Web 构建入口
```

本机空间数据保存在 `~/Library/Application Support/LifeNote/`，不随 App 升级或重装删除。

## 常用命令

```bash
flutter test                   # 测试
flutter analyze                # 静态检查
./tool/build_web.sh            # 构建 Web 发布版到 site_publish/
./tool/build_macos_wrapper.sh  # 打包 macOS WKWebView 壳并安装到 /Applications/生活笔记.app
```

macOS 壳默认加载随 App 打包的本地页面；需要云端登录时可用 `QZ_ONLINE=1` 启动可执行文件。
