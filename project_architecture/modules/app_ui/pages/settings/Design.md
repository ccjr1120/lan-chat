# 设置页（App）

## 路由与入口

`SettingsPage.open([context])` 以 `MaterialPageRoute` 推入 `SettingsPage`，已打开时不重复入栈。入口：

- 首页与聊天页顶栏的齿轮 `SettingsButton`（有新版本时显示红点）；首页点击设备名也会打开。
- macOS 应用菜单「设置…」（⌘,）：MainFlutterWindow 经 `lanchat/window` 调用 `openSettings`，`SettingsPage.listenToNativeMenu` 处理。
- Windows Ctrl+,：`lib/app.dart` 在 MaterialApp.builder 中的 CallbackShortcuts，通过 `SettingsPage.navigatorKey` 打开。

实现入口：`lib/ui/pages/settings/settings_page.dart`。

## 页面结构

宽度达到 720 时，左侧为 220 宽分组导航，右侧显示当前分组（内容最大宽度 640）；窄屏单列依次列出全部分组。每个分组为一张卡片，行之间用分隔线分开；行宽达到 520 时控件在右侧，否则在说明下方。

| 分组 | 内容 | 平台 |
| --- | --- | --- |
| 通用 | 设备名称（输入框 + 保存按钮，未修改时禁用，回车也可保存，保存后提示下次会话生效）；界面语言（跟随系统 / 简体中文 / English 分段按钮） | 全部 |
| 外观 | 主题（跟随系统 / 浅色 / 深色分段按钮） | 全部 |
| 文件 | 下载位置：当前路径（可选中复制，默认时带「默认」标签）、「更改…」（file_picker 选择文件夹）、「在 Finder / 资源管理器中打开」、非默认时「恢复默认」 | macOS / Windows |
| 更新 | 当前版本（package_info_plus）、检查更新或「更新至 vX」、自动下载开关（Android 为自动下载，桌面为自动下载并在退出时安装） | AppUpdates.supported |

## 交互状态

- 更改下载位置期间按钮禁用；所选文件夹不可写或授权失败时提示「无法使用该文件夹」，设置保持不变；成功后提示新文件将保存到该文件夹。
- 打开文件夹前先创建目录，失败时提示打开失败。
- 主题、语言即时生效；设备名称保存后在下次创建或加入会话时生效。

## 数据来源与接口依赖

- `AppPreferences`：themeMode、locale、deviceName、downloadDir、defaultDownloadDir 及对应回调（写入 SettingsStore / AppStorage.setDownloadDir）。
- `AppUpdates`：version、automatic、check、toggle。
- `NativeFiles.openFolder`（lanchat/files）。

不涉及 HTTP / WebSocket 协议。
