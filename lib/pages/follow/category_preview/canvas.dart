import 'dart:math' as math;

import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/camera.dart';
import 'package:flutter/foundation.dart' show listEquals;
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
    final vertices = {
      _root: Node.Id(_root),
      for (final id in nodes.keys) id: Node.Id(id)..size = _tile,
    };
    final expanded = Graph()
      ..isTree = true
      ..addNodes(vertices.values.toList())
      ..addEdges([
        for (final id in nodes.keys)
          Edge(vertices[ancestors[id]!.lastOrNull ?? _root]!, vertices[id]!),
      ]);
    BuchheimWalkerAlgorithm(_config, null).run(expanded, 0, 0);
    final real = expanded.nodes.where((node) => node.key!.value != _root);
    final left = real.map((node) => node.x).reduce(math.min);
    final top = real.map((node) => node.y).reduce(math.min);
    final right = real.map((node) => node.x + _tile.width).reduce(math.max);
    final bottom = real.map((node) => node.y + _tile.height).reduce(math.max);
    size = Size(right - left + 2 * _padding, bottom - top + 2 * _padding);
    final shift = Offset(_padding - left, _padding - top);
    positions = {
      for (final node in real)
        node.key!.value as int: (node.position + shift) & _tile,
    };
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
  late final Map<int, Rect> positions;
}

typedef CategoryTreeLink = ({
  int parentId,
  int childId,
  Offset start,
  Offset end,
  bool highlighted,
});

/// Links use the exact same scene-space rectangles as the positioned tiles.
class CategoryTreeLinkPainter extends CustomPainter {
  const CategoryTreeLinkPainter({
    required this.links,
    required this.color,
    required this.highlightColor,
  });

