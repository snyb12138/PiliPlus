import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/dialog/jm_title_review.dart';
import 'package:PiliPlus/main.dart' show webViewEnvironment;
import 'package:PiliPlus/models/user/jm_reading_list.dart';
import 'package:PiliPlus/pages/video/widgets/player_image_search_diagnostics.dart';
import 'package:PiliPlus/pages/video/widgets/player_image_search_handoff.dart';
import 'package:PiliPlus/pages/video/widgets/player_image_search_policy.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

const _fullFrame = Rect.fromLTWH(0, 0, 1, 1);

class PlayerImageSearchCropPage extends StatefulWidget {
  const PlayerImageSearchCropPage({super.key, required this.frame});

  final ui.Image frame;

  @override
  State<PlayerImageSearchCropPage> createState() => _CropPageState();
}

class _CropPageState extends State<PlayerImageSearchCropPage> {
  Rect _crop = _fullFrame;
  Rect _previousCrop = _fullFrame;
  Offset? _start;
  bool _encoding = false;

  Offset _normalized(Offset point, Size size) => Offset(
    (point.dx / size.width).clamp(0.0, 1.0),
    (point.dy / size.height).clamp(0.0, 1.0),
  );

  Future<void> _confirm() async {
    if (_encoding || _start != null) return;
    final frame = widget.frame;
    final crop = imageSearchCropPixels(
      left: _crop.left,
      top: _crop.top,
      right: _crop.right,
      bottom: _crop.bottom,
      width: frame.width,
      height: frame.height,
    );
    if (crop == null) return;
    final (:width, :height) = imageSearchOutputSize(
      crop.right - crop.left,
      crop.bottom - crop.top,
    );
    setState(() => _encoding = true);
    ui.Picture? picture;
    ui.Image? cropped;
    try {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        frame,
        Rect.fromLTRB(
          crop.left.toDouble(),
          crop.top.toDouble(),
          crop.right.toDouble(),
          crop.bottom.toDouble(),
        ),
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..filterQuality = FilterQuality.medium,
      );
      picture = recorder.endRecording();
      cropped = await picture.toImage(width, height);
      final bytes = await cropped.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (bytes == null) {
        _message('无法生成裁剪图，请重试');
      } else {
        Navigator.of(context).pop<Uint8List>(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      }
    } catch (error) {
      debugPrint('Player image crop: ${error.runtimeType}');
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        _message('无法生成裁剪图，请重试');
      }
    } finally {
      cropped?.dispose();
      picture?.dispose();
      if (mounted) setState(() => _encoding = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('裁剪视频画面'),
      actions: [
        TextButton(
          onPressed: _encoding || _start != null
              ? null
              : () => setState(() => _crop = _fullFrame),
          child: const Text('还原'),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final frame = widget.frame;
                final scale = math.min(
                  constraints.maxWidth / frame.width,
                  constraints.maxHeight / frame.height,
                );
                final size = Size(frame.width * scale, frame.height * scale);
                if (size.isEmpty) return const SizedBox.shrink();
                return Center(
                  child: SizedBox.fromSize(
                    size: size,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onPanStart: _encoding
                          ? null
                          : (details) => setState(() {
                              _previousCrop = _crop;
                              _start = _normalized(details.localPosition, size);
                            }),
                      onPanUpdate: _encoding
                          ? null
                          : (details) {
                              final start = _start;
                              if (start == null) return;
                              final end = _normalized(
                                details.localPosition,
                                size,
                              );
                              setState(
                                () => _crop = Rect.fromPoints(start, end),
                              );
                            },
                      onPanEnd: (_) => setState(() {
                        _start = null;
                        if (_crop.width * size.width < 12 ||
                            _crop.height * size.height < 12) {
                          _crop = _previousCrop;
                        }
                      }),
                      onPanCancel: () {
                        if (_start == null) return;
                        setState(() {
                          _start = null;
                          _crop = _previousCrop;
                        });
                      },
                      child: CustomPaint(
                        foregroundPainter: _CropOverlay(_crop),
                        child: RawImage(image: frame, fit: BoxFit.fill),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('拖动框选要搜索的画面，可重新框选或还原。'),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FilledButton(
              onPressed: _encoding || _start != null ? null : _confirm,
              child: Text(_encoding ? '正在生成裁剪图…' : '使用此截图'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CropOverlay extends CustomPainter {
  const _CropOverlay(this.crop);

  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    if (crop == _fullFrame) return;
    final selection = Rect.fromLTWH(
      crop.left * size.width,
      crop.top * size.height,
      crop.width * size.width,
      crop.height * size.height,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(selection),
      Paint()..color = Colors.black54,
    );
    canvas.drawRect(
      selection,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_CropOverlay oldDelegate) => oldDelegate.crop != crop;
}

class PlayerImageSearchWebPage extends StatefulWidget {
  const PlayerImageSearchWebPage({super.key, required this.image});

  final Uint8List image;

  @override
  State<PlayerImageSearchWebPage> createState() => _SearchWebPageState();
}

class _SearchWebPageState extends State<PlayerImageSearchWebPage> {
  bool _saving = false;
  InAppWebViewController? _controller;
  bool _homeReady = false;
  bool _attaching = false;
  bool _attached = false;
  bool _diagnosticsActive = false;
  bool _diagnosticsBusy = false;
  bool _reviewingTitle = false;

  bool _isHome(WebUri? url) {
    final uri = url?.uriValue;
    return uri != null &&
        isImageSearchOrigin(uri) &&
        (uri.path == '/' || uri.path.isEmpty);
  }

  void _onLoadStop(InAppWebViewController controller, WebUri? url) {
    if (!mounted) return;
    // SOUTUBot may start uploading immediately when the file input changes.
    // Loading the page only enables the button, and never passes image bytes.
    setState(() => _homeReady = _isHome(url));
  }

  Future<void> _sendCrop() async {
    final controller = _controller;
    if (controller == null ||
        !_homeReady ||
        _attaching ||
        _attached ||
        _diagnosticsBusy) {
      return;
    }
    setState(() => _attaching = true);
    try {
      if (!_isHome(await controller.getUrl()) || !mounted || !_homeReady)
        return;
      final source = imageSearchHandoffScript(widget.image);
      if (source == null) {
        _message('无法带入此图片，可保存裁剪图后在网页中选取。');
        return;
      }
      final result = await controller.evaluateJavascript(source: source);
      if (mounted) {
        if (result == true || result == 'true') {
          setState(() => _attached = true);
        } else {
          _message('未能带入图片，请使用网页中已有的图片，或保存裁剪图后手动选择。');
        }
      }
    } catch (error) {
      debugPrint('Player image search handoff: ${error.runtimeType}');
      if (mounted) _message('未能带入图片，可保存裁剪图后手动选择。');
    } finally {
      if (mounted) setState(() => _attaching = false);
    }
  }

  Future<void> _runDiagnostics(_SearchDiagnosticAction action) async {
    final controller = _controller;
    if (controller == null || _diagnosticsBusy) return;
    setState(() => _diagnosticsBusy = true);
    try {
      switch (action) {
        case _SearchDiagnosticAction.start:
          final ready = await controller.evaluateJavascript(
            source: imageSearchDiagnosticsStart,
          );
          if (!mounted) return;
          setState(() => _diagnosticsActive = ready == true || ready == 'true');
          _message(_diagnosticsActive ? '测速已开启，请开始一次新搜索。' : '请等搜图首页加载完成再开启测速。');
        case _SearchDiagnosticAction.read:
          final result = await controller.evaluateJavascript(
            source: imageSearchDiagnosticsRead,
          );
          if (!mounted) return;
          final report = imageSearchDiagnosticsReport(result);
          if (report == null) {
            setState(() => _diagnosticsActive = false);
            _message('当前没有测速记录，可返回搜图首页再试。');
          } else {
            await showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('搜图测速诊断'),
                content: SingleChildScrollView(child: SelectableText(report)),
                actions: [
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: report));
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                      if (mounted) _message('已复制测速数据');
                    },
                    child: const Text('复制测速数据'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            );
          }
        case _SearchDiagnosticAction.stop:
          await controller.evaluateJavascript(
            source: imageSearchDiagnosticsStop,
          );
          if (!mounted) return;
          setState(() => _diagnosticsActive = false);
          _message('测速已关闭，当前记录已清除。');
      }
    } catch (error) {
      debugPrint('Player image search diagnostics: ${error.runtimeType}');
      if (mounted) _message('无法切换或读取测速诊断。');
    } finally {
      if (mounted) setState(() => _diagnosticsBusy = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ImageUtils.saveByteImg(
        bytes: widget.image,
        fileName: 'PiliPlus-search-${DateTime.now().millisecondsSinceEpoch}',
      );
    } catch (error) {
      debugPrint('Player image search save: ${error.runtimeType}');
      if (mounted) _message('无法保存裁剪图');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openBrowser() async {
    try {
      if (await launchUrl(
        playerImageSearchUri,
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (error) {
      debugPrint('Player image search browser: ${error.runtimeType}');
    }
    if (mounted) _message('无法打开系统浏览器');
  }

  Future<void> _reviewTitle() async {
    if (_reviewingTitle) return;
    setState(() => _reviewingTitle = true);
    String? selected;
    try {
      final controller = _controller;
      if (controller != null &&
          isImageSearchOrigin((await controller.getUrl())?.uriValue)) {
        selected = imageSearchSelection(
          await controller.evaluateJavascript(
            source: imageSearchSelectionScript,
          ),
        );
      }
    } catch (_) {
      // A desktop native selection may disappear when the toolbar gains focus.
      // The editor still supports explicitly pasting a copied title.
    }
    try {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => JmTitleReview(
          initial: JmReadingList.normalizeTitle(selected ?? '') ?? '',
          allowClipboard: true,
        ),
      );
    } finally {
      if (mounted) setState(() => _reviewingTitle = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('以图找来源'),
      actions: [
        IconButton(
          tooltip: '自由复制漫画名 / 加入待阅读名单',
          icon: const Icon(Icons.playlist_add),
          onPressed: _reviewingTitle ? null : _reviewTitle,
        ),
        IconButton(
          tooltip: '保存裁剪图',
          icon: const Icon(Icons.save_alt),
          onPressed: _saving ? null : _save,
        ),
        IconButton(
          tooltip: '用系统浏览器打开',
          icon: const Icon(Icons.open_in_new),
          onPressed: _openBrowser,
        ),
        PopupMenuButton<_SearchDiagnosticAction>(
          tooltip: '搜图测速诊断（临时）',
          icon: Icon(_diagnosticsActive ? Icons.speed : Icons.timer_outlined),
          enabled: _controller != null && !_diagnosticsBusy && !_attaching,
          onSelected: _runDiagnostics,
          itemBuilder: (_) => [
            if (!_diagnosticsActive)
              const PopupMenuItem(
                value: _SearchDiagnosticAction.start,
                child: Text('开启测速'),
              )
            else ...[
              const PopupMenuItem(
                value: _SearchDiagnosticAction.read,
                child: Text('查看测速结果'),
              ),
              const PopupMenuItem(
                value: _SearchDiagnosticAction.stop,
                child: Text('关闭并清除测速'),
              ),
            ],
          ],
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (!_attached)
            ListTile(
              leading: SizedBox(
                width: 66,
                child: Image.memory(
                  widget.image,
                  fit: BoxFit.contain,
                  cacheWidth: 165,
                ),
              ),
              title: const Text('本次裁剪图'),
              subtitle: const Text('点击后将截图交给 SOUTUBot 搜索。'),
              trailing: FilledButton(
                onPressed: _homeReady && !_attaching && !_diagnosticsBusy
                    ? _sendCrop
                    : null,
                child: Text(_attaching ? '正在带图…' : '开始搜索'),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text('已带入裁剪图。若网页未自动搜索，请使用网页的「开始搜索」。'),
            ),
          Expanded(
            child: Platform.isWindows && webViewEnvironment == null
                ? const Center(child: Text('未找到 WebView2，可用右上角按钮打开系统浏览器。'))
                : InAppWebView(
                    webViewEnvironment: webViewEnvironment,
                    onWebViewCreated: (controller) {
                      if (mounted) setState(() => _controller = controller);
                    },
                    onLoadStart: (_, _) {
                      if (mounted && (_homeReady || _diagnosticsActive)) {
                        setState(() {
                          _homeReady = false;
                          _diagnosticsActive = false;
                        });
                      }
                    },
                    onLoadStop: _onLoadStop,
                    initialUrlRequest: URLRequest(
                      url: WebUri.uri(playerImageSearchUri),
                    ),
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      useShouldOverrideUrlLoading: true,
                      allowFileAccess: false,
                      geolocationEnabled: false,
                      mixedContentMode: .MIXED_CONTENT_NEVER_ALLOW,
                    ),
                    shouldOverrideUrlLoading: (_, action) async =>
                        !action.isForMainFrame ||
                            isImageSearchOrigin(action.request.url?.uriValue)
                        ? .ALLOW
                        : .CANCEL,
                    onPermissionRequest: (_, request) async =>
                        PermissionResponse(
                          resources: request.resources,
                          action: .DENY,
                        ),
                  ),
          ),
        ],
      ),
    ),
  );
}

enum _SearchDiagnosticAction { start, read, stop }
