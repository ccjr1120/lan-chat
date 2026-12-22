import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/models/chat_message.dart';

/// 传输文件的本地存储。
///
/// - 内部目录 `<Documents>/files/<fileId>/<fileName>`：主机自己发出的文件，
///   以及移动端收到的文件（iOS 开启了 `UIFileSharingEnabled`，可在“文件”App 中看到）。
/// - 接收目录 [receiveDir]（桌面端下载位置）：收到的文件直接以原文件名保存，
///   重名时追加 ` (1)`；`file_index.json` 记录文件 ID 到实际路径的映射。
///
/// 查找时先查索引，再回退到内部目录，旧版本保存的文件仍可读取。
class FileStore {
  FileStore._(this.rootDir, this._indexFile, this._index);

  final Directory rootDir;
  final File _indexFile;
  final Map<String, String> _index;

  /// 收到的文件写入此目录；为 null 时写入内部目录。
  Directory? receiveDir;

  /// 正在改名的目标路径，避免并发保存时选中同一个名称。
  final Set<String> _claimed = {};
  Future<void> _indexWrite = Future.value();

  static Future<FileStore> open(Directory root, File indexFile) async {
    final index = <String, String>{};
    try {
      final decoded = jsonDecode(await indexFile.readAsString());
      if (decoded is Map<String, dynamic>) {
        decoded.forEach((key, value) {
          if (value is String) index[key] = value;
        });
      }
    } on FileSystemException {
      // 首次启动没有索引。
    } on FormatException {
      // 索引损坏时回退到内部目录查找。
    }
    return FileStore._(root, indexFile, index);
  }

  Directory dirFor(String fileId) =>
      Directory(p.join(rootDir.path, sanitizeId(fileId)));

  File fileFor(FileMeta meta) {
    final saved = _index[sanitizeId(meta.id)];
    if (saved != null) return File(saved);
    return File(p.join(dirFor(meta.id).path, sanitizeFileName(meta.name)));
  }

  Future<bool> exists(FileMeta meta) => fileFor(meta).exists();

  /// 每次传输独占临时文件，成功后才替换目标。失败时保留已有文件。
  ///
  /// [received] 为 true 且设置了 [receiveDir] 时保存到下载位置；
  /// 该目录不可写时回退到内部目录，不让设置影响传输。
  Future<File> save({
    required String id,
    required String name,
    required Future<void> Function(File part) write,
    int? expectedSize,
    bool received = false,
  }) async {
    final safeName = sanitizeFileName(name);
    final external = received ? await _writableReceiveDir() : null;
    final dir = external ?? dirFor(id);
    await dir.create(recursive: true);
    final part = File(p.join(dir.path, '.${const Uuid().v4()}.part'));
    try {
      await write(part);
      if (expectedSize != null && await part.length() != expectedSize) {
        throw StateError('文件大小不符');
      }
      if (external == null) {
        final saved = await part.rename(p.join(dir.path, safeName));
        if (_index.remove(sanitizeId(id)) != null) _persistIndex();
        return saved;
      }
      final target = await _claim(external, safeName);
      try {
        final saved = await part.rename(target);
        _index[sanitizeId(id)] = saved.path;
        _persistIndex();
        return saved;
      } finally {
        _claimed.remove(target);
      }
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
    bool received = false,
  }) => save(
    id: id,
    name: name,
    received: received,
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

  /// 删除本次保存的文件（发布失败时清理）。
  Future<void> delete(String id) async {
    final saved = _index.remove(sanitizeId(id));
    if (saved != null) {
      _persistIndex();
      try {
        await File(saved).delete();
      } on FileSystemException {
        // 文件可能已被用户移走。
      }
    }
    final dir = dirFor(id);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// 清空记录时调用：删除内部副本，下载位置里的文件属于用户，只解除关联。
  Future<void> forget(String id) async {
    if (_index.remove(sanitizeId(id)) != null) _persistIndex();
    final dir = dirFor(id);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<Directory?> _writableReceiveDir() async {
    final dir = receiveDir;
    if (dir == null) return null;
    try {
      await dir.create(recursive: true);
      return dir;
    } on FileSystemException catch (e) {
      debugPrint('下载位置不可用，改存内部目录：$e');
      return null;
    }
  }

  /// 选取不重名的目标路径：`name.ext`、`name (1).ext`……
  Future<String> _claim(Directory dir, String name) async {
    final ext = p.extension(name);
    final base = ext.isEmpty
        ? name
        : name.substring(0, name.length - ext.length);
    for (var i = 0; ; i++) {
      final candidate = p.join(dir.path, i == 0 ? name : '$base ($i)$ext');
      if (_claimed.contains(candidate)) continue;
      if (await FileSystemEntity.type(candidate, followLinks: false) !=
          FileSystemEntityType.notFound) {
        continue;
      }
      // 检查与登记之间没有 await，其他保存不会选中同一路径。
      if (_claimed.add(candidate)) return candidate;
    }
  }

  /// 串行原子写入索引；失败只记录日志，下次保存时重试。
  void _persistIndex() {
    final file = _indexFile;
    final snapshot = jsonEncode(_index);
    _indexWrite = _indexWrite.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.tmp');
        await temp.writeAsString(snapshot, flush: true);
        await temp.rename(file.path);
      } on FileSystemException catch (e) {
        debugPrint('文件索引保存失败：$e');
      }
    });
  }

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
