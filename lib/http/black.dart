import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/blacklist/data.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:dio/dio.dart' show Options;

abstract final class BlackHttp {
  static Future<LoadingState<BlackListData>> blackList({
    required int pn,
    int ps = 50,
    Account? account,
  }) async {
    account ??= Accounts.main;
    final res = await Request().get(
      Api.blackList,
      options: Options(extra: {'account': account}),
      queryParameters: {
        'pn': pn,
        'ps': ps,
        're_version': 0,
        'jsonp': 'jsonp',
        'csrf': account.csrf,
      },
    );
    if (res.data['code'] == 0) {
      return Success(BlackListData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  /// A null result means no account was signed in, not an empty online list.
  /// This read never modifies the local block list.
  static Future<Set<int>?> collectOnlineBlackMids() async {
    final account = Accounts.main;
    if (!account.isLogin) return null;

    final mids = <int>{};
    int? total;
    for (var page = 1; page <= 1000; page++) {
      final result = await blackList(pn: page, account: account);
      if (!identical(Accounts.main, account)) {
        throw StateError('导出期间切换了账号，请重试');
      }
      if (result case Success(:final response)) {
        final items = response.list ?? [];
        mids.addAll(
          items
              .map((item) => item.mid)
              .whereType<int>()
              .where((mid) => mid > 0),
        );
        total = response.total ?? total;
        if (total != null && mids.length >= total) return mids;
        if (items.isEmpty) {
          if (total == null) return mids;
          throw StateError('在线黑名单尚未读完（${mids.length}/$total）');
        }
      } else {
        throw StateError('无法读取第 $page 页在线黑名单');
      }
    }
    throw StateError('在线黑名单分页超过安全上限');
  }
}
