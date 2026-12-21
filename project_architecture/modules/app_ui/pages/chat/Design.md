# 聊天页（App）

## 路由

从首页 `Navigator.push(MaterialPageRoute)` 进入：`ChatPage(session, ownsSession)`。主机会话 `ownsSession=false`，客户端会话为 `true`。

## 页面结构

消息区与输入栏最大宽度 880。邀请区域覆盖消息区，保留顶部按钮和输入栏。

- AppBar：本地化标题（主机为「我的会话」，客户端为主机名）、副标题（连接状态 / 在线数）。右侧依次为：
  - 在线设备下拉（图标 + 数量）：列出每台设备的名称与平台，自己标注“我”。
  - 文件夹按钮打开 SessionFiles 底部弹层。按最新优先列出已同步文件，显示总数、总大小、下载进度，支持打开和分享。只在消息快照变化时重建文件索引。
  - 主机二维码按钮切换邀请面板。
- 返回与结束：客户端返回即断开。主机返回即结束会话并回到首页；仅当有其他设备在线时，通过 `PopScope` 与 `AlertDialog` 先确认（继续会话 / 结束会话），无人在线时直接结束。
- 状态横幅：连接中、已断开（客户端有「立即重试」）；出现/消失与文案变化以 AnimatedSize + AnimatedSwitcher（滑动+淡入，200ms easeOutCubic）过渡。
- 邀请区域仅主机可见。邀请卡在消息区居中，内容宽度达到 580 时左侧为二维码、右侧为地址与访问控制，窄屏纵向排列。初始空会话自动打开，设备加入或开始发送后自动收起。手动打开后可通过二维码按钮或返回键收起。默认展示主地址、二维码、刷新和加入确认开关，其他地址折叠。
- 消息列表按发送方对齐，间隔大于 5 分钟时显示时间分组，连续同一发送方隐藏重复名称并缩小行距。进度更新复用消息快照。仅单条追加消息首次构建时播放入场动画。发送时或距底部 80 以内跟随新消息，上翻时保持位置，离底部超过 160 显示回到最新消息按钮。
- 主体区域（等待确认 / 被拒绝 / 空态 / 消息列表）切换时使用 AnimatedSwitcher 淡入淡出，按状态分组键避免列表内更新重放。
- 输入栏：浮动输入栏中的附件按钮（file_picker 多选，逐个发送）、多行输入框、发送按钮（主题 FilledButton 纯色）；Enter 发送、Shift+Enter 换行，输入法组字期间不触发发送；未连接或文本为空时禁用发送。容器聚焦时边框高亮为 primary 并显示外环（AnimatedContainer 200ms 过渡）。系统关闭动画时横幅、主体切换与聚焦过渡均直接切换。
- 工作区背景：共享 WorkspaceBackground（background 纯色底）。

## 交互状态

| SessionStatus | 主体区域 |
| --- | --- |
| `pending` | 沙漏图标与“等待主机确认”文案 |
| `rejected` | “无法加入会话”、拒绝原因、返回按钮 |
| 列表为空 | 主机首次自动展示邀请区域。已连接的空聊天显示消息图标和选择文件按钮 |
| 其他 | 消息列表 |

文件进度：下载（`downloads[file.id]`）与发送（`OutgoingTransfer.progress`）同时显示线性进度条和百分比。文件卡宽度上限为 326，下载时保持宽度。

文件操作：点击文件时调用 `ensureLocal` 拿到本地路径（客户端按需下载并显示进度），然后用 `OpenFilex.open` 打开；无可用应用时提示改用分享。分享按钮调用 `SharePlus.instance.share(ShareParams(files: [...]))`。

## 数据来源

`ChatSession`：`messages`、`outgoing`、`downloads`、`peers`、`status`。

## 接口依赖

- 主机端：直接调用 `LanServer`（不经 HTTP）。
- 客户端：`/ws`（文字）、`POST /api/upload`、`GET /api/files/<id>`。

## 实现入口

`lib/ui/pages/chat/chat_page.dart`，文件面板位于同目录的 `session_files.dart`，气泡位于 `lib/ui/widgets/message_bubble.dart`。

## 系统明暗主题

聊天页、邀请区域、消息气泡、发送进度和输入栏使用当前主题的 AppColors；弹窗与菜单继承同一 ThemeData。浅色 / 深色按全局主题选项更新（250ms 淡入淡出），默认跟随系统实时更新，状态提示保持语义配色。自己发送的文字气泡为 selfBubble 浅底 + 正文色文字，选区使用默认样式。二维码白底保留用于扫码。

## 本地化

所有页面 / 弹层文案、按钮提示、状态标签和系统诊断通过 AppLocalizations / UiStrings 展示，支持跟随系统的中英文。在线设备及文件数量使用 ICU 复数，日期按当前 locale 格式化。系统诊断在展示边界转换，不修改 ChatSession 和协议；用户消息、设备名、文件名保持原值。主题、语言与设备名称设置与首页共用 AppPreferences，可在聊天期间更新。

## 应用更新

Mac、Windows 和 Android 共用的设置菜单提供更新入口。正在传输时请求重启更新会提示等待，Windows 和 Mac 重启后由首页恢复活动会话。
