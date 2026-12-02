import 'dart:convert';

enum JmReadingKind { id, title }

abstract final class JmReadingList {
  static final _digits = RegExp(r'[0-9]+');
  static final _kana = RegExp(r'[\u3041-\u309f\u30a1-\u30ff\uff66-\uff9f]');
  static final _quoted = RegExp(r'「([^」]+)」|『([^』]+)』|《([^》]+)》|【([^】]+)】');
  static final _control = RegExp(r'[\x00-\x1f\x7f\u2028\u2029]');

  static String _normalizeDigits(String text) => String.fromCharCodes(
    text.runes.map(
      (rune) => rune >= 0xff10 && rune <= 0xff19 ? rune - 0xfee0 : rune,
    ),
  );

  /// Search treats every digit in one comment as a single ordered candidate.
  static String? assembleSearchCandidate(String comment) {
    final digits = _digits
        .allMatches(_normalizeDigits(comment))
        .map((match) => match.group(0)!)
        .join();
    return digits.length > 4 ? digits : null;
  }

  static List<String> extractSelectionIds(String selection) {
    final ids = extractIds(selection);
    if (ids.isNotEmpty) return ids;
    final assembled = assembleSearchCandidate(selection);
    return assembled != null && assembled.length <= 8 ? [assembled] : [];
  }

  /// Split before filtering by length so two IDs never become one.
  static List<String> extractIds(String selection) {
    final normalized = _normalizeDigits(selection);
    return {
      for (final match in _digits.allMatches(normalized))
        if (match.end - match.start >= 5 && match.end - match.start <= 8)
          match.group(0)!,
    }.toList();
  }

  static String? normalizeTitle(String text) {
    final title = text.trim();
    return title.isNotEmpty &&
            title.runes.length <= 256 &&
            !_control.hasMatch(title)
        ? title
        : null;
  }

  /// Kana gives a tentative signal; titles still require manual confirmation.
  static Iterable<String> japaneseSearchCandidates(String comment) sync* {
    final seen = <String>{};
    for (final line in const LineSplitter().convert(comment)) {
      final quoted = [
        for (final match in _quoted.allMatches(line))
          for (var i = 1; i <= 4; i++)
            if (match.group(i) case final value? when _kana.hasMatch(value))
              value,
      ];
      for (final candidate in quoted.isEmpty ? [line] : quoted) {
        if (!_kana.hasMatch(candidate) || candidate.contains('://')) continue;
        if (normalizeTitle(candidate) case final title?) {
          if (seen.add(title.toLowerCase())) yield title;
        }
      }
    }
  }

  static String encodeShare(Iterable<JmReadingEntry> entries, DateTime now) {
    final ids = <String>[];
    final titles = <String>[];
    for (final entry in entries) {
      (entry.kind == JmReadingKind.id ? ids : titles).add(entry.query);
    }
    return const JsonEncoder.withIndent('  ').convert({
      'type': 'jm-lite-favorites',
      'version': 1,
      'exportedAt': now.toUtc().toIso8601String(),
      'comicIds': ids,
      if (titles.isNotEmpty) 'comicTitles': titles,
    });
  }

  static List<JmReadingEntry> add(
    List<JmReadingEntry> entries,
    Iterable<String> ids,
    JmCommentSource source,
  ) => _merge(entries, ids.map((id) => JmReadingEntry(id, [source])));

  static List<JmReadingEntry> addTitle(
    List<JmReadingEntry> entries,
    String title, [
    JmCommentSource? source,
  ]) => _merge(entries, [
    if (normalizeTitle(title) case final value?)
      JmReadingEntry.title(value, [?source]),
  ]);

  static List<JmReadingEntry> _merge(
    List<JmReadingEntry> entries,
    Iterable<JmReadingEntry> incoming,
  ) {
    final byKey = {for (final entry in entries) entry.key: entry};
    for (final entry in incoming) {
      final current = byKey[entry.key];
      if (current == null) {
        byKey[entry.key] = entry;
      } else {
        byKey[entry.key] = current.withSources([
          ...current.sources,
          for (final source in entry.sources)
            if (!current.sources.any((item) => item.key == source.key)) source,
        ]);
      }
    }
    return byKey.values.toList();
  }
}

class JmReadingEntry {
  const JmReadingEntry(this.query, this.sources) : kind = JmReadingKind.id;
  const JmReadingEntry.title(this.query, this.sources)
    : kind = JmReadingKind.title;
  final String query;
  final JmReadingKind kind;
  final List<JmCommentSource> sources;

  (JmReadingKind, String) get key => (kind, query.toLowerCase());

  JmReadingEntry withSources(List<JmCommentSource> sources) =>
      kind == JmReadingKind.id
      ? JmReadingEntry(query, sources)
      : JmReadingEntry.title(query, sources);

  factory JmReadingEntry.fromJson(Map<String, dynamic> json) {
    final sources = (json['sources'] as List)
        .map((item) => JmCommentSource.fromJson(item as Map<String, dynamic>))
        .toList();
    if (json['title'] case final String title) {
      return JmReadingEntry.title(title, sources);
    }
    return JmReadingEntry(json['id'] as String, sources);
  }

  Map<String, dynamic> toJson() => {
    if (kind == JmReadingKind.id) 'id': query else 'title': query,
    'sources': [for (final source in sources) source.toJson()],
  };
}

class JmCommentSource {
  const JmCommentSource({
    required this.aid,
    required this.rootId,
    required this.replyId,
    required this.excerpt,
    this.videoTitle,
  });
  final String aid;
  final String rootId;
  final String replyId;
  final String excerpt;
  final String? videoTitle;

  (String, String) get key => (aid, replyId);

  Uri get link => Uri.https('www.bilibili.com', '/video/av$aid', {
    'comment_on': '1',
    'comment_root_id': rootId,
    if (replyId != rootId) 'comment_secondary_id': replyId,
  });

  factory JmCommentSource.fromJson(Map<String, dynamic> json) =>
      JmCommentSource(
        aid: json['aid'] as String,
        rootId: json['rootId'] as String,
        replyId: json['replyId'] as String,
        excerpt: json['excerpt'] as String,
        videoTitle: json['videoTitle'] as String?,
      );

  Map<String, dynamic> toJson() => {
    'aid': aid,
    'rootId': rootId,
    'replyId': replyId,
    'excerpt': excerpt,
    if (videoTitle != null) 'videoTitle': videoTitle,
  };
}
