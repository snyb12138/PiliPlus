import 'dart:io';

import 'package:PiliPlus/pages/video_purify/up_categories_page.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/up_category_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory storage;
  setUpAll(() async {
    storage = await Directory.systemTemp.createTemp('pili-category-transfer');
    Hive.init(storage.path);
    GStorage.upCategories = await Hive.openBox<String>('upCategories');
    await UpCategoryStore.update(
      (state) => state.create('技术').create('编程', parentId: 1).create('音乐'),
    );
  });
  tearDownAll(() async {
    await Hive.close();
    await storage.delete(recursive: true);
  });

  testWidgets(
    'follow picker differentiates cancel, follow only and category choices',
    (tester) async {
      final selections = <Set<int>?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => selections.add(
                  await pickUpCategoriesForFollow(
                    context,
                    mid: 42,
                    name: '测试 UP',
                  ),
                ),
                child: const Text('关注入口'),
              ),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('关注入口'));
        await tester.pumpAndSettle();
        expect(find.textContaining('测试 UP · UID 42'), findsOneWidget);
      }

      await open();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await open();
      await tester.tap(find.text('仅关注'));
      await tester.pumpAndSettle();
      await open();
      await tester.tap(find.text('编程'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '关注并归类'));
      await tester.pumpAndSettle();
      expect(selections, [
        null,
        <int>{},
        {2},
      ]);
      expect(UpCategoryStore.state.value.memberships(42), isEmpty);
    },
  );

  testWidgets(
    'export picker preserves selection and marks descendants as included',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => exportUpCategories(context),
                child: const Text('导出入口'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('导出入口'));
      await tester.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, '导出');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.tap(find.text('编程'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(find.text('已随上级分类选中'), findsNothing);
      await tester.tap(find.text('技术'));
      await tester.pumpAndSettle();
      expect(find.text('已随上级分类选中'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('导出入口'), findsOneWidget);
    },
  );
}
