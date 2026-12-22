# 应用更新

## 职责和接口

main 启动 AppUpdates.start。设置页「更新」分组监听 version、automatic，并调用 check 和 toggle；首页 / 聊天页齿轮 SettingsButton 监听 version 显示红点。AppUpdates.messenger 显示手动检查结果和传输等待提示。iOS 不启用，Mac 继续通过 lanchat/updates 与 Sparkle 通信。

## Windows 与 Android

```
启动 / 每 12 小时 / 手动检查 → SignedUpdate.latest → GitHub 最新 Release 的 updates.json
  → 验证 Ed25519 签名、应用标识 → 比较 build 与系统构建号 → 提示新版本
自动下载或手动请求 → 对应平台的安装包 → 缓存 updates/*.part → 长度与 SHA-256 → 重命名
TransferActivity.busy 归零 → 等待 2 秒 → 再次校验安装包和空闲状态
  ├─ Windows 退出或手动安装 → Inno Setup 等待 LANChatRunning 互斥量释放 → 覆盖安装
  └─ Android 前台 → lanchat/updates.install → 私有缓存 FileProvider → 系统安装确认
```

lib/updates/app_updates.dart 管理调度、前台状态、关闭事件与安装。ApplicationSupport 中的 disable-update-download 标记关闭自动下载。Windows 手动安装后重新启动，正常退出时不再打开。Android 缺少安装来源权限时提示用户点击更新，授权返回后继续。安装不强制结束文件传输。

lib/updates/signed_update.dart 使用 dio 5.11.1、cryptography 2.7.0、crypto 3.0.7、package_info_plus 10.2.2 和 path_provider 2.1.6。清单包含 Base64 编码的 payload 与 signature，签名覆盖原始 UTF-8 JSON。字段为 app、version、build 及 android.apk、windows-x64-setup.exe 两个文件的 size 与 sha256。客户端固定仓库地址、平台后缀和公钥。清单或包验证失败时停止安装。

## 发布和变更影响

.github/workflows/packages.yml 固定 Inno Setup 版本与 SHA-256，tool/windows/setup.iss 定义当前用户安装和卸载。Android 使用 MainActivity.kt、AndroidManifest.xml 与 res/xml/update_paths.xml。安装包命名和清单字段需与 tool/publish.mjs 同步。局域网服务协议不变。

在标签对应提交的发布机运行 `APKSIGNER_JAR=/path/to/apksigner.jar node tool/publish.mjs <Actions运行ID>`，依赖 gh、Node 24 和 Java 17。签名材料存于发布机 ~/.local/share/lan-chat/signing/（android.p12、android.pass、updates.pem）。发布脚本核对标签、运行结果和 APK 发布证书，检查安装包远端摘要后最后上传签名清单。Mac 独立使用 Sparkle 签名。
