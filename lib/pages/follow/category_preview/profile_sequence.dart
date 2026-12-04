import 'package:get/get.dart';

/// Supplied only when a profile was opened from the unclassified follow pane.
class FollowCategoryProfileSequence {
  const FollowCategoryProfileSequence(this.resolveNext);

  final Future<int?> Function(int currentMid) resolveNext;

  void open(int mid) => Get.toNamed('/member?mid=$mid', arguments: this);

  void replace(int mid) => Get.offNamed(
    '/member?mid=$mid',
    arguments: this,
    preventDuplicates: false,
  );
}
