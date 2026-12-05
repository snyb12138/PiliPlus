enum CategoryFollowOutcome { followed, skipped, failed }

typedef CategoryFollowProgress = ({int followed, int skipped, int failed});

/// Process each UID once, without retrying requests or continuing after
/// cancellation, an account change, or repeated failures.
Future<CategoryFollowProgress> runCategoryBatchFollow({
  required Iterable<int> mids,
  required Future<CategoryFollowOutcome?> Function(int mid) follow,
  required bool Function() canContinue,
  required void Function(CategoryFollowProgress progress) onProgress,
  Duration interval = const Duration(milliseconds: 500),
}) async {
  var progress = (followed: 0, skipped: 0, failed: 0);
  var failuresInARow = 0;
  var first = true;
  for (final mid in mids.toSet()) {
    if (!canContinue() || failuresInARow >= 3) break;
    if (!first && interval > Duration.zero) {
      await Future<void>.delayed(interval);
      if (!canContinue()) break;
    }
    first = false;
    CategoryFollowOutcome? outcome;
    try {
      outcome = await follow(mid);
    } catch (_) {
      outcome = CategoryFollowOutcome.failed;
    }
    if (outcome == null) break;
    failuresInARow = outcome == CategoryFollowOutcome.failed
        ? failuresInARow + 1
        : 0;
    progress = (
      followed:
          progress.followed +
          (outcome == CategoryFollowOutcome.followed ? 1 : 0),
      skipped:
          progress.skipped + (outcome == CategoryFollowOutcome.skipped ? 1 : 0),
      failed:
          progress.failed + (outcome == CategoryFollowOutcome.failed ? 1 : 0),
    );
    onProgress(progress);
  }
  return progress;
}
