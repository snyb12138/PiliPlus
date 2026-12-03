import 'dart:math' as math;

import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/camera.dart';
import 'package:graphview/GraphView.dart';
import 'package:material_ui/material_ui.dart';

const _root = 0; // Stored categories have positive IDs.
const _tile = Size(152, 52);
const _padding = 24.0;

class _Layout {
  _Layout(UpCategories data) {
    void visit(List<UpCategory> children, List<int> path) {
      for (final child in children) {
        nodes[child.id] = child;
        ancestors[child.id] = path;
        visit(child.children, [...path, child.id]);
      }
    }

    visit(data.categories, const []);
    final expanded = visible(const {});
    BuchheimWalkerAlgorithm(_config, null).run(expanded, 0, 0);
    final real = expanded.nodes.where((node) => node.key!.value != _root);
    final left = real.map((node) => node.x).reduce(math.min);
    final top = real.map((node) => node.y).reduce(math.min);
    final right = real.map((node) => node.x + _tile.width).reduce(math.max);
    final bottom = real.map((node) => node.y + _tile.height).reduce(math.max);
    size = Size(right - left + 2 * _padding, bottom - top + 2 * _padding);
    final shift = Offset(_padding - left, _padding - top);
    positions = {
      _root: Offset.zero,
      for (final node in real) node.key!.value as int: node.position + shift,
    };
    algorithm = _FixedLayout(size, positions, _config);
  }

  final nodes = <int, UpCategory>{};
  final ancestors = <int, List<int>>{};
  final _config = BuchheimWalkerConfiguration(
    orientation: BuchheimWalkerConfiguration.ORIENTATION_LEFT_RIGHT,
    levelSeparation: 54,
    siblingSeparation: 12,
    subtreeSeparation: 24,
  );
  late final Size size;
  late final Map<int, Offset> positions;
  late final Algorithm algorithm;

  Graph visible(Set<int> collapsed) {
    final vertices = {
      _root: Node.Id(_root),
      for (final id in nodes.keys)
        if (!ancestors[id]!.any(collapsed.contains))
          id: Node.Id(id)..size = _tile,
    };
    return Graph()
      ..isTree = true
      ..addNodes(vertices.values.toList())
      ..addEdges([
        for (final id in vertices.keys)
          if (id != _root)
            Edge(vertices[ancestors[id]!.lastOrNull ?? _root]!, vertices[id]!),
      ]);
  }
}

class _FixedLayout extends Algorithm {
  _FixedLayout(this.size, this.positions, BuchheimWalkerConfiguration config) {
    renderer = _Edges(config);
  }

  final Size size;
  final Map<int, Offset> positions;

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

class _Edges extends TreeEdgeRenderer {
  _Edges(super.configuration);

  @override
  void render(Canvas canvas, Graph graph, Paint paint) {
    for (final edge in graph.edges) {
      if (edge.source.key!.value != _root) renderEdge(canvas, edge, paint);
    }
  }
}

/// Owns the viewport only: node clicks never write to the account or store.
class FollowCategoryCanvas extends StatefulWidget {
  const FollowCategoryCanvas({
    super.key,
    required this.data,
    required this.focus,
  });

  final UpCategories data;
  final ({int id, int request})? focus;

