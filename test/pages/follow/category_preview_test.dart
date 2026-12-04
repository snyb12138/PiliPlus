import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
import 'package:PiliPlus/pages/follow/category_preview/grouping.dart';
import 'package:PiliPlus/pages/follow/category_preview/members.dart';
import 'package:PiliPlus/pages/follow/category_preview/profile_sequence.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

final _links = find.byKey(const ValueKey('follow-category-links'));

Finder _node(int id) => find.byKey(ValueKey('follow-category-node-$id'));

class _SequenceTestController extends GetxController {}

class _SequenceTestProfile extends StatefulWidget {
  const _SequenceTestProfile(this.mid, this.onDispose, this.sequence);

  final int mid;
  final ValueChanged<int> onDispose;
  final FollowCategoryProfileSequence sequence;

  @override
  State<_SequenceTestProfile> createState() => _SequenceTestProfileState();
}

class _SequenceTestProfileState extends State<_SequenceTestProfile> {
  @override
  void initState() {
    super.initState();
    Get.put(_SequenceTestController(), tag: 'test-profile-${widget.mid}');
  }

  @override
  void dispose() {
    widget.onDispose(widget.mid);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TextButton(
      onPressed: () => widget.sequence.replace(widget.mid + 1),
      child: Text('UP ${widget.mid}'),
    ),
  );
}

CategoryTreeLinkPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_links).painter! as CategoryTreeLinkPainter;

void _expectAttachedLinks(
  WidgetTester tester,
  List<(int, int)> pairs,
  List<(int, int)> highlighted,
) {
  final links = _painter(tester).links;
  expect(links.map((link) => (link.parentId, link.childId)), pairs);
  expect(
    links
        .where((link) => link.highlighted)
        .map((link) => (link.parentId, link.childId)),
    highlighted,
  );
  final frame = tester.getRect(_links);
  final scale = frame.width / tester.getSize(_links).width;
  void expectAnchor(Offset offset, Offset expected) {
    final projected = frame.topLeft + offset * scale;
    expect(projected.dx, closeTo(expected.dx, 0.01));
    expect(projected.dy, closeTo(expected.dy, 0.01));
  }
  for (final link in links) {
    expectAnchor(link.start, tester.getRect(_node(link.parentId)).centerRight);
    expectAnchor(link.end, tester.getRect(_node(link.childId)).centerLeft);
  }
}

