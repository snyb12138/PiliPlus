import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:material_ui/material_ui.dart';

/// Shows direct, locally saved members, independent of follow-list pagination.
Future<int?> showFollowCategoryMembers(
  BuildContext context,
  List<UpCategory> path, {
  String? Function(int)? loadedName,
}) {
  final node = path.last;
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(path.map((category) => category.name).join(' › ')),
      content: SizedBox(
        width: 440,
        child: node.members.isEmpty
            ? Text(
                node.children.isEmpty
                    ? '此分类没有 UP 主'
                    : '此分类没有直接成员。长按子分类可查看其 UP 主。',
              )
            : SizedBox(
                height: (node.members.length * 72.0)
                    .clamp(0.0, MediaQuery.sizeOf(context).height * 0.5),
                child: ListView.builder(
                  itemCount: node.members.length,
                  itemBuilder: (context, index) {
                    final member = node.members[index];
                    final currentName = loadedName?.call(member.mid)?.trim();
                    final name = currentName?.isNotEmpty == true
                        ? currentName
                        : member.name;
                    final uid = 'UID ${member.mid}';
                    final hasName = name?.trim().isNotEmpty == true;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_outline),
                      title: Text(hasName ? name! : uid),
                      subtitle: hasName ? Text(uid) : null,
                      onTap: () => Navigator.pop(context, member.mid),
                    );
                  },
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}
