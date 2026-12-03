import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/http/follow.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/pages/follow/category_preview/canvas.dart';
import 'package:PiliPlus/pages/follow/category_preview/grouping.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/up_category_store.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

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
  bool _loading = false, _atEnd = false;
  String? _error;
  ({int id, int request})? _focus;

  bool get _isOwner => Accounts.main.isLogin && Accounts.main.mid == widget.mid;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading || !_isOwner) return;
    final page = refresh ? 1 : _nextPage;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await FollowHttp.followings(
        vmid: widget.mid,
        pn: page,
        orderType: _orderType,
      );
      if (!mounted || !_isOwner) return;
      switch (result) {
        case Success(:final response):
          final items = response.list ?? const <FollowItemModel>[];
          final next = refresh ? <int, FollowItemModel>{} : {..._follows};
          for (final item in items) {
            if (item.mid > 0) next.putIfAbsent(item.mid, () => item);
          }
          final total = response.total;
          setState(() {
            _atEnd = items.isEmpty ||
                (total != null && next.length >= total);
            _follows = next;
            _total = total;
            _nextPage = page + 1;
          });
        case Error(:final errMsg):
          setState(() => _error = errMsg ?? '关注列表加载失败');
        case Loading():
          break;
      }
    } catch (_) {
      if (mounted) setState(() => _error = '关注列表加载失败，请重试');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _profile(int mid) => Get.toNamed('/member?mid=$mid');

  void _locate(int id) => setState(() => _focus = (id: id, request: ++_request));

  Widget _followList(UpCategories categories) {
    final groups = groupLoadedFollows(
      categories,
      _follows.values,
      (item) => item.mid,
    );
    final colors = ColorScheme.of(context);
    final total = _total;
    return Column(
      children: [
        ListTile(
          title: Text('已加载 ${_follows.length}${total == null ? '' : ' / $total'} 位关注'),
          subtitle: const Text('点击已分类 UP 主定位；分类仅在本机读取'),
          trailing: IconButton(
            tooltip: '刷新关注',
            onPressed: _loading ? null : () => _load(refresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ),
        Expanded(
          child: CustomScrollView(
            key: const PageStorageKey('follow-category-preview-list'),
            slivers: [
              for (final group in groups) ...[
                SliverToBoxAdapter(
                  child: ColoredBox(
                    color: group.id == null
                        ? colors.tertiaryContainer
                        : colors.surfaceContainerHigh,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text(
                        '${group.path} · ${group.members.length}',
                        style: TextStyle(
                          color: group.id == null
                              ? colors.onTertiaryContainer
                              : colors.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: group.members.length,
                  itemBuilder: (_, index) {
                    final item = group.members[index];
                    final id = group.id;
                    final name = item.uname;
                    return ListTile(
                      key: ValueKey((id, item.mid)),
                      leading: PendantAvatar(
                        item.face,
                        size: 34,
                        officialType: item.officialVerify?.type,
                        onTap: () => _profile(item.mid),
                      ),
                      title: Text(
                        name == null || name.isEmpty ? 'UID ${item.mid}' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: id != null && _focus?.id == id,
                      onTap: id == null ? () => _profile(item.mid) : () => _locate(id),
                      trailing: id == null ? null : IconButton(
                        tooltip: '打开 UP 主主页',
                        icon: const Icon(Icons.person_outline),
                        onPressed: () => _profile(item.mid),
                      ),
                    );
                  },
                ),
              ],
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: _loading
                        ? const CircularProgressIndicator()
                        : _error != null
                        ? Column(
                            children: [
                              Text(_error!),
                              TextButton(
                                onPressed: () => _load(refresh: _nextPage == 1 || _atEnd),
                                child: const Text('重试'),
                              ),
                            ],
                          )
                        : _atEnd
                        ? Text(_follows.isEmpty ? '没有关注的 UP 主' : '已加载全部关注')
                        : TextButton(
                            onPressed: _load,
                            child: const Text('加载更多关注'),
                          ),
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
    appBar: AppBar(title: const Text('关注分类树 · 只读测试')),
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
                        child: FollowCategoryCanvas(data: data, focus: _focus),
                      ),
                    ],
                  );
                },
              ),
            ),
    ),
  );
}
