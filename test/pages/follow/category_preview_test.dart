import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
import 'package:PiliPlus/pages/follow/category_preview/grouping.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final data = const UpCategories.empty()
      .create('科技')
      .create('软件', parentId: 1)
      .create('开源', parentId: 2)
      .create('音乐')
      .assign(101, 'UP A', {1, 3})
      .assign(102, 'UP B', {3})
      .assign(103, '不在已加载关注页中', {4});

  test('only loaded follows join local category paths; the list deduplicates by UID', () {
    final groups = groupLoadedFollows(data, [102, 101, 102, 104], (id) => id);
    expect(groups.map((group) => group.path), ['科技', '科技 › 软件 › 开源', '未分类']);
    expect(groups.map((group) => group.id), [1, 3, null]);
    expect(groups.map((group) => group.members), [
      [101],
      [102, 101],
      [104],
    ]);
  });

  test('empty follow slices and empty category stores do not synthesize matches', () {
    expect(groupLoadedFollows(data, <int>[], (id) => id), isEmpty);
    final group = groupLoadedFollows(
      const UpCategories.empty(),
      [0, 101, 101],
      (id) => id,
    ).single;
    expect(group.id, isNull);
    expect(group.members, [101]);
  });

  testWidgets('focusing third-level membership unfolds ancestors without modifying data', (tester) async {
    final snapshot = data.encodeStorage();
    Future<void> render({({int id, int request})? focus}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FollowCategoryCanvas(data: data, focus: focus)),
        ),
      );
      await tester.pumpAndSettle();
    }

    final root = find.byKey(const ValueKey('follow-category-node-1'));
    final middle = find.byKey(const ValueKey('follow-category-node-2'));
    final leaf = find.byKey(const ValueKey('follow-category-node-3'));
    await render();
    expect(leaf, findsOneWidget);
    await tester.tap(root);
    await tester.pumpAndSettle();
    expect(middle, findsNothing);
    expect(leaf, findsNothing);
    await render(focus: (id: 3, request: 1));
    expect(middle, findsOneWidget);
    expect(leaf.hitTestable(), findsOneWidget);
    expect(data.encodeStorage(), snapshot);
  });
}
