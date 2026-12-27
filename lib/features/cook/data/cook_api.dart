import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/json.dart';
import '../../auth/data/auth_models.dart';
import '../../cooks/data/cook_models.dart';
import '../../orders/data/orders.dart';

class VerificationInfo {
  const VerificationInfo({
    required this.status,
    this.kitchenPhotoUrls = const [],
    this.certificateUrl,
    this.rejectionReason,
    this.submittedAt,
  });
  final VerificationStatus status;
  final List<String> kitchenPhotoUrls;
  final String? certificateUrl;
  final String? rejectionReason;
  final DateTime? submittedAt;

  bool get hasDocuments =>
      kitchenPhotoUrls.isNotEmpty || certificateUrl != null;

  factory VerificationInfo.fromJson(Map<String, dynamic> j) {
    final docs = asMap(j['documents']);
    return VerificationInfo(
      status:
          parseVerificationStatus(j['verificationStatus']) ??
          VerificationStatus.pending,
      kitchenPhotoUrls: asStringList(docs['kitchenPhotoUrls']),
      certificateUrl: asStringOrNull(docs['certificateUrl']),
      rejectionReason:
          asStringOrNull(docs['rejectionReason']) ??
          asStringOrNull(j['rejectionReason']),
      submittedAt: DateTime.tryParse(asString(docs['submittedAt'])),
    );
  }
}

/// A local file chosen by the user (path + mime) to upload.
class PickedUpload {
  const PickedUpload({
    required this.path,
    required this.name,
    required this.mime,
    this.size = 0,
  });
  final String path;
  final String name;
  final String mime;
  final int size;

  bool get isPdf => mime == 'application/pdf';

  Future<MultipartFile> toMultipart() => MultipartFile.fromFile(
    path,
    filename: name,
    contentType: DioMediaType.parse(mime),
  );
}

class CookStats {
  const CookStats(this.raw);
  final Map<String, dynamic> raw;
  double num_(String k) => asDouble(raw[k]);
  int int_(String k) => asInt(raw[k]);
  bool get isActiveNow => asBool(raw['isActiveNow']);

  /// Commission rate for new orders as the API reports it (null from an older API).
  int? get commissionPercent =>
      raw['commissionPercent'] == null ? null : asInt(raw['commissionPercent']);

  /// [label] followed by the API's commission rate, e.g. "Total commission (12%)".
  String withCommissionPercent(String label) {
    final p = commissionPercent;
    return p == null ? label : '$label ($p%)';
  }
}

class CookSchedule {
  const CookSchedule({this.start, this.end, this.isActiveNow = false});
  final DateTime? start;
  final DateTime? end;
  final bool isActiveNow;

  factory CookSchedule.fromJson(Map<String, dynamic> j) => CookSchedule(
    start: DateTime.tryParse(asString(j['workStartAt']))?.toLocal(),
    end: DateTime.tryParse(asString(j['workEndAt']))?.toLocal(),
    isActiveNow: asBool(j['isActiveNow']),
  );
}

class CookInfo {
  const CookInfo({
    this.image,
    this.phone,
    this.avgCookingTime = 0,
    this.countDishes = 0,
  });
  final String? image;
  final String? phone;
  final double avgCookingTime;
  final int countDishes;
}

class CookMenuDay {
  const CookMenuDay({
    required this.id,
    required this.date,
    required this.dishes,
  });
  final String id;
  final String date;
  final List<Dish> dishes;

  factory CookMenuDay.fromJson(Map<String, dynamic> j) {
    final d = asString(j['date']);
    return CookMenuDay(
      id: asString(j['id']),
      date: d.length >= 10 ? d.substring(0, 10) : d,
      dishes: asMapList(j['dishes']).map(Dish.fromJson).toList(),
    );
  }
}

class DishDraft {
  DishDraft({
    this.name = '',
    this.description = '',
    this.price = 0,
    this.cookingTime = 30,
    this.preparationType = PreparationType.fast,
    this.portionCount = 1,
    this.calories,
    this.isAvailable = true,
    this.image,
  });
  String name;
  String description;
  double price;
  int cookingTime;
  PreparationType preparationType;
  int portionCount;
  int? calories;
  bool isAvailable;
  PickedUpload? image;

  Future<FormData> toForm() async => FormData.fromMap({
    'name': name.trim(),
    'description': description.trim(),
    'price': price.toString(),
    'cookingTime': cookingTime.toString(),
    'preparationType': preparationType == PreparationType.long
        ? 'LONG'
        : 'FAST',
    'portionCount': portionCount.toString(),
    if (calories != null) 'calories': calories.toString(),
    'isAvailable': isAvailable.toString(),
    if (image != null) 'image': await image!.toMultipart(),
  });
}

class CookApi {
  CookApi(this._api);
  final ApiClient _api;

  // Verification
  Future<VerificationInfo> verification() async => VerificationInfo.fromJson(
    await _api.get<Map<String, dynamic>>('/cooks/me/verification'),
  );

