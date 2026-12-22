import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/session/chat_session.dart';
import '../../../l10n/ui_strings.dart';
import '../../../storage/native_files.dart';
import '../../format.dart';
import '../../theme.dart';
import '../../widgets/feature_icon.dart';
import '../../widgets/file_actions.dart';

/// 会话中已同步的文件。保留聊天页的下载去重、打开和系统分享行为。
///
/// 宽屏作为聊天页右侧面板（[embedded]），窄屏作为底部弹层。
/// 每一项支持右键（移动端长按）菜单：打开、复制、在 Finder 中显示、分享。
class SessionFiles extends StatefulWidget {
  const SessionFiles({
    super.key,
    required this.session,
    required this.actions,
    required this.onClose,
    this.embedded = false,
  });

  final ChatSession session;
  final FileActions actions;
  final VoidCallback onClose;
  final bool embedded;

  @override
  State<SessionFiles> createState() => _SessionFilesState();
}

class _SessionFilesState extends State<SessionFiles> {
  List<ChatMessage>? _snapshot;
  List<FileMeta> _files = const [];
  int _total = 0;

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final messages = widget.session.messages;
        if (!identical(messages, _snapshot)) {
          _snapshot = messages;
          _files = messages.reversed
              .map((m) => m.file)
              .whereType<FileMeta>()
              .toList();
          _total = _files.fold(0, (sum, f) => sum + f.size);
        }
        final downloads = widget.session.downloads;
        final l = context.l10n;
        final desktop = NativeFiles.supported;
        return Column(
          children: [
            ListTile(
              title: Text(
                l.sessionFiles,
                style: widget.embedded
                    ? Theme.of(context).textTheme.titleMedium
                    : Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: _files.isEmpty
                  ? null
                  : Text(l.fileCountSize(_files.length, formatBytes(_total))),
              trailing: IconButton(
                tooltip: widget.embedded
                    ? l.closeFilesPanel
                    : MaterialLocalizations.of(context).closeButtonTooltip,
                icon: Icon(
                  widget.embedded ? LucideIcons.panelRightClose : LucideIcons.x,
                  size: 20,
                ),
                onPressed: widget.onClose,
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _files.isEmpty
                  ? Center(child: Text(l.filesAppearHere))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: _files.length,
                      itemBuilder: (context, i) {
                        final file = _files[i];
                        final progress = downloads[file.id];
                        final actions = widget.actions;
                        return FileMenuRegion(
                          key: ValueKey(file.id),
                          file: file,
                          actions: actions,
                          enabled: progress == null,
                          child: ListTile(
                            leading: FeatureIcon(
                              icon: file.isImage
                                  ? LucideIcons.image
                                  : LucideIcons.file,
                            ),
                            title: Text(
                              file.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              progress == null
                                  ? formatBytes(file.size)
                                  : l.downloadProgress(
                                      (progress * 100).round().toString(),
                                    ),
                            ),
                            onTap: progress == null
                                ? () => actions.open(file)
                                : null,
                            trailing: IconButton(
                              tooltip: desktop ? revealLabel(l) : l.share,
                              color: AppColors.of(context).primary,
                              icon: Icon(
                                desktop
                                    ? LucideIcons.folderSearch
                                    : LucideIcons.share2,
                                size: 19,
                              ),
                              onPressed: progress == null
                                  ? () => desktop
                                        ? actions.reveal(file)
                                        : actions.share(file)
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
    if (widget.embedded) {
      return Material(color: AppColors.of(context).surface, child: content);
    }
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .62,
      child: SafeArea(top: false, child: content),
    );
  }
}
