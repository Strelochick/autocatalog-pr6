import 'role.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    this.recordId = '',
  });

  final int id;
  final String email;
  final String name;
  final AppRole role;
  final String recordId;

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: (json['id'] as num).toInt(),
    email: json['email'] as String,
    name: json['name'] as String,
    role: AppRolePermissions.parseServerValue(json['role']),
    recordId: json['recordId'] as String? ?? '',
  );

  Map<String, Object> toJson() => {
    'id': id,
    'email': email,
    'name': name,
    'role': role.serverValue,
    if (recordId.isNotEmpty) 'recordId': recordId,
  };
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.accessExpiresAt,
    required this.sessionExpiresAt,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime accessExpiresAt;
  final DateTime sessionExpiresAt;
  final AppUser user;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    accessExpiresAt: DateTime.parse(json['accessExpiresAt'] as String),
    sessionExpiresAt: DateTime.parse(json['sessionExpiresAt'] as String),
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
  );
}
