import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../l10n/ui_strings.dart';
import '../../../storage/native_files.dart';
import '../../../updates/app_updates.dart';
import '../../theme.dart';
import '../../theme_controller.dart';
import '../../widgets/file_actions.dart';
import '../../widgets/workspace_panel.dart';

enum _Section { general, appearance, files, updates }

/// 设置页：通用（设备名称、语言）、外观（主题）、文件（桌面端下载位置）、更新。
///
/// 宽屏左侧为分组导航、右侧为内容；窄屏单列显示全部分组。
/// 首页 / 聊天页的齿轮、macOS「设置…」（⌘,）与 Windows Ctrl+, 打开同一页面。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  static final navigatorKey = GlobalKey<NavigatorState>();
  static bool _visible = false;

  /// 打开设置页；已经打开时不重复入栈。
  static Future<void> open([BuildContext? context]) async {
    if (_visible) return;
    final navigator = context == null
        ? navigatorKey.currentState
        : Navigator.of(context);
    if (navigator == null) return;
    _visible = true;
    try {
      await navigator.push(
        MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
      );
    } finally {
      _visible = false;
    }
  }

  /// macOS 应用菜单「设置…」通过 lanchat/window 的 openSettings 通知。
  static void listenToNativeMenu() {
    if (!Platform.isMacOS) return;
    const MethodChannel('lanchat/window').setMethodCallHandler((call) async {
      if (call.method == 'openSettings') unawaited(open());
    });
  }

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  _Section _selected = _Section.general;

  List<_Section> get _sections => [
    _Section.general,
    _Section.appearance,
    if (NativeFiles.supported) _Section.files,
    if (AppUpdates.supported) _Section.updates,
  ];

  (IconData, String) _label(_Section section) {
    final l = context.l10n;
    return switch (section) {
      _Section.general => (LucideIcons.slidersHorizontal, l.settingsGeneral),
      _Section.appearance => (LucideIcons.sunMoon, l.settingsAppearance),
      _Section.files => (LucideIcons.folderDown, l.settingsFiles),
      _Section.updates => (LucideIcons.refreshCw, l.settingsUpdates),
    };
  }

  Widget _content(_Section section) => switch (section) {
    _Section.general => const _GeneralSection(),
    _Section.appearance => const _AppearanceSection(),
    _Section.files => const _FilesSection(),
    _Section.updates => const _UpdatesSection(),
  };

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (!sections.contains(_selected)) _selected = sections.first;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.settings),
        backgroundColor: AppColors.of(context).surface,
      ),
      body: WorkspaceBackground(
        child: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 720) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    for (final section in sections) ...[
                      _SectionTitle(label: _label(section)),
                      _content(section),
                      const SizedBox(height: 24),
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 220,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
                      children: [
                        for (final section in sections)
                          _NavItem(
                            label: _label(section),
                            selected: section == _selected,
                            onTap: () => setState(() => _selected = section),
                          ),
                      ],
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    color: AppColors.of(context).divider,
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: PageStorageKey(_selected),
                      padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _SectionTitle(label: _label(_selected)),
                              _content(_selected),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final (IconData, String) label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final color = selected ? colors.primary : colors.textPrimary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? colors.selfBubble : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(label.$1, size: 18, color: color),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label.$2,
                      style: TextStyle(
                        color: color,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.label});

  final (IconData, String) label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
    child: Text(label.$2, style: Theme.of(context).textTheme.titleLarge),
  );
}

/// 分组卡片：内部各行之间以分隔线隔开。
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: AppColors.of(context).divider),
          children[i],
        ],
      ],
    ),
  );
}

/// 一行设置：标题与说明在上，控件在下（窄）或右侧（宽）。
class _Row extends StatelessWidget {
  const _Row({required this.title, this.detail, required this.control});

  final String title;
  final String? detail;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(detail!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(18),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth >= 520
            ? Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: 16),
                  control,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [text, const SizedBox(height: 12), control],
              ),
      ),
    );
  }
}

class _GeneralSection extends StatelessWidget {
  const _GeneralSection();

  @override
  Widget build(BuildContext context) {
    final preferences = AppPreferences.of(context);
    final l = context.l10n;
    final current = preferences.locale?.languageCode ?? 'system';
    return _Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(18),
          child: _DeviceNameEditor(
            initial: preferences.deviceName,
            onSaved: preferences.onDeviceNameChanged,
          ),
        ),
        _Row(
          title: l.language,
          detail: l.languageDetail,
          control: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'system', label: Text(l.languageSystem)),
              // 语言名称使用各自语言书写，便于在不熟悉的界面语言下找到。
              const ButtonSegment(value: 'zh', label: Text('简体中文')),
              const ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {current},
            onSelectionChanged: (value) => preferences.onLocaleChanged(
              value.first == 'system' ? null : Locale(value.first),
            ),
          ),
        ),
      ],
    );
  }
}

/// 设备名称：输入后点击保存或回车，未修改时保存按钮不可用。
class _DeviceNameEditor extends StatefulWidget {
  const _DeviceNameEditor({required this.initial, required this.onSaved});

  final String initial;
  final ValueChanged<String> onSaved;

  @override
  State<_DeviceNameEditor> createState() => _DeviceNameEditorState();
}

