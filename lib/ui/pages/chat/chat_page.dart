import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import 'session_files.dart';

import '../../../client/client_session.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/peer.dart';
import '../../../core/session/chat_session.dart';
import '../../../l10n/ui_strings.dart';
import '../../../server/host_session.dart';
import '../../../storage/native_files.dart';
import '../../format.dart';
import '../../theme.dart';
import '../../widgets/feature_icon.dart';
import '../../widgets/file_actions.dart';
import '../../widgets/host_address_card.dart';
import '../../widgets/message_bubble.dart';
import '../../widgets/motion.dart';
import '../../widgets/workspace_panel.dart';
import '../settings/settings_page.dart';

/// 聊天页：主机与客户端共用，通过 [ChatSession] 区分行为。
///
/// 客户端会话由本页持有，返回首页时断开连接；
/// 主机会话由首页持有，返回首页后结束；加入请求弹窗由首页统一处理。
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.session, required this.ownsSession});

  final ChatSession session;

  /// 为 true 时页面销毁会一并结束会话。
  final bool ownsSession;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _inputFocus = FocusNode();
  late List<ChatMessage> _lastMessages;
  late int _lastOutgoingCount;
  bool _scrollScheduled = false;
  String? _enteringMessageId;
  final _showLatest = ValueNotifier(false);
  bool _showInvite = false;
  bool _autoInvite = true;

  /// 宽屏右侧文件面板是否打开。
  bool _showFiles = false;

  /// 正在把文件拖入窗口。
  bool _dragging = false;

  late final FileActions _fileActions = FileActions(
    open: _openFile,
    share: _shareFile,
    copy: _copyFile,
    reveal: _revealFile,
  );

  /// 宽屏阈值：文件以右侧面板显示，否则使用底部弹层。
  static const _sidePanelWidth = 1000.0;

  ChatSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    session.addListener(_onSessionChanged);
    _scroll.addListener(_updateScrollButton);
    _lastMessages = session.messages;
    _autoInvite =
        session.isHost && session.peers.length == 1 && _lastMessages.isEmpty;
    _lastOutgoingCount = session.outgoing.length;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollToBottom(jump: true),
    );
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    // dispose 内部会结束会话（断开连接）。
    if (widget.ownsSession) session.dispose();
    _input.dispose();
    _scroll.dispose();
    _showLatest.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _updateScrollButton() {
    _showLatest.value =
        _scroll.positions.length == 1 &&
        _scroll.position.hasContentDimensions &&
        _scroll.position.extentAfter > 160;
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final messages = session.messages;
    final outgoingCount = session.outgoing.length;
    if (_autoInvite &&
        session.isHost &&
        (session.peers.length > 1 ||
            messages.isNotEmpty ||
            outgoingCount > 0)) {
      _autoInvite = false;
    }
    final previous = _lastMessages;
    final sending = outgoingCount > _lastOutgoingCount;
    _lastOutgoingCount = outgoingCount;
    if (identical(previous, messages) && !sending) return;

    _lastMessages = messages;
    final appended =
        messages.length == previous.length + 1 &&
        (previous.isEmpty ||
            messages[previous.length - 1].id == previous.last.id);
    if (!identical(previous, messages)) {
      _enteringMessageId = appended ? messages.last.id : null;
    }

    // 正在阅读历史时保持位置。主动发送或已经在底部时跟随新消息。
    final ownMessage = appended && messages.last.sender.id == session.self.id;
    if (!sending &&
        !ownMessage &&
        _scroll.positions.length == 1 &&
        _scroll.position.hasContentDimensions &&
        _scroll.position.extentAfter > 80) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateScrollButton();
      });
      return;
    }
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (mounted) {
        _scrollToBottom(jump: previous.isEmpty && messages.length > 1);
        _updateScrollButton();
      }
    });
  }

  void _scrollToBottom({bool jump = false}) {
    if (!mounted ||
        _scroll.positions.length != 1 ||
        !_scroll.position.hasContentDimensions) {
      return;
    }
    final target = _scroll.position.maxScrollExtent;
    if (jump || MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      unawaited(
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  bool get _canSend => session.status == SessionStatus.connected;

  // ---------------------------------------------------------------------------
  // 操作

  Future<void> _sendText() async {
    final strings = context.l10n;
    final text = _input.text.trim();
    if (text.isEmpty || !_canSend) return;
    if (_showInvite) setState(() => _showInvite = false);
    try {
      final draft = _input.text;
      await session.sendText(text);
      if (mounted && _input.text == draft) _input.clear();
    } catch (e) {
      _toast(strings.sendFailed(strings.diagnostic(e.toString())));
    }
    if (mounted) _inputFocus.requestFocus();
  }

  Future<void> _pickAndSendFiles() async {
    final strings = context.l10n;
    if (!_canSend) return;
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(dialogTitle: strings.chooseFiles);
    } catch (e) {
      _toast(strings.filePickerFailed(strings.diagnostic(e.toString())));
      return;
    }
    await _sendFiles([
      for (final file in picked)
        _PendingFile(
          file.name,
          () async => file.lengthSync() ?? await file.length() ?? 0,
          file.readAsByteStream,
        ),
    ]);
  }

  /// 逐个发送文件；选择、拖入与粘贴共用。
  Future<void> _sendFiles(List<_PendingFile> files) async {
    final strings = context.l10n;
    if (!_canSend || files.isEmpty) return;
    if (_showInvite) setState(() => _showInvite = false);
    for (final file in files) {
      if (!mounted || !_canSend) break;
      try {
        final size = await file.size();
        if (!mounted || !_canSend) break;
        await session.sendFile(
          LocalFileSource(name: file.name, size: size, openRead: file.openRead),
        );
      } catch (e) {
        _toast(strings.fileSendFailed(file.name));
      }
    }
  }

  static _PendingFile _pathFile(String path) {
    final file = File(path);
    return _PendingFile(p.basename(path), file.length, file.openRead);
  }

  /// 拖入窗口的文件；文件夹暂不支持。
  Future<void> _onDrop(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (!_canSend) return;
    final items = details.files;
    final files = items.where((item) => item is! DropItemDirectory).toList();
    if (files.length < items.length) _toast(context.l10n.foldersNotSupported);
    if (Platform.isMacOS) {
      // 沙盒中拖入的文件通过 bookmark 保持访问，直到逐个发送完成。
      for (final item in files) {
        final bookmark = item.extraAppleBookmark;
        if (bookmark != null && bookmark.isNotEmpty) {
          await DesktopDrop.instance.startAccessingSecurityScopedResource(
            bookmark: bookmark,
          );
        }
      }
    }
    try {
      await _sendFiles([
        for (final item in files)
          _PendingFile(item.name, item.length, item.openRead),
      ]);
    } finally {
      if (Platform.isMacOS) {
        for (final item in files) {
          final bookmark = item.extraAppleBookmark;
          if (bookmark != null && bookmark.isNotEmpty) {
            await DesktopDrop.instance.stopAccessingSecurityScopedResource(
              bookmark: bookmark,
            );
          }
        }
      }
    }
  }

  /// 输入框粘贴：剪贴板里有文件或截图时确认后发送，返回 false 则按文字粘贴。
  Future<bool> _pasteFiles() async {
    if (!_canSend) return false;
    final paths = await NativeFiles.clipboardFiles();
    if (paths.isEmpty || !mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l = context.l10n;
        final names = paths.map(p.basename).toList();
        const shown = 5;
        return AlertDialog(
          title: Text(l.sendFilesTitle(names.length)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final name in names.take(shown))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.file,
                        size: 18,
                        color: AppColors.of(context).primary,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(name, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              if (names.length > shown)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l.moreFiles(names.length - shown),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.send),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await _sendFiles(paths.map(_pathFile).toList());
    }
    if (mounted) _inputFocus.requestFocus();
    // 剪贴板是文件时不再粘贴文件名文本，取消也一样。
    return true;
  }

  Future<void> _openFile(FileMeta file) async {
    final strings = context.l10n;
    try {
      final path = await session.ensureLocal(file);
      final result = await OpenFilex.open(path, type: file.mime);
      if (result.type == ResultType.noAppToOpen) {
        _toast(strings.noAppForFile);
      } else if (result.type != ResultType.done) {
        _toast(strings.openFailed((result.message).toString()));
      }
    } catch (e) {
      _toast(strings.openFailed(strings.diagnostic(_describe(e))));
    }
  }

  Future<void> _shareFile(FileMeta file) async {
    final strings = context.l10n;
    final box = context.findRenderObject() as RenderBox?;
    try {
      final path = await session.ensureLocal(file);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path, mimeType: file.mime, name: file.name)],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      _toast(strings.shareFailed(strings.diagnostic(_describe(e))));
    }
  }

  Future<void> _copyFile(FileMeta file) async {
    final strings = context.l10n;
    try {
      final path = await session.ensureLocal(file);
      await NativeFiles.copyFiles([path]);
      _toast(strings.fileCopied);
    } catch (e) {
      _toast(strings.copyFailed(strings.diagnostic(describeFileError(e))));
    }
  }

  Future<void> _revealFile(FileMeta file) async {
    final strings = context.l10n;
    try {
      final path = await session.ensureLocal(file);
      await NativeFiles.reveal(path);
    } catch (e) {
      _toast(strings.openFailed(strings.diagnostic(describeFileError(e))));
    }
  }

  void _toggleFiles(ChatSession s) {
    if (MediaQuery.sizeOf(context).width >= _sidePanelWidth) {
      setState(() => _showFiles = !_showFiles);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheet) => SessionFiles(
        session: s,
        actions: _fileActions,
        onClose: () => Navigator.of(sheet).pop(),
      ),
    );
  }

  Future<void> _copyText(String text) async {
    final strings = context.l10n;
    await Clipboard.setData(ClipboardData(text: text));
    _toast(strings.copied);
  }

  /// 仅当有其他设备在线时才确认；没有人在线可直接结束。
  Future<bool> _confirmEndSession(HostSession host) async {
    if (host.peers.length <= 1) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.endSessionTitle),
        content: Text(context.l10n.endSessionDetail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.continueSession),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.of(context).danger,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.endSession),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static String _describe(Object e) => describeFileError(e);

  // ---------------------------------------------------------------------------
  // 界面

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final s = session;
        final host = s is HostSession ? s : null;
        final sidePanel =
            _showFiles && MediaQuery.sizeOf(context).width >= _sidePanelWidth;
        final inviting =
            host != null &&
            (_showInvite ||
                (_autoInvite &&
                    host.peers.length == 1 &&
                    s.messages.isEmpty &&
                    s.outgoing.isEmpty));
        return PopScope(
          // 主机离开聊天页即结束会话；有其他设备在线时先确认。
          canPop: !_showInvite && (host == null || host.peers.length <= 1),
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop || host == null) return;
            if (_showInvite) {
              setState(() => _showInvite = false);
              return;
            }
            final ok = await _confirmEndSession(host);
            if (ok && mounted) Navigator.of(this.context).pop();
          },
          child: Scaffold(
            appBar: AppBar(
              toolbarHeight: 68,
              titleSpacing: 0,
              backgroundColor: AppColors.of(context).surface,
              title: Row(
                children: [
                  if (MediaQuery.sizeOf(context).width >= 560) ...[
                    Image.asset('assets/lan.png', width: 36, height: 36),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.isHost ? context.l10n.mySession : s.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: _canSend
                                  ? AppColors.of(context).success
                                  : AppColors.of(context).warning,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _subtitle(s),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.of(context).textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                _PeersMenu(session: s),
                IconButton(
                  icon: const Icon(LucideIcons.folder, size: 21),
                  tooltip: context.l10n.sessionFiles,
                  isSelected: sidePanel,
                  onPressed: () => _toggleFiles(s),
                ),
                if (host != null)
                  IconButton(
                    tooltip: inviting
                        ? context.l10n.hideInvitePanel
                        : context.l10n.showInvitePanel,
                    icon: const Icon(LucideIcons.qrCode),
                    isSelected: inviting,
                    onPressed: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() {
                        _autoInvite = false;
                        _showInvite = !inviting;
                      });
                    },
                  ),
                const SettingsButton(),
                const SizedBox(width: 4),
              ],
            ),
            body: Column(
              children: [
                _StatusBanner(session: s),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: DropTarget(
                          enable: NativeFiles.supported && _canSend,
                          onDragEntered: (_) =>
                              setState(() => _dragging = true),
                          onDragExited: (_) =>
                              setState(() => _dragging = false),
                          onDragDone: _onDrop,
                          child: Stack(
                            children: [
                              Column(
                                children: [
                                  Expanded(
                                    child: WorkspaceBackground(
                                      child: Center(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 880,
                                          ),
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              Visibility(
                                                visible: !inviting,
                                                maintainState: true,
                                                child: AnimatedSwitcher(
                                                  duration:
                                                      AppMotion.durationOf(
                                                        context,
                                                      ),
                                                  switchInCurve:
                                                      AppMotion.curve,
                                                  switchOutCurve:
                                                      AppMotion.curve,
                                                  child: KeyedSubtree(
                                                    key: ValueKey(
                                                      _bodyStateKey(s),
                                                    ),
                                                    child: _buildBody(s),
                                                  ),
                                                ),
                                              ),
                                              if (inviting)
                                                _InvitePanel(session: host),
                                              if (!inviting &&
                                                  s.messages.isNotEmpty)
                                                Positioned(
                                                  bottom: 10,
                                                  right: 18,
                                                  child: ValueListenableBuilder<bool>(
                                                    valueListenable:
                                                        _showLatest,
                                                    builder:
                                                        (
                                                          context,
                                                          visible,
                                                          _,
                                                        ) => visible
                                                        ? IconButton.filled(
                                                            tooltip: context
                                                                .l10n
                                                                .latestMessages,
                                                            icon: const Icon(
                                                              LucideIcons
                                                                  .arrowDown,
                                                              size: 20,
                                                            ),
                                                            onPressed: () =>
                                                                _scrollToBottom(
                                                                  jump: true,
                                                                ),
                                                          )
                                                        : const SizedBox.shrink(),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  _Composer(
                                    controller: _input,
                                    focusNode: _inputFocus,
                                    enabled: _canSend,
                                    onSend: _sendText,
                                    onAttach: _pickAndSendFiles,
                                    onPasteFiles: _pasteFiles,
                                  ),
                                ],
                              ),
                              if (_dragging)
                                const Positioned.fill(child: _DropOverlay()),
                            ],
                          ),
                        ),
                      ),
                      if (sidePanel) ...[
                        VerticalDivider(
                          width: 1,
                          color: AppColors.of(context).divider,
                        ),
                        SizedBox(
                          width: 340,
                          child: SessionFiles(
                            session: s,
                            actions: _fileActions,
                            embedded: true,
                            onClose: () => setState(() => _showFiles = false),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _subtitle(ChatSession s) {
    switch (s.status) {
      case SessionStatus.connected:
        return context.l10n.connectedDevices(s.peers.length);
      case SessionStatus.connecting:
        return context.l10n.connecting;
      case SessionStatus.pending:
        return context.l10n.awaitingApproval;
      case SessionStatus.rejected:
        return context.l10n.rejected;
      case SessionStatus.disconnected:
        return context.l10n.disconnected;
      case SessionStatus.closed:
        return context.l10n.sessionEnded;
    }
  }

  /// 主体区域切换动画的分组键：状态/空态变化时淡入淡出，列表内更新不重放。
  String _bodyStateKey(ChatSession s) {
    if (s.status == SessionStatus.pending) return 'pending';
    if (s.status == SessionStatus.rejected) return 'rejected';
    if (s.messages.isEmpty && s.outgoing.isEmpty) return 'empty';
    return 'list';
  }

  Widget _buildBody(ChatSession s) {
    if (s.status == SessionStatus.pending) {
      return _CenteredState(
        icon: LucideIcons.hourglass,
        title: context.l10n.awaitingApproval,
        detail: context.l10n.approvalPendingDetail,
      );
    }
    if (s.status == SessionStatus.rejected) {
      return _CenteredState(
        icon: LucideIcons.circleSlash,
        title: context.l10n.unableToJoin,
        detail:
            (s.statusMessage == null
                ? null
                : context.l10n.diagnostic(s.statusMessage!)) ??
            context.l10n.joinRejected,
        action: FilledButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(context.l10n.back),
        ),
      );
    }
    final messages = s.messages;
    final outgoing = s.outgoing;
    if (messages.isEmpty && outgoing.isEmpty) {
      return _CenteredState(
        icon: LucideIcons.messagesSquare,
        title: _canSend
            ? context.l10n.startSharing
            : context.l10n.preparingSession,
        detail: _canSend
            ? (NativeFiles.supported
                  ? '${context.l10n.sharingHint}\n${context.l10n.composerShortcutHint}'
                  : context.l10n.sharingHint)
            : null,
        action: _canSend
            ? FilledButton.icon(
                onPressed: _pickAndSendFiles,
                icon: const Icon(LucideIcons.paperclip, size: 18),
                label: Text(context.l10n.chooseFileToSend),
              )
            : null,
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 20),
      itemCount: messages.length + outgoing.length,
      itemBuilder: (context, index) {
        if (index >= messages.length) {
          final transfer = outgoing[index - messages.length];
          return FadeSlideIn(
            child: OutgoingTransferBubble(
              transfer: transfer,
              onDismiss: () {
                final current = session;
                if (current is HostSession) current.dismissTransfer(transfer);
                if (current is ClientSession) {
                  current.dismissTransfer(transfer);
                }
              },
            ),
          );
        }
        final message = messages[index];
        final previous = index > 0 ? messages[index - 1] : null;
        final separated =
            previous == null ||
            message.timestamp - previous.timestamp > 5 * 60 * 1000;
        // 仅单条追加消息首次构建时播放，历史回填和滚动重建不重播。
        final animateEntrance = message.id == _enteringMessageId;
        if (animateEntrance) _enteringMessageId = null;
        return Column(
          children: [
            if (separated)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  formatTime(
                    message.timestamp,
                    locale: context.l10n.localeName,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ),
            FadeSlideIn(
              key: ValueKey(message.id),
              enabled: animateEntrance,
              child: MessageBubble(
                showSender:
                    separated || previous.sender.id != message.sender.id,
                message: message,
                isSelf: message.sender.id == s.self.id,
                session: s,
                fileActions: _fileActions,
                onCopyText: _copyText,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.session});

  final ChatSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final String? text;
    final Color color;
    switch (s.status) {
      case SessionStatus.connecting:
        text =
            (s.statusMessage == null
                ? null
                : context.l10n.diagnostic(s.statusMessage!)) ??
            context.l10n.connectingNow;
        color = AppColors.of(context).warning;
      case SessionStatus.disconnected:
        text =
            (s.statusMessage == null
                ? null
                : context.l10n.diagnostic(s.statusMessage!)) ??
            context.l10n.reconnecting;
        color = AppColors.of(context).warning;
      default:
        text = null;
        color = AppColors.of(context).warning;
    }
    final duration = AppMotion.durationOf(context);
    return AnimatedSize(
      duration: duration,
      curve: AppMotion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppMotion.curve,
        switchOutCurve: AppMotion.curve,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.3),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: text == null
            ? const SizedBox.shrink(key: ValueKey('hidden'))
            : Material(
                key: ValueKey(text),
                color: color.withValues(alpha: 0.12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.wifiOff, size: 18, color: color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          text,
                          style: TextStyle(color: color, fontSize: 13),
                        ),
                      ),
                      if (s is ClientSession &&
                          s.status == SessionStatus.disconnected)
                        TextButton(
                          onPressed: s.retryNow,
                          child: Text(context.l10n.retryNow),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onSend,
    required this.onAttach,
    required this.onPasteFiles,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  /// 剪贴板里有文件时接管粘贴并返回 true；否则按普通文字粘贴。
  final Future<bool> Function() onPasteFiles;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.of(context).background,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: ListenableBuilder(
                listenable: focusNode,
                builder: (context, _) {
                  final focused = focusNode.hasFocus;
                  final colors = AppColors.of(context);
                  return AnimatedContainer(
                    duration: AppMotion.durationOf(context),
                    curve: AppMotion.curve,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      boxShadow: [
                        BoxShadow(
                          color: focused
                              ? colors.selfBubble
                              : colors.textPrimary.withValues(alpha: .05),
                          blurRadius: focused ? 0 : 18,
                          spreadRadius: focused ? 3 : 0,
                          offset: focused ? Offset.zero : const Offset(0, 4),
                        ),
                      ],
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: focused ? colors.primary : colors.divider,
                      ),
                    ),
                    padding: const EdgeInsets.all(6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: context.l10n.sendFile,
                          color: colors.primary,
                          icon: const Icon(LucideIcons.paperclip, size: 22),
                          onPressed: enabled ? onAttach : null,
                        ),
                        Expanded(
                          child: Focus(
                            onKeyEvent: (_, event) {
                              final composing = controller.value.composing;
                              if (!enabled ||
                                  event is! KeyDownEvent ||
                                  event.logicalKey !=
                                      LogicalKeyboardKey.enter ||
                                  HardwareKeyboard.instance.isShiftPressed ||
                                  (composing.isValid &&
                                      !composing.isCollapsed)) {
                                return KeyEventResult.ignored;
                              }
                              onSend();
                              return KeyEventResult.handled;
                            },
                            child: Actions(
                              actions: {
                                PasteTextIntent: _PasteFilesAction(
                                  onPasteFiles,
                                ),
                              },
                              child: TextField(
                                controller: controller,
                                focusNode: focusNode,
                                enabled: enabled,
                                minLines: 1,
                                maxLines: 5,
                                textInputAction: TextInputAction.newline,
                                decoration: InputDecoration(
                                  hintText: enabled
                                      ? context.l10n.messageHint
                                      : context.l10n.connectBeforeSending,
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: controller,
                          builder: (context, value, _) => IconButton.filled(
                            tooltip: context.l10n.send,
                            icon: const Icon(LucideIcons.arrowUp, size: 22),
                            style: IconButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: enabled && value.text.trim().isNotEmpty
                                ? onSend
                                : null,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CenteredState extends StatelessWidget {
  const _CenteredState({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.of(context).selfBubble,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 32, color: AppColors.of(context).primary),
            ),
            const SizedBox(height: 20),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.of(context).textSecondary),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// 顶栏在线设备入口：轻量下拉列表，替代常驻侧栏与底部弹层。
class _PeersMenu extends StatelessWidget {
  const _PeersMenu({required this.session});
  final ChatSession session;

  @override
  Widget build(BuildContext context) {
    final secondary = AppColors.of(context).textSecondary;
    return PopupMenuButton<void>(
      position: PopupMenuPosition.under,
      tooltip: context.l10n.onlineDevicesCount(session.peers.length),
      itemBuilder: (_) => [
        for (final peer in session.peers)
          PopupMenuItem<void>(
            child: Row(
              children: [
                FeatureIcon(
                  size: 36,
                  icon: switch (peer.platform) {
                    PeerPlatform.host => LucideIcons.radio,
                    PeerPlatform.app => LucideIcons.smartphone,
                    PeerPlatform.web => LucideIcons.globe,
                  },
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    peer.id == session.self.id
                        ? context.l10n.peerIsMe(peer.name)
                        : peer.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  context.l10n.platformLabel(peer.platform),
                  style: TextStyle(fontSize: 12, color: secondary),
                ),
              ],
            ),
          ),
      ],
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.users, size: 20, color: secondary),
              const SizedBox(width: 4),
              Text(
                '${session.peers.length}',
                style: TextStyle(color: secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 覆盖消息区，保留顶栏和输入框。
class _InvitePanel extends StatelessWidget {
  const _InvitePanel({required this.session});
  final HostSession session;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width >= 680 ? 24 : 16,
              ),
              child: HostAddressCard(session: session),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 选择、拖入或粘贴得到的待发送文件。
class _PendingFile {
  const _PendingFile(this.name, this.size, this.openRead);

  final String name;
  final Future<int> Function() size;
  final Stream<List<int>> Function() openRead;
}

/// 覆盖输入框的粘贴：先尝试发送剪贴板中的文件，没有文件再执行默认文字粘贴。
class _PasteFilesAction extends Action<PasteTextIntent> {
  _PasteFilesAction(this.onPasteFiles);

  final Future<bool> Function() onPasteFiles;

  @override
  Object? invoke(PasteTextIntent intent) {
    // callingAction 只在本次调用期间有效，异步检查前先保存。
    final fallback = callingAction;
    unawaited(() async {
      if (!await onPasteFiles()) fallback?.invoke(intent);
    }());
    return null;
  }
}

/// 拖入文件时覆盖消息区和输入栏的提示层。
class _DropOverlay extends StatelessWidget {
  const _DropOverlay();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background.withValues(alpha: .92),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.primary, width: 2),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colors.selfBubble,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(
                    LucideIcons.fileUp,
                    size: 32,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  context.l10n.dropFilesToSend,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.dropFilesDetail,
                  style: TextStyle(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
