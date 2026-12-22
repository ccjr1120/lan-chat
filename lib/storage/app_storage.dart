import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'file_store.dart';
import 'native_files.dart';
import 'session_store.dart';
import 'settings_store.dart';

/// 存储模块入口，应用启动时打开一次。
///
/// - 设置、聊天记录与文件索引放在 ApplicationSupport 目录（用户不可见）；
/// - 发出的文件与移动端收到的文件放在 Documents/files（iOS 可在“文件”App 中查看）；
/// - 桌面端收到的文件放在下载位置（默认系统「下载」文件夹，可在设置页修改）。
class AppStorage {
  AppStorage._(
    this.settings,
    this.sessions,
    this.files,
    this.defaultDownloadDir,
  );

  final SettingsStore settings;
  final SessionStore sessions;
  final FileStore files;

  /// 系统「下载」文件夹；移动端或无法获取时为 null。
  final String? defaultDownloadDir;

  /// 桌面端才允许修改下载位置。
  static bool get supportsDownloadDir =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows);

  /// 当前生效的下载位置；移动端为 null。
  String? get downloadDir => files.receiveDir?.path;

  static Future<AppStorage> open() async {
    final support = await getApplicationSupportDirectory();
    final docs = await getApplicationDocumentsDirectory();
    await support.create(recursive: true);
    final filesDir = Directory(p.join(docs.path, 'files'));
    await filesDir.create(recursive: true);
    final storage = AppStorage._(
      await SettingsStore.load(File(p.join(support.path, 'settings.json'))),
      await SessionStore.open(support),
      await FileStore.open(
        filesDir,
        File(p.join(support.path, 'file_index.json')),
      ),
      supportsDownloadDir ? await _systemDownloads() : null,
    );
    await storage._applyDownloadDir();
    return storage;
  }

  /// 修改下载位置；[path] 为 null 时恢复系统「下载」文件夹。
  ///
  /// 文件夹不可写时抛出 [FileSystemException]，设置保持不变。
  Future<void> setDownloadDir(String? path) async {
    if (!supportsDownloadDir) return;
    if (path == null || path == defaultDownloadDir) {
      final fallback = defaultDownloadDir;
      files.receiveDir = fallback == null ? null : Directory(fallback);
      await settings.setDownloadDir(null);
      return;
    }
    final dir = Directory(path);
    final probe = File(
      p.join(path, '.lanchat-${DateTime.now().microsecondsSinceEpoch}'),
    );
    await probe.writeAsString('');
    await probe.delete();
    // 先更新接收目录再保存设置，设置通知触发的界面刷新读到的是新路径。
    final bookmark = await NativeFiles.bookmark(path);
    files.receiveDir = dir;
    await settings.setDownloadDir(path, bookmark: bookmark);
  }

  Future<void> _applyDownloadDir() async {
    if (!supportsDownloadDir) return;
    var custom = settings.downloadDir;
    final bookmark = settings.downloadBookmark;
    if (custom != null && Platform.isMacOS) {
      // 沙盒重启后需通过 bookmark 恢复授权；文件夹被移动时更新为新路径。
      final resolved = bookmark == null
          ? null
          : await NativeFiles.resolveBookmark(bookmark);
      if (resolved == null) {
        debugPrint('无法恢复下载位置授权，改用系统下载文件夹');
        custom = null;
        await settings.setDownloadDir(null);
      } else if (resolved.$1 != custom || resolved.$2 != null) {
        custom = resolved.$1;
        await settings.setDownloadDir(
          custom,
          bookmark: resolved.$2 ?? bookmark,
        );
      }
    }
    final path = custom ?? defaultDownloadDir;
    files.receiveDir = path == null ? null : Directory(path);
  }

  static Future<String?> _systemDownloads() async {
    try {
      final dir = await getDownloadsDirectory();
      if (dir == null) return null;
      // macOS 沙盒返回容器内指向 ~/Downloads 的链接，显示真实路径。
      try {
        return await dir.resolveSymbolicLinks();
      } on FileSystemException {
        return dir.path;
      }
    } catch (e) {
      debugPrint('无法获取下载文件夹：$e');
      return null;
    }
  }
}
