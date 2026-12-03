import '../lib/camera.dart';

void main() {
  bool close(double a, double b) => (a - b).abs() < 0.000001;
  void check(bool result, String message) {
    if (!result) throw StateError(message);
  }

  final land = CameraBounds(
    width: 600,
    height: 300,
    sceneWidth: 540,
    sceneHeight: 600,
  );
  check(
    land.overview == (scale: 0.5, x: 165.0, y: 0.0),
    'full scene fit and centering',
  );
  check(
    land.clamp((scale: 100, x: 1e5, y: -1e5)) ==
        (scale: 2.0, x: 0.0, y: -900.0),
    'max zoom and finite pan',
  );
  check(land.clamp((scale: 0.01, x: 12, y: 450)) == land.overview, 'min zoom');
  final focus = land.focus(280, 300, 1.5);
  check(close(focus.x + 280 * focus.scale, 300), 'scene to viewport x');
  check(close(focus.y + 300 * focus.scale, 150), 'scene to viewport y');
  final edge = land.focus(525, 580, 1.5);
  check(
    edge.x + 525 * edge.scale <= 600 && edge.y + 580 * edge.scale <= 300,
    'clamped edge focus stays visible',
  );
  final portrait = CameraBounds(
    width: 320,
    height: 530,
    sceneWidth: 540,
    sceneHeight: 600,
  );
  check(
    close(portrait.minScale, 320 / 540),
    'orientation recomputes min scale',
  );
  check(
    portrait.resizeFrom(land, land.overview) == portrait.overview,
    'overview survives resize',
  );
  final resized = portrait.resizeFrom(land, focus);
  check(
    close(resized.x + 280 * resized.scale, 160),
    'resize preserves focal x',
  );
  check(
    close(resized.y + 300 * resized.scale, 265),
    'resize preserves focal y',
  );
}
