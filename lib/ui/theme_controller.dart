import 'package:flutter/material.dart';

/// App-wide theme, language, device name and download location. Persisted by
/// SettingsStore in the app root. [locale] is null when the interface follows
/// the system language.
class AppPreferences extends InheritedWidget {
  const AppPreferences({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    required this.locale,
    required this.onLocaleChanged,
    required this.deviceName,
    required this.onDeviceNameChanged,
    required this.downloadDir,
    required this.defaultDownloadDir,
    required this.onDownloadDirChanged,
    required super.child,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final Locale? locale;
  final ValueChanged<Locale?> onLocaleChanged;

  /// 本机显示名称；修改后在下次开启会话或加入会话时生效。
  final String deviceName;
  final ValueChanged<String> onDeviceNameChanged;

  /// 桌面端当前下载位置；移动端为 null（不显示该设置）。
  final String? downloadDir;

  /// 系统「下载」文件夹。
  final String? defaultDownloadDir;

  /// 传入 null 恢复系统「下载」文件夹。
  final Future<void> Function(String? path) onDownloadDirChanged;

  static AppPreferences of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppPreferences>()!;

  @override
  bool updateShouldNotify(AppPreferences oldWidget) =>
      themeMode != oldWidget.themeMode ||
      locale != oldWidget.locale ||
      deviceName != oldWidget.deviceName ||
      downloadDir != oldWidget.downloadDir ||
      defaultDownloadDir != oldWidget.defaultDownloadDir;
}
