# storage 模块

## 职责

本地持久化：设备设置、主机聊天记录、传输文件与桌面端下载位置。

## 内部结构

| 文件 | 说明 |
| --- | --- |
| `lib/storage/app_storage.dart` | `AppStorage.open()`：解析目录，创建三个 store，桌面端解析下载位置（启动时调用一次）；`setDownloadDir(path?)` 校验可写后切换，`defaultDownloadDir` / `downloadDir` 供设置页显示 |
| `lib/storage/native_files.dart` | `NativeFiles`：`lanchat/files` 通道封装（bookmark、resolveBookmark、copyFiles、reveal、openFolder、clipboardFiles），仅 macOS / Windows |
| `lib/storage/settings_store.dart` | `SettingsStore`（ChangeNotifier）：`deviceId`（首次生成 UUID）、`deviceName`（默认：iPhone/Android-XXXX，macOS 取主机名，Windows 取 `COMPUTERNAME`）、`accessMode`、`themeMode`、`locale`、`downloadDir`、`downloadBookmark` → `settings.json` |
| `lib/storage/history_store.dart` | `HistoryStore`：`history.jsonl`，每行一条 `ChatMessage`，只追加，写入串行化，坏行跳过 |
| `lib/storage/file_store.dart` | `FileStore`：内部目录 `files/<fileId>/<fileName>`；`received` 的文件写入 `receiveDir`（下载位置），原文件名，重名追加 ` (n)`，`file_index.json` 记录 ID → 路径。每次传输写入同目录独立的 `.<uuid>.part`，成功后改名；文件 ID 和文件名经过清洗，防止路径穿越 |

## 存储位置

| 内容 | 目录 |
| --- | --- |
| `settings.json`、`history.jsonl` | `getApplicationSupportDirectory()` |
| 历史记录归档 | ApplicationSupport 下 `history_archive/<uuid>.jsonl` |
| 发出的文件、移动端收到的文件 | `getApplicationDocumentsDirectory()/files`（iOS 开启 `UIFileSharingEnabled`，可在“文件”App 中查看） |
| 桌面端收到的文件 | 下载位置：默认 `getDownloadsDirectory()`（macOS 解析沙盒链接后显示真实路径），可在设置页修改 |
| 文件索引 | ApplicationSupport 下 `file_index.json`，串行原子写入 |

## 公开接口

- `SettingsStore.setDeviceName()`、`setAccessMode()`、`setThemeMode(String)`。
- `HistoryStore.load({limit})`、`append()`、`clear()`。
- `SettingsStore.setDownloadDir(path?, bookmark?)`；`AppStorage.setDownloadDir(path?)`（null 恢复系统「下载」）。
- `FileStore.open(root, indexFile)`、`fileFor(meta)`（先查索引再回退内部目录）、`dirFor(id)`、`save(id, name, write, expectedSize?, received?)`、`importStream(id, name, source, onProgress?, received?)`、`delete(id)`（失败清理，连同下载位置副本）、`forget(id)`（清空记录，只删内部副本并解除关联），以及 `sanitizeId` / `sanitizeFileName`。

`FileStore.importStream` 等待每个数据块写入完成再读取下一块。下载调用 `save` 提供预期大小，写入或校验失败时清理本次临时文件。HistoryStore 的串行队列独立处理每个操作的错误，调用者得到异常，后续操作仍可执行。

## 依赖关系

- 依赖：`core`（ChatMessage、FileMeta、AccessMode）、path_provider、uuid。
- 被依赖：`server`、`client`、`app_ui`。

## 变更影响

- 修改 `ChatMessage` 的 JSON 结构时必须向后兼容已有的 `history.jsonl`（`fromJson` 对缺失字段给出默认值）。
- 修改文件目录结构会影响主机文件服务（`/api/files`）和客户端下载缓存。

## 主题选项兼容性

settings.json 新增 themeMode 字符串，仅接受 system / light / dark，缺失或非法值回退 system；旧设备身份、名称与访问方式保持原值。setThemeMode 校验选项后通知 UI 并保存。locale 字符串仅接受 system / zh / en，缺失或非法值回退 system（跟随系统 locale）；setLocale 校验后通知 UI 并保存。

SessionStore 从 history.jsonl 和 history_archive/*.jsonl 读取首条预览与时间。新会话分配独立 UUID 文件，清空只截断选中文件。sessions.json 串行原子保存最近成功连接的地址与当前会话 ID，客户端消息仍由主机提供。

## 下载位置

桌面端（macOS / Windows）收到的文件保存到下载位置，移动端保持内部目录。settings.json 新增可选的 downloadDir 与 downloadBookmark，缺失表示系统「下载」文件夹，旧设置无需迁移。

- 切换：设置页选择文件夹 → AppStorage 写入探测文件确认可写 → macOS 通过 NativeFiles.bookmark 生成 security-scoped bookmark → 先更新 FileStore.receiveDir 再保存设置，界面读取到新路径。
- 启动：macOS 用 bookmark 恢复授权，文件夹被移动时更新为新路径，bookmark 过期时刷新；恢复失败回退系统「下载」。Windows 直接使用保存的路径。
- 写入：下载位置不可创建时回退内部目录，不因设置导致传输失败。并发保存通过登记中的目标路径避免选中同一名称。
- 读取：索引指向的文件被用户移走或删除后，主机返回 404，客户端视为未下载并重新下载。
