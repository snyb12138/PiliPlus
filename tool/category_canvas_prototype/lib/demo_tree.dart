import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:graphview/GraphView.dart';

const categories = <String, (String, String?)>{
  'tech': ('技术', null),
  'dev': ('开发', 'tech'),
  'mobile': ('移动端', 'dev'),
  'desktop': ('桌面端', 'dev'),
  'hardware': ('硬件', 'tech'),
  'creative': ('创作', null),
  'audio': ('声音', 'creative'),
  'music': ('音乐', 'audio'),
  'outdoors': ('户外', null),
  'travel': ('旅行', 'outdoors'),
};
const demoUsers = <int, (String, String)>{
  101: ('UP A · 一级', 'tech'),
  102: ('UP B · 二级', 'dev'),
  103: ('UP C · 三级', 'mobile'),
};
const _root = '_virtual-root';
const tileSize = Size(132, 52);
const _padding = 30.0;

List<String> ancestorsOf(String id) {
  final path = <String>[];
  var parent = categories[id]?.$2;
  while (parent != null) {
    path.add(parent);
    parent = categories[parent]?.$2;
  }
  return path;
}

bool hasChildren(String id) => categories.values.any((item) => item.$2 == id);

Graph _graphFor(Iterable<String> ids) {
  final vertices = {
    _root: Node.Id(_root),
    for (final id in ids) id: Node.Id(id)..size = tileSize,
  };
  return Graph()
    ..isTree = true
    ..addNodes(vertices.values.toList())
    ..addEdges([
      for (final id in ids)
        Edge(vertices[categories[id]!.$2 ?? _root]!, vertices[id]!),
    ]);
}

class DemoLayout {
  DemoLayout() {
    final graph = _graphFor(categories.keys);
    BuchheimWalkerAlgorithm(_config, null).run(graph, 0, 0);
    final nodes = graph.nodes.where((node) => node.key!.value != _root);
    final left = nodes.map((node) => node.x).reduce(math.min);
    final top = nodes.map((node) => node.y).reduce(math.min);
    final right = nodes.map((node) => node.x + tileSize.width).reduce(math.max);
    final bottom = nodes
        .map((node) => node.y + tileSize.height)
        .reduce(math.max);
    size = Size(right - left + 2 * _padding, bottom - top + 2 * _padding);
    final shift = Offset(_padding - left, _padding - top);
    algorithm = _StableLayout(size, {
      _root: Offset.zero,
      for (final node in nodes)
        node.key!.value as String: node.position + shift,
    }, _config);
  }
  final _config = BuchheimWalkerConfiguration(
    orientation: BuchheimWalkerConfiguration.ORIENTATION_LEFT_RIGHT,
    levelSeparation: 68,
    siblingSeparation: 16,
    subtreeSeparation: 28,
  );
  late final Size size;
  late final Algorithm algorithm;
  Graph visible(Set<String> collapsed) => _graphFor(
    categories.keys.where((id) => !ancestorsOf(id).any(collapsed.contains)),
  );
}

class _StableLayout extends Algorithm {
  _StableLayout(this.size, this.positions, BuchheimWalkerConfiguration config) {
    renderer = _VisibleEdges(config);
  }
  final Size size;
  final Map<String, Offset> positions;
  @override
  Size run(Graph? graph, double shiftX, double shiftY) {
    for (final node in graph?.nodes ?? const <Node>[]) {
      node.position = positions[node.key!.value]! + Offset(shiftX, shiftY);
    }
    return size;
  }

  @override
  void init(Graph? graph) {}
  @override
  void setDimensions(double width, double height) {}
}

class _VisibleEdges extends TreeEdgeRenderer {
  _VisibleEdges(super.configuration);
  @override
  void render(Canvas canvas, Graph graph, Paint paint) {
    for (final edge in graph.edges) {
      if (edge.source.key!.value != _root) renderEdge(canvas, edge, paint);
    }
  }
}
