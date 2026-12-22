# LAN Chat · 项目架构

## 项目边界

- 同一局域网（含手机热点）内设备之间的文字与文件互传，不经过公网、无账号体系。
- 一台设备以「主机」模式运行 App，内置 HTTP + WebSocket 服务；其他设备以 App 客户端或浏览器（网页端）接入。
- 聊天记录与文件由主机保存；客户端只在需要时下载文件到本地。
- 不包含：公网中继、端到端加密、TLS、多主机互联、离线消息推送。

## 技术栈

| 领域 | 选型（版本锁定见 `pubspec.yaml`） |
| --- | --- |
| 框架 | Flutter 3.47 / Dart 3.13，Material 3 |
| HTTP/WS 服务 | shelf 1.4.2、shelf_router 1.1.4、shelf_web_socket 3.0.0 |
| WS 客户端 | web_socket_channel 3.0.3 |
| HTTP 传输（进度） | dio 5.11.1 |
| 设备发现 | bonsoir 7.1.5（mDNS，服务类型 `_lanchat._tcp`） |
| 本地网络信息 | network_info_plus 8.2.1（8.2.2 与 bonsoir 7.1.5 的 dbus 依赖冲突） |
| 文件 | file_picker 13.1.0、path_provider 2.1.6、open_filex 4.7.0、share_plus 13.3.1、mime 2.1.0 |
| 桌面拖放 | desktop_drop 0.8.4（0.9.x 需要 cross_file 0.4，与 share_plus 13.3.1 的 cross_file 0.3 冲突） |
| 本地化 | flutter_localizations（随 Flutter SDK 锁定）、intl 0.20.3；ARB + Flutter gen-l10n |
| 其他 | qr_flutter 4.1.0、uuid 4.6.0、path 1.9.1 |
| 图标 | App：lucide_icons_flutter 3.1.24；网页：lucide-static 1.54.0 和自绘内联 SVG（保留上游许可） |
| 网页端 | 原生 HTML/CSS/JS 单文件，主机从 rootBundle 读取托管 |

## 整体结构

```
lib/
  main.dart / app.dart        启动：打开存储 → MaterialApp → 首页
  core/                       模型、协议事件、会话抽象（无平台依赖）
  storage/                    设置、聊天记录（JSON Lines）、文件存储
  discovery/                  mDNS 广播与发现
  server/                     主机：shelf 服务、访问控制、主机会话
  client/                     客户端：WS 连接、dio 上传下载、客户端会话
  ui/                         App 界面（首页、聊天页、共享组件、主题）
  l10n/                       中英文 ARB、生成代码、UI 本地化辅助方法
assets/web/index.html         网页端单页聊天界面（内嵌品牌图标）
tool/mascot/render_icons.mjs  从卡通蓝猫头像生成四端图标、Flutter 与网页资源
android/ ios/ macos/ windows/  flutter create 生成，补充网络权限（windows/ 无需额外权限声明）
.github/workflows/packages.yml  GitHub Actions 并行构建 Android、macOS 和 Windows 安装包
```

## 版本发布

```
推送 vX.Y.Z 标签或手动触发 → 校对 pubspec.yaml 版本 → Flutter 3.47.7
  ├─ Ubuntu + Java 17 → flutter analyze → Android APK
  ├─ macOS → LAN Chat.app → arm64 DMG
  └─ Windows x64 → LAN Chat.exe 与运行库 → Inno Setup 6.7.4 → Setup.exe
全部打包成功 → Actions 发布 Mac DMG 与 Sparkle 清单
发布机 tool/publish.mjs → APK 发布签名 + Windows 安装器 → GitHub Release
  → 核对资产摘要 → SHA256SUMS.txt → 已签名 updates.json
```

三端使用同一提交。内置网页随 App 打包。发布机使用保存在仓库外的 Android 签名密钥，按最终文件计算校验值。macOS 沿用 ad-hoc 签名，Windows 安装器未使用 Authenticode，客户端安装前校验清单签名与文件摘要。

