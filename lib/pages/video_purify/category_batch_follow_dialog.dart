import 'dart:async' show unawaited;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/user/up_category_batch_follow.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:material_ui/material_ui.dart';

class CategoryBatchFollowDialog extends StatefulWidget {
  const CategoryBatchFollowDialog({
    super.key,
    required this.account,
    required this.mids,
  });

  final Account account;
  final Set<int> mids;

  @override
  State<CategoryBatchFollowDialog> createState() =>
      _CategoryBatchFollowDialogState();
}

class _CategoryBatchFollowDialogState extends State<CategoryBatchFollowDialog> {
  CategoryFollowProgress _progress = (followed: 0, skipped: 0, failed: 0);
  bool _stopping = false;
  bool _done = false;

  bool _canContinue() =>
      mounted && !_stopping && identical(Accounts.main, widget.account);

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    await runCategoryBatchFollow(
      mids: widget.mids,
      canContinue: _canContinue,
      onProgress: (progress) {
        if (mounted) setState(() => _progress = progress);
      },
      follow: (mid) async {
        if (mid == widget.account.mid || GlobalData().blackMids.contains(mid)) {
          return CategoryFollowOutcome.skipped;
        }
        final relation = await UserHttp.userRelation(mid);
        if (!_canContinue()) return null;
        if (relation case Success(:final response)) {
          final attribute = response.attribute;
          if (attribute == null) return CategoryFollowOutcome.failed;
          if (attribute != 0 || response.special == 1) {
            return CategoryFollowOutcome.skipped;
          }
        } else {
          return CategoryFollowOutcome.failed;
        }
        final result = await VideoHttp.relationMod(mid: mid, act: 1, reSrc: 11);
        return result.isSuccess
            ? CategoryFollowOutcome.followed
            : CategoryFollowOutcome.failed;
      },
    );
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    final (:followed, :skipped, :failed) = _progress;
    final processed = followed + skipped + failed;
    final remaining = widget.mids.length - processed;
    final status = !identical(Accounts.main, widget.account)
        ? '登录账号已变更，未继续关注。'
        : _stopping
        ? _done
              ? '已停止批量关注。'
              : '等待当前请求结束…'
        : _done && remaining > 0
        ? '连续多次失败，已停止剩余请求。'
        : '已处理 $processed / ${widget.mids.length} 位 UP 主';
    return PopScope(
      canPop: _done,
      child: AlertDialog(
        title: Text(_done ? '批量关注结果' : '正在批量关注'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(status),
            if (!_done)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(
                  value: processed / widget.mids.length,
                ),
              ),
            Text('成功 $followed · 跳过 $skipped · 失败 $failed · 未处理 $remaining'),
            const Text('导入的分类已保存，不受关注结果影响。'),
          ],
        ),
        actions: [
          if (_done)
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('完成'),
            )
          else
            TextButton(
              onPressed: _stopping
                  ? null
                  : () => setState(() => _stopping = true),
              child: const Text('停止'),
            ),
        ],
      ),
    );
  }
}
