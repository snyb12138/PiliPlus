import 'package:PiliPlus/models/user/jm_reading_list.dart';
import 'package:PiliPlus/utils/jm_reading_list_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

class JmTitleReview extends StatefulWidget {
  const JmTitleReview({
    super.key,
    required this.initial,
    this.original,
    this.source,
    this.allowClipboard = false,
  });

  final String initial;
  final String? original;
  final JmCommentSource? source;
  final bool allowClipboard;

  @override
  State<JmTitleReview> createState() => _JmTitleReviewState();
}

class _JmTitleReviewState extends State<JmTitleReview> {
  late final _input = TextEditingController(text: widget.initial);
  bool _saving = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text;
      if (text == null || text.trim().isEmpty) {
        SmartDialog.showToast('剪贴板中没有文本');
        return;
      }
      _input.text = text.trim();
    } catch (_) {
      if (mounted) SmartDialog.showToast('无法读取剪贴板');
    }
  }

  Future<void> _save(String title) async {
    setState(() => _saving = true);
    try {
      final added = await JmReadingListStore.addTitle(
        title,
        source: widget.source,
      );
      if (!mounted) return;
      if (added) Navigator.pop(context);
      SmartDialog.showToast(added ? '已加入待阅读名单' : '名单已满，无法添加');
    } catch (_) {
      if (mounted) SmartDialog.showToast('保存失败，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('确认漫画名'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.original case final original?) ...[
            SelectableText(original),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _input,
            enabled: !_saving,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: '漫画名',
              helperText: widget.allowClipboard
                  ? '可直接编辑，或从网页复制后粘贴。'
                  : '核对原文后再添加，可编辑候选名称。',
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      if (widget.allowClipboard)
        TextButton(onPressed: _saving ? null : _paste, child: const Text('粘贴')),
      ValueListenableBuilder(
        valueListenable: _input,
        builder: (context, value, _) {
          final title = JmReadingList.normalizeTitle(value.text);
          return Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: title == null
                    ? null
                    : () => Clipboard.setData(ClipboardData(text: title)),
                child: const Text('复制'),
              ),
              FilledButton(
                onPressed: _saving || title == null ? null : () => _save(title),
                child: const Text('加入待阅读名单'),
              ),
            ],
          );
        },
      ),
    ],
  );
}