  @override
  State<FollowCategoryCanvas> createState() => _FollowCategoryCanvasState();
}

class _FollowCategoryCanvasState extends State<FollowCategoryCanvas> {
  final _transform = TransformationController();
  final _collapsed = <int>{};
  _Layout? _layout;
  Graph? _graph;
  CameraBounds? _bounds;
  int? _highlight;
  int? _pendingFocus;
  bool _correcting = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_clamp);
    _loadTree();
    _select(widget.focus?.id);
  }

  @override
  void didUpdateWidget(FollowCategoryCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.data, widget.data)) {
      _loadTree();
      _select(widget.focus?.id);
    } else if (widget.focus != oldWidget.focus) {
      _select(widget.focus?.id);
    }
  }

  void _loadTree() {
    _layout = widget.data.categories.isEmpty ? null : _Layout(widget.data);
    _collapsed.retainWhere((id) => _layout?.nodes.containsKey(id) ?? false);
    _graph = _layout?.visible(_collapsed);
    _bounds = null;
    _highlight = null;
    _pendingFocus = null;
  }

  void _select(int? id) {
    if (id == null || !(_layout?.nodes.containsKey(id) ?? false)) return;
    _highlight = id;
    _pendingFocus = id;
    _collapsed.removeAll(_layout!.ancestors[id]!);
    _graph = _layout!.visible(_collapsed);
  }

  Camera get _camera {
    final matrix = _transform.value;
    return (
      scale: matrix.entry(0, 0),
      x: matrix.entry(0, 3),
      y: matrix.entry(1, 3),
    );
  }

  void _apply(Camera camera) {
    final old = _camera;
    if ((old.scale - camera.scale).abs() < 0.000001 &&
        (old.x - camera.x).abs() < 0.00001 &&
        (old.y - camera.y).abs() < 0.00001) {
      return;
    }
    _transform.value = Matrix4.diagonal3Values(camera.scale, camera.scale, 1)
      ..setTranslationRaw(camera.x, camera.y, 0);
  }

  void _clamp() {
    final bounds = _bounds;
    if (bounds == null || _correcting) return;
    _correcting = true;
    try {
      _apply(bounds.clamp(_camera));
    } finally {
      _correcting = false;
    }
  }

  CameraBounds _updateBounds(Size viewport, _Layout layout) {
    final previous = _bounds;
    final resized = previous?.width != viewport.width ||
        previous?.height != viewport.height;
    final bounds = resized || previous == null
        ? CameraBounds(
            width: viewport.width,
            height: viewport.height,
            sceneWidth: layout.size.width,
            sceneHeight: layout.size.height,
          )
        : previous;
    _bounds = bounds;
    if (resized || _pendingFocus != null) {
      final old = _camera;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _bounds != bounds) return;
        final id = _pendingFocus;
        _pendingFocus = null;
        if (layout.positions[id] case final position?) {
          final center = position + _tile.center(Offset.zero);
          _apply(bounds.focus(center.dx, center.dy, math.max(1.0, old.scale)));
        } else if (resized) {
          _apply(previous == null
              ? bounds.overview
              : bounds.resizeFrom(previous, old));
        }
      });
    }
    return bounds;
  }

  void _overview() {
    setState(() {
      _pendingFocus = null;
      _collapsed.clear();
      _graph = _layout!.visible(_collapsed);
    });
    if (_bounds case final bounds?) _apply(bounds.overview);
  }

  void _zoom(double factor) {
    final bounds = _bounds;
    if (bounds == null) return;
    final center = _transform.toScene(
      Offset(bounds.width / 2, bounds.height / 2),
    );
    _apply(bounds.focus(center.dx, center.dy, _camera.scale * factor));
  }

  Widget _node(BuildContext context, Node vertex) {
    final id = vertex.key!.value as int;
    final node = _layout!.nodes[id];
    if (node == null) return const SizedBox.shrink();
    final colors = ColorScheme.of(context);
    final selected = _highlight == id;
    final collapsed = _collapsed.contains(id);
    final hasChildren = node.children.isNotEmpty;
    return SizedBox.fromSize(
      size: _tile,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? colors.primary : colors.outline),
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          key: ValueKey('follow-category-node-$id'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() {
            _highlight = id;
            if (hasChildren) {
              if (!_collapsed.add(id)) _collapsed.remove(id);
              _graph = _layout!.visible(_collapsed);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(child: Text(
                  node.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                )),
                if (hasChildren)
                  Icon(collapsed ? Icons.chevron_right : Icons.expand_more),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    if (layout == null) {
      return const Center(child: Text('还没有本地 UP 主分类'));
    }
    return Column(
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('本地分类树'),
            IconButton(
              tooltip: '缩小',
              onPressed: () => _zoom(0.8),
              icon: const Icon(Icons.remove),
            ),
            IconButton(
              tooltip: '放大',
              onPressed: () => _zoom(1.25),
              icon: const Icon(Icons.add),
            ),
            TextButton(onPressed: _overview, child: const Text('查看全图')),
          ],
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            final viewport = constraints.biggest;
            if (viewport.isEmpty) return const SizedBox.shrink();
            final bounds = _updateBounds(viewport, layout);
            return InteractiveViewer(
              constrained: false,
              alignment: Alignment.topLeft,
              minScale: bounds.minScale,
              maxScale: CameraBounds.maxScale,
              boundaryMargin: const EdgeInsets.all(double.infinity),
              transformationController: _transform,
              child: SizedBox.fromSize(
                size: layout.size,
                child: ColoredBox(
                  color: ColorScheme.of(context).surfaceContainerLowest,
                  child: GraphView(
                    graph: _graph!,
                    algorithm: layout.algorithm,
                    animated: false,
                    builder: (node) => _node(context, node),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }
}
