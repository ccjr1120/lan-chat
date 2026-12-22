import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/models/chat_message.dart';
import '../../core/models/peer.dart';
import '../../core/session/chat_session.dart';
import '../../l10n/ui_strings.dart';
import '../format.dart';
import '../../storage/native_files.dart';
import '../theme.dart';
import 'file_actions.dart';

/// 聊天气泡：文字消息可长按 / 右键复制；文件消息点击打开，右键（移动端长按）
/// 弹出打开、复制、在 Finder 中显示与分享。
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isSelf,
    required this.session,
    required this.fileActions,
    required this.onCopyText,
    this.showSender = true,
  });

  final bool showSender;
  final ChatMessage message;
  final bool isSelf;
  final ChatSession session;
  final FileActions fileActions;
  final void Function(String text) onCopyText;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * 0.8;
    final sender = message.sender;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, showSender ? 10 : 2, 16, 4),
      // 父级 Column 默认居中且本 Column 宽度随内容收缩，需显式对齐到发送方一侧：
      // 自己的消息靠右，其他人的消息靠左。
      child: Align(
        alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: isSelf
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (showSender)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(
                  '${isSelf ? context.l10n.me : sender.name}'
                  '${sender.platform == PeerPlatform.host && !isSelf ? context.l10n.hostSuffix : ''}'
                  ' · ${formatTime(message.timestamp, locale: context.l10n.localeName)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth > 560 ? 560 : maxWidth,
              ),
              child: message.kind == MessageKind.file && message.file != null
                  ? _FileBubble(
                      file: message.file!,
                      isSelf: isSelf,
                      session: session,
                      actions: fileActions,
                    )
                  : _TextBubble(
                      text: message.text ?? '',
                      isSelf: isSelf,
                      onCopy: onCopyText,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 气泡圆角：尾角（小圆角）位于发送方一侧的底部。
BorderRadius _bubbleRadius(bool isSelf) => BorderRadius.only(
  topLeft: const Radius.circular(14),
  topRight: const Radius.circular(14),
  bottomLeft: Radius.circular(isSelf ? 14 : 5),
  bottomRight: Radius.circular(isSelf ? 5 : 14),
);

/// `filled` 为 false 时（文件气泡）使用 surface 底色以保证文件图标对比度，
/// 尾角方向仍跟随 [isSelf]。
BoxDecoration _bubbleDecoration(
  BuildContext context,
  bool isSelf, {
  bool filled = true,
}) {
  final colors = AppColors.of(context);
  final accent = isSelf && filled;
  return BoxDecoration(
    // 自己发送的文字气泡使用浅色强调底；其余气泡保持 surface。
    color: accent ? colors.selfBubble : colors.otherBubble,
    borderRadius: _bubbleRadius(isSelf),
    border: Border.all(
      color: accent ? colors.primary.withValues(alpha: 0.18) : colors.divider,
    ),
  );
}

class _TextBubble extends StatelessWidget {
  const _TextBubble({
    required this.text,
    required this.isSelf,
    required this.onCopy,
  });

  final String text;
  final bool isSelf;
  final void Function(String text) onCopy;

  @override
  Widget build(BuildContext context) {
    final selectable = SelectableText(
      text,
      style: TextStyle(
        fontSize: 15,
        height: 1.6,
        color: AppColors.of(context).textPrimary,
      ),
      // 右键菜单在系统的复制 / 全选之外增加「复制全文」。
      contextMenuBuilder: (context, state) =>
          AdaptiveTextSelectionToolbar.buttonItems(
            anchors: state.contextMenuAnchors,
            buttonItems: [
              ...state.contextMenuButtonItems,
              ContextMenuButtonItem(
                label: context.l10n.copyAllText,
                onPressed: () {
                  ContextMenuController.removeAny();
                  onCopy(text);
                },
              ),
            ],
          ),
    );
    return GestureDetector(
      onLongPress: () => onCopy(text),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: _bubbleDecoration(context, isSelf),
        child: selectable,
      ),
    );
  }
}

class _FileBubble extends StatefulWidget {
  const _FileBubble({
    required this.file,
    required this.isSelf,
    required this.session,
    required this.actions,
  });

  final FileMeta file;
  final bool isSelf;
  final ChatSession session;
  final FileActions actions;

  @override
  State<_FileBubble> createState() => _FileBubbleState();
}

class _FileBubbleState extends State<_FileBubble> {
  /// 本地路径缓存：首次构建与下载结束时刷新，避免每次重建都访问磁盘。
  late Future<String?> _local = widget.session.localPathFor(widget.file);
  bool _downloading = false;

  @override
  void didUpdateWidget(_FileBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    final downloading = widget.session.downloads.containsKey(widget.file.id);
    if (oldWidget.file.id != widget.file.id ||
        !identical(oldWidget.session, widget.session) ||
        (_downloading && !downloading)) {
      _local = widget.session.localPathFor(widget.file);
    }
    _downloading = downloading;
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final isSelf = widget.isSelf;
    final actions = widget.actions;
    final progress = widget.session.downloads[file.id];
    _downloading = progress != null;
    final colors = AppColors.of(context);
    final fg = colors.textPrimary;
    final sub = colors.textSecondary;
    final desktop = NativeFiles.supported;
    return FutureBuilder<String?>(
      future: _local,
      builder: (context, snapshot) {
        final path = snapshot.data;
        final saved = path != null;
        final l = context.l10n;
        final size = formatBytes(file.size);
        final String status;
        if (progress != null) {
          status = l.downloadProgress((progress * 100).toStringAsFixed(0));
        } else if (saved && !widget.session.isHost) {
          status = l.savedFile(size);
        } else if (!saved && !widget.session.isHost) {
          status = l.fileDownloadHint(size);
        } else {
          status = l.fileOpenHint(size);
        }
        return Semantics(
          button: true,
          label: l.fileAccessibility(file.name, size),
          child: FileMenuRegion(
            file: file,
            actions: actions,
            enabled: progress == null,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: _bubbleRadius(isSelf),
                onTap: progress == null ? () => actions.open(file) : null,
                child: Ink(
                  width: 326,
                  decoration: _bubbleDecoration(context, isSelf, filled: false),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (file.isImage && path != null)
                        _ImagePreview(file: file, path: path),
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: colors.selfBubble,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(_iconFor(file), color: colors.primary),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  file.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: fg,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  status,
                                  style: TextStyle(color: sub, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          if (desktop && saved)
                            IconButton(
                              tooltip: revealLabel(l),
                              icon: Icon(
                                LucideIcons.folderSearch,
                                color: sub,
                                size: 20,
                              ),
                              onPressed: progress == null
                                  ? () => actions.reveal(file)
                                  : null,
                            )
                          else
                            IconButton(
                              tooltip: l.share,
                              icon: Icon(
                                LucideIcons.share2,
                                color: sub,
                                size: 20,
                              ),
                              onPressed: progress == null
                                  ? () => actions.share(file)
                                  : null,
                            ),
                        ],
                      ),
                      if (progress != null) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: progress,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static IconData _iconFor(FileMeta file) {
    final mime = file.mime;
    if (mime.startsWith('image/')) return LucideIcons.image;
    if (mime.startsWith('video/')) return LucideIcons.video;
    if (mime.startsWith('audio/')) return LucideIcons.music;
    if (mime == 'application/pdf') return LucideIcons.fileText;
    if (mime.contains('zip') || mime.contains('compressed')) {
      return LucideIcons.archive;
    }
    if (mime.startsWith('text/')) return LucideIcons.fileText;
    return LucideIcons.file;
  }
}

/// 图片已在本地时显示缩略图（主机始终在本地，客户端下载后显示）。
class _ImagePreview extends StatelessWidget {
  const _ImagePreview({required this.file, required this.path});

  final FileMeta file;
  final String path;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: 600,
          semanticLabel: file.name,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

/// 发送中的文件气泡（右侧）。
class OutgoingTransferBubble extends StatelessWidget {
  const OutgoingTransferBubble({
    super.key,
    required this.transfer,
    required this.onDismiss,
  });

  final OutgoingTransfer transfer;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final failed = transfer.error != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: failed
                    ? AppColors.of(context).danger
                    : AppColors.of(context).divider,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      failed ? LucideIcons.circleAlert : LucideIcons.fileUp,
                      color: failed
                          ? AppColors.of(context).danger
                          : AppColors.of(context).primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        transfer.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (failed)
                      IconButton(
                        tooltip: context.l10n.remove,
                        icon: const Icon(LucideIcons.x, size: 18),
                        onPressed: onDismiss,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (failed)
                  Text(
                    context.l10n.diagnostic(transfer.error!),
                    style: TextStyle(
                      color: AppColors.of(context).danger,
                      fontSize: 12,
                    ),
                  )
                else ...[
                  LinearProgressIndicator(
                    value: transfer.progress,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatBytes(transfer.sent)} / ${formatBytes(transfer.size)}'
                    '  ${(transfer.progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.of(context).textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
