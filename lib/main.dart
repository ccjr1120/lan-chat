import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'storage/app_storage.dart';
import 'ui/widgets/mac_updates.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await AppStorage.open();
  unawaited(MacUpdates.start());
  runApp(LanChatApp(storage: storage));
}
