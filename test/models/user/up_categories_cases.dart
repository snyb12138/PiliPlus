import 'dart:convert';

import 'package:PiliPlus/models/user/up_categories.dart';

void main() {
  void check(bool condition, String label) {
    if (!condition) throw StateError(label);
  }

  const mid = 9007199254740993;
  final empty = const UpCategories.empty().create(' 学习 ').create('新闻');
  final learning = empty.categories.first.id;
  final news = empty.categories.last.id;
  final assigned = empty
      .assign(mid, '甲', {learning, news})
      .assign(22, '乙', {learning})
      .assign(33, null, {learning});

  check(empty.memberships(mid).isEmpty, 'assignment keeps old state intact');
  check(
    assigned.memberships(mid).containsAll({learning, news}),
    'multi-select',
  );
  final refreshed = assigned.assign(mid, '', {news});
  check(
    !refreshed.memberships(mid).contains(learning),
    'untick removes membership',
  );
  check(
    refreshed.categories.last.members.single.name == '甲',
    'retains known name',
  );
  check(
    assigned.removeMember(learning, mid).memberships(mid).single == news,
    'remove affects only one category',
  );
  final restored = UpCategories.decodeStorage(assigned.encodeStorage());
  check(restored.categories.first.name == '学习', 'round trip and trim');
  check(restored.categories.first.members.first.mid == mid, 'UID precision');
  check(
    restored.rename(learning, '技术').categories.first.id == learning,
    'renaming preserves ID',
  );
  check(
    restored.delete(news).create('科技').categories.last.id > news,
    'deleted ID is never reused',
  );
  try {
    restored.create('学习');
    throw StateError('duplicate category accepted');
  } on FormatException {
    // Expected.
  }

  final snapshot = jsonDecode(
    restored.encodeExport(
      localBlocked: {mid, 99},
      onlineBlocked: {22},
      now: DateTime.utc(2026, 12, 2),
      categoryId: learning,
    ),
  ) as Map<String, dynamic>;
  check(snapshot['format'] == 'piliplus-up-categories', 'public format');
  check(snapshot['version'] == 2, 'tree export version');
  check(snapshot['blockScope'] == 'local-and-online', 'online scope');
  final category = (snapshot['categories'] as List).single;
  final members = category['members'] as List;
  check(members.length == 3, 'only the chosen category and its members');
  check(
    members[0]['mid'] == '$mid' && members[0]['blocked'] == true,
    'local block',
  );
  check(members[1]['blocked'] == true, 'online block');
  check(members[2]['blocked'] == false, 'unblocked member preserved');
  final offline = jsonDecode(
    restored.encodeExport(
      localBlocked: {},
      onlineBlocked: null,
      now: DateTime.utc(2026, 12, 2),
    ),
  ) as Map<String, dynamic>;
  check(
    offline['blockScope'] == 'local',
    'guest does not assert online status',
  );
  check((offline['categories'] as List).length == 2, 'export all categories');

  final legacy = UpCategories.decodeStorage('''
    {"nextId":11,"categories":[
      {"id":3,"name":"技术","members":[{"mid":"$mid","name":"甲"}]},
      {"id":10,"name":"新闻","members":[]}
    ]}
  ''');
  check(
    legacy.memberships(mid).single == 3 &&
        legacy.categories.first.children.isEmpty,
    'old categories remain roots without changing IDs or members',
  );
  final tree = legacy
      .create('编程', parentId: 3)
      .create('编程', parentId: 10)
      .create('移动端', parentId: 11)
      .create('桌面端', parentId: 11)
      .toggleMembership(13, 22, '乙')
      .toggleMembership(14, 33, '丙');
  check(
    tree.pathTo(13)!.map((e) => e.name).join('/') == '技术/编程/移动端',
    'three levels',
  );
  check(
    tree.memberships(mid).single == 3,
    'adding children does not move existing members',
  );
  check(tree.memberships(22).single == 13, 'tap adds direct membership');
  check(
    tree.toggleMembership(13, 22, '乙').memberships(22).isEmpty,
    'second tap removes direct membership',
  );
  check(
    tree.toggleMembership(11, 22, '乙').memberships(22).containsAll({11, 13}),
    'ancestor and descendant memberships stay independent',
  );
  try {
    tree.create('第四级', parentId: 13);
    throw StateError('accepted a fourth level');
  } on FormatException {
    // Expected.
  }
  try {
    tree.rename(14, '移动端');
    throw StateError('accepted duplicate sibling name');
  } on FormatException {
    // Expected.
  }
  final migrated = UpCategories.decodeStorage(tree.encodeStorage());
  check(
    migrated.pathTo(13)!.length == 3 && migrated.memberships(22).single == 13,
    'tree storage round trip',
  );
  final cut = migrated.delete(11);
  check(
    cut.pathTo(13) == null && cut.pathTo(14) == null,
    'deletion removes descendants',
  );
  check(
    cut.pathTo(12) != null && cut.memberships(mid).single == 3,
    'deletion preserves unrelated branches and memberships',
  );

  final subtree = jsonDecode(
    migrated.encodeExport(
      localBlocked: {22},
      onlineBlocked: null,
      now: DateTime.utc(2026, 12, 3),
      categoryId: 13,
    ),
  ) as Map<String, dynamic>;
  final parent = (subtree['categories'] as List).single;
  final branch = (parent['children'] as List).single;
  final leaf = (branch['children'] as List).single;
  check(
    parent['id'] == 3 && branch['id'] == 11 && leaf['id'] == 13,
    'single-branch export retains complete ancestry',
  );
  check(
    (parent['members'] as List).isEmpty && (branch['members'] as List).isEmpty,
    'single-branch export excludes ancestor members',
  );
  check(
    (leaf['members'] as List).single['blocked'] == true,
    'subtree export preserves member status',
  );
}
