import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/export_import.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/http/black.dart';
import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/up_category_store.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

Future<bool> _update(UpCategories Function(UpCategories) operation) async {
  try {
    await UpCategoryStore.update(operation);
    return true;
  } on FormatException catch (error) {
    SmartDialog.showToast(error.message);
  } catch (_) {
    SmartDialog.showToast('分类保存失败，请重试');
  }
  return false;
}

Future<void> _editCategory(BuildContext context, [UpCategory? category]) async {
  final form = GlobalKey<FormState>();
  var text = category?.name ?? '';
  final name = await showDialog<String>(
    context: context,
    builder: (context) {
      void confirm() {
        if (form.currentState?.validate() == true) {
          Navigator.pop(context, text);
        }
      }

      return AlertDialog(
        title: Text(category == null ? '新建分类' : '重命名分类'),
        scrollable: true,
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: text,
            autofocus: true,
            decoration: const InputDecoration(labelText: '分类名'),
            onChanged: (value) => text = value,
            onFieldSubmitted: (_) => confirm(),
            validator: (value) =>
                UpCategories.normalizeName(value ?? '') == null
                ? '请输入 1–60 个字符，不可换行'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(onPressed: confirm, child: const Text('保存')),
        ],
      );
    },
  );
  if (name != null) {
    await _update(
      (state) => category == null
          ? state.create(name)
          : state.rename(category.id, name),
    );
  }
}

Future<void> showUpCategoryPicker(
  BuildContext context, {
  required int mid,
  String? name,
}) async {
  final selected = UpCategoryStore.state.value.memberships(mid);
  final ids = await showDialog<Set<int>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('归类 UP 主'),
        scrollable: true,
        content: SizedBox(
          width: 400,
          child: ValueListenableBuilder(
            valueListenable: UpCategoryStore.state,
            builder: (context, state, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name?.isNotEmpty == true ? '$name · UID $mid' : 'UID $mid',
                ),
                const Text('可多选；不会改变关注或屏蔽状态。'),
                if (state.categories.isEmpty) const Text('还没有分类，请先新建。'),
                for (final category in state.categories)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(category.name),
                    value: selected.contains(category.id),
                    onChanged: (value) => setState(() {
                      if (value == true) {
                        selected.add(category.id);
                      } else {
                        selected.remove(category.id);
                      }
                    }),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _editCategory(context),
            child: const Text('新建分类'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, selected),
            child: const Text('保存归类'),
          ),
        ],
      ),
    ),
  );
  if (ids == null) return;
  if (await _update((state) => state.assign(mid, name, ids))) {
    SmartDialog.showToast('归类已保存');
  }
}

void openUpCategories(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const _UpCategoriesPage()));

class _UpCategoriesPage extends StatefulWidget {
  const _UpCategoriesPage({this.categoryId});

  final int? categoryId;

  @override
  State<_UpCategoriesPage> createState() => _UpCategoriesPageState();
}

class _UpCategoriesPageState extends State<_UpCategoriesPage> {
  bool _exporting = false;

  Future<void> _export(UpCategories state) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final online = await BlackHttp.collectOnlineBlackMids();
      if (!mounted) return;
      final json = state.encodeExport(
        categoryId: widget.categoryId,
        localBlocked: GlobalData().blackMids,
        onlineBlocked: online,
        now: DateTime.now(),
      );
      exportToLocalFile(
        onExport: () => json,
        localFileName: () => 'up_categories',
      );
    } catch (error) {
      if (mounted) SmartDialog.showToast('分类导出失败：$error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _deleteCategory(UpCategory category) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text('删除「${category.name}」？'),
      content: const Text('只会移除这一分类及其归属，不会解除屏蔽或取消关注。'),
    );
    if (confirmed && await _update((state) => state.delete(category.id))) {
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _removeMember(
    UpCategory category,
    UpCategoryMember member,
  ) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text('将 ${member.name ?? member.mid} 移出此分类？'),
      content: const Text('不影响其他分类和屏蔽状态。'),
    );
    if (confirmed) {
      await _update((state) => state.removeMember(category.id, member.mid));
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: UpCategoryStore.state,
    builder: (context, state, _) {
      final category = state.categories
          .where((e) => e.id == widget.categoryId)
          .firstOrNull;
      final isIndex = widget.categoryId == null;
      return SimpleScaffold(
        appBar: AppBar(
          title: Text(isIndex ? 'UP 主分类名单' : category?.name ?? '分类已删除'),
          actions: [
            if (isIndex)
              IconButton(
                tooltip: '新建分类',
                onPressed: () => _editCategory(context),
                icon: const Icon(Icons.add),
              ),
            if (category != null)
              IconButton(
                tooltip: '重命名分类',
                onPressed: () => _editCategory(context, category),
                icon: const Icon(Icons.edit_outlined),
              ),
            if (category != null)
              IconButton(
                tooltip: '删除分类',
                onPressed: () => _deleteCategory(category),
                icon: const Icon(Icons.delete_outline),
              ),
            IconButton(
              tooltip: isIndex ? '导出全部分类' : '导出此分类',
              onPressed:
                  _exporting ||
                      (isIndex ? state.categories.isEmpty : category == null)
                  ? null
                  : () => _export(state),
              icon: const Icon(Icons.file_download_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_exporting) const LinearProgressIndicator(),
              if (isIndex)
                const ListTile(
                  title: Text('分类不会改变关注或屏蔽状态'),
                  subtitle: Text('导出包含已屏蔽与未屏蔽成员。公开前请检查分类名称和成员。'),
                ),
              Expanded(
                child: isIndex
                    ? _categoryList(state.categories)
                    : _memberList(category),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _categoryList(List<UpCategory> categories) => categories.isEmpty
      ? const Center(child: Text('请新建分类，再从 UP 主主页添加成员'))
      : ListView.builder(
          itemCount: categories.length,
          itemBuilder: (context, index) {
            final category = categories[index];
            return ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(category.name),
              subtitle: Text('${category.members.length} 位 UP 主'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _UpCategoriesPage(categoryId: category.id),
                ),
              ),
            );
          },
        );

  Widget _memberList(UpCategory? category) =>
      category == null || category.members.isEmpty
      ? const Center(child: Text('此分类没有成员'))
      : ListView.builder(
          itemCount: category.members.length,
          itemBuilder: (context, index) {
            final member = category.members[index];
            return ListTile(
              title: Text(member.name ?? 'UID ${member.mid}'),
              subtitle: member.name == null ? null : Text('UID ${member.mid}'),
              onTap: () => Get.toNamed('/member?mid=${member.mid}'),
              trailing: IconButton(
                tooltip: '移出此分类',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => _removeMember(category, member),
              ),
            );
          },
        );
}
