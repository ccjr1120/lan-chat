import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/models/chat_message.dart';
import 'history_store.dart';

class RecentSession {
  const RecentSession(this.id, this.date, {this.label, this.address});

  final String id;
  final DateTime date;
  final String? label;
  final Uri? address;
}

/// Host histories are independent files. Remote entries only remember an endpoint.
class SessionStore {
  SessionStore._(this._root);

  final Directory _root;
  final Map<String, RecentSession> _remote = {};
  String? _active;
  Future<void> _writes = Future.value();

  Directory get _archive => Directory(p.join(_root.path, 'history_archive'));
  File get _index => File(p.join(_root.path, 'sessions.json'));

  static Future<SessionStore> open(Directory root) async {
    final store = SessionStore._(root);
    await store._archive.create(recursive: true);
    if (await store._index.exists()) {
      try {
        final data = jsonDecode(await store._index.readAsString());
        if (data is Map<String, dynamic> && data['remote'] is List<dynamic>) {
          if (data['active'] is String) store._active = data['active'] as String;
          for (final row in data['remote'] as List<dynamic>) {
            if (row is! Map<String, dynamic> || row['url'] is! String || row['name'] is! String ||
                row['date'] is! int) {
              continue;
            }
            final uri = Uri.tryParse(row['url'] as String);
            if (uri == null || uri.scheme != 'http' || uri.host.isEmpty) continue;
            final entry = RecentSession(uri.toString(),
              DateTime.fromMillisecondsSinceEpoch(row['date'] as int),
              label: row['name'] as String, address: uri);
            store._remote[entry.id] = entry;
          }
        }
      } on FormatException {
        // The independent history files remain available.
      }
    }
    return store;
  }

  HistoryStore history(String id) {
    if (id == 'history') return HistoryStore(File(p.join(_root.path, 'history.jsonl')));
    if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(id)) throw ArgumentError.value(id);
    return HistoryStore(File(p.join(_archive.path, '$id.jsonl')));
  }

  String newId() => const Uuid().v4();

  Future<RecentSession?> active() async {
    final id = _active;
    if (id == null) return null;
    if (_remote.containsKey(id)) return _remote[id];
    if (id != 'history' && !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id)) return null;
    final file = history(id).file;
    return await file.exists() ? RecentSession(id, await file.lastModified()) : null;
  }

  Future<List<RecentSession>> recent() async {
    final items = _remote.values.toList();
    Future<void> add(File file) async {
      try {
        final date = await file.lastModified();
        String? label;
        if (await file.length() > 0) {
          final line = await file.openRead().transform(utf8.decoder)
              .transform(const LineSplitter()).first;
          try {
            final message = ChatMessage.fromJson(jsonDecode(line) as Map<String, dynamic>);
            label = message.file?.name ?? message.text?.trim();
          } on FormatException {
            // Still offer this session when the first line is incomplete.
          } on TypeError {
            // The timestamp identifies sessions without a usable preview.
          }
        }
        items.add(RecentSession(p.basenameWithoutExtension(file.path), date, label: label));
      } on FileSystemException {
        // A history may disappear during enumeration.
      }
    }
    final current = history('history').file;
    if (await current.exists()) await add(current);
    await for (final file in _archive.list(followLinks: false)) {
      if (file is File && RegExp(r'^[a-f0-9-]{36}\.jsonl$').hasMatch(p.basename(file.path))) {
        await add(file);
      }
    }
    return items..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<void> joined(Uri address, String name) {
    final id = address.toString();
    _remote[id] = RecentSession(id, DateTime.now(), label: name, address: address);
    return select(id);
  }

  Future<void> select(String? id) {
    _active = id;
    final data = jsonEncode({
      'active': id,
      'remote': [
        for (final item in _remote.values)
          {'url': item.id, 'name': item.label, 'date': item.date.millisecondsSinceEpoch},
      ],
    });
    return _writes = _writes.then((_) async {
      final temp = File('${_index.path}.tmp');
      await temp.writeAsString(data, flush: true);
      await temp.rename(_index.path);
    }).catchError((Object error) {
      stderr.writeln('Cannot save recent sessions: $error');
    });
  }
}
