import 'package:flutter_test/flutter_test.dart';
import 'package:taptamaq/features/auth/application/auth_controller.dart';
import 'package:taptamaq/features/auth/data/auth_models.dart';
import 'package:taptamaq/router.dart';

AuthState signedIn(UserRole role, [VerificationStatus? vs]) => AuthState(
  status: AuthStatus.signedIn,
  user: AppUser(id: '1', firstName: 'A', role: role),
  verificationStatus: vs,
);

void main() {
  const out = AuthState(status: AuthStatus.signedOut);

  test('unknown state waits on splash', () {
    expect(resolveRedirect(const AuthState(), '/home'), '/splash');
    expect(resolveRedirect(const AuthState(), '/splash'), isNull);
  });

  test('signed out: only auth and legal pages', () {
    expect(resolveRedirect(out, '/home'), '/login');
    expect(resolveRedirect(out, '/cook/dashboard'), '/login');
    expect(resolveRedirect(out, '/login'), isNull);
    expect(resolveRedirect(out, '/register?role=cook'), isNull);
    expect(resolveRedirect(out, '/legal/privacy'), isNull);
    expect(resolveRedirect(out, '/splash'), '/login');
  });

  test('customer is kept out of cook routes', () {
    final s = signedIn(UserRole.user);
    expect(resolveRedirect(s, '/login'), '/home');
    expect(resolveRedirect(s, '/cook/orders'), '/home');
    expect(resolveRedirect(s, '/orders'), isNull);
  });

  test('unverified cook is held on verification', () {
    final s = signedIn(UserRole.cook, VerificationStatus.underReview);
    expect(resolveRedirect(s, '/splash'), '/cook/verify');
    expect(resolveRedirect(s, '/cook/dashboard'), '/cook/verify');
    expect(resolveRedirect(s, '/home'), '/cook/verify');
    expect(resolveRedirect(s, '/cook/verify'), isNull);
    expect(resolveRedirect(s, '/legal/terms'), isNull);
  });

  test('approved cook goes to dashboard', () {
    final s = signedIn(UserRole.cook, VerificationStatus.approved);
    expect(resolveRedirect(s, '/login'), '/cook/dashboard');
    expect(resolveRedirect(s, '/cook/verify'), '/cook/dashboard');
    expect(resolveRedirect(s, '/home'), '/cook/dashboard');
    expect(resolveRedirect(s, '/cook/menu'), isNull);
  });
}
