import 'package:latlong2/latlong.dart';

import '../../../core/utils/json.dart';

class CookSummary {
  const CookSummary({
    required this.id,
    required this.businessName,
    this.userId,
    this.bio,
    this.profileImageUrl,
    this.rating = 0,
    this.totalReviews = 0,
    this.latitude,
    this.longitude,
    this.isAvailable = false,
    this.isOwn = false,
    this.kitchenPhotoUrls = const [],
    this.countDishes = 0,
    this.workStartAt,
    this.workEndAt,
  });

  final String id;
  final String? userId;
  final String businessName;
  final String? bio;
  final String? profileImageUrl;
  final double rating;
  final int totalReviews;
  final double? latitude;
  final double? longitude;
  final bool isAvailable;

  /// The signed-in cook's own kitchen; only the menu response sends it.
  final bool isOwn;
  final List<String> kitchenPhotoUrls;
  final int countDishes;

  /// The cook's last saved working window, in the phone's local time.
  /// Only the `/cooks` list sends it; the menu and basket responses do not.
  final DateTime? workStartAt;
  final DateTime? workEndAt;

  bool get hasCoords => latitude != null && longitude != null;

  LatLng get point => LatLng(latitude ?? 0, longitude ?? 0);

  String? get coverUrl =>
      kitchenPhotoUrls.isNotEmpty ? kitchenPhotoUrls.first : profileImageUrl;

  factory CookSummary.fromJson(Map<String, dynamic> j) => CookSummary(
    id: asString(j['id']),
    userId: asStringOrNull(j['userId']),
    businessName: asString(j['businessName']),
    bio: asStringOrNull(j['bio']),
    profileImageUrl:
        asStringOrNull(j['profileImageUrl']) ??
        asStringOrNull(j['chefAvatarUrl']),
    rating: asDouble(j['rating']),
    totalReviews: asInt(j['totalReviews']),
    latitude: asDoubleOrNull(j['latitude']),
    longitude: asDoubleOrNull(j['longitude']),
    isAvailable: asBool(j['isAvailable'], true),
    isOwn: asBool(j['isOwn']),
    kitchenPhotoUrls: asStringList(j['kitchenPhotoUrls']),
    countDishes: asInt(j['countDishes']),
    workStartAt: DateTime.tryParse(asString(j['workStartAt']))?.toLocal(),
    workEndAt: DateTime.tryParse(asString(j['workEndAt']))?.toLocal(),
  );
}

enum PreparationType { fast, long }

class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.price,
    this.description,
    this.imageUrl,
    this.isAvailable = true,
    this.cookingTime,
    this.preparationType = PreparationType.fast,
    this.portionCount,
    this.calories,
    this.category,
  });

  final String id;
  final String name;
  final String? description;
  final double price;
  final String? imageUrl;
  final bool isAvailable;
  final int? cookingTime;
  final PreparationType preparationType;
  final int? portionCount;
  final int? calories;
  final String? category;

  factory Dish.fromJson(Map<String, dynamic> j) => Dish(
    id: asString(j['id']),
    name: asString(j['name']),
    description: asStringOrNull(j['description']),
    price: asDouble(j['price']),
    imageUrl: asStringOrNull(j['imageUrl']),
    isAvailable: asBool(j['isAvailable'], true),
    cookingTime: j['cookingTime'] == null ? null : asInt(j['cookingTime']),
    preparationType: '${j['preparationType']}'.toUpperCase() == 'LONG'
        ? PreparationType.long
        : PreparationType.fast,
    portionCount: j['portionCount'] == null ? null : asInt(j['portionCount']),
    calories: j['calories'] == null ? null : asInt(j['calories']),
    category: asStringOrNull(j['category']),
  );
}

class CookMenu {
  const CookMenu({required this.cook, required this.dishes, this.menuId});
  final CookSummary cook;
  final String? menuId;
  final List<Dish> dishes;

  factory CookMenu.fromJson(Map<String, dynamic> j) {
    final menu = j['menu'];
    return CookMenu(
      cook: CookSummary.fromJson(asMap(j['cook'])),
      menuId: menu is Map ? asStringOrNull(menu['id']) : null,
      dishes: asMapList(j['dishes']).map(Dish.fromJson).toList(),
    );
  }
}
