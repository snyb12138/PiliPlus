import 'dart:convert';

typedef UpCategoryMember = ({int mid, String? name});

class UpCategory {
  const UpCategory._(this.id, this.name, this.members, this.children);

  final int id;
  final String name;
  final List<UpCategoryMember> members;
  final List<UpCategory> children;

  UpCategory _copyWith({
    String? name,
    List<UpCategoryMember>? members,
    List<UpCategory>? children,
  }) => UpCategory._(
    id,
    name ?? this.name,
    members ?? this.members,
    children ?? this.children,
  );
}

class UpCategories {
  const UpCategories.empty() : categories = const [], _nextId = 1;
  const UpCategories._(this.categories, this._nextId);

  static const maxDepth = 3;
  final List<UpCategory> categories;
  final int _nextId;

  Iterable<UpCategory> get nodes => _walk(categories);

  static Iterable<UpCategory> _walk(List<UpCategory> nodes) sync* {
    for (final node in nodes) {
      yield node;
      yield* _walk(node.children);
    }
  }

  List<UpCategory>? pathTo(int id) {
    List<UpCategory>? find(List<UpCategory> nodes) {
      for (final node in nodes) {
        if (node.id == id) return [node];
        if (find(node.children) case final tail?) return [node, ...tail];
      }
      return null;
    }

    return find(categories);
  }

  static String? normalizeName(String input) {
    final name = input.trim();
    if (name.isEmpty ||
        name.runes.length > 60 ||
        RegExp(r'[\x00-\x1f\x7f\u2028\u2029]').hasMatch(name)) {
      return null;
    }
    return name;
  }

