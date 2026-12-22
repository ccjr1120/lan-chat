import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 桌面端原生文件能力（`lanchat/files`）：macOS 由 MainFlutterWindow.swift 的
/// FileBridge 实现，Windows 由 windows/runner/flutter_window.cpp 实现。
abstract final class NativeFiles {
  static const _channel = MethodChannel('lanchat/files');

  static bool get supported =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows);

  /// macOS：为用户选择的文件夹创建 security-scoped bookmark（base64）。
  static Future<String?> bookmark(String path) async {
    if (!Platform.isMacOS) return null;
    try {
      return await _channel.invokeMethod<String>('bookmark', path);
    } on PlatformException catch (e) {
      debugPrint('无法保存文件夹授权：${e.message}');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// macOS：解析 bookmark 并开始访问。返回 (路径, 刷新后的 bookmark)；失败返回 null。
  static Future<(String, String?)?> resolveBookmark(String bookmark) async {
    if (!Platform.isMacOS) return null;
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'resolveBookmark',
        bookmark,
      );
      final path = result?['path'];
      if (path is! String) return null;
      return (path, result?['bookmark'] as String?);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 把文件本身放进系统剪贴板，可直接粘贴到 Finder / 资源管理器。
  static Future<void> copyFiles(List<String> paths) =>
      _channel.invokeMethod<void>('copyFiles', paths);

  /// 在 Finder / 资源管理器中显示并选中文件。
  static Future<void> reveal(String path) =>
      _channel.invokeMethod<void>('reveal', path);

  /// 在 Finder / 资源管理器中打开文件夹。
  static Future<void> openFolder(String path) =>
      _channel.invokeMethod<void>('openFolder', path);

  /// 剪贴板中的文件路径；只有截图等图片数据时，原生端先写入临时文件再返回。
  static Future<List<String>> clipboardFiles() async {
    if (!supported) return const [];
    try {
      final result = await _channel.invokeListMethod<String>('clipboardFiles');
      return result ?? const [];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }
}
