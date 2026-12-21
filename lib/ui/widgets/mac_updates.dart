import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/transfer_activity.dart';

abstract final class MacUpdates {
  static const _channel = MethodChannel('lanchat/updates');
  static final version = ValueNotifier('');
  static final automatic = ValueNotifier(true);
  static final messenger = GlobalKey<ScaffoldMessengerState>();

  static Future<void> start() async {
    if (!Platform.isMacOS) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'updateVersion') {
        version.value = call.arguments as String? ?? '';
      } else if (call.method == 'waitingForTransfers') {
        final state = messenger.currentState;
        if (state == null) return;
        final zh = Localizations.localeOf(state.context).languageCode == 'zh';
        state.showSnackBar(SnackBar(content: Text(zh
            ? '文件传输完成后将重启并更新'
            : 'LAN Chat will restart to update after transfers finish.')));
      }
    });
    TransferActivity.busy.addListener(() {
      unawaited(_channel.invokeMethod<void>('busy', TransferActivity.busy.value));
    });
    final data = await _channel.invokeMapMethod<String, Object?>('state');
    automatic.value = data?['automatic'] as bool? ?? true;
    version.value = data?['version'] as String? ?? '';
  }

  static Future<void> check() => _channel.invokeMethod<void>('check');

  static Future<void> toggle() async {
    automatic.value = await _channel.invokeMethod<bool>(
      'automatic', !automatic.value,
    ) ?? automatic.value;
  }
}
