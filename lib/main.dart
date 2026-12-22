import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'storage/app_storage.dart';
import 'ui/pages/settings/settings_page.dart';
import 'updates/app_updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await AppStorage.open();
  unawaited(AppUpdates.start());
  SettingsPage.listenToNativeMenu();
  runApp(LanChatApp(storage: storage));
}
