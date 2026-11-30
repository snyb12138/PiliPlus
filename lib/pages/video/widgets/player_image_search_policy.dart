import 'dart:math' as math;

final playerImageSearchUri = Uri.https('soutubot.moe', '/');

bool isImageSearchOrigin(Uri? uri) =>
    uri != null &&
    uri.scheme == 'https' &&
    uri.host == playerImageSearchUri.host &&
    uri.port == 443 &&
    uri.userInfo.isEmpty;

({int left, int top, int right, int bottom})? imageSearchCropPixels({
  required double left,
  required double top,
  required double right,
  required double bottom,
  required int width,
  required int height,
}) {
  left = left.clamp(0.0, 1.0);
  top = top.clamp(0.0, 1.0);
  right = right.clamp(0.0, 1.0);
  bottom = bottom.clamp(0.0, 1.0);
  if (left >= right || top >= bottom || width <= 0 || height <= 0) {
    return null;
  }
  return (
    left: (left * width).floor(),
    top: (top * height).floor(),
    right: (right * width).ceil(),
    bottom: (bottom * height).ceil(),
  );
}

({int width, int height}) imageSearchOutputSize(int width, int height) {
  const maxEdge = 1600;
  final scale = math.min(1.0, maxEdge / math.max(width, height));
  return (
    width: math.max(1, (width * scale).round()),
    height: math.max(1, (height * scale).round()),
  );
}
