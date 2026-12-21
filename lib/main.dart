import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'storage/app_storage.dart';
import 'updates/app_updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await AppStorage.open();
  unawaited(AppUpdates.start());
  runApp(LanChatApp(storage: storage));
}
