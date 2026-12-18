# 私人内容空间：数据格式与技术架构

状态：基线方案 v1（2026-12-10，已落地部分持续标注）

## 产品与数据原则

- 本机空间是默认且完整可用的产品；断网不影响浏览、整理、编辑和发布到本机。
- 家庭空间由用户指定的一台 Mac/电脑/NAS 保存数据。手机与电脑在同一 Wi-Fi 下访问同一空间；主机休眠或离线时客户端显示不可达，不丢本机数据。
- 云空间是未来可选部署形态，复用相同内容模型和 API 语义。任何本机内容都不自动上传。
- 照片、视频等二进制文件不进数据库；数据库保存稳定媒体 ID 和元数据。
- 删除笔记默认只删除引用关系；原始文件是否删除由明确的媒体管理操作决定。导入默认复制到空间，另提供“引用原文件”并提示移动/删除原文件会使引用失效。
- 空间导出应可离线恢复，不依赖账号、服务器或当前 App 版本在线。

## 空间目录与备份包

```text
LifeNoteSpace/
  manifest.json              # 格式版本、空间 UUID、创建时间、应用版本
  db/library.sqlite          # SQLite 数据库
  media/original/<sha256前2位>/<sha256>.<ext>
  media/thumbnail/<media-id>/<preset>.jpg
  media/poster/<media-id>.jpg
  journal/                   # 可选操作日志/恢复材料
  exports/                   # 用户生成的静态导出，不参与真源读写
```

媒体对象以 SHA-256 内容哈希作为存储名，实现去重和完整性检查；原始文件名保存在数据库。相同字节可被多个内容项引用。媒体路径使用相对空间根目录的 POSIX 路径，禁止存绝对设备路径。缩略图可再生成，原件不可由缩略图替代。备份是带 manifest、SQLite 一致性快照和媒体文件的 ZIP（`.qzspace`）；备份导出时校验每个文件哈希，恢复到新目录后再打开，不覆盖当前空间。

`manifest.json` 示例：

```json
{
  "format": "lifenote-space",
  "format_version": 1,
  "space_id": "UUID",
  "created_at": "2026-12-10T00:00:00Z",
  "app_version": "1.0.0",
  "database": "db/library.sqlite",
  "media_root": "media"
}
```

## SQLite 模型（v1）

主键均为 UUID 字符串；时间统一存 UTC ISO-8601（SQLite 可用整数毫秒，但导出/API 一律 ISO-8601）。数据库启用外键、WAL 和迁移版本表。所有可编辑表含 `created_at`、`updated_at`；删除先使用 `deleted_at` 软删除，清理由用户维护操作触发。

### 核心实体

```sql
spaces(id TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL,
       created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
profiles(id TEXT PRIMARY KEY, display_name TEXT, bio TEXT, avatar_media_id TEXT,
         created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
channels(id TEXT PRIMARY KEY, name TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
         cover_media_id TEXT, theme TEXT, visibility TEXT NOT NULL DEFAULT 'private',
         sort_order INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL,
         updated_at TEXT NOT NULL, deleted_at TEXT);
posts(id TEXT PRIMARY KEY, kind TEXT NOT NULL, title TEXT NOT NULL DEFAULT '',
      body TEXT NOT NULL DEFAULT '', url TEXT, channel_id TEXT REFERENCES channels(id),
      visibility TEXT NOT NULL DEFAULT 'private', status TEXT NOT NULL DEFAULT 'ready',
      cover_media_id TEXT, captured_at TEXT, location_label TEXT,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT);
media(id TEXT PRIMARY KEY, sha256 TEXT NOT NULL, relative_path TEXT,
      original_name TEXT NOT NULL, mime_type TEXT NOT NULL, byte_size INTEGER NOT NULL,
      width INTEGER, height INTEGER, duration_ms INTEGER, captured_at TEXT,
      latitude REAL, longitude REAL, import_mode TEXT NOT NULL,
      availability TEXT NOT NULL DEFAULT 'available', created_at TEXT NOT NULL,
      UNIQUE(sha256, relative_path));
post_media(post_id TEXT NOT NULL REFERENCES posts(id), media_id TEXT NOT NULL REFERENCES media(id),
           position INTEGER NOT NULL, role TEXT NOT NULL DEFAULT 'attachment',
           PRIMARY KEY(post_id, position));
post_attachments(id TEXT PRIMARY KEY, post_id TEXT NOT NULL REFERENCES posts(id),
                 name TEXT NOT NULL, mime_type TEXT NOT NULL, byte_size INTEGER NOT NULL DEFAULT 0,
                 media_id TEXT, external_url TEXT, position INTEGER NOT NULL);
tags(id TEXT PRIMARY KEY, name TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL);
post_tags(post_id TEXT NOT NULL REFERENCES posts(id), tag_id TEXT NOT NULL REFERENCES tags(id),
          PRIMARY KEY(post_id, tag_id));
collections(id TEXT PRIMARY KEY, name TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
collection_posts(collection_id TEXT NOT NULL REFERENCES collections(id),
                 post_id TEXT NOT NULL REFERENCES posts(id), created_at TEXT NOT NULL,
                 PRIMARY KEY(collection_id, post_id));
reading_history(post_id TEXT PRIMARY KEY REFERENCES posts(id), last_opened_at TEXT NOT NULL,
                progress REAL NOT NULL DEFAULT 0);
```

