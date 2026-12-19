import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/session/chat_session.dart';
import '../../../l10n/ui_strings.dart';
import '../../format.dart';
import '../../theme.dart';
import '../../widgets/feature_icon.dart';

/// 会话中已同步的文件。保留聊天页的下载去重、打开和系统分享行为。
class SessionFiles extends StatefulWidget {
  const SessionFiles({
    super.key,
    required this.session,
    required this.onOpen,
    required this.onShare,
  });

  final ChatSession session;
  final ValueChanged<FileMeta> onOpen;
  final ValueChanged<FileMeta> onShare;

  @override
  State<SessionFiles> createState() => _SessionFilesState();
}

class _SessionFilesState extends State<SessionFiles> {
  List<ChatMessage>? _snapshot;
  List<FileMeta> _files = const [];
  int _total = 0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .62,
    child: SafeArea(
      top: false,
      child: ListenableBuilder(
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
          return Column(
            children: [
              ListTile(
                title: Text(
                  l.sessionFiles,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: _files.isEmpty
                    ? null
                    : Text(l.fileCountSize(_files.length, formatBytes(_total))),
                trailing: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const Divider(),
              Expanded(
                child: _files.isEmpty
                    ? Center(child: Text(l.filesAppearHere))
                    : ListView.builder(
                        itemCount: _files.length,
                        itemBuilder: (context, i) {
                          final file = _files[i];
                          final progress = downloads[file.id];
                          return ListTile(
                            key: ValueKey(file.id),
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
                                ? () => widget.onOpen(file)
                                : null,
                            trailing: IconButton(
                              tooltip: l.share,
                              color: AppColors.of(context).primary,
                              icon: const Icon(LucideIcons.share2, size: 19),
                              onPressed: progress == null
                                  ? () => widget.onShare(file)
                                  : null,
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
