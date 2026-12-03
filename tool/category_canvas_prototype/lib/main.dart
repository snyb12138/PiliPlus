import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:graphview/GraphView.dart';

import 'camera.dart';
import 'demo_tree.dart';

void main() => runApp(const MaterialApp(home: CanvasPrototype()));

class CanvasPrototype extends StatefulWidget {
  const CanvasPrototype({super.key});
  @override
  State<CanvasPrototype> createState() => _CanvasPrototypeState();
}

class _CanvasPrototypeState extends State<CanvasPrototype> {
  final _transform = TransformationController();
  final _sceneKey = GlobalKey();
  final _nodeKeys = {for (final id in categories.keys) id: GlobalKey()};
  final _layout = DemoLayout();
  final _collapsed = <String>{};
  late Graph _graph = _layout.visible(_collapsed);
  CameraBounds? _bounds;
  bool _useGraph = false, _correcting = false;
  String? _highlight;
  int _focusRequest = 0;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_clamp);
  }

  @override
  void dispose() {
    _transform.removeListener(_clamp);
    _transform.dispose();
    super.dispose();
  }

  Camera get _camera {
    final m = _transform.value;
    return (scale: m.entry(0, 0), x: m.entry(0, 3), y: m.entry(1, 3));
  }

  void _apply(Camera camera) {
    final previous = _camera;
    if ((previous.scale - camera.scale).abs() < 0.000001 &&
        (previous.x - camera.x).abs() < 0.00001 &&
        (previous.y - camera.y).abs() < 0.00001)
      return;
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

  CameraBounds _updateBounds(Size size) {
    final previous = _bounds;
    if (previous != null &&
        previous.width == size.width &&
        previous.height == size.height) {
      return previous;
    }
    final bounds = CameraBounds(
      width: size.width,
      height: size.height,
      sceneWidth: _layout.size.width,
      sceneHeight: _layout.size.height,
    );
    final oldCamera = _camera;
    _bounds = bounds;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _bounds != bounds) return;
      final camera = previous == null
          ? bounds.overview
          : bounds.resizeFrom(previous, oldCamera);
      _apply(camera);
      final dx = CameraBounds.axisRange(
        size.width,
        _layout.size.width * camera.scale,
      );
      final dy = CameraBounds.axisRange(
        size.height,
        _layout.size.height * camera.scale,
      );
      debugPrint(
        'canvas viewport=$size scene=${_layout.size} min=${bounds.minScale} '
        'max=${CameraBounds.maxScale} xBounds=$dx yBounds=$dy camera=$_camera',
      );
    });
    return bounds;
  }

  void _overview() {
    _focusRequest++;
    if (_useGraph && _collapsed.isNotEmpty) {
      setState(() {
        _collapsed.clear();
        _graph = _layout.visible(_collapsed);
      });
    }
    if (_bounds case final bounds?) _apply(bounds.overview);
  }

  void _zoom(double ratio) {
    final bounds = _bounds;
    if (bounds == null) return;
    final p = _transform.toScene(Offset(bounds.width / 2, bounds.height / 2));
    _apply(bounds.focus(p.dx, p.dy, _camera.scale * ratio));
  }

  void _toggle(String id) {
    _focusRequest++;
    setState(() {
      _highlight = id;
      if (hasChildren(id)) {
        if (!_collapsed.add(id)) _collapsed.remove(id);
        _graph = _layout.visible(_collapsed);
      }
    });
  }

  void _focusUser(int uid) {
    final id = demoUsers[uid]!.$2;
    final request = ++_focusRequest;
    setState(() {
      _useGraph = true;
      _highlight = id;
      _collapsed.removeAll(ancestorsOf(id));
      _graph = _layout.visible(_collapsed);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || request != _focusRequest) return;
      final scene = _sceneKey.currentContext?.findRenderObject();
      final target = _nodeKeys[id]!.currentContext?.findRenderObject();
      final bounds = _bounds;
      if (scene is! RenderBox ||
          target is! RenderBox ||
          !target.hasSize ||
          bounds == null) {
        debugPrint('locate failed: uid=$uid node=$id not laid out');
        return;
      }
      // The ancestor coordinate space is the untransformed scene.
      final center = target.localToGlobal(
        target.size.center(Offset.zero),
        ancestor: scene,
      );
      _apply(bounds.focus(center.dx, center.dy, math.max(1.0, _camera.scale)));
      debugPrint('locate uid=$uid node=$id scene=$center camera=$_camera');
    });
  }

  Widget _node(BuildContext context, Node node) {
    final id = node.key!.value as String;
    if (!categories.containsKey(id)) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return SizedBox.fromSize(
      key: _nodeKeys[id],
      size: tileSize,
      child: Material(
        color: _highlight == id ? colors.primaryContainer : colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: _highlight == id ? colors.primary : colors.outline,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          key: ValueKey('node-$id'),
          onTap: () => _toggle(id),
          borderRadius: BorderRadius.circular(8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(categories[id]!.$1),
              if (hasChildren(id))
                Icon(
                  _collapsed.contains(id)
                      ? Icons.chevron_right
                      : Icons.expand_more,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _viewer() => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      final bounds = _updateBounds(size);
      return Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            key: const ValueKey('outer-viewer'),
            constrained: false,
            alignment: Alignment.topLeft,
            panEnabled: true,
            scaleEnabled: true,
            minScale: bounds.minScale,
            maxScale: CameraBounds.maxScale,
            // The controller clamps both gesture updates and inertia.
            boundaryMargin: const EdgeInsets.all(double.infinity),
            transformationController: _transform,
            onInteractionUpdate: (_) => _clamp(),
            child: SizedBox.fromSize(
              key: _sceneKey,
              size: _layout.size,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                child: _useGraph
                    // .builder would add a second viewer.
                    ? GraphView(
                        graph: _graph,
                        algorithm: _layout.algorithm,
                        animated: false,
                        builder: (node) => _node(context, node),
                      )
                    : Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outline,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Text('占位画布 · 拖动 / 双指缩放'),
                      ),
              ),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: _transform,
                builder: (_, _, _) => Text(
                  '${size.width.toStringAsFixed(0)} × ${size.height.toStringAsFixed(0)}'
                  '   缩放 ${_camera.scale.toStringAsFixed(2)}   最小 ${bounds.minScale.toStringAsFixed(2)}'
                  '   平移 ${_camera.x.toStringAsFixed(0)}, ${_camera.y.toStringAsFixed(0)}',
                  key: const ValueKey('metrics'),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _demoUserList() => Wrap(
    spacing: 6,
    children: [
      for (final entry in demoUsers.entries)
        TextButton(
          key: ValueKey('uid-${entry.key}'),
          onPressed: () => _focusUser(entry.key),
          child: Text(entry.value.$1),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('分类树 · 只读原型')),
    body: SafeArea(
      child: Column(
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              ChoiceChip(
                key: const ValueKey('placeholder-mode'),
                label: const Text('占位画布'),
                selected: !_useGraph,
                onSelected: (_) => setState(() {
                  _focusRequest++;
                  _useGraph = false;
                }),
              ),
              ChoiceChip(
                key: const ValueKey('graph-mode'),
                label: const Text('GraphView'),
                selected: _useGraph,
                onSelected: (_) => setState(() => _useGraph = true),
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 720;
                return Flex(
                  direction: wide ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: wide ? 144 : null, child: _demoUserList()),
                    Expanded(child: _viewer()),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
