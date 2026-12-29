import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/providers.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';

enum AuthStatus { unknown, signedOut, signedIn }

class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.verificationStatus,
    this.clientMode = false,
  });

  final AuthStatus status;
  final AppUser? user;
  final VerificationStatus? verificationStatus;

  /// A cook who is using the customer side of the app to order food.
  /// Means nothing for other roles.
  final bool clientMode;

  bool get isSignedIn => status == AuthStatus.signedIn;
  bool get isCook => user?.isCook ?? false;

  /// Shows the kitchen side of the app: a cook who is not in client mode.
  bool get actsAsCook => isCook && !clientMode;
  bool get isApprovedCook =>
      isCook && verificationStatus == VerificationStatus.approved;

  AuthState copyWith({
    AuthStatus? status,
    AppUser? user,
    VerificationStatus? verificationStatus,
    bool clearVerification = false,
    bool? clientMode,
  }) => AuthState(
    status: status ?? this.status,
    user: user ?? this.user,
    verificationStatus: clearVerification
        ? null
        : (verificationStatus ?? this.verificationStatus),
    clientMode: clientMode ?? this.clientMode,
  );
}

class AuthController extends Notifier<AuthState> {
  static const _verificationKey = 'verificationStatus';
  static const _clientModeKey = 'clientMode';

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    final api = ref.read(apiClientProvider);
    api.onSessionExpired = () {
      if (state.isSignedIn) signOut(callApi: false);
    };
    api.onTokensRefreshed = (raw) {
      if (raw == null) return;
      final user = (state.user ?? AppUser.fromJson(raw)).merge(
        AppUser.fromJson(raw),
      );
      state = state.copyWith(user: user);
      _persistUser();
    };
    return const AuthState();
  }

  /// Restores the saved session on app start.
  Future<void> restore() async {
    final api = ref.read(apiClientProvider);
    await api.loadTokens();
    if (!api.hasSession) {
      state = const AuthState(status: AuthStatus.signedOut);
      return;
    }
    final raw = await ref.read(tokenStorageProvider).readUserJson();
    AppUser? user;
    VerificationStatus? vs;
    var clientMode = false;
    if (raw != null) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        user = AppUser.fromJson(map);
        vs = parseVerificationStatus(map[_verificationKey]);
        clientMode = map[_clientModeKey] == true;
      } catch (_) {}
    }
    if (user == null) {
      await api.clearTokens();
      state = const AuthState(status: AuthStatus.signedOut);
      return;
    }
    state = AuthState(
      status: AuthStatus.signedIn,
      user: user,
      verificationStatus: vs,
      clientMode: clientMode,
    );
    if (user.isCook) {
      // Refresh in the background; routing already uses the cached value.
      refreshVerificationStatus();
    }
  }

  Future<void> login({required String phone, required String password}) async {
    final result = await _repo.login(phone: phone, password: password);
    await ref
        .read(apiClientProvider)
        .setTokens(result.accessToken, result.refreshToken);
    var vs = result.verificationStatus;
    if (result.user.isCook) {
      try {
        vs = await _repo.fetchVerificationStatus() ?? vs;
      } on ApiException catch (_) {}
    }
    state = AuthState(
      status: AuthStatus.signedIn,
      user: result.user,
      verificationStatus: vs,
    );
    await _persistUser();
  }

  /// Registers and signs in right away (the web app sent people back to the
  /// login form and made them type the same credentials again).
  Future<void> registerAndLogin({
    required String firstName,
    required String phone,
    required String password,
    required UserRole role,
  }) async {
    await _repo.register(
      firstName: firstName,
      phone: phone,
      password: password,
      role: role,
    );
    await login(phone: phone, password: password);
  }

  Future<VerificationStatus?> refreshVerificationStatus() async {
    try {
      final vs = await _repo.fetchVerificationStatus();
      setVerificationStatus(vs);
      return vs;
    } on ApiException catch (_) {
      return state.verificationStatus;
    }
  }

  void setVerificationStatus(VerificationStatus? vs) {
    if (vs == state.verificationStatus) return;
    state = state.copyWith(
      verificationStatus: vs,
      clearVerification: vs == null,
    );
    _persistUser();
  }

  /// Moves a cook to the customer side of the app and back. Survives a
  /// restart, because Android may close the app while they pay in Kaspi.
  void setClientMode(bool on) {
    if (!state.isCook || on == state.clientMode) return;
    state = state.copyWith(clientMode: on);
    _persistUser();
  }

  void updateUser(AppUser user) {
    state = state.copyWith(user: user);
    _persistUser();
  }

  Future<void> signOut({bool callApi = true}) async {
    if (callApi) {
      try {
        await _repo.logout();
      } catch (_) {}
    }
    await ref.read(apiClientProvider).clearTokens();
    state = const AuthState(status: AuthStatus.signedOut);
  }

  Future<void> _persistUser() async {
    final user = state.user;
    if (user == null) return;
    await ref
        .read(tokenStorageProvider)
        .saveUserJson(
          json.encode({
            ...user.toJson(),
            _verificationKey: verificationStatusToApi(state.verificationStatus),
            _clientModeKey: state.clientMode,
          }),
        );
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
