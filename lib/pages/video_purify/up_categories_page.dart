import 'dart:convert' show utf8;

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/http/black.dart';
import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
import 'package:PiliPlus/pages/video_purify/category_batch_follow_dialog.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/storage_utils.dart';
import 'package:PiliPlus/utils/up_category_store.dart';
import 'package:file_picker/file_picker.dart';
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
  await _showUpCategoryCanvasPicker(context, mid: mid, name: name);
}

Future<Set<int>?> pickUpCategoriesForFollow(
  BuildContext context, {
  required int mid,
  String? name,
}) =>
    _showUpCategoryCanvasPicker(context, mid: mid, name: name, forFollow: true);

Future<Set<int>?> _showUpCategoryCanvasPicker(
  BuildContext context, {
  required int mid,
  String? name,
  bool forFollow = false,
}) {
  final selected = {...UpCategoryStore.state.value.memberships(mid)};
  var saving = false;
  return showDialog<Set<int>>(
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
                  title: Text(forFollow ? '关注并归类' : '归类 UP 主'),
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
                                if (forFollow) {
                                  Navigator.pop(
                                    context,
                                    Set<int>.unmodifiable(selected),
                                  );
                                  return;
                                }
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
                        child: Text(
                          forFollow
                              ? selected.isEmpty
                                    ? '仅关注'
                                    : '关注并归类'
                              : saving
                              ? '保存中…'
                              : '完成',
                        ),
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
  const _CategoryTree({
    required this.roots,
    required this.onTap,
    this.checked,
    this.editable = true,
  });

  final List<UpCategory> roots;
  final ValueChanged<UpCategory> onTap;
  final Set<int>? checked;
  final bool editable;

  @override
  State<_CategoryTree> createState() => _CategoryTreeState();
}

class _CategoryTreeState extends State<_CategoryTree> {
  final _collapsed = <int>{};

  Iterable<({UpCategory category, int depth, bool included})> _visible(
    List<UpCategory> nodes, [
    int depth = 1,
    bool included = false,
  ]) sync* {
    for (final node in nodes) {
      yield (category: node, depth: depth, included: included);
      if (!_collapsed.contains(node.id)) {
        yield* _visible(
          node.children,
          depth + 1,
          included ||
              (!widget.editable &&
                  (widget.checked?.contains(node.id) ?? false)),
        );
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
        final (:category, :depth, :included) = rows[index];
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
            selected: included || (checked?.contains(category.id) ?? false),
            subtitle: included
                ? const Text('已随上级分类选中')
                : checked == null || !widget.editable
                ? Text('${category.members.length} 位直接成员')
                : null,
            onTap: included ? null : () => widget.onTap(category),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (checked != null)
                  Checkbox(
                    value: included || checked.contains(category.id),
                    onChanged: included ? null : (_) => widget.onTap(category),
                  ),
                if (widget.editable && checked == null && canAddChild)
                  IconButton(
                    tooltip: '添加子分类',
                    onPressed: addChild,
                    icon: const Icon(Icons.add, size: 20),
                  ),
                if (widget.editable)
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

typedef _TransferSelection = ({Set<int> ids, bool merge, bool follow});

Future<_TransferSelection?> _selectTransferCategories(
  BuildContext context,
  UpCategories data, {
  required bool importing,
  int? initialId,
  bool canFollow = false,
}) {
  final selected = <int>{?initialId};
  var merge = true;
  var follow = false;
  return showDialog<_TransferSelection>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final count = importing && canFollow
            ? data.selectedMemberIds(selected).length
            : 0;
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          child: SizedBox(
            width: 540,
            height: MediaQuery.sizeOf(context).height * 0.87,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  title: Text(importing ? '选择要导入的分类' : '选择要导出的分类'),
                  subtitle: Text(
                    importing
                        ? '选中上级会包含其全部子分类。默认只导入分类。'
                        : '选中上级会包含其全部子分类。单选子分类时，上级只保留路径。',
                  ),
                  trailing: TextButton(
                    onPressed: () => setDialogState(() {
                      final all = data.categories.every(
                        (node) => selected.contains(node.id),
                      );
                      selected.clear();
                      if (!all) {
                        selected.addAll(data.categories.map((node) => node.id));
                      }
                    }),
                    child: const Text('全选／清空'),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: _CategoryTree(
                    roots: data.categories,
                    checked: selected,
                    editable: false,
                    onTap: (node) => setDialogState(() {
                      if (!selected.add(node.id)) selected.remove(node.id);
                    }),
                  ),
                ),
                if (importing) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    dense: true,
                    title: const Text('与已有分类去重合并'),
                    subtitle: Text(
                      merge ? '同路径合并，成员按 UID 去重' : '另建副本，同名自动加「导入」后缀',
                    ),
                    value: merge,
                    onChanged: (value) => setDialogState(() => merge = value),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('同时批量关注'),
                    subtitle: Text(
                      !canFollow
                          ? '登录后可选择批量关注'
                          : count == 0
                          ? '所选分类中没有 UP 主'
                          : '处理所选分类的 $count 位 UP 主（按 UID 去重）',
                    ),
                    value: follow && count > 0,
                    onChanged: canFollow && count > 0
                        ? (value) => setDialogState(() => follow = value)
                        : null,
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('取消'),
                      ),
                      FilledButton(
                        onPressed: selected.isEmpty
                            ? null
                            : () => Navigator.pop(context, (
                                ids: Set<int>.unmodifiable(selected),
                                merge: merge,
                                follow: follow && count > 0,
                              )),
                        child: Text(
                          importing
                              ? follow && count > 0
                                    ? '导入并关注'
                                    : '导入'
                              : '导出',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Future<void> exportUpCategories(BuildContext context, {int? initialId}) async {
  final data = UpCategoryStore.state.value;
  if (data.categories.isEmpty) {
    SmartDialog.showToast('还没有可导出的分类');
    return;
  }
  final selection = await _selectTransferCategories(
    context,
    data,
    importing: false,
    initialId: initialId,
  );
  if (selection == null || !context.mounted) return;
  try {
    final online = await BlackHttp.collectOnlineBlackMids();
    if (!context.mounted) return;
    final now = DateTime.now();
    final json = data.encodeExport(
      categoryIds: selection.ids,
      localBlocked: GlobalData().blackMids,
      onlineBlocked: online,
      now: now,
    );
    await StorageUtils.saveBytes2File(
      name:
          'piliplus_up_categories_${DateFormatUtils.only0_9.format(now)}.json',
      bytes: utf8.encode(json),
    );
  } catch (error) {
    SmartDialog.showToast('分类导出失败：$error');
  }
}

Future<void> importUpCategories(BuildContext context) async {
  try {
    final result = await FilePicker.pickFile(
      type: .custom,
      allowedExtensions: const ['json', 'txt'],
    );
    if (result == null || !context.mounted) return;
    final file = result.xFile;
    if (await file.length() > 5 * 1024 * 1024) {
      throw const FormatException('分类名单不能超过 5 MB');
    }
    final data = UpCategories.decodeExport(await file.readAsString());
    if (data.categories.isEmpty) throw const FormatException('文件中没有分类');
    if (!context.mounted) return;
    final account = Accounts.main;
    final selection = await _selectTransferCategories(
      context,
      data,
      importing: true,
      canFollow: account.isLogin,
    );
    if (selection == null || !context.mounted) return;
    final saved = await _update(
      (current) =>
          current.importBranches(data, selection.ids, merge: selection.merge),
    );
    if (!saved) return;
    if (!selection.follow || !context.mounted) {
      SmartDialog.showToast('分类导入成功');
      return;
    }
    if (!account.isLogin || !identical(Accounts.main, account)) {
      SmartDialog.showToast('分类已导入，登录账号已变更，未执行批量关注');
      return;
    }
    final mids = data.selectedMemberIds(selection.ids);
    if (mids.isNotEmpty) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CategoryBatchFollowDialog(account: account, mids: mids),
      );
    }
  } on FormatException catch (error) {
    SmartDialog.showToast('分类导入失败：${error.message}');
  } catch (_) {
    SmartDialog.showToast('无法读取分类名单，请重试');
  }
}

class _UpCategoriesPage extends StatefulWidget {
  const _UpCategoriesPage({this.categoryId});

  final int? categoryId;

  @override
  State<_UpCategoriesPage> createState() => _UpCategoriesPageState();
}

class _UpCategoriesPageState extends State<_UpCategoriesPage> {
  bool _transferring = false;

  Future<void> _transfer({required bool importing}) async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      if (importing) {
        await importUpCategories(context);
      } else {
        await exportUpCategories(context, initialId: widget.categoryId);
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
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
              tooltip: '导出分类',
              onPressed:
                  _transferring ||
                      (isIndex ? state.categories.isEmpty : category == null)
                  ? null
                  : () => _transfer(importing: false),
              icon: const Icon(Icons.file_download_outlined),
            ),
            if (isIndex)
              IconButton(
                tooltip: '导入分类',
                onPressed: _transferring
                    ? null
                    : () => _transfer(importing: true),
                icon: const Icon(Icons.file_upload_outlined),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_transferring) const LinearProgressIndicator(),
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
