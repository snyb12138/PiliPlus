import 'package:PiliPlus/models/user/up_categories.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;

abstract final class UpCategoryStore {
  static const _key = 'categoriesV1';
  static ValueListenable<UpCategories> get state => _state;
  static final _state = _initState();
  static Future<void> _pending = Future.value();

  static ValueNotifier<UpCategories> _initState() {
    final state = ValueNotifier(_load());
    GStorage.upCategories.watch(key: _key).listen((event) {
      if (event.deleted && GStorage.upCategories.get(_key) == null) {
        state.value = const UpCategories.empty();
      }
    });
    return state;
  }

  static UpCategories _load() => switch (GStorage.upCategories.get(_key)) {
    final json? => UpCategories.decodeStorage(json),
    null => const UpCategories.empty(),
  };

  static Future<void> update(UpCategories Function(UpCategories) change) {
    final operation = _pending.then((_) async {
      final next = change(_load());
      await GStorage.upCategories.put(_key, next.encodeStorage());
      _state.value = _load();
    });
    _pending = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }
}
