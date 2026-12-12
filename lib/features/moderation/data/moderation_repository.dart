import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/providers.dart';
import '../../../core/utils/json.dart';

enum ReportReason { offensiveContent, harassment, hate, spam, fraud, other }

extension ReportReasonX on ReportReason {
  String get api => switch (this) {
    ReportReason.offensiveContent => 'OFFENSIVE_CONTENT',
    ReportReason.harassment => 'HARASSMENT',
    ReportReason.hate => 'HATE',
    ReportReason.spam => 'SPAM',
    ReportReason.fraud => 'FRAUD',
    ReportReason.other => 'OTHER',
  };
  String get labelKey => switch (this) {
    ReportReason.offensiveContent => 'l_Report_reason_offensive',
    ReportReason.harassment => 'l_Report_reason_harassment',
    ReportReason.hate => 'l_Report_reason_hate',
    ReportReason.spam => 'l_Report_reason_spam',
    ReportReason.fraud => 'l_Report_reason_fraud',
    ReportReason.other => 'l_Report_reason_other',
  };
}

enum ReportTarget { cook, dish, user }

class BlockedUser {
  const BlockedUser({required this.userId, this.cookId, this.name});
  final String userId;
  final String? cookId;
  final String? name;
}

/// Report and block (required by App Store guideline 1.2 for user content).
class ModerationRepository {
  ModerationRepository(this._api);
  final ApiClient _api;

  Future<void> report({
    required ReportTarget target,
    required String targetId,
    required ReportReason reason,
    String? details,
  }) => _api.post<Object?>(
    '/moderation/reports',
    body: {
      'targetType': target.name.toUpperCase(),
      'targetId': targetId,
      'reason': reason.api,
      if (details != null && details.trim().isNotEmpty)
        'details': details.trim(),
    },
  );

  Future<void> blockCook(String cookId, {ReportReason? reason}) =>
      _api.post<Object?>(
        '/moderation/blocks',
        body: {'cookId': cookId, if (reason != null) 'reason': reason.api},
      );

  Future<void> unblock(String userId) =>
      _api.delete<Object?>('/moderation/blocks/${Uri.encodeComponent(userId)}');

  Future<List<BlockedUser>> blocks() async {
    final data = await _api.get<Object?>('/moderation/blocks');
    final items = data is Map ? data['items'] : data;
    return asMapList(items).map((row) {
      final user = asMap(row['blockedUser']);
      final cook = asMap(user['cook']);
      return BlockedUser(
        userId: asString(row['blockedUserId']),
        cookId: asStringOrNull(cook['id']),
        name:
            asStringOrNull(cook['businessName']) ??
            asStringOrNull(user['firstName']),
      );
    }).toList();
  }
}

final moderationRepositoryProvider = Provider(
  (ref) => ModerationRepository(ref.watch(apiClientProvider)),
);

final blockedUsersProvider = FutureProvider.autoDispose<List<BlockedUser>>(
  (ref) => ref.watch(moderationRepositoryProvider).blocks(),
);

final blockedCookIdsProvider = FutureProvider.autoDispose<Set<String>>((
  ref,
) async {
  try {
    final list = await ref.watch(blockedUsersProvider.future);
    return list.map((b) => b.cookId).whereType<String>().toSet();
  } catch (_) {
    return <String>{};
  }
});
