import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/env.dart';
import '../../../core/providers.dart';
import '../../../core/utils/phone.dart';
import 'auth_models.dart';

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Future<AuthResult> login({
    required String phone,
    required String password,
  }) async {
    final data = await _api.post<Map<String, dynamic>>(
      '/auth/login',
      body: {'phone': normalizePhone(phone), 'password': password},
    );
    return AuthResult.fromJson(data);
  }

  Future<void> register({
    required String firstName,
    required String phone,
    required String password,
    required UserRole role,
  }) async {
    await _api.post<Object?>(
      '/auth/register',
      body: {
        'firstName': firstName.trim(),
        'phone': normalizePhone(phone),
        'password': password,
        'role': roleToApi(role),
        'acceptedTermsVersion': Env.legalTermsVersion,
        'acceptedPrivacyVersion': Env.legalPrivacyVersion,
      },
    );
  }

  Future<void> logout() => _api.post<Object?>('/auth/logout');

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _api.patch<Object?>(
    '/auth/change-password',
    body: {'currentPassword': currentPassword, 'newPassword': newPassword},
  );

  Future<void> deleteAccount() => _api.delete<Object?>('/users/me');

  /// GET /cooks/me/verification → status only (full payload lives in the
  /// verification feature).
  Future<VerificationStatus?> fetchVerificationStatus() async {
    final data = await _api.get<Map<String, dynamic>>('/cooks/me/verification');
    return parseVerificationStatus(data['verificationStatus']);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider)),
);
