import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/models/chat_message.dart';
import '../../l10n/ui_strings.dart';
import '../../storage/native_files.dart';
import '../theme.dart';

/// 文件操作回调，由聊天页实现，文件气泡与会话文件列表共用。
class FileActions {
  const FileActions({
    required this.open,
    required this.share,
    required this.copy,
    required this.reveal,
  });

  final ValueChanged<FileMeta> open;
  final ValueChanged<FileMeta> share;

  /// 桌面端：把文件放进系统剪贴板。
  final ValueChanged<FileMeta> copy;

  /// 桌面端：在 Finder / 资源管理器中显示。
  final ValueChanged<FileMeta> reveal;
}

/// 「在 Finder 中显示」/「在资源管理器中显示」。
String revealLabel(AppLocalizations l) =>
    Platform.isWindows ? l.showInExplorer : l.showInFinder;

/// 「在 Finder 中打开」/「在资源管理器中打开」（文件夹）。
String openFolderLabel(AppLocalizations l) =>
    Platform.isWindows ? l.openInExplorer : l.openInFinder;

/// 文件与原生调用错误的简短说明。
String describeFileError(Object e) => switch (e) {
  StateError() => e.message,
  PlatformException() => e.message ?? e.code,
  FileSystemException() => e.osError?.message ?? e.message,
  _ => e.toString().replaceFirst(RegExp(r'^\w+Exception: '), ''),
};

enum _FileAction { open, copy, reveal, share }

/// 文件右键菜单：打开、复制、在 Finder 中显示（桌面端）、分享。
Future<void> showFileMenu(
  BuildContext context,
  Offset globalPosition,
  FileMeta file,
  FileActions actions,
) async {
  final l = context.l10n;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final local = overlay.globalToLocal(globalPosition);
  final desktop = NativeFiles.supported;
  PopupMenuItem<_FileAction> item(
    _FileAction value,
    IconData icon,
    String label,
  ) => PopupMenuItem<_FileAction>(
    value: value,
    height: 40,
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.of(context).textSecondary),
        const SizedBox(width: 12),
        Text(label),
      ],
    ),
  );
  final choice = await showMenu<_FileAction>(
    context: context,
    position: RelativeRect.fromRect(
      local & const Size(1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      item(_FileAction.open, LucideIcons.squareArrowOutUpRight, l.open),
      if (desktop) ...[
        item(_FileAction.copy, LucideIcons.copy, l.copyFile),
        item(_FileAction.reveal, LucideIcons.folderSearch, revealLabel(l)),
      ],
      const PopupMenuDivider(),
      item(_FileAction.share, LucideIcons.share2, l.share),
    ],
  );
  switch (choice) {
    case _FileAction.open:
      actions.open(file);
    case _FileAction.copy:
      actions.copy(file);
    case _FileAction.reveal:
      actions.reveal(file);
    case _FileAction.share:
      actions.share(file);
    case null:
      break;
  }
}

/// 为子组件提供文件菜单：桌面端右键，移动端长按。
class FileMenuRegion extends StatelessWidget {
  const FileMenuRegion({
    super.key,
    required this.file,
    required this.actions,
    required this.child,
    this.enabled = true,
  });

  final FileMeta file;
  final FileActions actions;
  final Widget child;

  /// 下载中禁用，避免重复触发。
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final desktop = NativeFiles.supported;
    return GestureDetector(
      onSecondaryTapUp: (details) =>
          showFileMenu(context, details.globalPosition, file, actions),
      onLongPressStart: desktop
          ? null
          : (details) =>
                showFileMenu(context, details.globalPosition, file, actions),
      child: child,
    );
  }
}
