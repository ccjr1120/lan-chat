import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/models/chat_message.dart';

/// 传输文件的本地存储：`<Documents>/files/<fileId>/<fileName>`。
///
/// 主机保存所有收到/发出的文件；客户端 App 保存已下载的文件。
/// iOS 开启了 `UIFileSharingEnabled`，可在“文件”App 中看到该目录。
class FileStore {
  FileStore(this.rootDir);

  final Directory rootDir;

  Directory dirFor(String fileId) =>
      Directory(p.join(rootDir.path, sanitizeId(fileId)));

  File fileFor(FileMeta meta) =>
      File(p.join(dirFor(meta.id).path, sanitizeFileName(meta.name)));

  Future<bool> exists(FileMeta meta) => fileFor(meta).exists();

  /// 每次传输独占临时文件，成功后才替换目标。失败时保留已有文件。
  Future<File> save({
    required String id,
    required String name,
    required Future<void> Function(File part) write,
    int? expectedSize,
  }) async {
    final dir = dirFor(id);
    await dir.create(recursive: true);
    final part = File(p.join(dir.path, '.${const Uuid().v4()}.part'));
    try {
      await write(part);
      if (expectedSize != null && await part.length() != expectedSize) {
        throw StateError('文件大小不符');
      }
      return await part.rename(p.join(dir.path, sanitizeFileName(name)));
    } catch (_) {
      try {
        await part.delete();
      } on FileSystemException {
        // 下载器可能已经清理了临时文件，保留原始传输错误。
      }
      rethrow;
    }
  }

  /// 本机发送与接收上传共用写入路径，由文件接收端控制读取速度。
  Future<File> importStream({
    required String id,
    required String name,
    required Stream<List<int>> source,
    void Function(int written)? onProgress,
  }) => save(
    id: id,
    name: name,
    write: (part) async {
      var written = 0;
      final output = await part.open(mode: FileMode.write);
      try {
        await for (final chunk in source) {
          await output.writeFrom(chunk);
          written += chunk.length;
          onProgress?.call(written);
        }
      } finally {
        await output.close();
      }
    },
  );

  /// 文件 ID 只允许字母数字与连字符，防止路径穿越。
  static String sanitizeId(String id) {
    final cleaned = id.replaceAll(RegExp(r'[^A-Za-z0-9\-]'), '');
    return cleaned.isEmpty ? 'invalid' : cleaned;
  }

  /// 去除路径分隔符、控制字符，限制长度，保留扩展名。
  static String sanitizeFileName(String name) {
    var base = p.basename(name.replaceAll('\\', '/'));
    base = base.replaceAll(RegExp(r'[\x00-\x1F\x7F/:*?"<>|]'), '_').trim();
    if (base.isEmpty || base == '.' || base == '..' || base == '.part') {
      base = 'file';
    }
    if (base.length > 120) {
      final ext = p.extension(base);
      final keep = ext.length < 20 ? ext : '';
      base = base.substring(0, 120 - keep.length) + keep;
    }
    return base;
  }
}
