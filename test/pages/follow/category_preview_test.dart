import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
import 'package:PiliPlus/pages/follow/category_preview/grouping.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphview/GraphView.dart';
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

  test('insertion keeps category IDs, member labels, size limit and on-disk data', () {
    final updated = data
        .insertSibling(1, '读书')
        .insertParent(4, '创作');
    expect(updated.categories.map((node) => node.name), ['科技', '读书', '创作']);
    expect(updated.pathTo(4)!.map((node) => node.name), ['创作', '音乐']);
    expect(updated.memberships(101), {1, 3});
    expect(updated.memberships(103), {4});
    expect(updated.canInsertParent(1), isFalse);
    expect(() => updated.insertParent(2, '中间层'), throwsFormatException);
    expect(() => updated.create('第四级', parentId: 3), throwsFormatException);
    expect(() => updated.insertSibling(1, '读书'), throwsFormatException);
    final encoded = updated.encodeStorage();
    expect(UpCategories.decodeStorage(encoded).encodeStorage(), encoded);
  });

  test('dissolve promotes child branches; delete removes only subtree labels', () {
    final dissolved = data.dissolve(1);
    expect(dissolved.categories.map((node) => node.id), [2, 4]);
    expect(dissolved.pathTo(3)!.map((node) => node.id), [2, 3]);
    expect(dissolved.memberships(101), {3});
    expect(dissolved.memberships(102), {3});
    expect(data.delete(2).memberships(101), {1});
    expect(data.delete(2).memberships(103), {4});
    expect(data.memberships(101), {1, 3});
    expect(() => data.create('软件').dissolve(1), throwsFormatException);
  });

  testWidgets('dark graph paints real edges but never paints virtual root links', (tester) async {
    final scheme = ColorScheme.fromSeed(
      seedColor: Colors.indigo,
      brightness: Brightness.dark,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: scheme),
        home: Scaffold(body: FollowCategoryCanvas(data: data, focus: null)),
      ),
    );
    await tester.pumpAndSettle();
    final graph = tester.widget<GraphView>(find.byType(GraphView));
    final renderer = graph.algorithm.renderer!;
    final rootLinks = graph.graph.edges.where((edge) => edge.source.key!.value == 0);
    expect(rootLinks.map((edge) => edge.destination.key!.value), [1, 4]);
    for (final edge in rootLinks) {
      expect((Canvas canvas) => renderer.renderEdge(canvas, edge, graph.paint!), paintsNothing);
    }
    final realLink = graph.graph.edges.firstWhere((edge) => edge.source.key!.value == 1);
    expect((Canvas canvas) => renderer.renderEdge(canvas, realLink, graph.paint!), paints..path());
    final line = graph.paint!.color.computeLuminance();
    final background = scheme.surfaceContainerLow.computeLuminance();
    expect((line + 0.05) / (background + 0.05), greaterThanOrEqualTo(3));
  });

  testWidgets('an empty new root is shown with focus and after viewing the full tree', (tester) async {
    Future<void> render(UpCategories categories, {({int id, int request})? focus}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FollowCategoryCanvas(data: categories, focus: focus),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await render(data);
    expect(find.text('音乐').hitTestable(), findsOneWidget);
    final saved = UpCategories.decodeStorage(data.create('新分类').encodeStorage());
    final id = saved.categories.last.id;
    await render(saved, focus: (id: id, request: 1));
    expect(find.text('新分类').hitTestable(), findsOneWidget);
    await tester.tap(find.text('查看全图'));
    await tester.pumpAndSettle();
    expect(find.text('音乐').hitTestable(), findsOneWidget);
    expect(find.text('新分类').hitTestable(), findsOneWidget);
  });

  testWidgets('all standalone roots remain visible without any child categories', (tester) async {
    final categories = const UpCategories.empty().create('一级 A').create('一级 B');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FollowCategoryCanvas(data: categories, focus: null)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('一级 A').hitTestable(), findsOneWidget);
    expect(find.text('一级 B').hitTestable(), findsOneWidget);
  });

  testWidgets('blank taps add roots but node taps, long presses and drags stay separate', (tester) async {
    var rootRequests = 0;
    int? editId;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FollowCategoryCanvas(
            data: data,
            focus: null,
            onCreateRoot: () => rootRequests++,
            onEditNode: (id) => editId = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final root = find.byKey(const ValueKey('follow-category-node-1'));
    await tester.longPress(root);
    expect(editId, 1);
    expect(rootRequests, 0);
    await tester.tap(root);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('follow-category-node-2')), findsNothing);
    final viewport = tester.getRect(find.byType(InteractiveViewer));
    final blank = viewport.bottomRight - const Offset(30, 30);
    await tester.dragFrom(blank, const Offset(-64, -48));
    expect(rootRequests, 0);
    await tester.tapAt(blank);
    expect(rootRequests, 1);
  });
}
