import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/models/access_mode.dart';

/// 本机设置：设备 ID、设备名、主机访问模式、主题、界面语言与下载位置。保存为 `settings.json`。
class SettingsStore extends ChangeNotifier {
  SettingsStore._(
    this._file,
    this._deviceId,
    this._deviceName,
    this._accessMode,
    this._themeMode,
    this._locale,
    this._downloadDir,
    this._downloadBookmark,
  );

  static const themeModes = ['system', 'light', 'dark'];

  /// 界面语言：system 跟随系统，其余为 AppLocalizations 支持的语言代码。
  static const locales = ['system', 'zh', 'en'];

  final File _file;
  final String _deviceId;
  String _deviceName;
  AccessMode _accessMode;
  String _themeMode;
  String _locale;
  String? _downloadDir;
  String? _downloadBookmark;

  String get deviceId => _deviceId;
  String get deviceName => _deviceName;
  AccessMode get accessMode => _accessMode;
  String get themeMode => _themeMode;
  String get locale => _locale;

  /// 用户选择的下载文件夹；null 表示使用系统「下载」文件夹（仅桌面端使用）。
  String? get downloadDir => _downloadDir;

  /// macOS 沙盒的 security-scoped bookmark（base64），重启后恢复文件夹授权。
  String? get downloadBookmark => _downloadBookmark;

  static Future<SettingsStore> load(File file) async {
    Map<String, dynamic> json = const {};
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) json = decoded;
      } on FormatException {
        // 设置损坏时回退为默认值。
      }
    }
    final id = json['deviceId'] as String? ?? const Uuid().v4();
    final store = SettingsStore._(
      file,
      id,
      (json['deviceName'] as String?)?.trim().isNotEmpty == true
          ? json['deviceName'] as String
          : _defaultDeviceName(id),
      AccessMode.parse(json['accessMode']),
      themeModes.contains(json['themeMode'])
          ? json['themeMode'] as String
          : 'system',
      locales.contains(json['locale']) ? json['locale'] as String : 'system',
      _nonEmpty(json['downloadDir']),
      _nonEmpty(json['downloadBookmark']),
    );
    if (json.isEmpty) await store._save();
    return store;
  }

  Future<void> setDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == _deviceName) return;
    _deviceName = trimmed.length > 32 ? trimmed.substring(0, 32) : trimmed;
    notifyListeners();
    await _save();
  }

  Future<void> setAccessMode(AccessMode mode) async {
    if (mode == _accessMode) return;
    _accessMode = mode;
    notifyListeners();
    await _save();
  }

  Future<void> setThemeMode(String mode) async {
    if (!themeModes.contains(mode) || mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _save();
  }

  Future<void> setLocale(String locale) async {
    if (!locales.contains(locale) || locale == _locale) return;
    _locale = locale;
    notifyListeners();
    await _save();
  }

  /// [path] 为 null 时恢复系统「下载」文件夹。
  Future<void> setDownloadDir(String? path, {String? bookmark}) async {
    if (path == _downloadDir && bookmark == _downloadBookmark) return;
    _downloadDir = path;
    _downloadBookmark = path == null ? null : bookmark;
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      jsonEncode({
        'deviceId': _deviceId,
        'deviceName': _deviceName,
        'accessMode': _accessMode.name,
        'themeMode': _themeMode,
        'locale': _locale,
        'downloadDir': ?_downloadDir,
        'downloadBookmark': ?_downloadBookmark,
      }),
    );
  }

  static String? _nonEmpty(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static String _defaultDeviceName(String id) {
    final suffix = id.substring(0, 4).toUpperCase();
    if (Platform.isIOS) return 'iPhone-$suffix';
    if (Platform.isAndroid) return 'Android-$suffix';
    if (Platform.isMacOS) {
      final host = Platform.localHostname.split('.').first;
      return host.isNotEmpty ? host : 'Mac-$suffix';
    }
    if (Platform.isWindows) {
      final host = Platform.environment['COMPUTERNAME'] ?? '';
      return host.isNotEmpty ? host : 'PC-$suffix';
    }
    return '设备-$suffix';
  }
}
