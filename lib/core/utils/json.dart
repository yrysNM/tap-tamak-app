/// Defensive JSON readers: the backend sometimes sends numbers as strings
/// and optional fields as null.
double asDouble(Object? v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

double? asDoubleOrNull(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int asInt(Object? v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) {
    return int.tryParse(v) ?? double.tryParse(v)?.toInt() ?? fallback;
  }
  return fallback;
}

String asString(Object? v, [String fallback = '']) =>
    v is String ? v : (v == null ? fallback : '$v');

String? asStringOrNull(Object? v) =>
    v is String && v.trim().isNotEmpty ? v : null;

bool asBool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

List<Map<String, dynamic>> asMapList(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const [];

List<String> asStringList(Object? v) =>
    v is List ? v.whereType<String>().toList() : const [];

Map<String, dynamic> asMap(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
