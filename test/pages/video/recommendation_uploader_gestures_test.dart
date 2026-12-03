import 'dart:io';

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/selection_text.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/up_category_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Recommendation extends BaseRcmdVideoItemModel {
  _Recommendation() {
    goto = 'av';
    title = '测试视频';
    owner = Owner(mid: 42, name: '测试 UP 主');
    stat = Stat.fromJson({'view': 123, 'danmaku': 4});
  }
}

class _TestCard extends VideoCardV {
  _TestCard(this.openVideo) : super(videoItem: _Recommendation());

  final VoidCallback openVideo;

  @override
  Future<void> onPushDetail() async => openVideo();
}

void main() {
  late Directory storageDir;
  setUpAll(() async {
    storageDir = await Directory.systemTemp.createTemp('pili-up-entry-test');
    Hive.init(storageDir.path);
    GStorage.upCategories = await Hive.openBox<String>('upCategories');
    await UpCategoryStore.update(
      (state) => state
          .create('技术')
          .create('编程', parentId: 1)
          .create('移动端', parentId: 2),
    );
  });
  tearDownAll(() async {
    await Hive.close();
    await storageDir.delete(recursive: true);
  });

  testWidgets('uploader gestures do not trigger the card gestures', (
    tester,
  ) async {
    var videoOpens = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              height: 240,
              child: _TestCard(() => videoOpens++),
            ),
          ),
        ),
        getPages: [
          GetPage(
            name: '/member',
            page: () => Scaffold(body: Text('UP 主页 ${Get.parameters['mid']}')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final cover = find.byType(NetworkImgLayer);
    final author = find.text('测试 UP 主');
    void back() =>
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();

    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(videoOpens, 1);

    await tester.tap(author);
    await tester.pumpAndSettle();
    expect(find.text('UP 主页 42'), findsOneWidget);
    expect(videoOpens, 1);
    back();
    await tester.pumpAndSettle();

    await tester.longPress(author);
    await tester.pumpAndSettle();
    expect(find.text('归类 UP 主'), findsOneWidget);
    expect(find.text('测试 UP 主 · UID 42'), findsOneWidget);
    expect(find.text('移动端'), findsOneWidget);
    await tester.tap(find.byTooltip('折叠技术'));
    await tester.pumpAndSettle();
    expect(find.text('移动端'), findsNothing);
    await tester.tap(find.byTooltip('展开技术'));
    await tester.pumpAndSettle();
    expect(find.text('移动端'), findsOneWidget);
    expect(find.byType(SelectionText), findsNothing);
    expect(videoOpens, 1);
    back();
    await tester.pumpAndSettle();

    await tester.longPress(cover);
    await tester.pumpAndSettle();
    expect(find.byType(SelectionText), findsOneWidget);
    expect(find.text('归类 UP 主'), findsNothing);
    expect(videoOpens, 1);
  });
}
