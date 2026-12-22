import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/providers.dart';

const _storeUrls = {
  TargetPlatform.android:
      'https://play.google.com/store/apps/details?id=com.taptamaq.app',
  TargetPlatform.iOS: 'https://apps.apple.com/app/id6782316621',
};

Uri get storeUrl => Uri.parse(
  _storeUrls[defaultTargetPlatform] ?? _storeUrls[TargetPlatform.android]!,
);

/// True when [version] is lower than [min] ("1.1.6" < "1.1.10"). A value that
/// can't be read never blocks the app.
bool isOlderVersion(String version, String min) {
  final a = _parse(version);
  final b = _parse(min);
  if (a == null || b == null) return false;
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}

List<int>? _parse(String version) {
  final parts = version.trim().split('+').first.split('.').map(int.tryParse);
  return parts.contains(null) ? null : parts.cast<int>().toList();
}

/// Whether the server says this version may no longer be used. Any failure
/// (offline, older server) counts as "no", so it can't lock users out.
final updateRequiredProvider = FutureProvider<bool>((ref) async {
  try {
    final data = await ref
        .watch(apiClientProvider)
        .get<Map<String, dynamic>>('/app-version');
    final platform = data[defaultTargetPlatform.name.toLowerCase()];
    final min = platform is Map ? platform['minVersion'] : null;
    return min is String && isOlderVersion(Env.appVersion, min);
  } catch (_) {
    return false;
  }
});
