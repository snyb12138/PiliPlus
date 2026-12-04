import 'package:PiliPlus/models/user/up_categories.dart';

const unclassifiedFollowWindowSize = 20;

bool needsUnclassifiedFollowPage(
  UpCategories categories,
  Iterable<int> loadedIds, {
  required bool atEnd,
  int? after,
}) {
  if (atEnd) return false;
  if (after != null) {
    return nextUnclassifiedFollow(categories, loadedIds, after) == null;
  }
  return unclassifiedLoadedFollows(categories, loadedIds, (id) => id).length <
      unclassifiedFollowWindowSize;
}

int? nextUnclassifiedFollow(
  UpCategories categories,
  Iterable<int> loadedIds,
  int currentMid,
) {
  final tail = loadedIds.skipWhile((id) => id != currentMid).skip(1);
  return unclassifiedLoadedFollows(categories, tail, (id) => id).firstOrNull;
}

/// A follow assigned anywhere in the local tree is omitted from the left pane.
List<T> unclassifiedLoadedFollows<T>(
  UpCategories categories,
  Iterable<T> follows,
  int Function(T) midOf,
) {
  final excluded = {
    for (final category in categories.nodes)
      for (final member in category.members) member.mid,
  };
  final unclassified = <T>[];
  for (final follow in follows) {
    final mid = midOf(follow);
    if (mid > 0 && excluded.add(mid)) unclassified.add(follow);
  }
  return unclassified;
}
