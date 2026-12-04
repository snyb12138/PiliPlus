import 'package:PiliPlus/models/user/up_categories.dart';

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