`kind` 的 v1 值：`image_text`、`video`、`thought`、`article`、`link`。`visibility`：`private`、`lan`、`public`；本机空间仅允许 `private`，家庭空间可允许 `private`/`lan`，云端适配器才开放 `public`。`status` 表示内容处理状态：`ready`、`draft`、`missing_media`；云端审核状态属于云端扩展字段，不混进本机内容状态。

### 后续同步字段

局域网首版由主机持有单一 SQLite 真源，手机客户端访问 API，不在多客户端并发写同一 SQLite 文件。等需要离线多设备编辑，再增加独立 `sync_id`、`revision`、`device_id`、`origin_space_id` 和 `conflict_of`，采用显式变更日志及冲突副本。v1 不承诺双向自动同步。

### 当前 macOS 迁移投影

当前版本为了兼容已经发布的壳和 `notes.json`，采用“JSON 兼容层 + SQLite 投影”的渐进迁移：

- `Application Support/LifeNote/library.sqlite` 的 `library_state` 保存一份经过校验的 JSON 快照；Flutter 读写接口暂时保持不变。
- 每次保存快照时，同一事务会重建 `channels`、`posts`、`media`、`post_media`、`tags`、`post_tags` 及索引，供后续查询和局域网 API 使用。
- 首次读取时若 SQLite 没有快照，会导入旧 `notes.json`；旧文件保留作为回滚副本。当前不会自动删除旧文件。
- 这组投影表的 `media.ref` 对应现有媒体目录文件名；正式空间迁移时再升级为 `media.id + sha256 + relative_path` 的完整模型，届时通过 migration 一次性转换。
- 规范化表与 JSON 快照必须在同一事务中成功；任一投影失败都会回滚快照写入，避免两套数据出现半更新。
- 链接和文件附件使用独立的 `post_attachments` 关系，不再把网页地址和本机文件混在 `posts.url`；`media_id` 表示空间内文件，`external_url` 表示外部链接。
- 当前迁移标记为 v2；v1 是 JSON 快照表，v2 是规范化投影表和索引。后续迁移必须继续只增不删，避免旧壳无法读取空间。

## 文件格式与兼容策略

- API/交换 JSON 使用 UTF-8、snake_case、显式 `schema_version`；Dart 内部模型可继续 camelCase。
- 本地数据库以 SQL migration 升级，`schema_migrations(version, applied_at, checksum)` 记录已应用迁移。
- 当前 `notes.json` / `outbox.json` 是旧格式 v1。迁移器先复制原文件为带日期的只读备份，再事务导入 posts/media/post_media/tags；校验行数与媒体存在性，成功后记 migration marker。旧数据不在迁移事务完成前删除。无法识别的数据进入报告，不静默丢弃。
- 当前本地 ID（`l_...`）在导入时保留为 `legacy_id`，新的主键使用 UUID；云端数字 ID 保存在 `external_refs(provider, external_id, entity_type, entity_id)`，不再混作本地主键。
- 云端现有 notes/comments/follows 等表暂时由 `CloudRepository` 适配；不要直接把云端表结构当本地格式。媒体存储路径在云端和本地空间之间由 adapter 映射。

## 客户端与服务端

```text
Flutter UI
  └── Repository interfaces (LibraryRepository, MediaRepository, SpaceRepository)
       ├── LocalSQLiteRepository ── 本机 SQLite + 本机空间目录
       ├── LanHttpRepository ────── 家庭主机 REST API
       └── CloudRepository ──────── 现有云端服务（可选）

家庭主机进程（先 macOS；后续 Linux/NAS）
  ├── REST/JSON API + OpenAPI 文档
  ├── SQLite（唯一写入者）
  ├── 媒体 HTTP 流（Range 支持视频拖动）
  ├── 局域网发现（Bonjour/mDNS）与配对
  └── 空间目录与备份
```

API v1 建议：`GET /api/v1/health`、`GET /api/v1/space`、`GET /api/v1/posts`、`GET /api/v1/posts/{id}`、`GET /api/v1/media/{id}`、`POST/PUT/DELETE /api/v1/posts`、频道和标签对应 CRUD。分页用游标；媒体响应支持 Range/ETag。局域网传输不经过互联网；配对码短时有效，设备拿到随机 token，主机提供撤销设备能力。初版只在用户主动打开“共享给家庭 Wi-Fi”后监听局域网端口，显示主机 IP/二维码和连接设备；不默认开放访客写权限。敏感内容访问需配对认证。公网监听必须关闭，云端必须使用 TLS 和独立鉴权。

