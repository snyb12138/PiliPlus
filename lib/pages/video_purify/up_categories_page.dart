import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/dialog/export_import.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/http/black.dart';
import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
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

Future<void> _editCategory(
  BuildContext context, {
  UpCategory? category,
  UpCategory? parent,
}) async {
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
        title: Text(
          category != null
              ? '重命名分类'
              : parent == null
              ? '新建一级分类'
              : '在「${parent.name}」下添加子分类',
        ),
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
          ? state.create(name, parentId: parent?.id)
          : state.rename(category.id, name),
    );
  }
}

Future<bool> _deleteCategory(BuildContext context, UpCategory category) async {
  final confirmed = await showConfirmDialog(
    context: context,
    title: Text('删除「${category.name}」？'),
    content: Text(
      category.children.isEmpty
          ? '只会移除这个分类及其归属，不会解除屏蔽或取消关注。'
          : '会同时删除下属分类及其归属。其他分类中的成员、关注和屏蔽状态不受影响。',
    ),
  );
  return confirmed && await _update((state) => state.delete(category.id));
}

Future<void> showUpCategoryPicker(
  BuildContext context, {
  required int mid,
  String? name,
}) async {
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('归类 UP 主'),
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name?.isNotEmpty == true ? '$name · UID $mid' : 'UID $mid'),
            const Text('点分类名称即加入，再点一次移出；箭头用于展开或折叠。'),
            const SizedBox(height: 8),
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.45,
              child: ValueListenableBuilder(
                valueListenable: UpCategoryStore.state,
                builder: (context, state, _) => _CategoryTree(
                  roots: state.categories,
                  checked: state.memberships(mid),
                  onTap: (category) {
                    _update(
                      (state) => state.toggleMembership(category.id, mid, name),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _editCategory(context),
          child: const Text('新建一级分类'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('完成'),
        ),
      ],
    ),
  );
}