## 模块地图

| 模块 | 文档 | 实现位置 |
| --- | --- | --- |
| updates | [modules/updates/Design.md](modules/updates/Design.md) | `lib/updates/` |
| core | [modules/core/Design.md](modules/core/Design.md) | `lib/core/` |
| storage | [modules/storage/Design.md](modules/storage/Design.md) | `lib/storage/` |
| discovery | [modules/discovery/Design.md](modules/discovery/Design.md) | `lib/discovery/` |
| server | [modules/server/Design.md](modules/server/Design.md) | `lib/server/` |
| client | [modules/client/Design.md](modules/client/Design.md) | `lib/client/` |
| app_ui（前端） | [modules/app_ui/Design.md](modules/app_ui/Design.md) | `lib/ui/` |
| web_ui（前端） | [modules/web_ui/Design.md](modules/web_ui/Design.md) | `assets/web/index.html` |

## 跨模块依赖

```
app_ui ──> updates ──> core (TransferActivity)、系统安装程序、GitHub Releases
app_ui ──> server(HostSession) ──> storage, discovery(LanBroadcaster), core
   │  └──> client(ClientSession) ──> storage, core
   └────> discovery(LanDiscovery)
web_ui ──(HTTP/WS)──> server
client ──(HTTP/WS)──> server
```

- `core` 不依赖其他业务模块；`ChatSession` 是 UI 与主机/客户端实现之间的唯一接口。
- `server` 与 `client` 互不依赖，只通过协议交互。

## 通信协议

主机监听 `0.0.0.0:8686`（被占用时由系统分配端口），明文 HTTP/WS。

### WebSocket `/ws`

帧格式：`{"type": string, "data": any}`。

| 方向 | type | data |
| --- | --- | --- |
| C→H | `hello` | `{deviceId, name, platform: app\|web}`，连接后 10 秒内必须发送 |
| C→H | `message` | `{text}`（≤ 20000 字符） |
| H→C | `pending` | `{message}`：需确认模式下等待主机同意 |
| H→C | `welcome` | `{self, host, token, accessMode}`：已加入会话 |
| H→C | `rejected` | `{reason}`：被拒绝，随后关闭连接 |
| H→C | `peers` | `Peer[]`：在线设备（含主机） |
| H→C | `history` | `ChatMessage[]`：最近 500 条，空数组表示已清空 |
| H→C | `message` | `ChatMessage`：新消息广播 |
| H→C | `error` | `{message}` |

### HTTP

| 接口 | 鉴权 | 说明 |
| --- | --- | --- |
| `GET /`、`/index.html` | 无 | 网页端页面 |
| `GET /api/info` | 无 | `{app:'lanchat', version, name, deviceId, accessMode}`，客户端用来确认地址 |
| `GET /api/history?limit=` | token | 历史消息 |
| `POST /api/upload?name=` | token | multipart/form-data，取第一个文件分段；`name` 为 UTF-8 文件名 |
| `GET /api/files/<id>?download=1` | token | 文件下载，支持单段 `Range`（206/416） |

token 通过 `?token=` 或 `Authorization: Bearer` 传递。它只在对应 WS 连接已加入会话期间有效，连接断开即失效。

## 关键架构决策

1. **主机为唯一事实来源**：消息 ID、时间戳由主机分配，写入对应的 JSONL 文件 后广播；客户端不持久化聊天记录，重连后由 `history` 全量覆盖。
2. **访问控制**（主机可随时切换，持久化在设置中）：
   - 无需认证（`open`）：hello 后直接加入。
   - 需确认（`approval`）：hello 后进入 pending，主机 App 弹窗确认；同意后该设备 ID 在本次服务运行期间免确认（断线重连不重复弹窗），拒绝则发送 `rejected` 并断开。切换到 `open` 时，等待中的请求全部放行。
   - HTTP 接口依赖 WS 加入后下发的 token，未加入的设备无法读取历史或文件。
