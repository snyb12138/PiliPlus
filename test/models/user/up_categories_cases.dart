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
  check(snapshot['version'] == 1, 'version');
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
}
