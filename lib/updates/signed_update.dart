import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Only the release signer can choose a version and digest. The download host
/// and file naming convention are fixed by the client.
class SignedUpdate {
  SignedUpdate._(this.version, this._size, this._digest);

  static const _releases = 'https://github.com/ccjr1120/lan-chat/releases';
  static const _publicKey = 'gqYi2k5plTXMu7Dyrhi8sK98bc3ebpr633D8bEN6a5o=';
  static final _http = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 45),
    ),
  );

  final String version;
  final int _size;
  final String _digest;
  static String get _suffix =>
      Platform.isWindows ? 'windows-x64-setup.exe' : 'android.apk';

  static Future<SignedUpdate?> latest() async {
    final response = await _http.get<String>(
      '$_releases/latest/download/updates.json',
      options: Options(responseType: ResponseType.plain),
    );
    final envelope = jsonDecode(response.data!) as Map<String, dynamic>;
    final payload = base64Decode(envelope['payload'] as String);
    final signature = Signature(
      base64Decode(envelope['signature'] as String),
      publicKey: SimplePublicKey(
        base64Decode(_publicKey),
        type: KeyPairType.ed25519,
      ),
    );
    if (!await Ed25519().verify(payload, signature: signature)) {
      throw const FormatException('Invalid update signature');
    }
    final data = jsonDecode(utf8.decode(payload)) as Map<String, dynamic>;
    final version = data['version'] as String;
    final info = await PackageInfo.fromPlatform();
    if (data['app'] != 'com.lanchat.lanChat' ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) {
      throw const FormatException('Invalid update metadata');
    }
    if ((data['build'] as int) <= int.parse(info.buildNumber)) return null;
    final file = data[_suffix] as Map<String, dynamic>;
    return SignedUpdate._(
      version,
      file['size'] as int,
      file['sha256'] as String,
    );
  }

  Future<bool> matches(File file) async =>
      await file.exists() &&
      await file.length() == _size &&
      (await sha256.bind(file.openRead()).first).toString() == _digest;

  Future<File> download() async {
    final cache = await getApplicationCacheDirectory();
    final dir = await Directory(
      p.join(cache.path, 'updates'),
    ).create(recursive: true);
    final target = File(
      p.join(dir.path, Platform.isWindows ? 'LANChatSetup.exe' : 'LANChat.apk'),
    );
    if (await matches(target)) return target;
    final partial = File('${target.path}.part');
    try {
      await _http.download(
        '$_releases/download/v$version/lan-chat-v$version-$_suffix',
        partial.path,
      );
      if (!await matches(partial)) {
        throw const FormatException('Invalid update file');
      }
      return await partial.rename(target.path);
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }
}