  static String _requireName(
    String input,
    List<UpCategory> siblings, {
    int? except,
  }) {
    final name = normalizeName(input);
    if (name == null) throw const FormatException('分类名须为 1–60 个字符，不可换行');
    if (siblings.any(
      (e) => e.id != except && e.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw const FormatException('同一级下已存在同名分类');
    }
    return name;
  }

  UpCategories create(String name, {int? parentId}) {
    if (parentId == null) {
      return UpCategories._(
        List.unmodifiable([
          ...categories,
          UpCategory._(
            _nextId,
            _requireName(name, categories),
            const [],
            const [],
          ),
        ]),
        _nextId + 1,
      );
    }
    final path = pathTo(parentId);
    if (path == null) throw const FormatException('上级分类已删除');
    if (path.length >= maxDepth) {
      throw const FormatException('最多支持三级分类');
    }
    final node = UpCategory._(
      _nextId,
      _requireName(name, path.last.children),
      const [],
      const [],
    );
    final updated = _update(
      (e) => e.id == parentId
          ? e._copyWith(children: List.unmodifiable([...e.children, node]))
          : e,
    );
    return UpCategories._(updated.categories, _nextId + 1);
  }

  UpCategories rename(int id, String name) {
    final path = pathTo(id);
    if (path == null) throw const FormatException('分类已删除');
    final siblings = path.length == 1
        ? categories
        : path[path.length - 2].children;
    final normalized = _requireName(name, siblings, except: id);
    return _update((e) => e.id == id ? e._copyWith(name: normalized) : e);
  }

  UpCategories delete(int id) => _update((e) => e.id == id ? null : e);

  /// Insert an empty category immediately after this one at the same level.
  UpCategories insertSibling(int id, String name) => _replaceCategory(
    id,
    (node, siblings) => [
      node,
      UpCategory._(_nextId, _requireName(name, siblings), const [], const []),
    ],
    allocatesId: true,
  );

  static int _height(UpCategory node) {
    var height = 1;
    for (final child in node.children) {
      final candidate = 1 + _height(child);
      if (candidate > height) height = candidate;
    }
    return height;
  }

  bool canInsertParent(int id) {
    final path = pathTo(id);
    return path != null && path.length + _height(path.last) <= maxDepth;
  }

  /// Insert an empty parent above the whole branch, retaining node IDs.
  UpCategories insertParent(int id, String name) {
    if (!canInsertParent(id)) {
      if (pathTo(id) == null) throw const FormatException('分类已删除');
      throw const FormatException('插入上级会使分类超过三级');
    }
    return _replaceCategory(
      id,
      (node, siblings) => [
        UpCategory._(
          _nextId,
          _requireName(name, siblings, except: id),
          const [],
          List.unmodifiable([node]),
        ),
      ],
      allocatesId: true,
    );
  }

  /// Remove just this category and its direct labels, promoting its children.
  UpCategories dissolve(int id) => _replaceCategory(id, (node, siblings) {
    for (final child in node.children) {
      if (siblings.any(
        (peer) => peer.id != id &&
            peer.name.toLowerCase() == child.name.toLowerCase(),
      )) {
        throw FormatException('提升后会出现同名分类「${child.name}」，请先重命名');
      }
    }
    return node.children;
  });

  UpCategories _replaceCategory(
    int id,
    List<UpCategory> Function(UpCategory, List<UpCategory>) replacement, {
    bool allocatesId = false,
  }) {
    final path = pathTo(id);
    if (path == null) throw const FormatException('分类已删除');
    final parent = path.length == 1 ? null : path[path.length - 2];
    final siblings = parent?.children ?? categories;
    final newSiblings = List<UpCategory>.unmodifiable([
      for (final node in siblings)
        if (node.id == id) ...replacement(node, siblings) else node,
    ]);
    final roots = parent == null
        ? newSiblings
        : _update(
            (node) => node.id == parent.id
                ? node._copyWith(children: newSiblings)
                : node,
          ).categories;
    return UpCategories._(roots, _nextId + (allocatesId ? 1 : 0));
  }

  Set<int> memberships(int mid) => {
    for (final category in nodes)
      if (category.members.any((member) => member.mid == mid)) category.id,
  };

  UpCategories assign(int mid, String? name, Set<int> categoryIds) {
    if (mid <= 0) throw ArgumentError.value(mid, 'mid');
    return _update((e) => _setMember(e, mid, name, categoryIds.contains(e.id)));
  }

  UpCategories toggleMembership(int categoryId, int mid, String? name) {
    if (mid <= 0) throw ArgumentError.value(mid, 'mid');
    if (pathTo(categoryId) == null) throw const FormatException('分类已删除');
    return _update(
      (e) => e.id == categoryId
          ? _setMember(
              e,
              mid,
              name,
              !e.members.any((member) => member.mid == mid),
            )
          : e,
    );
  }

  static UpCategory _setMember(
    UpCategory category,
    int mid,
    String? name,
    bool included,
  ) {
    final existing = category.members.where((e) => e.mid == mid).firstOrNull;
    if (!included) {
      return existing == null ? category : _removeMember(category, mid);
    }
    final label = name?.trim();
    final member = (
      mid: mid,
      name: label == null || label.isEmpty ? existing?.name : label,
    );
    if (existing == member) return category;
    return category._copyWith(
      members: List.unmodifiable([
        for (final e in category.members) e.mid == mid ? member : e,
        if (existing == null) member,
      ]),
    );
  }

  UpCategories removeMember(int categoryId, int mid) =>
      _update((e) => e.id == categoryId ? _removeMember(e, mid) : e);

  UpCategories _update(UpCategory? Function(UpCategory) transform) {
    List<UpCategory> visit(List<UpCategory> nodes) => List.unmodifiable([
      for (final e in nodes)
        if (transform(e) case final node?)
          node._copyWith(children: visit(node.children)),
    ]);
    return UpCategories._(visit(categories), _nextId);
  }

  static UpCategory _removeMember(UpCategory category, int mid) =>
      category._copyWith(
        members: List.unmodifiable(category.members.where((e) => e.mid != mid)),
      );

  String encodeStorage() {
    Map<String, Object> encode(UpCategory node) => {
      'id': node.id,
      'name': node.name,
      'members': [for (final member in node.members) _memberJson(member)],
      if (node.children.isNotEmpty)
        'children': node.children.map(encode).toList(),
    };
    return jsonEncode({
      'nextId': _nextId,
      'categories': categories.map(encode).toList(),
    });
  }

  factory UpCategories.decodeStorage(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    List<UpCategory> decode(List nodes, int depth) {
      if (nodes.isNotEmpty && depth > maxDepth) {
        throw const FormatException('分类数据超过三级');
      }
      return List.unmodifiable([
        for (final e in nodes)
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
            // The original flat list has no children and becomes level one.
            decode(e['children'] as List? ?? const [], depth + 1),
          ),
      ]);
    }

    return UpCategories._(
      decode(json['categories'] as List, 1),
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
    Map<String, Object> encode(UpCategory node) => {
      'id': node.id,
      'name': node.name,
      'members': [
        for (final member in node.members)
          {
            ..._memberJson(member),
            'blocked':
                localBlocked.contains(member.mid) ||
                (onlineBlocked?.contains(member.mid) ?? false),
          },
      ],
      'children': node.children.map(encode).toList(),
    };
    final path = categoryId == null ? null : pathTo(categoryId);
    Map<String, Object> encodeBranch(List<UpCategory> path, int index) {
      final node = path[index];
      if (index == path.length - 1) return encode(node);
      // Keep the path, but never export members outside the selected subtree.
      return {
        'id': node.id,
        'name': node.name,
        'members': const [],
        'children': [encodeBranch(path, index + 1)],
      };
    }

    return const JsonEncoder.withIndent('  ').convert({
      'format': 'piliplus-up-categories',
      'version': 2,
      'exportedAt': now.toUtc().toIso8601String(),
      'blockScope': onlineBlocked == null ? 'local' : 'local-and-online',
      'categories': categoryId == null
          ? categories.map(encode).toList()
          : [if (path != null) encodeBranch(path, 0)],
    });
  }

  static Map<String, Object> _memberJson(UpCategoryMember member) => {
    'mid': member.mid.toString(),
    'name': ?member.name,
  };
}