  final List<CategoryTreeLink> links;
  final Color color;
  final Color highlightColor;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()..style = PaintingStyle.stroke;
    for (final highlighted in const [false, true]) {
      brush
        ..color = highlighted ? highlightColor : color
        ..strokeWidth = highlighted ? 2.4 : 1.6;
      for (final link in links) {
        if (link.highlighted != highlighted) continue;
        final start = link.start;
        final end = link.end;
        final middle = (start.dx + end.dx) / 2;
        canvas.drawPath(
          Path()
            ..moveTo(start.dx, start.dy)
            ..cubicTo(middle, start.dy, middle, end.dy, end.dx, end.dy),
          brush,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CategoryTreeLinkPainter oldDelegate) =>
      color != oldDelegate.color ||
      highlightColor != oldDelegate.highlightColor ||
      !listEquals(links, oldDelegate.links);
}

/// Owns the viewport; persistent edits are handled by the page.
class FollowCategoryCanvas extends StatefulWidget {
  const FollowCategoryCanvas({
    super.key,
    required this.data,
    required this.focus,
    this.onCreateRoot,
    this.onViewMembers,
    this.onEditNode,
    this.onToggleMembership,
    this.selectedCategoryIds = const {},
  });

  final UpCategories data;
  final ({int id, int request})? focus;
  final VoidCallback? onCreateRoot;
  final ValueChanged<int>? onViewMembers;
  final ValueChanged<int>? onEditNode;
  final ValueChanged<int>? onToggleMembership;
  final Set<int> selectedCategoryIds;

  @override
  State<FollowCategoryCanvas> createState() => _FollowCategoryCanvasState();
}

class _FollowCategoryCanvasState extends State<FollowCategoryCanvas> {
  final _transform = TransformationController();
  final _collapsed = <int>{};
  _Layout? _layout;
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
    _bounds = null;
    _highlight = null;
    _pendingFocus = null;
  }

  void _select(int? id) {
    if (id == null || !(_layout?.nodes.containsKey(id) ?? false)) return;
    _highlight = id;
    _pendingFocus = id;
    _collapsed.removeAll(_layout!.ancestors[id]!);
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
        if (layout.positions[id] case final tile?) {
          final center = tile.center;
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

  Widget _node(BuildContext context, UpCategory node) {
    final id = node.id;
    final colors = ColorScheme.of(context);
    final toggle = widget.onToggleMembership;
    final assigned = widget.selectedCategoryIds.contains(id);
    final selected = assigned || _highlight == id;
    final ancestor = _layout!.ancestors[_highlight]?.contains(id) ?? false;
    final collapsed = _collapsed.contains(id);
    final hasChildren = node.children.isNotEmpty;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = colors.surfaceContainerHigh;
    final fill = selected
        ? Color.alphaBlend(colors.primary.withValues(alpha: dark ? 0.20 : 0.13), base)
        : base;
    void edit() => widget.onEditNode?.call(id);
    void toggleFold() {
      if (!_collapsed.add(id)) _collapsed.remove(id);
    }

    return SizedBox.fromSize(
      size: _tile,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: selected || ancestor ? colors.primary : colors.outlineVariant,
            width: selected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          key: ValueKey('follow-category-node-$id'),
          borderRadius: BorderRadius.circular(8),
          onLongPress: widget.onViewMembers == null
              ? null
              : () => widget.onViewMembers!(id),
          onSecondaryTap: widget.onEditNode == null ? null : edit,
          onTap: toggle != null
              ? () => toggle(id)
              : () => setState(() {
                  _highlight = id;
                  if (hasChildren) toggleFold();
                }),
          child: Padding(
            padding: const EdgeInsets.only(left: 10, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    node.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (toggle != null)
                  Icon(
                    assigned ? Icons.check_box : Icons.check_box_outline_blank,
                    color: assigned ? colors.primary : colors.onSurfaceVariant,
                    size: 18,
                    semanticLabel: assigned ? '已归入' : '未归入',
                  ),
                if (hasChildren && toggle != null)
                  SizedBox(
                    width: 30,
                    height: 44,
                    child: IconButton(
                      tooltip: collapsed ? '展开${node.name}' : '折叠${node.name}',
                      icon: Icon(
                        collapsed ? Icons.chevron_right : Icons.expand_more,
                      ),
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      onPressed: () => setState(toggleFold),
                    ),
                  )
                else if (hasChildren)
                  Icon(
                    collapsed ? Icons.chevron_right : Icons.expand_more,
                    color: colors.onSurfaceVariant,
                    size: 18,
                  ),
                if (widget.onEditNode != null)
                  SizedBox(
                    width: 34,
                    height: 44,
                    child: IconButton(
                      iconSize: 19,
                      padding: EdgeInsets.zero,
                      tooltip: '编辑${node.name}',
                      color: colors.onSurfaceVariant,
                      onPressed: edit,
                      icon: const Icon(Icons.more_vert),
                    ),
                  ),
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
    final colors = ColorScheme.of(context);
    if (layout == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('还没有本地 UP 主分类'),
            if (widget.onCreateRoot case final create?)
              TextButton(onPressed: create, child: const Text('新增一级分类')),
          ],
        ),
      );
    }
    final visible = [
      for (final id in layout.nodes.keys)
        if (!layout.ancestors[id]!.any(_collapsed.contains)) id,
    ];
    final focusedId = _highlight;
    final highlightedPath = focusedId == null
        ? const <int>{}
        : {...layout.ancestors[focusedId]!, focusedId};
    final links = [
      for (final childId in visible)
        if (layout.ancestors[childId]!.lastOrNull case final parentId?)
          (
            parentId: parentId,
            childId: childId,
            start: layout.positions[parentId]!.centerRight,
            end: layout.positions[childId]!.centerLeft,
            highlighted: highlightedPath.contains(childId),
          ),
    ];
    return Column(
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('本地分类树'),
            if (widget.onCreateRoot case final create?)
              IconButton(
                tooltip: '新增一级分类',
                onPressed: create,
                icon: const Icon(Icons.create_new_folder_outlined),
              ),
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
            return ColoredBox(
              color: colors.surfaceContainerLow,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggleMembership == null
                    ? widget.onCreateRoot
                    : null,
                child: InteractiveViewer(
                  constrained: false,
                  alignment: Alignment.topLeft,
                  minScale: bounds.minScale,
                  maxScale: CameraBounds.maxScale,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  transformationController: _transform,
                  child: SizedBox.fromSize(
                    size: layout.size,
                    child: RepaintBoundary(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                key: const ValueKey('follow-category-links'),
                                painter: CategoryTreeLinkPainter(
                                  links: links,
                                  color: colors.outline,
                                  highlightColor: colors.primary,
                                ),
                              ),
                            ),
                          ),
                          for (final id in visible)
                            Positioned.fromRect(
                              key: ValueKey(id),
                              rect: layout.positions[id]!,
                              child: _node(context, layout.nodes[id]!),
                            ),
                        ],
                      ),
                    ),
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