3. **网页端离线自包含**：单个 HTML 文件，通过 rootBundle 读取后内存托管；Lucide SVG 内联在 HTML 中并保留许可，无 CDN、运行时第三方 JS 或构建步骤。
4. **文件名传输**：上传时文件名同时放在查询参数 `name` 中，规避各客户端对 multipart `filename` 非 ASCII 字符编码不一致的问题。
5. **存储位置**：设置、历史和文件索引 `file_index.json` 放在 ApplicationSupport。自己发出的文件与移动端收到的文件放在 `Documents/files/<fileId>/<name>`（iOS 可在“文件”App 查看）。桌面端收到的文件（客户端下载、主机接收上传）直接以原文件名保存到下载位置，默认系统「下载」文件夹，可在设置页修改，重名追加 ` (1)`；索引记录文件 ID 到实际路径，查找时先查索引再回退内部目录。下载位置不可写时回退内部目录，清空记录不删除下载位置中的文件。
6. **安全边界**：仅适用于可信局域网；通信为明文，token 仅用于区分是否已加入会话。

## UI 第三方库选型（2026-10-10）

本次 UI 优化沿用 Flutter Material 3 与原生 HTML/CSS/JS。App 通过 `lucide_icons_flutter 3.1.24` 使用 Lucide 线性图标；该社区封装仅依赖 Flutter，支持 Android / iOS / macOS，采用 MIT 许可。网页内联 `lucide-static 1.54.0` 的 SVG，并保留 ISC / Feather MIT 许可，不通过公网拉取字体、图标或脚本。

| 功能 | 采用的库（准确版本见 pubspec.yaml） | 判断 |
| --- | --- | --- |
| HTTP 主机 / WebSocket | shelf、shelf_router、shelf_web_socket、web_socket_channel | 保留已有库，业务层仅实现会话协议与访问控制 |
| 上传下载与进度 | dio | 保留已有库；网页 XHR 已支持进度，无需新依赖 |
| 局域网发现 | bonsoir | 已封装 mDNS 广播和发现，继续使用 |
| 文件选择 / 打开 / 分享 | file_picker、open_filex、share_plus | 继续复用平台插件 |
| 二维码 | qr_flutter | 继续复用，不手写编码器 |
| 图标 | lucide_icons_flutter / lucide-static | 新增并锁定版本，两端离线使用 |
| 完整聊天 UI | flutter_chat_ui（调查时为 2.12.0） | 支持自定义 builder 与独立后端；本次暂不采用，额外消息模型和控制器需要适配现有 ChatSession、上传队列与按需下载，不足以减少本次改版复杂度 |

