// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get allowDevice => '允许这台设备加入？';

  @override
  String peerType(String value0) {
    return '类型：$value0';
  }

  @override
  String peerAddress(String value0) {
    return '地址：$value0';
  }

  @override
  String get joinPermissionDetail => '同意后该设备可以查看聊天记录、收发消息和文件。';

  @override
  String get reject => '拒绝';

  @override
  String get allowJoin => '允许加入';

  @override
  String get joinOptions => '设备如何加入';

  @override
  String get joinDirectly => '直接加入';

  @override
  String get requireApproval => '需要我确认';

  @override
  String get sessionStarted => '会话已开启';

  @override
  String get scanToJoin => '扫码加入，开始互传';

  @override
  String get scanInstructions => '用另一台设备扫描，或在浏览器打开地址';

  @override
  String qrDescription(String value0) {
    return '网页访问二维码：$value0';
  }

  @override
  String get otherAddresses => '其他网络地址';

  @override
  String get refreshAddresses => '刷新地址';

  @override
  String get accessMode => '加入方式';

  @override
  String get directJoinDetail => '同一网络中的设备可直接加入';

  @override
  String get approvalDetail => '新设备加入时，由你决定是否允许';

  @override
  String get currentDirectJoin => '当前：直接加入';

  @override
  String get currentApproval => '当前：需要我确认';

  @override
  String get copyAddress => '复制地址';

  @override
  String get addressCopied => '地址已复制';

  @override
  String get noNetworkAddress => '未获取到局域网地址';

  @override
  String get networkHint => '连接 Wi-Fi 或开启个人热点后，刷新地址。';

  @override
  String fileAccessibility(String value0, String value1) {
    return '文件 $value0，$value1，点击打开';
  }

  @override
  String fileOpenHint(String value0) {
    return '$value0 · 点击打开';
  }

  @override
  String downloadProgress(String value0) {
    return '下载中 $value0%';
  }

  @override
  String get share => '分享';

  @override
  String get remove => '移除';

  @override
  String get currentDevice => '当前设备';

  @override
  String get phoneBrowser => '手机 / 浏览器';

  @override
  String get connectionDiagram => '连接方式示意';

  @override
  String get sameNetworkNoAccount => '通过同一网络连接 · 无需账号';

  @override
  String startFailed(String value0) {
    return '启动失败：$value0';
  }

  @override
  String get endSessionTitle => '结束会话？';

  @override
  String get endSessionDetail => '所有设备将断开连接，正在进行的传输会中断。聊天记录和文件会保留。';

  @override
  String get continueSession => '继续会话';

  @override
  String get endSession => '结束会话';

  @override
  String get invalidAddress => '请输入有效地址，例如 192.168.1.8:8686';

  @override
  String get deviceName => '设备名称';

  @override
  String get deviceNameHint => '其他设备看到的名称';

  @override
  String get cancel => '取消';

  @override
  String get save => '保存';

  @override
  String get backHome => '返回首页';

  @override
  String get joinSession => '加入会话';

  @override
  String get appName => 'LAN Chat';

  @override
  String get renameDevice => '修改设备名称';

  @override
  String get homeHeadline => '分享文件和消息';

  @override
  String get homeHeadlineCompact => '在设备之间，\n轻松传文件';

  @override
  String get sessionReady => '你的会话已准备好';

  @override
  String get findDevicesDetail => '输入地址或选择附近的会话。';

  @override
  String get homeDetail => '同一个 Wi-Fi，无需账号。文字和文件即刻互传。';

  @override
  String get inviteDetail => '邀请其他设备加入，电脑浏览器也能使用。';

  @override
  String get allDevicesHint => '手机、电脑，都能轻松连接';

  @override
  String get createSession => '创建会话';

  @override
  String get createSessionDetail => '在本机创建，其他设备扫码加入。';

  @override
  String get creatingSession => '正在创建…';

  @override
  String enterSession(int value0) {
    return '进入会话 · $value0 台设备在线';
  }

  @override
  String get nearbySessions => '附近的会话';

  @override
  String get searchAgain => '重新搜索';

  @override
  String get searchingDevices => '正在寻找附近的会话';

  @override
  String get discoveryFailed => '暂时无法发现设备';

  @override
  String get nearbyHint => '在同一 Wi-Fi 下创建会话后，设备会出现在这里。';

  @override
  String get enterAddress => '输入会话地址';

  @override
  String get manualAddressHint => '输入主机显示的地址';

  @override
  String get sessionAddress => '会话地址';

  @override
  String get connectDevice => '连接设备';

  @override
  String sendFailed(String value0) {
    return '发送失败：$value0';
  }

  @override
  String get chooseFiles => '选择要发送的文件';

  @override
  String filePickerFailed(String value0) {
    return '无法打开文件选择器：$value0';
  }

  @override
  String fileSendFailed(String value0) {
    return '“$value0”发送失败';
  }

  @override
  String get noAppForFile => '没有可以打开该文件的应用，可尝试分享';

  @override
  String openFailed(String value0) {
    return '打开失败：$value0';
  }

  @override
  String shareFailed(String value0) {
    return '分享失败：$value0';
  }

  @override
  String get copied => '已复制';

  @override
  String get clearHistory => '清空聊天记录';

  @override
  String get clearHistoryDetail => '将删除所有消息与主机保存的文件，所有设备的聊天记录同步清空，无法恢复。';

  @override
  String get clear => '清空';

  @override
  String get mySession => '我的会话';

  @override
  String get sessionSettings => '访问地址与设置';

  @override
  String get sessionInfo => '会话信息';

  @override
  String connectedDevices(int value0) {
    return '已连接 · $value0 台设备在线';
  }

  @override
  String get connecting => '连接中…';

  @override
  String get awaitingApproval => '等待主机确认';

  @override
  String get rejected => '已被拒绝';

  @override
  String get disconnected => '已断开';

  @override
  String get sessionEnded => '会话已结束';

  @override
  String get approvalPendingDetail => '主机同意后即可进入会话';

  @override
  String get unableToJoin => '无法加入会话';

  @override
  String get joinRejected => '主机拒绝了你的加入请求';

  @override
  String get back => '返回';

  @override
  String get startSharing => '会话已就绪';

  @override
  String get preparingSession => '正在准备会话';

  @override
  String get inviteFirstFile => '点击右上角二维码\n查看连接地址，邀请其他设备';

  @override
  String get sharingHint => '可发送文字、图片和文件。';

  @override
  String get hideInvitePanel => '隐藏邀请面板';

  @override
  String get showInvitePanel => '显示邀请面板';

  @override
  String get inviteDevice => '邀请设备';

  @override
  String get connectingNow => '正在连接…';

  @override
  String get reconnecting => '连接已断开，正在重连';

  @override
  String get retryNow => '立即重试';

  @override
  String get sendFile => '发送文件';

  @override
  String get messageHint => '输入文字，或发送文件…';

  @override
  String get connectBeforeSending => '连接后即可发送';

  @override
  String get send => '发送';

  @override
  String hostAddress(String value0) {
    return '主机地址 $value0';
  }

  @override
  String onlineDevicesCount(int value0) {
    return '在线设备（$value0）';
  }

  @override
  String peerIsMe(String value0) {
    return '$value0（我）';
  }

  @override
  String get currentSession => '当前会话';

  @override
  String get sessionDetails => '会话详情';

  @override
  String onlineDevices(int value0) {
    return '在线设备 · $value0';
  }

  @override
  String get myDevice => '我的设备';

  @override
  String get networkSharingHint => '连接同一个 Wi-Fi，文字和文件直接在设备之间传输。';

  @override
  String get devicesConnected => '你的设备，已经连在一起';

  @override
  String readyToShare(int value0) {
    return '$value0 台设备在线。选择一个文件，开始这次互传。';
  }

  @override
  String get sessionEmptyHint => '会话已开启。邀请另一台设备，或先把文件放进会话。';

  @override
  String get chooseFileToSend => '选择文件发送';

  @override
  String get inviteOtherDevices => '邀请其他设备';

  @override
  String get writeMessage => '发送一条文字';

  @override
  String get documentsFiles => '文档与文件';

  @override
  String get imagesVideos => '图片与视频';

  @override
  String get textLinks => '文字与链接';

  @override
  String get latestMessages => '回到最新消息';

  @override
  String get sessionFiles => '会话文件';

  @override
  String fileCountSize(int value0, String value1) {
    return '$value0 个文件 · $value1';
  }

  @override
  String get filesAppearHere => '文件会出现在这里';

  @override
  String get recentFilesHint => '会话中的最近文件可直接打开，无需在消息中翻找。';

  @override
  String get recentFilesLimit => '这里显示当前同步记录中的文件，最多展示最近 12 个。';

  @override
  String get theme => '主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get settings => '设置';

  @override
  String get language => '语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get me => '我';

  @override
  String get host => '主机';

  @override
  String get web => '网页';

  @override
  String get app => 'App';

  @override
  String get unnamedDevice => '未命名设备';

  @override
  String get hostSuffix => '（主机）';

  @override
  String get orDivider => '或';

  @override
  String get settingsGeneral => '通用';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsFiles => '文件';

  @override
  String get settingsUpdates => '更新';

  @override
  String get deviceNameSaved => '已保存，下次创建或加入会话时生效。';

  @override
  String get deviceNameDetail => '其他设备在会话和附近列表中看到的名称。';

  @override
  String get themeDetail => '跟随系统，或固定为浅色 / 深色。';

  @override
  String get languageDetail => '应用界面使用的语言。';

  @override
  String get downloadLocation => '下载位置';

  @override
  String get downloadLocationDetail => '其他设备发来的文件会保存到这里。';

  @override
  String get downloadLocationDefault => '默认';

  @override
  String get changeFolder => '更改…';

  @override
  String get useDefaultFolder => '恢复默认';

  @override
  String get chooseDownloadFolder => '选择下载文件夹';

  @override
  String get downloadFolderChanged => '新收到的文件将保存到该文件夹。';

  @override
  String downloadFolderUnavailable(String value0) {
    return '无法使用该文件夹：$value0';
  }

  @override
  String get showInFinder => '在 Finder 中显示';

  @override
  String get showInExplorer => '在资源管理器中显示';

  @override
  String get openInFinder => '在 Finder 中打开';

  @override
  String get openInExplorer => '在资源管理器中打开';

  @override
  String currentVersion(String value0) {
    return '版本 $value0';
  }

  @override
  String get checkForUpdates => '检查更新';

  @override
  String updateToVersion(String value0) {
    return '更新至 v$value0';
  }

  @override
  String get updateAvailable => '有新版本可用';

  @override
  String get autoDownloadUpdates => '自动下载更新';

  @override
  String get autoInstallOnQuit => '自动下载，退出时安装';

  @override
  String get open => '打开';

  @override
  String get copyFile => '复制';

  @override
  String get fileCopied => '文件已复制';

  @override
  String copyFailed(String value0) {
    return '复制失败：$value0';
  }

  @override
  String get copyAllText => '复制全文';

  @override
  String savedFile(String value0) {
    return '$value0 · 已保存';
  }

  @override
  String fileDownloadHint(String value0) {
    return '$value0 · 点击下载';
  }

  @override
  String get dropFilesToSend => '松开即可发送';

  @override
  String get dropFilesDetail => '文件会逐个发送给会话中的所有设备。';

  @override
  String get foldersNotSupported => '暂不支持发送文件夹，请先压缩。';

  @override
  String sendFilesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '发送 $count 个文件？',
    );
    return '$_temp0';
  }

  @override
  String moreFiles(int value0) {
    return '等 $value0 个';
  }

  @override
  String get closeFilesPanel => '关闭文件面板';

  @override
  String get composerShortcutHint => 'Enter 发送 · Shift+Enter 换行 · 可粘贴或拖入文件';

  @override
  String get recentSessions => '最近会话';

  @override
  String get noRecentSessions => '还没有会话';
}
