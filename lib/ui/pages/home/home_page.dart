import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../client/client_session.dart';
import '../../../discovery/lan_discovery.dart';
import '../../../l10n/ui_strings.dart';
import '../../../server/host_session.dart';
import '../../../storage/app_storage.dart';
import '../../theme.dart';
import '../../widgets/feature_icon.dart';
import '../../widgets/join_request_dialog.dart';
import '../../widgets/mascot.dart';
import '../../widgets/motion.dart';
import '../../widgets/settings_menu.dart';
import '../../widgets/workspace_panel.dart';
import '../chat/chat_page.dart';
import 'sharing_art.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.storage});

  final AppStorage storage;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HostSession? _host;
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
  Future<void> _createSession() async {
    if (_away) return;
    _leaveHome();
    setState(() {
      _starting = true;
      _hostError = null;
    });
    HostSession? host;
    try {
      host = await HostSession.start(widget.storage);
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
                  child: Center(
                    child: SizedBox(
                      width: wide ? 940 : 520,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const ExcludeSemantics(
                                child: MascotLogo(size: 46),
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
                                    Text(
                                      widget.storage.settings.deviceName,
                                      style: theme.bodySmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SettingsMenu(),
                            ],
                          ),
                          SizedBox(height: wide ? 24 : 18),
                          FadeSlideIn(
                            child: wide
                                ? IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          flex: 46,
                                          child: _createPanel(true),
                                        ),
                                        const SizedBox(width: 18),
                                        Expanded(
                                          flex: 54,
                                          child: _joinPanel(true),
                                        ),
                                      ],
                                    ),
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _createPanel(false),
                                      const SizedBox(height: 14),
                                      _joinPanel(false),
                                    ],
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

  Widget _createPanel(bool wide) {
    final l = context.l10n;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.homeHeadline,
          style: TextStyle(
            color: Colors.white,
            fontSize: wide ? 29 : 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -.65,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l.createSessionDetail,
          style: const TextStyle(
            color: Color(0xFFE9EEFF),
            fontSize: 14,
            height: 1.5,
          ),
        ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: dark
              ? const [Color(0xFF354EAF), Color(0xFF1C3078)]
              : const [Color(0xFF526FF6), Color(0xFF2744C4)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(wide ? 32 : 21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (wide) ...[
              const SharingArt(height: 154),
              const SizedBox(height: 20),
              text,
            ] else
              Row(
                children: [
                  Expanded(flex: 3, child: text),
                  const SizedBox(width: 4),
                  const Expanded(flex: 2, child: SharingArt(height: 104)),
                ],
              ),
            if (_hostError != null) ...[
              const SizedBox(height: 12),
              Text(
                l.startFailed(l.diagnostic(_hostError!)),
                style: const TextStyle(color: Colors.white),
              ),
            ],
            SizedBox(height: wide ? 26 : 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF2646C6),
              ),
              onPressed: _starting ? null : _createSession,
              icon: _starting
                  ? const MascotLoader(
                      anim: MascotAnim.paw,
                      size: 18,
                      mini: true,
                    )
                  : const Icon(LucideIcons.plus, size: 20),
              label: Text(_starting ? l.creatingSession : l.createSession),
            ),
          ],
        ),
      ),
    );
  }

  Widget _joinPanel(bool wide) {
    final l = context.l10n;
    final theme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(wide ? 32 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.joinSession,
              style: theme.titleLarge?.copyWith(fontSize: wide ? 25 : 21),
            ),
            const SizedBox(height: 6),
            Text(l.findDevicesDetail, style: theme.bodySmall),
            const SizedBox(height: 16),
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
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(l.nearbySessions, style: theme.titleMedium),
                ),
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
                          icon: failed
                              ? LucideIcons.wifiOff
                              : LucideIcons.radio,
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
                            subtitle: Text(
                              host.address,
                              style: theme.bodySmall,
                            ),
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
        ),
      ),
    );
  }
}
