import 'dart:convert';
import 'dart:typed_data';

import 'package:PiliPlus/pages/video/widgets/player_image_search_diagnostics.dart';
import 'package:PiliPlus/pages/video/widgets/player_image_search_handoff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('form handoff is limited to in-memory PNG data', () {
    final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
    final source = imageSearchHandoffScript(png);
    expect(source, contains(base64Encode(png)));
    expect(source, contains('https://soutubot.moe'));
    expect(source, isNot(contains('PILIPLUS_PNG')));
    expect(imageSearchHandoffScript(Uint8List(9)), isNull);
    final large = Uint8List(5 * 1024 * 1024 + 1)..setAll(0, png);
    expect(imageSearchHandoffScript(large), isNull);
  });

  test('reports only timing, counts and sizes from WebView responses', () {
    final data = {
      'navMs': 112.6,
      'selectionMs': 50,
      'attempts': 2,
      'uploadMs': 300,
      'uploadBytes': 2048,
      'waitMs': 850,
      'ok': true,
      'url': 'https://soutubot.moe/ignore-me',
    };
    final report = imageSearchDiagnosticsReport(data);
    expect(report, contains('网页加载：113 ms'));
    expect(report, contains('300 ms / 2.0 KiB'));
    expect(report, contains('850 ms'));
    expect(report, contains('返回结果（含无匹配）'));
    expect(report, isNot(contains('ignore-me')));
    expect(imageSearchDiagnosticsReport(jsonEncode(jsonEncode(data))), report);
    expect(imageSearchDiagnosticsReport('null'), isNull);
    expect(imageSearchDiagnosticsReport({'ok': false}), contains('网页报错'));
  });
}
