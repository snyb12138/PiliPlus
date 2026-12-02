import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/models/user/jm_reading_list.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_utils.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

abstract final class JmReadingListStore {
  static final revision = ValueNotifier(0);
  static const maxEntries = 5000; // JM Lite's per-file import limit.
  static const _idKey = 'entriesV1';
  static const _titleKey = 'titleEntriesV1';
  static Future<void> _pending = Future.value();

  static List<JmReadingEntry> get entries => [
    ..._read(_idKey),
    ..._read(_titleKey),
  ];

  static List<JmReadingEntry> _read(String key) {
    final raw = GStorage.jmReadingList.get(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((item) => JmReadingEntry.fromJson(item as Map<String, dynamic>))
          .toList();
    } on FormatException {
      return [];
    } on TypeError {
      return [];
    }
  }

  static Future<bool> add(Iterable<String> ids, JmCommentSource source) =>
      _serialized(() async {
        final next = JmReadingList.add(entries, ids, source);
        if (next.length > maxEntries) return false;
        await _save(JmReadingKind.id, next);
        return true;
      });

  static Future<bool> addTitle(String title, {JmCommentSource? source}) =>
      _serialized(() async {
        if (JmReadingList.normalizeTitle(title) == null) return false;
        final next = JmReadingList.addTitle(entries, title, source);
        if (next.length > maxEntries) return false;
        await _save(JmReadingKind.title, next);
        return true;
      });

  static Future<void> remove((JmReadingKind, String) key) => _serialized(
    () => _save(key.$1, entries.where((entry) => entry.key != key)),
  );

  static Future<T> _serialized<T>(Future<T> Function() run) {
    final operation = _pending.then((_) => run());
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  static Future<void> _save(
    JmReadingKind kind,
    Iterable<JmReadingEntry> entries,
  ) async {
    await GStorage.jmReadingList.put(
      kind == JmReadingKind.id ? _idKey : _titleKey,
      jsonEncode([
        for (final entry in entries)
          if (entry.kind == kind) entry.toJson(),
      ]),
    );
    revision.value++;
  }

  static Future<void> export() async {
    final snapshot = entries;
    if (snapshot.isEmpty) return;
    final now = DateTime.now();
    await StorageUtils.saveBytes2File(
      name:
          'jm-lite-reading-list-${now.toIso8601String().split('T').first}.json',
      bytes: Uint8List.fromList(
        utf8.encode(JmReadingList.encodeShare(snapshot, now)),
      ),
    );
  }
}
