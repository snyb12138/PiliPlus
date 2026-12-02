import 'dart:convert';
import 'dart:ui' as ui;

import 'package:PiliPlus/pages/video/widgets/player_image_search.dart';
import 'package:PiliPlus/pages/video/widgets/player_image_search_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ({int left, int top, int right, int bottom})? crop(Rect rect) =>
      imageSearchCropPixels(
        left: rect.left,
        top: rect.top,
        right: rect.right,
        bottom: rect.bottom,
        width: 1920,
        height: 1080,
      );

  test('maps a selection to pixels and clamps to the video frame', () {
    expect(crop(const Rect.fromLTRB(0.125, 0.3, 0.75, 0.9)), (
      left: 240,
      top: 324,
      right: 1440,
      bottom: 972,
    ));
    expect(crop(const Rect.fromLTRB(-1, 0, 2, 2)), (
      left: 0,
      top: 0,
      right: 1920,
      bottom: 1080,
    ));
    expect(crop(const Rect.fromLTRB(2, 0, 3, 1)), isNull);
    expect(crop(Rect.zero), isNull);
  });

  test('limits large images without upscaling a small crop', () {
    expect(imageSearchOutputSize(3840, 2160), (width: 1600, height: 900));
    expect(imageSearchOutputSize(1080, 1920), (width: 900, height: 1600));
    expect(imageSearchOutputSize(400, 500), (width: 400, height: 500));
  });

  test('accepts only the HTTPS search origin for main-frame navigation', () {
    expect(isImageSearchOrigin(Uri.parse('https://soutubot.moe/a')), isTrue);
    for (final url in [
      'http://soutubot.moe',
      'https://soutubot.moe:8443',
      'https://soutubot.moe.example.org/',
      'https://user@soutubot.moe/',
      'file:///tmp/frame.png',
    ]) {
      expect(isImageSearchOrigin(Uri.parse(url)), isFalse, reason: url);
    }
    expect(isImageSearchOrigin(null), isFalse);
  });

  test('only reads explicitly selected text returned by the search site', () {
    final value = {'origin': 'https://soutubot.moe', 'selection': ' 雨の図書館 '};
    expect(imageSearchSelection(value), '雨の図書館');
    expect(imageSearchSelection(jsonEncode(jsonEncode(value))), '雨の図書館');
    value['origin'] = 'https://soutubot.moe.example.org';
    expect(imageSearchSelection(value), isNull);
    expect(imageSearchSelection('not json'), isNull);
  });

  testWidgets('can complete a crop gesture without opening a webview', (
    tester,
  ) async {
    final frame = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(Colors.red, BlendMode.src);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(200, 100);
      } finally {
        picture.dispose();
      }
    }))!;
    addTearDown(frame.dispose);
    await tester.pumpWidget(
      MaterialApp(home: PlayerImageSearchCropPage(frame: frame)),
    );
    final origin = tester.getTopLeft(find.byType(RawImage));
    final gesture = await tester.startGesture(origin + const Offset(20, 20));
    await gesture.moveBy(const Offset(120, 90));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
      false,
    );
    await gesture.up();
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
      true,
    );
    await tester.tap(find.text('还原'));
    await tester.pump();
    expect(find.byType(PlayerImageSearchWebPage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
