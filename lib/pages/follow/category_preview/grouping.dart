import 'package:PiliPlus/models/user/up_categories.dart';

typedef FollowCategoryGroup<T> = ({
  int? id,
  String path,
  List<T> members,
});

/// Joins local memberships with the loaded slice of the follow list only.
List<FollowCategoryGroup<T>> groupLoadedFollows<T>(
  UpCategories categories,
  Iterable<T> follows,
  int Function(T) midOf,
) {
  final loaded = <int, ({int position, T value})>{};
  for (final follow in follows) {
    final mid = midOf(follow);
    if (mid > 0) {
      loaded.putIfAbsent(mid, () => (position: loaded.length, value: follow));
    }
  }

  final groups = <FollowCategoryGroup<T>>[];
  final assigned = <int>{};
  void visit(List<UpCategory> nodes, List<String> path) {
    for (final node in nodes) {
      final fullPath = [...path, node.name];
      final members = [
        for (final member in node.members)
          if (loaded[member.mid] case final match?)
            (mid: member.mid, position: match.position, value: match.value),
      ]..sort((a, b) => a.position.compareTo(b.position));
      if (members.isNotEmpty) {
        assigned.addAll(members.map((member) => member.mid));
        groups.add((
          id: node.id,
          path: fullPath.join(' › '),
          members: [for (final member in members) member.value],
        ));
      }
      visit(node.children, fullPath);
    }
  }

  visit(categories.categories, const []);
  final unclassified = [
    for (final entry in loaded.entries)
      if (!assigned.contains(entry.key)) entry.value.value,
  ];
  if (unclassified.isNotEmpty) {
    groups.add((id: null, path: '未分类', members: unclassified));
  }
  return groups;
}
