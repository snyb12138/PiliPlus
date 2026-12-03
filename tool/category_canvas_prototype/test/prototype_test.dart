import 'package:category_canvas_prototype/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'camera_cases.dart' as camera_cases;

void main() {
  test('camera bounds and rotation geometry', camera_cases.main);
  final view = find.byKey(const ValueKey('outer-viewer'));
  InteractiveViewer viewer(WidgetTester w) => w.widget<InteractiveViewer>(view);
  Finder node(String id) => find.byKey(ValueKey('node-$id'));

  Future<void> setup(WidgetTester w) async {
    await w.binding.setSurfaceSize(const Size(820, 540));
    addTearDown(() => w.binding.setSurfaceSize(null));
    await w.pumpWidget(const MaterialApp(home: CanvasPrototype()));
    await w.pumpAndSettle();
  }

  testWidgets('one viewer handles drag and pinch in either mode', (w) async {
    await setup(w);
    for (final graph in [false, true]) {
      if (graph) await w.tap(find.byKey(const ValueKey('graph-mode')));
      await w.pumpAndSettle();
      await w.tap(find.text('查看全图'));
      await w.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final controller = viewer(w).transformationController!;
      final initialScale = controller.value.entry(0, 0);
      final center = w.getCenter(view);
      final a = await w.startGesture(center - const Offset(50, 0), pointer: 1);
      final b = await w.startGesture(center + const Offset(50, 0), pointer: 2);
      for (var i = 0; i < 2; i++) {
        await a.moveBy(const Offset(-45, 0));
        await b.moveBy(const Offset(45, 0));
        await w.pump();
      }
      await a.up();
      await b.up();
      await w.pumpAndSettle();
      final scale = controller.value.entry(0, 0);
      expect(scale, greaterThan(initialScale));
      expect(scale, lessThanOrEqualTo(2.0));
      final oldY = controller.value.entry(1, 3);
      final lowY =
          w.getSize(view).height -
          (viewer(w).child! as SizedBox).height! * scale;
      await w.dragFrom(center, Offset(0, oldY < lowY / 2 ? 68 : -68));
      await w.pumpAndSettle();
      final y = controller.value.entry(1, 3);
      expect(y, isNot(closeTo(oldY, 0.1)));
      expect(y, inInclusiveRange(lowY - 0.001, 0.001));
    }
  });

  testWidgets(
    'folding retains canvas and unrelated nodes; locate all three levels',
    (w) async {
      await setup(w);
      await w.tap(find.byKey(const ValueKey('graph-mode')));
      await w.pumpAndSettle();
      final controller = viewer(w).transformationController!;
      final matrix = controller.value.clone();
      final sceneSize = w.getSize(find.byWidget(viewer(w).child!));
      final other = w.getCenter(node('creative'));
      await w.tap(node('tech'));
      await w.pumpAndSettle();
      expect(node('mobile'), findsNothing);
      expect(w.getCenter(node('creative')), other);
      expect(w.getSize(find.byWidget(viewer(w).child!)), sceneSize);
      expect(controller.value.storage, orderedEquals(matrix.storage));

      for (final (uid, id) in [(101, 'tech'), (102, 'dev'), (103, 'mobile')]) {
        await w.tap(find.text('查看全图'));
        await w.pumpAndSettle();
        await w.tap(node('dev'));
        await w.pumpAndSettle();
        await w.tap(node('tech'));
        await w.pumpAndSettle();
        await w.tap(find.byKey(ValueKey('uid-$uid')));
        await w.pumpAndSettle();
        expect(node(id), findsOneWidget);
        expect(w.getRect(view).contains(w.getCenter(node(id))), isTrue);
      }
    },
  );

  testWidgets('rotation updates minScale and keeps the same scene', (w) async {
    await setup(w);
    await w.tap(find.byKey(const ValueKey('graph-mode')));
    await w.pumpAndSettle();
    final oldScale = viewer(w).minScale;
    final scene = w.getSize(find.byWidget(viewer(w).child!));
    await w.binding.setSurfaceSize(const Size(390, 820));
    await w.pumpAndSettle();
    final scale = viewer(w).minScale;
    final viewport = w.getSize(view);
    expect(scale, isNot(closeTo(oldScale, 0.001)));
    expect(
      viewer(w).transformationController!.value.entry(0, 0),
      closeTo(scale, 0.00001),
    );
    expect(scene.width * scale, lessThanOrEqualTo(viewport.width + 0.001));
    expect(scene.height * scale, lessThanOrEqualTo(viewport.height + 0.001));
    expect(w.getSize(find.byWidget(viewer(w).child!)), scene);
  });
}
