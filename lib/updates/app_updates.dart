import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/transfer_activity.dart';
import 'signed_update.dart';

abstract final class AppUpdates {
  static const _channel = MethodChannel('lanchat/updates');
  static final version = ValueNotifier('');
  static final automatic = ValueNotifier(true);
  static final messenger = GlobalKey<ScaffoldMessengerState>();
  static bool get supported =>
      Platform.isMacOS || Platform.isWindows || Platform.isAndroid;

  static SignedUpdate? _release;
  static File? _ready;
  static bool _checking = false;
  static bool _installing = false;
  static bool _requested = false;
  static bool _pendingAndroid = false;
  static bool _permissionRequested = false;
  static bool _quitWhenIdle = false;
  static Timer? _idleTimer;

  static void _notice(String zh, String en) {
    final state = messenger.currentState;
    if (state == null) return;
    final chinese = Localizations.localeOf(state.context).languageCode == 'zh';
    state.showSnackBar(SnackBar(content: Text(chinese ? zh : en)));
  }

  static Future<File> get _disabled async => File(
    p.join(
      (await getApplicationSupportDirectory()).path,
      'disable-update-download',
    ),
  );

  static Future<void> start() async {
    if (!supported) return;
    if (Platform.isMacOS) {
      await _startMac();
      return;
    }
    try {
      automatic.value = !await (await _disabled).exists();
    } on FileSystemException {
      automatic.value = false;
    }
    TransferActivity.busy.addListener(_activityChanged);
    AppLifecycleListener(
      onExitRequested: Platform.isWindows ? _onExit : null,
      onResume: () => unawaited(_installIfReady()),
    );
    Timer.periodic(const Duration(hours: 12), (_) => unawaited(_refresh()));
    await _refresh();
  }

  static Future<void> _startMac() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'updateVersion') {
        version.value = call.arguments as String? ?? '';
      } else if (call.method == 'waitingForTransfers') {
        _waiting();
      }
    });
    TransferActivity.busy.addListener(() {
      unawaited(
        _channel.invokeMethod<void>('busy', TransferActivity.busy.value),
      );
    });
    final data = await _channel.invokeMapMethod<String, Object?>('state');
    automatic.value = data?['automatic'] as bool? ?? true;
    version.value = data?['version'] as String? ?? '';
  }

  static Future<void> toggle() async {
    if (Platform.isMacOS) {
      automatic.value =
          await _channel.invokeMethod<bool>('automatic', !automatic.value) ??
          automatic.value;
      return;
    }
    try {
      await _toggleDownload();
    } on FileSystemException {
      _notice('无法保存更新设置', 'Unable to save update settings.');
    }
  }

  static Future<void> _toggleDownload() async {
    final marker = await _disabled;
    if (automatic.value) {
      await marker.create(recursive: true);
      automatic.value = false;
      _pendingAndroid = _permissionRequested = false;
      if (!_requested) _quitWhenIdle = false;
    } else {
      if (await marker.exists()) await marker.delete();
      automatic.value = true;
      await _refresh();
    }
  }

  static Future<void> check() async {
    if (Platform.isMacOS) return _channel.invokeMethod<void>('check');
    if (_checking || _installing) {
      _notice('正在检查或下载更新', 'Checking or downloading an update');
      return;
    }
    if (_ready != null) {
      _requested = true;
      await _installIfReady();
      return;
    }
    await _refresh(manual: true);
  }

  static Future<void> _refresh({bool manual = false}) async {
    if (_checking || _installing) return;
    _checking = true;
    try {
      if (manual) _notice('正在检查更新', 'Checking for updates');
      final release = await SignedUpdate.latest();
      if (release?.version != _release?.version) {
        _ready = null;
        _pendingAndroid = false;
        _requested = false;
      }
      _release = release;
      version.value = release?.version ?? '';
      if (release == null) {
        if (manual) _notice('已是最新版本', 'LAN Chat is up to date');
        return;
      }
      if (!manual && (!automatic.value || _ready != null)) return;
      if (manual) _notice('正在下载更新', 'Downloading update');
      _ready = await release.download();
      _requested = manual;
      _pendingAndroid = Platform.isAndroid && automatic.value;
      await _installIfReady();
    } catch (_) {
      if (manual) _notice('更新失败，请稍后重试', 'Update failed. Try again later.');
    } finally {
      _checking = false;
    }
  }

  static void _waiting() => _notice(
    '文件传输完成后将安装更新',
    'The update will install after transfers finish.',
  );

  static void _activityChanged() {
    _idleTimer?.cancel();
    if (!TransferActivity.busy.value &&
        (_requested || _pendingAndroid || _quitWhenIdle)) {
      _idleTimer = Timer(
        const Duration(seconds: 2),
        () => unawaited(_installIfReady()),
      );
    }
  }

  static Future<AppExitResponse> _onExit() async {
    if (_installing) return AppExitResponse.cancel;
    if (_ready == null || (!automatic.value && !_requested)) {
      return AppExitResponse.exit;
    }
    if (TransferActivity.busy.value) {
      _quitWhenIdle = true;
      _waiting();
      return AppExitResponse.cancel;
    }
    await _installIfReady(closing: true);
    return _quitWhenIdle ? AppExitResponse.cancel : AppExitResponse.exit;
  }

  static Future<void> _installIfReady({bool closing = false}) async {
    final file = _ready;
    if (file == null ||
        _installing ||
        !(closing || _requested || _pendingAndroid || _quitWhenIdle)) {
      return;
    }
    if (TransferActivity.busy.value) {
      if (_requested) _waiting();
      return;
    }
    if (Platform.isAndroid &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _installing = true;
    try {
      if (!await _release!.matches(file)) {
        _ready = null;
        throw const FormatException('Update changed on disk');
      }
      if (TransferActivity.busy.value) {
        if (closing) _quitWhenIdle = true;
        return;
      }
      if (Platform.isAndroid) {
        if (WidgetsBinding.instance.lifecycleState !=
            AppLifecycleState.resumed) {
          return;
        }
        final ask = _requested && !_permissionRequested;
        _permissionRequested = true;
        _pendingAndroid = false;
        _requested = false;
        final started = await _channel.invokeMethod<bool>('install', {
          'requestPermission': ask,
        });
        if (started == false && ask) {
          _pendingAndroid = true;
        } else {
          _permissionRequested = false;
          if (started == false) {
            _notice(
              '更新已下载，请在设置中点击「更新至」并允许安装',
              'Update downloaded. Select Update in Settings to allow installation.',
            );
          }
        }
      } else {
        await Process.start(file.path, [
          '/VERYSILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          if (_requested && !closing && !_quitWhenIdle) '/RELAUNCH=1',
        ], mode: ProcessStartMode.detached);
        _quitWhenIdle = false;
        if (!closing) {
          await ServicesBinding.instance.exitApplication(AppExitType.required);
        }
      }
    } catch (_) {
      _requested = _pendingAndroid = _permissionRequested = _quitWhenIdle =
          false;
      _notice('无法安装更新，请重试', 'Could not install the update. Try again.');
    } finally {
      _installing = false;
    }
  }
}