Future<void> showUpCategoryCanvasPicker(
  BuildContext context, {
  required int mid,
  String? name,
}) async {
  final selected = {...UpCategoryStore.state.value.memberships(mid)};
  var saving = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => PopScope(
        canPop: !saving,
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          child: SizedBox(
            width: 920,
            height: MediaQuery.sizeOf(context).height * 0.80,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  title: const Text('归类 UP 主'),
                  subtitle: Text(
                    '${name?.isNotEmpty == true ? '$name · ' : ''}UID $mid'
                    '\n点节点勾选，点箭头展开或折叠；可多选',
                  ),
                  isThreeLine: true,
                ),
                const Divider(height: 1),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: saving,
                    child: ValueListenableBuilder<UpCategories>(
                      valueListenable: UpCategoryStore.state,
                      builder: (context, data, _) => FollowCategoryCanvas(
                        data: data,
                        focus: null,
                        selectedCategoryIds: selected,
                        onToggleMembership: (id) => setDialogState(() {
                          if (!selected.add(id)) selected.remove(id);
                        }),
                        onCreateRoot: () => _editCategory(context),
                        onEditNode: (id) => _editCanvasCategory(context, id),
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: saving ? null : () => Navigator.pop(context),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: saving
                            ? null
                            : () async {
                                setDialogState(() => saving = true);
                                final saved = await _update(
                                  (state) => state.assign(mid, name, selected),
                                );
                                if (!context.mounted) return;
                                if (saved) {
                                  Navigator.pop(context);
                                } else {
                                  setDialogState(() => saving = false);
                                }
                              },
                        child: Text(saving ? '保存中…' : '完成'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _editCanvasCategory(BuildContext context, int id) async {
  final path = UpCategoryStore.state.value.pathTo(id);
  if (path == null) return;
  final category = path.last;
  final action = await showDialog<_CategoryAction>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(category.name),
      children: [
        if (path.length < UpCategories.maxDepth)
          ListTile(
            onTap: () => Navigator.pop(context, _CategoryAction.addChild),
            title: const Text('新建子分类'),
          ),
        ListTile(
          onTap: () => Navigator.pop(context, _CategoryAction.rename),
          title: const Text('重命名分类'),
        ),
        ListTile(
          onTap: () => Navigator.pop(context, _CategoryAction.delete),
          title: const Text('删除分类'),
        ),
      ],
    ),
  );
  if (!context.mounted || action == null) return;
  switch (action) {
    case _CategoryAction.addChild:
      await _editCategory(context, parent: category);
    case _CategoryAction.rename:
      await _editCategory(context, category: category);
    case _CategoryAction.delete:
      await _deleteCategory(context, category);
  }
}

enum _CategoryAction { addChild, rename, delete }

/// Both the chooser and the manager use the same expandable category tree.
class _CategoryTree extends StatefulWidget {
  const _CategoryTree({required this.roots, required this.onTap, this.checked});

  final List<UpCategory> roots;
  final ValueChanged<UpCategory> onTap;
  final Set<int>? checked;

  @override
  State<_CategoryTree> createState() => _CategoryTreeState();
}

class _CategoryTreeState extends State<_CategoryTree> {
  final _collapsed = <int>{};

  Iterable<({UpCategory category, int depth})> _visible(
    List<UpCategory> nodes, [
    int depth = 1,
  ]) sync* {
    for (final node in nodes) {
      yield (category: node, depth: depth);
      if (!_collapsed.contains(node.id)) {
        yield* _visible(node.children, depth + 1);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible(widget.roots).toList();
    if (rows.isEmpty) return const Center(child: Text('还没有分类，请先新建一级分类'));
    final checked = widget.checked;
    return ListView.builder(
      primary: false,
      padding: EdgeInsets.zero,
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final (:category, :depth) = rows[index];
        final expanded = !_collapsed.contains(category.id);
        final canAddChild = depth < UpCategories.maxDepth;
        void addChild() {
          setState(() => _collapsed.remove(category.id));
          _editCategory(context, parent: category);
        }

        return Padding(
          key: ValueKey(category.id),
          padding: EdgeInsetsDirectional.only(start: (depth - 1) * 16.0),
          child: ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 2),
            horizontalTitleGap: 4,
            leading: category.children.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Icon(Icons.folder_outlined, size: 20),
                  )
                : IconButton(
                    tooltip: expanded
                        ? '折叠${category.name}'
                        : '展开${category.name}',
                    onPressed: () => setState(() {
                      if (expanded) {
                        _collapsed.add(category.id);
                      } else {
                        _collapsed.remove(category.id);
                      }
                    }),
                    icon: Icon(
                      expanded ? Icons.expand_more : Icons.chevron_right,
                    ),
                  ),
            title: Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            selected: checked?.contains(category.id) ?? false,
            subtitle: checked == null
                ? Text('${category.members.length} 位直接成员')
                : null,
            onTap: () => widget.onTap(category),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (checked != null)
                  Checkbox(
                    value: checked.contains(category.id),
                    onChanged: (_) => widget.onTap(category),
                  ),
                if (checked == null && canAddChild)
                  IconButton(
                    tooltip: '添加子分类',
                    onPressed: addChild,
                    icon: const Icon(Icons.add, size: 20),
                  ),
                PopupMenuButton<_CategoryAction>(
                  tooltip: '编辑分类',
                  onSelected: (action) {
                    switch (action) {
                      case _CategoryAction.addChild:
                        addChild();
                      case _CategoryAction.rename:
                        _editCategory(context, category: category);
                      case _CategoryAction.delete:
                        _deleteCategory(context, category);
                    }
                  },
                  itemBuilder: (_) => [
                    if (checked != null && canAddChild)
                      const PopupMenuItem(
                        value: _CategoryAction.addChild,
                        child: Text('添加子分类'),
                      ),
                    const PopupMenuItem(
                      value: _CategoryAction.rename,
                      child: Text('重命名'),
                    ),
                    const PopupMenuItem(
                      value: _CategoryAction.delete,
                      child: Text('删除分类'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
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
      final path = widget.categoryId == null
          ? null
          : state.pathTo(widget.categoryId!);
      final category = path?.last;
      final isIndex = widget.categoryId == null;
      return SimpleScaffold(
        appBar: AppBar(
          title: Text(isIndex ? 'UP 主分类名单' : category?.name ?? '分类已删除'),
          actions: [
            if (isIndex)
              IconButton(
                tooltip: '新建一级分类',
                onPressed: () => _editCategory(context),
                icon: const Icon(Icons.add),
              ),
            if (category != null)
              IconButton(
                tooltip: '重命名分类',
                onPressed: () => _editCategory(context, category: category),
                icon: const Icon(Icons.edit_outlined),
              ),
            if (category != null)
              IconButton(
                tooltip: '删除分类',
                onPressed: () async {
                  if (await _deleteCategory(context, category) &&
                      context.mounted) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.delete_outline),
              ),
            IconButton(
              tooltip: isIndex ? '导出全部分类' : '导出此分类及其子分类',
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
                  title: Text('点击分类查看成员，＋号添加子分类'),
                  subtitle: Text('最多三级。分类不会改变关注或屏蔽状态。公开名单前请检查分类名称和成员。'),
                ),
              if (path != null)
                ListTile(
                  dense: true,
                  title: Text(path.map((e) => e.name).join(' › ')),
                  subtitle: const Text('仅显示此节点的直接成员'),
                ),
              Expanded(
                child: isIndex
                    ? _CategoryTree(
                        roots: state.categories,
                        onTap: (node) => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                _UpCategoriesPage(categoryId: node.id),
                          ),
                        ),
                      )
                    : _memberList(category),
              ),
            ],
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
