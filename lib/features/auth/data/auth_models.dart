enum UserRole { user, cook, admin }

UserRole parseRole(Object? v) => switch ('$v'.toUpperCase()) {
  'COOK' => UserRole.cook,
  'ADMIN' => UserRole.admin,
  _ => UserRole.user,
};

String roleToApi(UserRole r) => switch (r) {
  UserRole.cook => 'COOK',
  UserRole.admin => 'ADMIN',
  UserRole.user => 'USER',
};

enum VerificationStatus { pending, underReview, approved, rejected }

VerificationStatus? parseVerificationStatus(Object? v) =>
    switch ('$v'.toUpperCase()) {
      'PENDING' => VerificationStatus.pending,
      'UNDER_REVIEW' => VerificationStatus.underReview,
      'APPROVED' => VerificationStatus.approved,
      'REJECTED' => VerificationStatus.rejected,
      _ => null,
    };

String? verificationStatusToApi(VerificationStatus? s) => switch (s) {
  VerificationStatus.pending => 'PENDING',
  VerificationStatus.underReview => 'UNDER_REVIEW',
  VerificationStatus.approved => 'APPROVED',
  VerificationStatus.rejected => 'REJECTED',
  null => null,
};

class AppUser {
  const AppUser({
    required this.id,
    required this.firstName,
    required this.role,
    this.phone,
    this.lastName,
    this.email,
    this.avatarUrl,
  });

  final String id;
  final String firstName;
  final String? lastName;
  final String? phone;
  final String? email;
  final String? avatarUrl;
  final UserRole role;

  bool get isCook => role == UserRole.cook;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: '${j['id']}',
    firstName: (j['firstName'] as String?) ?? '',
    lastName: j['lastName'] as String?,
    phone: j['phone'] as String?,
    email: j['email'] as String?,
    avatarUrl: j['avatarUrl'] as String?,
    role: parseRole(j['role']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'firstName': firstName,
    'lastName': lastName,
    'phone': phone,
    'email': email,
    'avatarUrl': avatarUrl,
    'role': roleToApi(role),
  };

  AppUser merge(AppUser? other) => other == null
      ? this
      : AppUser(
          id: other.id,
          firstName: other.firstName.isNotEmpty ? other.firstName : firstName,
          lastName: other.lastName ?? lastName,
          phone: other.phone ?? phone,
          email: other.email ?? email,
          avatarUrl: other.avatarUrl ?? avatarUrl,
          role: other.role,
        );
}

class AuthResult {
  AuthResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    this.verificationStatus,
  });

  final String accessToken;
  final String refreshToken;
  final AppUser user;
  final VerificationStatus? verificationStatus;

  factory AuthResult.fromJson(Map<String, dynamic> j) {
    final user = j['user'] as Map<String, dynamic>? ?? const {};
    final cook = user['cook'];
    return AuthResult(
      accessToken: j['accessToken'] as String,
      refreshToken: j['refreshToken'] as String,
      user: AppUser.fromJson(user),
      verificationStatus: cook is Map
          ? parseVerificationStatus(cook['verificationStatus'])
          : null,
    );
  }
}
