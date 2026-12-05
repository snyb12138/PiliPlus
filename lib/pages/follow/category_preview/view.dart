import 'dart:async';

import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/http/follow.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
import 'package:PiliPlus/pages/follow/category_preview/grouping.dart';
import 'package:PiliPlus/pages/follow/category_preview/members.dart';
import 'package:PiliPlus/pages/follow/category_preview/profile_sequence.dart';
import 'package:PiliPlus/pages/video_purify/up_categories_page.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/up_category_store.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _TreeAction { child, sibling, parent, rename, dissolve, delete }

class FollowCategoryPreviewPage extends StatefulWidget {
  const FollowCategoryPreviewPage({super.key, required this.mid});

  final int mid;

  @override
  State<FollowCategoryPreviewPage> createState() =>
      _FollowCategoryPreviewPageState();
}

class _FollowCategoryPreviewPageState extends State<FollowCategoryPreviewPage> {
  late final _orderType = Pref.followOrderType.type;
  var _follows = <int, FollowItemModel>{};
  int _nextPage = 1;
  int? _total;
  int _request = 0;
  Future<void>? _loading;
  bool _atEnd = false, _saving = false;
  bool _transferring = false;
  bool _retryRefresh = false;
  String? _error;
  ({int id, int request})? _focus;
  late final _profileSequence = FollowCategoryProfileSequence(_nextProfile);
  late final bool _observesCategories;

  bool get _isOwner => Accounts.main.isLogin && Accounts.main.mid == widget.mid;

  @override
  void initState() {
    super.initState();
    _observesCategories = _isOwner;
    if (_observesCategories) {
      UpCategoryStore.state.addListener(_categoriesChanged);
      unawaited(_load(refresh: true));
    }
  }

  @override
  void dispose() {
    if (_observesCategories) {
      UpCategoryStore.state.removeListener(_categoriesChanged);
    }
    super.dispose();
  }

  void _categoriesChanged() {
    if (_error == null && _loading == null) unawaited(_load());
  }

  bool _needsPage(int? after) => needsUnclassifiedFollowPage(
    UpCategoryStore.state.value,
    _follows.keys,
    atEnd: _atEnd,
    after: after,
  );

  Future<void> _load({bool refresh = false, int? after}) async {
    while (true) {
      final pending = _loading;
      if (pending == null) break;
      await pending;
    }
    if (!mounted || !_isOwner || (!refresh && !_needsPage(after))) return;
    final job = _fillWindow(refresh: refresh, after: after);
    setState(() => _loading = job);
    await job;
    _loading = null;
    if (mounted) {
      setState(() {});
      if (_error == null && after != null) unawaited(_load());
    }
  }

  Future<void> _fillWindow({required bool refresh, int? after}) async {
    _error = null;
    _retryRefresh = refresh;
    var page = refresh ? 1 : _nextPage;
    try {
      do {
        final result = await FollowHttp.followings(
          vmid: widget.mid,
          pn: page,
          ps: unclassifiedFollowWindowSize,
          orderType: _orderType,
        );
        if (!mounted || !_isOwner) return;
        if (result case Success(:final response)) {
          final items = response.list ?? const <FollowItemModel>[];
          final next = page == 1 ? <int, FollowItemModel>{} : _follows;
          for (final item in items) {
            if (item.mid > 0) next.putIfAbsent(item.mid, () => item);
          }
          setState(() {
            final total = response.total ?? (page == 1 ? null : _total);
            _follows = next;
            _total = total;
            _nextPage = page + 1;
            _atEnd =
                items.isEmpty ||
                (total == null
                    ? items.length < unclassifiedFollowWindowSize
                    : page * unclassifiedFollowWindowSize >= total);
            _retryRefresh = false;
          });
          page++;
        } else {
          _error = result is Error ? result.errMsg ?? '关注列表加载失败' : '关注列表加载失败';
          return;
        }
      } while (_needsPage(after));
    } catch (_) {
      _error = '关注列表加载失败，请重试';
    }
  }

  void _profile(int mid) => Get.toNamed('/member?mid=$mid');