  Future<void> submitVerification({
    required List<PickedUpload> kitchenPhotos,
    required PickedUpload certificate,
    required double latitude,
    required double longitude,
    void Function(double)? onProgress,
  }) async {
    final form = FormData();
    for (final p in kitchenPhotos) {
      form.files.add(MapEntry('kitchenPhotos', await p.toMultipart()));
    }
    form.files.add(MapEntry('certificate', await certificate.toMultipart()));
    form.fields
      ..add(MapEntry('latitude', latitude.toString()))
      ..add(MapEntry('longitude', longitude.toString()));
    await _api.upload<Object?>(
      '/cooks/me/verification',
      form,
      onProgress: onProgress,
    );
  }

  // Dashboard / profile
  Future<CookStats> stats() async =>
      CookStats(await _api.get<Map<String, dynamic>>('/cooks/me/stats'));

  Future<CookInfo> info() async {
    final j = await _api.get<Map<String, dynamic>>('/cooks/me/informations');
    return CookInfo(
      image: asStringOrNull(j['image']),
      phone: asStringOrNull(j['phone']),
      avgCookingTime: asDouble(j['avgTimeCooking']),
      countDishes: asInt(j['countDishes']),
    );
  }

  Future<void> uploadProfileImage(PickedUpload image) async {
    final form = FormData()
      ..files.add(MapEntry('image', await image.toMultipart()));
    await _api.upload<Object?>(
      '/cooks/me/profile-image',
      form,
      method: 'PATCH',
    );
  }

  Future<CookSchedule> schedule() async => CookSchedule.fromJson(
    asMap(await _api.get<Object?>('/cooks/me/schedule')),
  );

  Future<void> setSchedule(DateTime start, DateTime end) => _api.patch<Object?>(
    '/cooks/me/schedule',
    body: {
      'workStartAt': start.toUtc().toIso8601String(),
      'workEndAt': end.toUtc().toIso8601String(),
    },
  );

  // Orders
  Future<List<Order>> orders() async {
    final data = await _api.get<Object?>(
      '/orders',
      query: {'page': 1, 'limit': 50},
    );
    final raw = data is Map ? (data['items'] ?? data['data']) : data;
    return asMapList(raw).map(Order.fromJson).toList()..sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
  }

  Future<void> acceptOrder(String id, int minutes) => _api.post<Object?>(
    '/orders/${Uri.encodeComponent(id)}/accept',
    body: {'preparationTimeMinutes': minutes},
  );

  Future<void> rejectOrder(String id, String reason) => _api.post<Object?>(
    '/orders/${Uri.encodeComponent(id)}/reject',
    body: {'reason': reason},
  );

  /// COOKING → READY. Later steps are set by operators in the CRM.
  Future<void> markReady(String id) => _api.patch<Object?>(
    '/orders/${Uri.encodeComponent(id)}/status',
    body: {'status': orderStatusToApi(OrderStatus.ready)},
  );

  // Dishes
  Future<List<Dish>> dishes() async {
    final data = await _api.get<Object?>(
      '/dishes',
      query: {'page': 1, 'limit': 100},
    );
    final raw = data is Map ? (data['items'] ?? data['data']) : data;
    return asMapList(raw).map(Dish.fromJson).toList();
  }

  Future<void> createDish(DishDraft d) async =>
      _api.upload<Object?>('/dishes', await d.toForm());

  Future<void> updateDish(String id, DishDraft d) async => _api.upload<Object?>(
    '/dishes/${Uri.encodeComponent(id)}',
    await d.toForm(),
    method: 'PATCH',
  );

  Future<void> deleteDish(String id) =>
      _api.delete<Object?>('/dishes/${Uri.encodeComponent(id)}');

  // Menus
  Future<CookMenuDay?> todayMenu() async {
    final data = await _api.get<Object?>('/menus/today');
    return data is Map ? CookMenuDay.fromJson(asMap(data)) : null;
  }

  Future<List<CookMenuDay>> menuHistory({
    required DateTime from,
    required DateTime to,
  }) async {
    final data = await _api.get<Object?>(
      '/menus/history',
      query: {'from': ymd(from), 'to': ymd(to), 'page': 1, 'limit': 50},
    );
    final raw = data is Map ? data['items'] : data;
    return asMapList(raw).map(CookMenuDay.fromJson).toList();
  }

  Future<void> createMenu(String date, List<String> dishIds) =>
      _api.post<Object?>('/menus', body: {'date': date, 'dishIds': dishIds});

  Future<void> updateMenu(String id, List<String> dishIds) =>
      _api.patch<Object?>(
        '/menus/${Uri.encodeComponent(id)}',
        body: {'dishIds': dishIds},
      );

  Future<void> deleteMenu(String id) =>
      _api.delete<Object?>('/menus/${Uri.encodeComponent(id)}');
}

final cookApiProvider = Provider(
  (ref) => CookApi(ref.watch(apiClientProvider)),
);

final verificationProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).verification(),
);
final cookStatsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).stats(),
);
final cookInfoProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).info(),
);
final cookScheduleProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).schedule(),
);
final cookOrdersProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).orders(),
);
final cookDishesProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).dishes(),
);
final cookTodayMenuProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(cookApiProvider).todayMenu(),
);
