import 'dart:math' as math;

typedef Camera = ({double scale, double x, double y});

final class CameraBounds {
  CameraBounds({
    required this.width,
    required this.height,
    required this.sceneWidth,
    required this.sceneHeight,
  }) : assert(width > 0 && height > 0 && sceneWidth > 0 && sceneHeight > 0);

  final double width, height, sceneWidth, sceneHeight;
  static const maxScale = 2.0;
  double get minScale =>
      math.min(1.0, math.min(width / sceneWidth, height / sceneHeight));
  Camera get overview => clamp((scale: minScale, x: 0, y: 0));

  static ({double min, double max}) axisRange(
    double viewport,
    double scaledScene,
  ) {
    final spare = viewport - scaledScene;
    return spare >= 0 ? (min: spare / 2, max: spare / 2) : (min: spare, max: 0);
  }

  Camera clamp(Camera camera) {
    final scale = camera.scale.clamp(minScale, maxScale);
    final xr = axisRange(width, sceneWidth * scale);
    final yr = axisRange(height, sceneHeight * scale);
    return (
      scale: scale,
      x: camera.x.clamp(xr.min, xr.max),
      y: camera.y.clamp(yr.min, yr.max),
    );
  }

  Camera focus(double x, double y, double scale) {
    final bounded = scale.clamp(minScale, maxScale);
    return clamp((
      scale: bounded,
      x: width / 2 - x * bounded,
      y: height / 2 - y * bounded,
    ));
  }

  Camera resizeFrom(CameraBounds previous, Camera camera) {
    if ((camera.scale - previous.minScale).abs() < 0.00001) return overview;
    return focus(
      (previous.width / 2 - camera.x) / camera.scale,
      (previous.height / 2 - camera.y) / camera.scale,
      camera.scale,
    );
  }
}
