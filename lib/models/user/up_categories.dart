import 'dart:convert';

typedef UpCategoryMember = ({int mid, String? name});

class UpCategory {
  const UpCategory._(this.id, this.name, this.members);

  final int id;
  final String name;
  final List<UpCategoryMember> members;
}

class UpCategories {
  const UpCategories.empty() : categories = const [], _nextId = 1;
  const UpCategories._(this.categories, this._nextId);

  final List<UpCategory> categories;
  final int _nextId;

  static String? normalizeName(String input) {
    final name = input.trim();
    if (name.isEmpty ||
        name.runes.length > 60 ||
        RegExp(r'[\x00-\x1f\x7f\u2028\u2029]').hasMatch(name)) {
      return null;
    }
    return name;
  }

  String _requireName(String input, {int? except}) {
    final name = normalizeName(input);
    if (name == null) throw const FormatException('分类名须为 1–60 个字符，不可换行');
    if (categories.any(
      (e) => e.id != except && e.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw const FormatException('已存在同名分类');
    }
    return name;
  }

  UpCategories create(String name) => UpCategories._(
    List.unmodifiable([
      ...categories,
      UpCategory._(_nextId, _requireName(name), const []),
    ]),
    _nextId + 1,
  );

  UpCategories rename(int id, String name) {
    final normalized = _requireName(name, except: id);
    return _update(
      (e) => e.id == id ? UpCategory._(e.id, normalized, e.members) : e,
    );
  }

  UpCategories delete(int id) => UpCategories._(
    List.unmodifiable(categories.where((e) => e.id != id)),
    _nextId,
  );

  Set<int> memberships(int mid) => {
    for (final category in categories)
      if (category.members.any((member) => member.mid == mid)) category.id,
  };

  UpCategories assign(int mid, String? name, Set<int> categoryIds) {
    if (mid <= 0) throw ArgumentError.value(mid, 'mid');
    return _update((category) {
      final existing = category.members.where((e) => e.mid == mid).firstOrNull;
      if (!categoryIds.contains(category.id)) {
        return existing == null ? category : _removeMember(category, mid);
      }
      final label = name?.trim();
      final member = (
        mid: mid,
        name: label == null || label.isEmpty ? existing?.name : label,
      );
      if (existing == member) return category;
      return UpCategory._(
        category.id,
        category.name,
        List.unmodifiable([
          for (final e in category.members) e.mid == mid ? member : e,
          if (existing == null) member,
        ]),
      );
    });
  }

  UpCategories removeMember(int categoryId, int mid) =>
      _update((e) => e.id == categoryId ? _removeMember(e, mid) : e);

  UpCategories _update(UpCategory Function(UpCategory) transform) =>
      UpCategories._(List.unmodifiable(categories.map(transform)), _nextId);

  static UpCategory _removeMember(UpCategory category, int mid) => UpCategory._(
    category.id,
    category.name,
    List.unmodifiable(category.members.where((e) => e.mid != mid)),
  );

  String encodeStorage() => jsonEncode({
    'nextId': _nextId,
    'categories': [
      for (final e in categories)
        {
          'id': e.id,
          'name': e.name,
          'members': [for (final member in e.members) _memberJson(member)],
        },
    ],
  });

  factory UpCategories.decodeStorage(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    return UpCategories._(
      List.unmodifiable([
        for (final e in json['categories'] as List)
          UpCategory._(
            e['id'] as int,
            e['name'] as String,
            List.unmodifiable([
              for (final member in e['members'] as List)
                (
                  mid: int.parse(member['mid'] as String),
                  name: member['name'] as String?,
                ),
            ]),
          ),
      ]),
      json['nextId'] as int,
    );
  }

  /// The public file contains only selected categories and their UP profiles.
  String encodeExport({
    required Set<int> localBlocked,
    required Set<int>? onlineBlocked,
    required DateTime now,
    int? categoryId,
  }) {
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'piliplus-up-categories',
      'version': 1,
      'exportedAt': now.toUtc().toIso8601String(),
      'blockScope': onlineBlocked == null ? 'local' : 'local-and-online',
      'categories': [
        for (final e in categories)
          if (categoryId == null || e.id == categoryId)
            {
              'id': e.id,
              'name': e.name,
              'members': [
                for (final member in e.members)
                  {
                    ..._memberJson(member),
                    'blocked':
                        localBlocked.contains(member.mid) ||
                        (onlineBlocked?.contains(member.mid) ?? false),
                  },
              ],
            },
      ],
    });
  }

  static Map<String, Object> _memberJson(UpCategoryMember member) => {
    'mid': member.mid.toString(),
    'name': ?member.name,
  };
}
