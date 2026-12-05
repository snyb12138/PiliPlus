import 'dart:convert';

import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/models/user/up_category_batch_follow.dart';

Future<void> main() async {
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

  final partial = UpCategories.decodeExport(
    migrated.encodeExport(
      localBlocked: {22},
      onlineBlocked: null,
      now: DateTime.utc(2026, 12, 5),
      categoryIds: {13, 14},
    ),
  );
  final partialRoot = partial.categories.single;
  final partialLeafNodes = partialRoot.children.single.children;
  check(
    partial.selectedMemberIds({partialLeafNodes.first.id}).single == 22 &&
        partial.selectedMemberIds({
              partialRoot.id,
              partialLeafNodes.first.id,
            }).length ==
            2 &&
        partial.selectedMemberIds({}).isEmpty,
    'batch follow scope only includes unique members of the selected subtrees',
  );
  check(
    partialRoot.members.isEmpty && partialRoot.children.single.members.isEmpty,
    'shared ancestors are preserved once and their members are not leaked',
  );
  check(
    partialLeafNodes.map((e) => e.members.single.mid).join(',') == '22,33',
    'two selected siblings coexist in the exported branch',
  );
  final withOverlap = UpCategories.decodeExport(
    migrated.encodeExport(
      localBlocked: const {},
      onlineBlocked: null,
      now: DateTime.utc(2026, 12, 5),
      categoryIds: {3, 13, 10},
    ),
  );
  check(
    withOverlap.categories.length == 2 &&
        withOverlap.memberships(mid).length == 1,
    'parent and child selected together do not duplicate branches or UIDs',
  );

  final old = const UpCategories.empty()
      .create('技术')
      .create('编程', parentId: 1)
      .create('移动端', parentId: 2)
      .create('影视')
      .assign(22, '本地名称', {3})
      .assign(44, '其他成员', {3});
  final imported = old.importBranches(partial, {
    partialLeafNodes.first.id,
  }, merge: true);
  check(
    imported.categories.length == 2 &&
        imported.pathTo(3)!.last.members.map((e) => e.mid).join(',') ==
            '22,44' &&
        imported.pathTo(3)!.last.members.first.name == '本地名称',
    'same path dedupes by UID and preserves local names and unrelated branches',
  );
  check(imported.memberships(33).isEmpty, 'unchecked sibling not imported');
  final merged = imported.importBranches(partial, {
    partialRoot.id,
  }, merge: true);
  check(
    merged.categories.first.children.single.children.length == 2 &&
        merged.memberships(33).single > 4,
    'merge adds missing children with fresh IDs',
  );
  check(
    merged.importBranches(partial, {
          partialRoot.id,
        }, merge: true).encodeStorage() ==
        merged.encodeStorage(),
    'repeated merge is idempotent',
  );
  final separate = old.importBranches(partial, {partialRoot.id}, merge: false);
  check(
    separate.categories.last.name == '技术（导入）' &&
        separate.memberships(22).contains(3) &&
        separate.memberships(22).length == 2,
    'separate import preserves original and creates a named copy',
  );
  check(
    separate
            .importBranches(partial, {partialRoot.id}, merge: false)
            .categories
            .last
            .name ==
        '技术（导入 2）',
    'multiple separate copies use distinct suffixes',
  );
  final v1 = UpCategories.decodeExport('''
    {"format":"piliplus-up-categories","version":1,"categories":[
      {"id":99,"name":" 新闻 ","members":[
        {"mid":"$mid","blocked":true},{"mid":"$mid","name":"旧名单"}
      ]}
    ]}
  ''');
  check(
    v1.categories.single.members.single == (mid: mid, name: '旧名单') &&
        v1.categories.single.children.isEmpty,
    'legacy flat imports, UID precision, and duplicate handling',
  );
  for (final invalid in [
    '{}',
    '{"format":"piliplus-up-categories","version":99,"categories":[]}',
    '{"format":"piliplus-up-categories","version":2,"categories":['
        '{"name":"A","members":[{"mid":"0"}]}]}',
    '{"format":"piliplus-up-categories","version":2,"categories":['
        '{"name":"A","members":[],"children":[{"name":"B","members":[],'
        '"children":[{"name":"C","members":[],"children":[{"name":"D","members":[]}]}]}]}]}',
  ]) {
    try {
      UpCategories.decodeExport(invalid);
      throw StateError('malformed/unsupported file accepted');
    } on FormatException {
      // Expected.
    }
  }

  final requested = <int>[];
  final progress = await runCategoryBatchFollow(
    mids: [1, 2, 1, 3, 4, 5, 6],
    interval: Duration.zero,
    canContinue: () => true,
    onProgress: (_) {},
    follow: (mid) async {
      requested.add(mid);
      if (mid == 1) return CategoryFollowOutcome.skipped;
      if (mid == 2) return CategoryFollowOutcome.followed;
      if (mid == 3) throw StateError('network failed');
      return CategoryFollowOutcome.failed;
    },
  );
  check(
    requested.join(',') == '1,2,3,4,5' &&
        progress == (followed: 1, skipped: 1, failed: 3),
    'batch deduplicates and stops after three consecutive errors',
  );
  requested.clear();
  final stopped = await runCategoryBatchFollow(
    mids: [1, 2, 3],
    interval: Duration.zero,
    canContinue: () => requested.length < 2,
    onProgress: (_) {},
    follow: (mid) async {
      requested.add(mid);
      return mid == 1 ? CategoryFollowOutcome.followed : null;
    },
  );
  check(
    requested.join(',') == '1,2' &&
        stopped == (followed: 1, skipped: 0, failed: 0),
    'interrupted preflight does not send or count follow requests',
  );
}
