import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../client/client_session.dart';
import '../../../storage/session_store.dart';
import '../../../core/session/chat_session.dart';
import '../../../discovery/lan_discovery.dart';
import '../../../l10n/ui_strings.dart';
import '../../../server/host_session.dart';
import '../../../storage/app_storage.dart';
import '../../theme.dart';
import '../../theme_controller.dart';
import '../../widgets/feature_icon.dart';
import '../../widgets/join_request_dialog.dart';
import '../../widgets/workspace_panel.dart';
import '../chat/chat_page.dart';
import '../settings/settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.storage});

  final AppStorage storage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HostSession? _host;
  List<RecentSession> _recent = const [];

  Future<void> _refreshSessions() async {
    final entries = await widget.storage.sessions.recent();
    if (mounted) setState(() => _recent = entries);
  }

  Future<void> _resume(RecentSession item) {
    final address = item.address;
    if (address == null) return _createSession(item.id);
    return _connect(address.host, address.port, name: item.label);
  }

  bool _starting = false;
  String? _hostError;
  final TextEditingController _manualAddress = TextEditingController();
  String? _manualError;
  String? _requestInDialog;

  final _discovery = LanDiscovery();
  late final AppLifecycleListener _lifecycle;
  bool _away = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshSessions());
    if (Platform.isMacOS || Platform.isWindows) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final active = await widget.storage.sessions.active();
        if (mounted && !_away && active != null) await _resume(active);
      });
    }
    _discovery.ownDeviceId = widget.storage.settings.deviceId;
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _hidden = true;
        unawaited(_discovery.stop());
      },
      onShow: () {
        _hidden = false;
        if (!_away) unawaited(_discovery.start());
      },
    );
    unawaited(_discovery.start());
  }

  void _leaveHome() {
    _away = true;
    unawaited(_discovery.stop());
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _returnHome() {
    if (!mounted) return;
    setState(() {
      _away = false;
      _starting = false;
    });
    unawaited(widget.storage.sessions.select(null));
    unawaited(_refreshSessions());
    if (!_hidden) unawaited(_discovery.start());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _discovery.dispose();
    _host?.removeListener(_onHostChanged);
    _host?.dispose();
    _manualAddress.dispose();
    super.dispose();
  }

  /// 创建会话后直接进入聊天页；离开聊天页即结束会话。
  Future<void> _createSession([String? existing]) async {
    if (_away) return;
    _leaveHome();
    setState(() {
      _starting = true;
      _hostError = null;
    });
    HostSession? host;
    try {
      final sessions = widget.storage.sessions;
      final id = existing ?? sessions.newId();
      final history = sessions.history(id);
      if (existing == null) await history.file.create(exclusive: true);
      try {
        host = await HostSession.start(widget.storage, history);
      } catch (_) {
        if (existing == null && await history.file.length() == 0) {
          await history.file.delete();
        }
        rethrow;
      }
      unawaited(sessions.select(id));
    } catch (e) {
      if (mounted) setState(() => _hostError = e.toString());
    }
    if (!mounted) {
      host?.dispose();
      return;
    }
    if (host == null) {
      _returnHome();
      return;
    }
    setState(() => _starting = false);
    host.addListener(_onHostChanged);
    _host = host;
    // 广播启动期间已有设备请求加入时，在聊天路由就绪后处理。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _host == host) unawaited(_maybeShowJoinRequest());
    });
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(session: host!, ownsSession: false),
      ),
    );
    await _stopHost();
    _returnHome();
  }

  Future<void> _stopHost() async {
    final host = _host;
    if (host == null) return;
    _host = null;
    host.removeListener(_onHostChanged);
    await host.close();
    host.dispose();
  }

  void _onHostChanged() => unawaited(_maybeShowJoinRequest());

  Future<void> _maybeShowJoinRequest() async {
    final host = _host;
    if (host == null || _requestInDialog != null || !mounted) return;
    final requests = host.pendingRequests;
    if (requests.isEmpty) return;
    final request = requests.first;
    _requestInDialog = request.peer.id;
    final approved = await showJoinRequestDialog(context, host, request);
    _requestInDialog = null;
    if (approved == true) {
      host.approve(request.peer.id);
    } else if (approved == false) {
      host.reject(request.peer.id);
    }
    if (mounted) unawaited(_maybeShowJoinRequest());
  }

  Future<void> _connect(String host, int port, {String? name}) async {
    if (_away) return;
    _leaveHome();
    final session = ClientSession(
      storage: widget.storage,
      host: host,
      port: port,
      hostName: name,
    );
    void remember() {
      if (session.status != SessionStatus.connected) return;
      session.removeListener(remember);
      final uri = Uri(scheme: 'http', host: host, port: port);
      unawaited(widget.storage.sessions.joined(uri, session.title));
    }

    session.addListener(remember);
    unawaited(session.connect());
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(session: session, ownsSession: true),
      ),
    );
    _returnHome();
  }

  static (String, int)? _parseAddress(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.host.contains('%20')) {
      return null;
    }
    final port = uri.hasPort ? uri.port : 8686;
    if (port <= 0 || port > 65535) return null;
    return (uri.host, port);
  }

  void _submitManual() {
    final parsed = _parseAddress(_manualAddress.text);
    if (parsed == null) {
      setState(() => _manualError = context.l10n.invalidAddress);
      return;
    }
    setState(() => _manualError = null);
    unawaited(_connect(parsed.$1, parsed.$2));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      body: WorkspaceBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 800;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: wide ? 36 : 16,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 40).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: Align(
                    alignment: wide
                        ? const Alignment(0, -.4)
                        : Alignment.topCenter,
                    child: SizedBox(
                      width: wide ? 940 : 520,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/lan.png',
                                width: 44,
                                height: 44,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      context.l10n.appName,
                                      style: theme.titleLarge,
                                    ),
                                    // 点击设备名直接进入设置页修改。
                                    InkWell(
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () => SettingsPage.open(context),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            LucideIcons.monitorSmartphone,
                                            size: 13,
                                            color: AppColors.of(
                                              context,
                                            ).textSecondary,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              AppPreferences.of(
                                                context,
                                              ).deviceName,
                                              style: theme.bodySmall,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SettingsButton(),
                            ],
                          ),
                          SizedBox(height: wide ? 20 : 16),
                          Card(
                            child: Padding(
                              padding: EdgeInsets.all(wide ? 28 : 18),
                              child: _sections(wide, _create(), _join()),
                            ),
                          ),
                          SizedBox(height: wide ? 28 : 18),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: wide ? 28 : 12,
                            ),
                            child: wide
                                ? _sections(true, _recentSessions(), _nearby())
                                : _sections(
                                    false,
                                    _nearby(),
                                    _recentSessions(),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sections(bool wide, Widget first, Widget second) {
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const Divider(height: 32), second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 40),
        Expanded(child: second),
      ],
    );
  }

  Widget _create() {
    final l = context.l10n;
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.mySession, style: theme.titleLarge),
        const SizedBox(height: 6),
        Text(l.createSessionDetail, style: theme.bodySmall),
        const SizedBox(height: 18),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
          onPressed: _starting ? null : () => _createSession(),
          icon: _starting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(LucideIcons.plus, size: 19),
          label: Text(_starting ? l.creatingSession : l.createSession),
        ),
        if (_hostError != null)
          Text(
            l.startFailed(l.diagnostic(_hostError!)),
            style: TextStyle(color: AppColors.of(context).danger),
          ),
      ],
    );
  }

  Widget _join() {
    final l = context.l10n;
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.joinSession, style: theme.titleLarge),
        const SizedBox(height: 6),
        Text(l.findDevicesDetail, style: theme.bodySmall),
        const SizedBox(height: 18),
        TextField(
          controller: _manualAddress,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _submitManual(),
          onChanged: (_) {
            if (_manualError != null) setState(() => _manualError = null);
          },
          decoration: InputDecoration(
            prefixIcon: const Icon(LucideIcons.link, size: 18),
            hintText: '192.168.1.8:8686',
            labelText: l.sessionAddress,
            errorText: _manualError,
            errorMaxLines: 3,
            suffixIcon: Padding(
              padding: const EdgeInsets.all(5),
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                tooltip: l.connectDevice,
                icon: const Icon(LucideIcons.arrowRight, size: 20),
                onPressed: _submitManual,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _nearby() {
    final l = context.l10n;
    final theme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l.nearbySessions, style: theme.titleMedium)),
            IconButton(
              tooltip: l.searchAgain,
              icon: const Icon(LucideIcons.refreshCw, size: 17),
              onPressed: () {
                if (!_away) unawaited(_discovery.restart());
              },
            ),
          ],
        ),
        ListenableBuilder(
          listenable: _discovery,
          builder: (context, _) {
            final hosts = _discovery.hosts;
            if (hosts.isEmpty) {
              final failed = _discovery.error != null;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    FeatureIcon(
                      icon: failed ? LucideIcons.wifiOff : LucideIcons.radio,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            failed ? l.discoveryFailed : l.searchingDevices,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            failed ? l.manualAddressHint : l.nearbyHint,
                            style: theme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            return ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 210),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  children: [
                    for (final host in hosts)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const FeatureIcon(icon: LucideIcons.radio),
                        title: Text(
                          host.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(host.address, style: theme.bodySmall),
                        trailing: Icon(
                          LucideIcons.arrowRight,
                          color: AppColors.of(context).primary,
                          size: 18,
                        ),
                        onTap: () =>
                            _connect(host.host, host.port, name: host.name),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _recentSessions() {
    final l = context.l10n;
    final theme = Theme.of(context).textTheme;
    final local = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(l.recentSessions, style: theme.titleMedium),
          ),
        ),
        const SizedBox(height: 8),
        if (_recent.isEmpty)
          Text(l.noRecentSessions, style: theme.bodySmall)
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView.separated(
              primary: false,
              shrinkWrap: true,
              itemCount: _recent.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 54),
              itemBuilder: (_, index) {
                final entry = _recent[index];
                final address = entry.address;
                final title = entry.label;
                final date = local.formatShortDate(entry.date);
                final time = local.formatTimeOfDay(
                  TimeOfDay.fromDateTime(entry.date),
                );
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: FeatureIcon(
                    icon: address == null
                        ? LucideIcons.messagesSquare
                        : LucideIcons.radio,
                  ),
                  title: Text(
                    title == null || title.isEmpty ? l.mySession : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    address == null ? '$date $time' : address.authority,
                    style: theme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(LucideIcons.chevronRight, size: 16),
                  onTap: () => _resume(entry),
                );
              },
            ),
          ),
      ],
    );
  }
}
