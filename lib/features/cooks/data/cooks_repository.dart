import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/json.dart';
import '../../moderation/data/moderation_repository.dart';
import 'cook_models.dart';

class CooksRepository {
  CooksRepository(this._api);
  final ApiClient _api;

  Future<List<CookSummary>> fetchCooks({String? query, int limit = 100}) async {
    final data = await _api.get<Object?>(
      '/cooks',
      query: {'page': 1, 'limit': limit, 'q': query?.trim()},
    );
    final items = data is Map ? data['items'] : data;
    return asMapList(items).map(CookSummary.fromJson).toList();
  }

  Future<CookMenu> fetchMenu(String cookId, {String? date}) async {
    final data = await _api.get<Map<String, dynamic>>(
      '/cooks/${Uri.encodeComponent(cookId)}/menus-information',
      query: {'date': date ?? todayYmd()},
    );
    return CookMenu.fromJson(data);
  }
}

final cooksRepositoryProvider = Provider(
  (ref) => CooksRepository(ref.watch(apiClientProvider)),
);

/// All approved cooks, minus the ones this user blocked.
final cooksProvider = FutureProvider.autoDispose<List<CookSummary>>((
  ref,
) async {
  final cooks = await ref.watch(cooksRepositoryProvider).fetchCooks();
  final blocked = await ref.watch(blockedCookIdsProvider.future);
  return cooks.where((c) => !blocked.contains(c.id)).toList();
});

final cookMenuProvider = FutureProvider.autoDispose.family<CookMenu, String>((
  ref,
  cookId,
) {
  return ref.watch(cooksRepositoryProvider).fetchMenu(cookId);
});