void main() {
  final data = const UpCategories.empty()
      .create('科技')
      .create('软件', parentId: 1)
      .create('开源', parentId: 2)
      .create('音乐')
      .assign(101, 'UP A', {1, 3})
      .assign(102, 'UP B', {3})
      .assign(103, '不在已加载关注页中', {4});

  test('the follow pane omits members of any category and preserves loaded order', () {
    final follows = [105, 102, 101, 103, 104, 105];
    expect(
      unclassifiedLoadedFollows(data, follows, (id) => id),
      [105, 104],
    );
    final removed = data.removeMember(1, 101);
    expect(unclassifiedLoadedFollows(removed, follows, (id) => id), [105, 104]);
    expect(
      unclassifiedLoadedFollows(removed.removeMember(3, 101), follows, (id) => id),
      [105, 101, 104],
    );
  });

  test('empty follow slices and empty category stores do not synthesize members', () {
    expect(unclassifiedLoadedFollows(data, <int>[], (id) => id), isEmpty);
    expect(
      unclassifiedLoadedFollows(
        const UpCategories.empty(),
        [0, 101, 101],
        (id) => id,
      ),
      [101],
    );
  });

  test(
    'the queue refills after assignment and stops at the end of follows',
    () {
      var tree = const UpCategories.empty().create('已归类');
      final ids = List.generate(60, (i) => i + 1);
      for (final id in ids.take(20)) {
        tree = tree.assign(id, 'UP $id', {1});
      }
      final firstPage = ids.take(20);
      final secondPage = ids.take(40);
      expect(
        needsUnclassifiedFollowPage(tree, firstPage, atEnd: false),
        isTrue,
      );
      expect(
        needsUnclassifiedFollowPage(tree, secondPage, atEnd: false),
        isFalse,
      );
      tree = tree.assign(21, 'UP 21', {1});
      expect(
        needsUnclassifiedFollowPage(tree, secondPage, atEnd: false),
        isTrue,
      );
      expect(
        needsUnclassifiedFollowPage(tree, secondPage, atEnd: true),
        isFalse,
      );
      expect(
        unclassifiedLoadedFollows(
          tree,
          ids,
          (id) => id,
        ).take(unclassifiedFollowWindowSize),
        List.generate(20, (i) => i + 22),
      );
    },
  );

  test(
    'next skips assigned follows and fetches beyond the tail without wrapping',
    () {
      final tree = data.assign(104, 'UP 104', {3});
      final follows = [105, 102, 104, 106];
      expect(nextUnclassifiedFollow(tree, follows, 105), 106);
      expect(nextUnclassifiedFollow(tree, follows, 106), isNull);
      expect(nextUnclassifiedFollow(tree, follows, 999), isNull);
      expect(
        needsUnclassifiedFollowPage(tree, follows, atEnd: false, after: 105),
        isFalse,
      );
      expect(
        needsUnclassifiedFollowPage(tree, follows, atEnd: false, after: 106),
        isTrue,
      );
      expect(
        needsUnclassifiedFollowPage(tree, follows, atEnd: true, after: 106),
        isFalse,
      );
    },
  );

  testWidgets(
    'next replaces and disposes each profile, with one back to the queue',
    (tester) async {
      final sequence = FollowCategoryProfileSequence((_) async => null);
      final disposed = <int>[];
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: TextButton(
              onPressed: () => sequence.open(10),
              child: const Text('待分类列表'),
            ),
          ),
          getPages: [
            GetPage(
              name: '/member',
              page: () => _SequenceTestProfile(
                int.parse(Get.parameters['mid']!),
                disposed.add,
                Get.arguments as FollowCategoryProfileSequence,
              ),
            ),
          ],
        ),
      );
      await tester.tap(find.text('待分类列表'));
      await tester.pumpAndSettle();
      for (final current in [10, 11]) {
        await tester.tap(find.text('UP $current'));
        await tester.pumpAndSettle();
        expect(disposed, contains(current));
        expect(
          Get.isRegistered<_SequenceTestController>(
            tag: 'test-profile-$current',
          ),
          isFalse,
        );
        expect(find.text('UP ${current + 1}'), findsOneWidget);
      }
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(disposed, [10, 11, 12]);
      expect(find.text('待分类列表'), findsOneWidget);
    },
  );

  testWidgets('picker selects branches and leaves independently of folding', (
    tester,
  ) async {
    final selected = <int>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => FollowCategoryCanvas(
              data: data,
              focus: null,
              selectedCategoryIds: selected,
              onToggleMembership: (id) => setState(() {
                if (!selected.add(id)) selected.remove(id);
              }),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('科技'));
    await tester.pumpAndSettle();
    expect(selected, {1});
    expect(_node(3), findsOneWidget);
    await tester.tap(find.byTooltip('折叠科技'));
    await tester.pumpAndSettle();
    expect(selected, {1});
    expect(_node(3), findsNothing);
    await tester.tap(find.byTooltip('展开科技'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开源'));
    await tester.pumpAndSettle();
    expect(selected, {1, 3});
    await tester.tap(find.text('科技'));
    await tester.pumpAndSettle();
    expect(selected, {3});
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
    final painter = _painter(tester);
    _expectAttachedLinks(tester, [(1, 2), (2, 3)], []);
    expect(
      (Canvas canvas) => painter.paint(canvas, tester.getSize(_links)),
      paints..path()..path(),
    );
    final line = painter.color.computeLuminance();
    final background = scheme.surfaceContainerLow.computeLuminance();
    expect((line + 0.05) / (background + 0.05), greaterThanOrEqualTo(3));
  });

  testWidgets('links stay on the right tiles after edits, collapse, focus and full view', (tester) async {
    final tree = const UpCategories.empty()
        .create('ACG')
        .create('游戏')
        .create('电影')
        .create('漫画', parentId: 1)
        .create('动漫', parentId: 1)
        .create('里', parentId: 4)
        .create('表', parentId: 5);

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

    const all = [(1, 4), (4, 6), (1, 5), (5, 7)];
    await render(tree);
    _expectAttachedLinks(tester, all, []);
    await tester.tap(_node(4));
    await tester.pumpAndSettle();
    expect(_node(6), findsNothing);
    await render(tree, focus: (id: 7, request: 1));
    const folded = [(1, 4), (1, 5), (5, 7)];
    const highlight = [(1, 5), (5, 7)];
    _expectAttachedLinks(tester, folded, highlight);
    final widthBeforeZoom = tester.getRect(_links).width;
    await tester.tap(find.byTooltip('放大'));
    await tester.pumpAndSettle();
    expect(tester.getRect(_links).width, greaterThan(widthBeforeZoom));
    _expectAttachedLinks(tester, folded, highlight);
    await tester.tap(find.text('查看全图'));
    await tester.pumpAndSettle();
    _expectAttachedLinks(tester, all, highlight);

    final edited = tree.insertSibling(4, '新子类').dissolve(4);
    await render(edited, focus: (id: 7, request: 2));
    expect(_node(4), findsNothing);
    _expectAttachedLinks(
      tester,
      [(1, 6), (1, 8), (1, 5), (5, 7)],
      highlight,
    );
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
    int? viewId;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FollowCategoryCanvas(
            data: data,
            focus: null,
            onCreateRoot: () => rootRequests++,
            onViewMembers: (id) => viewId = id,
            onEditNode: (id) => editId = id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final root = find.byKey(const ValueKey('follow-category-node-1'));
    await tester.longPress(root);
    expect(viewId, 1);
    expect(editId, isNull);
    await tester.tap(find.byTooltip('编辑科技'));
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

  testWidgets('member dialog shows only direct saved members even without a loaded follow page', (tester) async {
    final categories = data.assign(106, null, {1});
    int? openedProfile;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FollowCategoryCanvas(
              data: categories,
              focus: null,
              onViewMembers: (id) async {
                openedProfile = await showFollowCategoryMembers(
                  context,
                  categories.pathTo(id)!,
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(_node(1));
    await tester.pumpAndSettle();
    expect(find.text('UP A'), findsOneWidget);
    expect(find.text('UID 106'), findsOneWidget);
    expect(find.text('UP B'), findsNothing);
    await tester.tap(find.text('UID 106'));
    await tester.pumpAndSettle();
    expect(openedProfile, 106);

    await tester.longPress(_node(4));
    await tester.pumpAndSettle();
    expect(find.text('不在已加载关注页中'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.longPress(_node(2));
    await tester.pumpAndSettle();
    expect(find.text('此分类没有直接成员。长按子分类可查看其 UP 主。'), findsOneWidget);
  });
}