class _DeviceNameEditorState extends State<_DeviceNameEditor> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  bool _saved = false;

  @override
  void didUpdateWidget(_DeviceNameEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initial != widget.initial &&
        _controller.text.trim() == oldWidget.initial) {
      _controller.text = widget.initial;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _changed {
    final text = _controller.text.trim();
    return text.isNotEmpty && text != widget.initial;
  }

  void _save() {
    if (!_changed) return;
    widget.onSaved(_controller.text.trim());
    setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.deviceName, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(l.deviceNameDetail, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  maxLength: 32,
                  maxLines: 1,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    if (_saved) setState(() => _saved = false);
                  },
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    hintText: l.deviceNameHint,
                    prefixIcon: const Icon(
                      LucideIcons.monitorSmartphone,
                      size: 18,
                    ),
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _changed ? _save : null,
                  child: Text(l.save),
                ),
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _saved
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.circleCheck,
                        size: 16,
                        color: AppColors.of(context).success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l.deviceNameSaved,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context) {
    final preferences = AppPreferences.of(context);
    final l = context.l10n;
    return _Group(
      children: [
        _Row(
          title: l.theme,
          detail: l.themeDetail,
          control: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                icon: const Icon(LucideIcons.monitor, size: 16),
                label: Text(l.themeSystem),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: const Icon(LucideIcons.sun, size: 16),
                label: Text(l.themeLight),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: const Icon(LucideIcons.moon, size: 16),
                label: Text(l.themeDark),
              ),
            ],
            selected: {preferences.themeMode},
            onSelectionChanged: (value) =>
                preferences.onThemeChanged(value.first),
          ),
        ),
      ],
    );
  }
}

class _FilesSection extends StatefulWidget {
  const _FilesSection();

  @override
  State<_FilesSection> createState() => _FilesSectionState();
}

class _FilesSectionState extends State<_FilesSection> {
  bool _busy = false;

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _change(String? current) async {
    final preferences = AppPreferences.of(context);
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      final path = await FilePicker.getDirectoryPath(
        dialogTitle: l.chooseDownloadFolder,
        initialDirectory: current,
      );
      if (path == null || path == current) return;
      await preferences.onDownloadDirChanged(path);
      _toast(l.downloadFolderChanged);
    } catch (e) {
      _toast(l.downloadFolderUnavailable(describeFileError(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openFolder(String path) async {
    final l = context.l10n;
    try {
      await Directory(path).create(recursive: true);
      await NativeFiles.openFolder(path);
    } catch (e) {
      _toast(l.openFailed(describeFileError(e)));
    }
  }

  Future<void> _reset() async {
    final preferences = AppPreferences.of(context);
    setState(() => _busy = true);
    try {
      await preferences.onDownloadDirChanged(null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = AppPreferences.of(context);
    final l = context.l10n;
    final colors = AppColors.of(context);
    final path = preferences.downloadDir;
    final isDefault = path == null || path == preferences.defaultDownloadDir;
    return _Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.downloadLocation,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                l.downloadLocationDetail,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.divider),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.folder, size: 20, color: colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SelectableText(
                        path ?? '—',
                        maxLines: 2,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    if (isDefault && path != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.selfBubble,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          l.downloadLocationDefault,
                          style: TextStyle(fontSize: 12, color: colors.primary),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _change(path),
                    icon: const Icon(LucideIcons.folderOpen, size: 18),
                    label: Text(l.changeFolder),
                  ),
                  OutlinedButton.icon(
                    onPressed: path == null ? null : () => _openFolder(path),
                    icon: const Icon(LucideIcons.externalLink, size: 18),
                    label: Text(openFolderLabel(l)),
                  ),
                  if (!isDefault)
                    TextButton(
                      onPressed: _busy ? null : _reset,
                      child: Text(l.useDefaultFolder),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UpdatesSection extends StatefulWidget {
  const _UpdatesSection();

  @override
  State<_UpdatesSection> createState() => _UpdatesSectionState();
}

class _UpdatesSectionState extends State<_UpdatesSection> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([AppUpdates.version, AppUpdates.automatic]),
      builder: (context, _) {
        final available = AppUpdates.version.value;
        return _Group(
          children: [
            FutureBuilder<PackageInfo>(
              future: _info,
              builder: (context, snapshot) => _Row(
                title: available.isEmpty
                    ? l.currentVersion(snapshot.data?.version ?? '…')
                    : l.updateAvailable,
                detail: available.isEmpty
                    ? null
                    : l.currentVersion(snapshot.data?.version ?? '…'),
                control: available.isEmpty
                    ? OutlinedButton.icon(
                        onPressed: AppUpdates.check,
                        icon: const Icon(LucideIcons.refreshCw, size: 16),
                        label: Text(l.checkForUpdates),
                      )
                    : FilledButton.icon(
                        onPressed: AppUpdates.check,
                        icon: const Icon(LucideIcons.download, size: 16),
                        label: Text(l.updateToVersion(available)),
                      ),
              ),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              title: Text(
                Platform.isAndroid
                    ? l.autoDownloadUpdates
                    : l.autoInstallOnQuit,
              ),
              value: AppUpdates.automatic.value,
              onChanged: (_) => AppUpdates.toggle(),
            ),
          ],
        );
      },
    );
  }
}

/// 首页 / 聊天页右上角设置入口：有新版本时显示红点。
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppUpdates.version,
    builder: (context, version, _) => IconButton(
      tooltip: context.l10n.settings,
      icon: Badge(
        isLabelVisible: version.isNotEmpty,
        child: const Icon(LucideIcons.settings2, size: 21),
      ),
      onPressed: () => SettingsPage.open(context),
    ),
  );
}