  Future<void> _transfer({required bool importing}) async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      if (importing) {
        await importUpCategories(context);
      } else {
        await exportUpCategories(context);
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<int?> _nextProfile(int currentMid) async {
    int? next() => nextUnclassifiedFollow(
      UpCategoryStore.state.value,
      _follows.keys,
      currentMid,
    );

    if (!mounted || !_isOwner || !_follows.containsKey(currentMid)) return null;
    if (next() case final mid?) return mid;
    await _load(after: currentMid);
    if (!mounted || !_isOwner) return null;
    final mid = next();
    if (mid == null && _error != null) throw StateError(_error!);
    return mid;
  }

  Future<void> _viewMembers(int id) async {
    final path = UpCategoryStore.state.value.pathTo(id);
    if (path == null) return;
    final mid = await showFollowCategoryMembers(
      context,
      path,
      loadedName: (mid) => _follows[mid]?.uname,
    );
    if (mounted && mid != null) _profile(mid);
  }

  void _locate(int id) => setState(() => _focus = (id: id, request: ++_request));

  Future<void> _save(
    UpCategories Function(UpCategories) edit, {
    bool focusNew = false,
    int? focus,
  }) async {
    if (_saving || !_isOwner) return;
    setState(() => _saving = true);
    try {
      await UpCategoryStore.update((state) {
        final next = edit(state);
        if (focusNew) {
          final previousIds = {for (final node in state.nodes) node.id};
          focus = next.nodes.firstWhere((node) => !previousIds.contains(node.id)).id;
        }
        return next;
      });
      if (!mounted) return;
      final target = focus;
      if (target != null && UpCategoryStore.state.value.pathTo(target) != null) {
        _locate(target);
      } else {
        setState(() => _focus = null);
      }
    } on FormatException catch (error) {
      if (mounted) SmartDialog.showToast(error.message);
    } catch (_) {
      if (mounted) SmartDialog.showToast('分类保存失败，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _nameAndSave(
    String title,
    UpCategories Function(UpCategories, String) edit, {
    String initial = '',
    int? focus,
  }) async {
    if (_saving || !_isOwner) return;
    final form = GlobalKey<FormState>();
    var draft = initial;
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        void confirm() {
          if (form.currentState?.validate() == true) Navigator.pop(context, draft);
        }

        return AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Form(
            key: form,
            child: TextFormField(
              initialValue: initial,
              autofocus: true,
              decoration: const InputDecoration(labelText: '分类名'),
              onChanged: (value) => draft = value,
              onFieldSubmitted: (_) => confirm(),
              validator: (value) => UpCategories.normalizeName(value ?? '') == null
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
    if (name != null && mounted) {
      await _save((data) => edit(data, name), focusNew: focus == null, focus: focus);
    }
  }

  Future<void> _createRoot() =>
      _nameAndSave('新增一级分类', (data, name) => data.create(name));

  Future<void> _editNode(int id) async {
    if (_saving || !_isOwner) return;
    final data = UpCategoryStore.state.value;
    final path = data.pathTo(id);
    if (path == null) return;
    final node = path.last;
    final action = await showDialog<_TreeAction>(
      context: context,
      builder: (context) {
        Widget option(_TreeAction action, String title, {bool enabled = true}) =>
            ListTile(
              title: Text(title),
              enabled: enabled,
              onTap: enabled ? () => Navigator.pop(context, action) : null,
            );

        return SimpleDialog(
          title: Text(node.name),
          children: [
            option(
              _TreeAction.child,
              '新增子分类',
              enabled: path.length < UpCategories.maxDepth,
            ),
            option(_TreeAction.sibling, '在后面插入同级分类'),
            option(_TreeAction.parent, '在上方插入一级', enabled: data.canInsertParent(id)),
            option(_TreeAction.rename, '重命名'),
            if (node.children.isNotEmpty)
              option(_TreeAction.dissolve, '解散此分类（保留子类）'),
            option(_TreeAction.delete, node.children.isEmpty ? '删除分类' : '删除整个分支'),
          ],
        );
      },
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _TreeAction.child:
        await _nameAndSave('新增子分类', (data, name) => data.create(name, parentId: id));
      case _TreeAction.sibling:
        await _nameAndSave('插入同级分类', (data, name) => data.insertSibling(id, name));
      case _TreeAction.parent:
        await _nameAndSave('插入上级分类', (data, name) => data.insertParent(id, name));
      case _TreeAction.rename:
        await _nameAndSave(
          '重命名分类',
          (data, name) => data.rename(id, name),
          initial: node.name,
          focus: id,
        );
      case _TreeAction.dissolve:
      case _TreeAction.delete:
        final dissolve = action == _TreeAction.dissolve;
        final text = dissolve
            ? '仅移除此分类及其直接归属。子类会提升一级，子类成员不变。'
            : node.children.isEmpty
            ? '仅移除此分类及对应归属。'
            : '此分类、全部子类及其对应归属都会被移除。';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('${dissolve ? '解散' : '删除'}「${node.name}」？'),
            content: Text('$text 不会取消关注或修改屏蔽状态。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(dissolve ? '解散' : '删除'),
              ),
            ],
          ),
        );
        if (mounted && confirmed == true) {
          await _save(
            (data) => dissolve ? data.dissolve(id) : data.delete(id),
            focus: dissolve
                ? node.children.firstOrNull?.id
                : path.length > 1 ? path[path.length - 2].id : null,
          );
        }
    }
  }

  Widget _followList(UpCategories categories) {
    final unclassified = unclassifiedLoadedFollows(
      categories,
      _follows.values,
      (item) => item.mid,
    ).take(unclassifiedFollowWindowSize).toList();
    final total = _total;
    final loading = _loading != null;
    return Column(
      children: [
        ListTile(
          title: Text('未分类关注 · ${unclassified.length} 位'),
          subtitle: Text(
            '已加载 ${_follows.length}${total == null ? '' : ' / $total'} 位关注'
            '\n长按分类查看成员',
          ),
          isThreeLine: true,
          trailing: IconButton(
            tooltip: '刷新关注',
            onPressed: loading ? null : () => _load(refresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ),
        Expanded(
          child: CustomScrollView(
            key: const PageStorageKey('follow-category-preview-list'),
            slivers: [
              if (unclassified.isEmpty && _atEnd && _follows.isNotEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('关注的 UP 主均已分类'),
                  ),
                ),
              SliverList.builder(
                itemCount: unclassified.length,
                itemBuilder: (_, index) {
                  final item = unclassified[index];
                  final name = item.uname;
                  return ListTile(
                    key: ValueKey(item.mid),
                    leading: PendantAvatar(
                      item.face,
                      size: 34,
                      officialType: item.officialVerify?.type,
                    ),
                    title: Text(
                      name == null || name.isEmpty ? 'UID ${item.mid}' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _profileSequence.open(item.mid),
                  );
                },
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: loading
                        ? const CircularProgressIndicator()
                        : _error != null
                        ? Column(
                            children: [
                              Text(_error!),
                              TextButton(
                                onPressed: () => _load(refresh: _retryRefresh),
                                child: const Text('重试'),
                              ),
                            ],
                          )
                        : _atEnd
                        ? Text(_follows.isEmpty ? '没有关注的 UP 主' : '已加载全部关注')
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('关注分类树 · 编辑测试'),
      actions: [
        if (_isOwner)
          PopupMenuButton<bool>(
            tooltip: '分类导入和导出',
            icon: const Icon(Icons.import_export),
            enabled: !_transferring && !_saving,
            onSelected: (importing) => unawaited(_transfer(importing: importing)),
            itemBuilder: (_) => const [
              PopupMenuItem(value: true, child: Text('导入分类')),
              PopupMenuItem(value: false, child: Text('导出分类')),
            ],
          ),
      ],
    ),
    body: SafeArea(
      child: !_isOwner
          ? const Center(child: Text('请使用当前登录账号查看自己的关注'))
          : ValueListenableBuilder<UpCategories>(
              valueListenable: UpCategoryStore.state,
              builder: (context, data, _) => LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 720 ||
                      constraints.maxWidth > constraints.maxHeight * 1.5;
                  return Flex(
                    direction: wide ? Axis.horizontal : Axis.vertical,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _followList(data)),
                      if (wide)
                        const VerticalDivider(width: 1)
                      else
                        const Divider(height: 1),
                      Expanded(
                        flex: wide ? 2 : 1,
                        child: FollowCategoryCanvas(
                          data: data,
                          focus: _focus,
                          onCreateRoot: _saving ? null : _createRoot,
                          onViewMembers: _viewMembers,
                          onEditNode: _saving ? null : _editNode,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
    ),
  );
}
