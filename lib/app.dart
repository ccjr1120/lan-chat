import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/ui_strings.dart';
import 'storage/app_storage.dart';
import 'ui/pages/home/home_page.dart';
import 'ui/pages/settings/settings_page.dart';
import 'ui/theme.dart';
import 'ui/theme_controller.dart';
import 'ui/widgets/native_window_theme.dart';
import 'updates/app_updates.dart';

class LanChatApp extends StatelessWidget {
  const LanChatApp({super.key, required this.storage});

  final AppStorage storage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: storage.settings,
    builder: (context, _) {
      final mode = ThemeMode.values.byName(storage.settings.themeMode);
      final localeCode = storage.settings.locale;
      final locale = localeCode == 'system' ? null : Locale(localeCode);
      return AppPreferences(
        themeMode: mode,
        onThemeChanged: (value) =>
            unawaited(storage.settings.setThemeMode(value.name)),
        locale: locale,
        onLocaleChanged: (value) => unawaited(
          storage.settings.setLocale(value?.languageCode ?? 'system'),
        ),
        deviceName: storage.settings.deviceName,
        onDeviceNameChanged: (value) =>
            unawaited(storage.settings.setDeviceName(value)),
        downloadDir: storage.downloadDir,
        defaultDownloadDir: storage.defaultDownloadDir,
        onDownloadDirChanged: storage.setDownloadDir,
        child: MaterialApp(
          navigatorKey: SettingsPage.navigatorKey,
          scaffoldMessengerKey: AppUpdates.messenger,
          locale: locale,
          onGenerateTitle: (context) => context.l10n.appName,
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          darkTheme: buildAppTheme(brightness: Brightness.dark),
          themeMode: mode,
          themeAnimationDuration: const Duration(milliseconds: 250),
          themeAnimationCurve: Curves.easeInOut,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => NativeWindowTheme(
            themeMode: mode,
            // macOS 由原生菜单「设置…」（⌘,）触发，Windows 使用 Ctrl+,。
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.comma, control: true):
                    SettingsPage.open,
                const SingleActivator(LogicalKeyboardKey.comma, meta: true):
                    SettingsPage.open,
              },
              child: child!,
            ),
          ),
          home: HomePage(storage: storage),
        ),
      );
    },
  );
}