参考：[Lucide Flutter 包](https://pub.dev/packages/lucide_icons_flutter)、[Lucide 官方文档](https://lucide.dev/guide/lucide)、[Flyer Chat](https://pub.dev/packages/flutter_chat_ui)、[Bonsoir](https://pub.dev/packages/bonsoir)、[Dio](https://pub.dev/packages/dio)、[file_picker](https://pub.dev/packages/file_picker)、[qr_flutter](https://pub.dev/packages/qr_flutter)、[share_plus](https://pub.dev/packages/share_plus)。实际跨平台运行兼容性仍需真机确认。

## App 主题、系统标题与精简界面

App 在 `lib/app.dart` 配置 Material 3 明暗主题。设置页（SettingsPage）提供设备名称、界面语言、主题、桌面端下载位置与更新设置；首页 / 聊天页齿轮、macOS 应用菜单「设置…」（⌘,）和 Windows Ctrl+, 打开同一页面。设备名在下次创建或加入会话时生效，主题与语言默认跟随系统，选择经 SettingsStore 保存。AppColors 与网页 CSS 变量统一主色、正文、分隔线与消息气泡配色，网页可以通过设置菜单覆盖系统主题。

App 包含首页、聊天页和设置页。首页允许直接创建、手动输入地址或通过 mDNS 点选附近会话。每个本机会话使用独立记录文件，首页提供最近会话列表。主机首次进入时自动展示二维码，其他设备加入或本机发起分享后收起，顶栏可以再次打开。聊天页与内置网页均能查看会话文件、返回最新消息。主机离开时结束会话，有其他设备在线时先确认。

首页与聊天页共享 WorkspaceBackground。首页使用统一的品牌和设备栏，宽屏双列，窄屏单列。macOS 保留原生窗口标题与按钮，`lanchat/window` 的 `setStyle` 同步 LAN Chat 标题和窗口主题。

App 微动效统一为 200ms easeOutCubic，集中在 `lib/ui/widgets/motion.dart`（AppMotion 常量、FadeSlideIn 入场），不新增依赖；主题切换为 250ms 淡入淡出（MaterialApp themeAnimationDuration/Curve）。首页把创建和加入放入同一操作区，附近设备与最近记录列在下方。

## 桌面端文件操作

```
设置页「更改…」→ file_picker 选择文件夹 → 写入探测 → (macOS) lanchat/files bookmark → SettingsStore.downloadDir → FileStore.receiveDir
启动 → (macOS) resolveBookmark → startAccessingSecurityScopedResource → receiveDir；失败回退系统「下载」
文件右键 → ensureLocal → lanchat/files：copyFiles（NSPasteboard / CF_HDROP）、reveal（Finder / SHOpenFolderAndSelectItems）
拖入窗口 → desktop_drop → (macOS) 拖放 bookmark 访问 → sendFile 逐个发送
输入框粘贴 → lanchat/files clipboardFiles（文件路径或截图临时 PNG/BMP）→ 确认 → sendFile；无文件时按文字粘贴
```

原生实现：macOS `macos/Runner/MainFlutterWindow.swift`（FileBridge），Windows `windows/runner/flutter_window.cpp`。macOS 新增 `com.apple.security.files.bookmarks.app-scope`，用于保存自选下载位置的授权。HTTP / WebSocket 协议与网页端不变。

## 会话与文件数据流

```
附近发现 / 手动地址 → ClientSession → 主机 /ws → 会话历史与在线设备
主机本地文件 / HTTP 上传 → FileStore 分块写入 → 同目录改名
文字 / 已保存文件 → 对应 JSONL 串行写入 → 消息快照与文件索引 → 广播
App / 网页 → 当前已同步消息 → 会话文件列表 → 按需打开或下载
App 下载 → 独立临时文件（桌面端位于下载位置）→ 核对字节数 → 改名（重名追加序号）→ 记录索引 → 打开、复制、显示或分享
```

传输进度与消息快照分别更新。主机在记录写入成功后才发布，写入失败不阻断下一条。网页按行更新消息和上传进度，历史同步与语言切换时重建列表。HTTP 与 WebSocket 事件、鉴权和协议版本保持不变。

## 品牌图标与传输反馈

```
tool/portrait.png → tool/mascot/render_icons.mjs（外部 @napi-rs/canvas 0.1.80）
  ├─ Android mipmap、iOS / macOS AppIcon、Windows ICO
  ├─ assets/lan.png → Flutter 首页与宽屏聊天页
  └─ index.html 内嵌 PNG → favicon 与网页标题栏
ChatSession.downloads / OutgoingTransfer.progress → Flutter 线性进度条
XHR.upload.onprogress → 网页 progress 与已传字节数
```

macOS 菜单栏保留适配系统明暗外观的单色模板，简化保留歪头、圆眼和 Wi-Fi 标记。网页无需额外请求图标。

## 中英文本地化

App 使用 Flutter SDK 的 flutter_localizations 与 intl 0.20.3，`lib/l10n/app_en.arb` / `app_zh.arb` 是文案来源，`l10n.yaml` 配置生成同目录 AppLocalizations。MaterialApp 的 delegates、supportedLocales、onGenerateTitle 默认跟随系统语言，支持中文和英文，其他语言回退英文；设备 / 文件数量使用 ICU 复数，日期格式按 locale 展示。UiStrings 在显示边界本地化平台标签和既有协议诊断文本，协议字段与事件不变，不翻译用户消息、文件名或设备名。

macOS / iOS 使用 en.lproj 与 zh-Hans.lproj 的 InfoPlist.strings 本地化显示名与权限说明；macOS MainMenu.strings 同步菜单标题，Xcode 注册语言资源。Android 使用 values / values-zh 的 app_name 资源。所有语言统一显示 LAN Chat。macOS 与 Windows 分别输出 LAN Chat.app 和 LAN Chat.exe，应用 ID 和网络标识保持不变。原生资源变更需完整重启 App 才能查看，热重载不更新它们。

网页端保持单 HTML 离线自包含，内联中英文词典，默认按 navigator.languages 选择支持语言（其他语言回退英文），也可在头部设置菜单固定为中文 / 英文并即时重渲染，不刷新页面、不断开连接；静态标签、可访问名称、状态提示与日期一起本地化。协议与上传 / 下载逻辑继续沿用现有实现。

参考：[Flutter 官方本地化](https://docs.flutter.dev/ui/internationalization)。具体实现及影响见 app_ui、storage、web_ui 模块文档。

## macOS 窗口和安装包

```
关窗 / ⌘W → MainFlutterWindow.orderOut → 保留 Flutter 路由、主机服务和客户端连接
MenuCat 单色卡通蓝猫轮廓 / Dock → AppDelegate → 显示原窗口
启动 → HomePage → SessionStore.active → HostSession（指定 JSONL）或 ClientSession（重连）
主动返回 → 清除活动标记 → 首页最近会话
packages.yml → Flutter macOS release → tool/macos/package.sh → ditto --arch arm64 → 逐个检查 Mach-O 架构与应用签名 → hdiutil 创建并验证 Apple Silicon DMG
```

## Mac 自动更新

```
启动 / 每 12 小时 / 手动检查 → Updates → Sparkle 2.11.0 → HTTPS appcast.xml
设置页 ↔ AppUpdates ↔ lanchat/updates ↔ Updates → 菜单栏红点
主机文件收发 / HTTP 响应流 / 客户端上传下载 → TransferActivity.busy → AppUpdates → Updates
签名验证 → 后台下载 → 退出安装或用户选择重启 → 传输结束后延迟两秒重启 → 恢复会话
```

Sparkle 通过 Swift Package Manager 固定版本。沙盒使用 Installer Launcher XPC 和 spks、spki 两个服务，复用已有网络客户端权限。更新清单绑定应用标识，清单与 DMG 使用独立的 Sparkle Ed25519 签名。关闭窗口保持运行，退出才触发已下载更新的安装。

### 版本发布与签名

```
vX.Y.Z 标签 → packages.yml → macOS ARM64 DMG 产物
  → 独立签名任务 → 固定校验值的 Sparkle 2.11.0 工具
  → generate_appcast（DMG + 可选 releases/vX.Y.Z.md）
  → sign_update 验证清单与 DMG → 校验 bundle ID、地址与构建号
  → GitHub Release → 比对远端 DMG 摘要 → GitHub Pages 发布 appcast.xml
```

发布前同步递增 pubspec.yaml 的版本和构建号，后者对应 CFBundleVersion。v1.5.0 对应构建号 9，更新清单使用 releases/v1.5.0.md，DMG 内的应用为 LAN Chat.app。签名任务仅在版本标签上运行，签名步骤通过 Actions Secret SPARKLE_PRIVATE_KEY 与标准输入提供密钥，项目中仅包含公钥。客户端通过 https://ccjr1120.github.io/lan-chat/appcast.xml 获取已签名清单，使用完整 DMG 更新。发布阶段检查最新版本，避免旧构建覆盖新清单。

AppKit 从主线程加载窗口和菜单栏，原生桥接初始化使用 MainActor.assumeIsolated 保持同步，以便 Dart 启动时可以立即读取更新设置。