当前 macOS 壳已实现局域网闭环：家庭页显式开启「本机作为家庭主机」后，固定端口 49152 监听局域网并发布 `_lifenote._tcp` Bonjour 服务，提供 `/api/v1/health`、`/api/v1/space`、`/api/v1/posts` 和带 Bearer 令牌的 `/api/v1/media/{ref}`；媒体支持 HTTP Range。`POST /api/v1/media` 接收最多 16 MB 的单文件原始字节，主机分块写临时文件，检查扩展名和文件头签名，并分块计算 SHA-256，校验后去重移动到媒体目录；`POST /api/v1/posts` 发布文字、链接或带已上传媒体引用的内容，服务端会检查引用文件存在，并只接受 HTTP/HTTPS 链接。Flutter 手机端可选择最多 9 个图片/视频，逐个以文件流上传，可查看进度、取消并调整顺序；第一项作为封面。链接卡片可用系统浏览器打开，也可复制链接。客户端可手动输入主机地址或连接串，也可搜索局域网主机（macOS 壳内通过原生 Bonjour 桥发现，并过滤本机）；主机页提供连接二维码。主机写入成功后通过 `qz-library-changed` 事件通知壳内页面重新读取本机真源。主机令牌持久化在 `Application Support/LifeNote/lan_token.txt`（权限 0600），重启主机后保持不变，可在主机页重新生成使旧设备失效；客户端默认只保存在会话内存，显式勾选「记住访问令牌」才落到本机 KV。图片和视频可主动下载到客户端缓存，视频支持从缓存文件播放。主机可配置共享范围：默认共享全部本机内容，也可只共享指定频道；受限范围下 `GET /api/v1/posts`、`/api/v1/space` 只返回范围内的频道和笔记，`POST /api/v1/posts` 拒绝发布到未共享频道。设备持久化和冲突同步尚未加入。

客户端的离线媒体缓存位于系统 Application Support 下的独立目录，与主机空间和本机原始媒体分离；“存储与清理”页会分别统计本机媒体与下载缓存。清理缓存只删除客户端副本，不影响主机原件；本机未引用媒体仍需经过单独确认才会删除。

macOS 本机的“存储与清理”页可导出并恢复 `.qzspace` 离线备份包，包含 `manifest.json`、`notes.json` 和可读取的 `media/` 文件；恢复前需要确认，会先校验包结构、导入媒体并重映射内容引用，最后才替换笔记 JSON。缺失媒体会写入清单并在导出后提示；当前恢复入口运行在 Mac 壳的 Web/JS Bridge 版本，原生移动端恢复文件选择器尚未接入。

## 技术选型与实施边界

- 客户端继续 Flutter/Dart，统一 macOS、iOS、Android UI；桌面壳逐步从线上 WKWebView 包装转为原生 Flutter 运行本机模式，减少核心能力对线上站点和 JS bridge 的依赖。
- 本地库采用 SQLite。Flutter 可用 `sqlite3`/`drift` 一类成熟方案；具体插件需按 iOS/macOS/Android 支持情况验证后锁定。业务层只依赖 repository，不依赖 ORM。
- 家庭主机初版可在 macOS 原生壳内嵌轻量 HTTP 服务，避免引入独立安装负担；稳定后抽成 Dart 服务或独立可运行服务。数据库必须由一个进程写入。
- 不引入 Kubernetes、微服务或复杂 CRDT。局域网可用 Bonjour 发现；提供手动 IP 作为可靠备用。
- 媒体存储先采用复制导入；外部引用是高级模式。缩略图后台生成且失败可重试，不阻塞原件入库。

## 分阶段交付

1. 固定本地领域模型、目录格式、migration 框架；实现旧 JSON 无损迁移和空间备份/恢复。
2. 让桌面本机模式完全离线可启动，浏览/编辑/频道/媒体管理走本地 repository。
3. 在 macOS 主机实现显式启停的局域网服务、设备配对、媒体 Range 和只读浏览闭环。
4. 接入手机 Flutter 客户端：发现/扫码连接主机、浏览频道内容、下载到本机。
5. 加家庭空间写入能力（发布/编辑/删除/频道整理）和主机休眠、断连、冲突提示。
6. 评估 Linux/NAS 主机形态；最后再做可选公网云端 adapter 与选择性分享。

## 验收底线

- 断网重启仍能打开本机空间、浏览媒体和创建内容。
- 迁移前后帖子数、标签、顺序、媒体引用和哈希一致；迁移失败能恢复旧文件。
- 停止家庭共享后局域网端口关闭；未配对设备不能读私人内容。
- 视频在手机端可拖动播放；原图和视频不会被上传云端。
- `.qzspace` 可在另一台设备离线恢复，恢复内容与源空间校验一致。
