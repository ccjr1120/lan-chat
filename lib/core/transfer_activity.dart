import 'package:flutter/foundation.dart';

/// Shared by all sessions, including HTTP clients without a Flutter route.
abstract final class TransferActivity {
  static final busy = ValueNotifier(false);
  static int _count = 0;

  static void _begin() {
    if (++_count == 1) busy.value = true;
  }

  static void _end() {
    if (--_count == 0) busy.value = false;
  }

  static Future<T> during<T>(Future<T> Function() operation) async {
    _begin();
    try {
      return await operation();
    } finally {
      _end();
    }
  }

  static Stream<List<int>> serving(Stream<List<int>> source) async* {
    _begin();
    try {
      yield* source;
    } finally {
      _end();
    }
  }
}
