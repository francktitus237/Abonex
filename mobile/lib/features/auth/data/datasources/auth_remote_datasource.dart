import 'package:dio/dio.dart';

import '../../../../core/network/api_endpoints.dart';
import '../models/auth_tokens_model.dart';
import '../models/user_model.dart';

/// Accès réseau pur à l'API d'authentification.
/// Zéro logique métier : on appelle, on parse, on laisse remonter
/// les DioException (le repository les traduit en Failure).
abstract class AuthRemoteDataSource {
  /// POST /auth/login/ → {access, refresh, user}
  Future<({AuthTokensModel tokens, UserModel user})> login({
    required String email,
    required String password,
  });

  /// POST /auth/register/ → {access, refresh, user}
  Future<({AuthTokensModel tokens, UserModel user})> register({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
    String? country,

    /// 'personal' | 'business' — type de compte choisi à
    /// l'inscription (espace entreprise = employés + rôles).
    String? kind,
  });

  /// GET /auth/me/ → user
  Future<UserModel> me();

  /// PATCH /auth/me/ {first_name?, last_name?, email?, language?,
  /// avatar: '' pour retirer la photo} → user
  Future<UserModel> updateMe(Map<String, dynamic> payload);

  /// PATCH /auth/me/ multipart {avatar: fichier} → user
  /// PATCH /users/me/ multipart — avatar. Sur le web [path]
  /// est null : passer les [bytes] de l'image.
  Future<UserModel> uploadAvatar({
    String? path,
    List<int>? bytes,
    String? filename,
  });

  /// POST /auth/password/change/ → 204
  Future<void> changePassword(String current, String next);

  /// PATCH /workspace/setup/ {default_currency} → user complet
  Future<UserModel> updateWorkspace(Map<String, dynamic> payload);

  /// POST /auth/logout/ {refresh} → blacklist du refresh token.
  Future<void> logout(String refreshToken);

  /// POST /auth/password/forgot/ {email}
  Future<void> forgotPassword(String email);

  /// 2FA : verify = 2ᵉ étape du login ; setup/enable/disable
  /// = gestion du TOTP dans le profil (étude Phase 4).
  Future<({AuthTokensModel tokens, UserModel user})> verify2fa({
    required String preToken,
    required String code,
  });
  Future<Map<String, dynamic>> totpSetup();
  Future<void> totpEnable(String code);
  Future<void> totpDisable(String code);
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  AuthRemoteDataSourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<({AuthTokensModel tokens, UserModel user})> login({
    required String email,
    required String password,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.login,
      data: {'email': email, 'password': password},
    );
    final data = res.data!;
    // 2FA activée côté compte → le backend répond
    // {requires_2fa, pre_token} : le code TOTP manque.
    if (data['requires_2fa'] == true) {
      throw TwoFaRequiredException(data['pre_token'] as String);
    }
    return (
      tokens: AuthTokensModel(
        access: data['access'] as String,
        refresh: data['refresh'] as String,
      ),
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  @override
  Future<({AuthTokensModel tokens, UserModel user})> register({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
    String? country,
    String? kind,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      ApiEndpoints.register,
      data: {
        'email': email,
        'password': password,
        'first_name': ?firstName,
        'last_name': ?lastName,
        'country': ?country,
        'kind': ?kind,
      },
    );
    final data = res.data!;
    return (
      tokens: AuthTokensModel(
        access: data['access'] as String,
        refresh: data['refresh'] as String,
      ),
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  @override
  Future<UserModel> me() async {
    final res = await _dio.get<Map<String, dynamic>>(ApiEndpoints.me);
    return UserModel.fromJson(res.data!);
  }

  @override
  Future<UserModel> updateMe(Map<String, dynamic> payload) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.me,
      data: payload,
    );
    return UserModel.fromJson(res.data!);
  }

  @override
  Future<UserModel> uploadAvatar({
    String? path,
    List<int>? bytes,
    String? filename,
  }) async {
    final MultipartFile part;
    if (bytes != null) {
      part = MultipartFile.fromBytes(
        bytes,
        filename: filename ?? 'avatar.png',
      );
    } else {
      part = await MultipartFile.fromFile(
        path!,
        filename: filename ?? 'avatar.png',
      );
    }
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.me,
      data: FormData.fromMap({'avatar': part}),
    );
    return UserModel.fromJson(res.data!);
  }

  @override
  Future<void> changePassword(String current, String next) async {
    await _dio.post<void>(
      ApiEndpoints.changePassword,
      data: {'current_password': current, 'new_password': next},
    );
  }

  @override
  Future<UserModel> updateWorkspace(Map<String, dynamic> payload) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      ApiEndpoints.workspaceSetup,
      data: payload,
    );
    return UserModel.fromJson(res.data!);
  }

  @override
  Future<void> logout(String refreshToken) async {
    await _dio.post<void>(ApiEndpoints.logout, data: {'refresh': refreshToken});
  }

  @override
  Future<void> forgotPassword(String email) async {
    await _dio.post<void>(ApiEndpoints.forgotPassword, data: {'email': email});
  }

  @override
  Future<({AuthTokensModel tokens, UserModel user})> verify2fa({
    required String preToken,
    required String code,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      'auth/2fa/verify/',
      data: {'pre_token': preToken, 'code': code},
    );
    final data = res.data!;
    return (
      tokens: AuthTokensModel(
        access: data['access'] as String,
        refresh: data['refresh'] as String,
      ),
      user: UserModel.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  @override
  Future<Map<String, dynamic>> totpSetup() async {
    final res = await _dio.post<Map<String, dynamic>>(
      'auth/2fa/setup/',
    );
    return res.data ?? {};
  }

  @override
  Future<void> totpEnable(String code) =>
      _dio.post<void>('auth/2fa/enable/', data: {'code': code});

  @override
  Future<void> totpDisable(String code) =>
      _dio.post<void>('auth/2fa/disable/', data: {'code': code});
}

/// 2FA : signal métier porté hors DioException — le repository
/// le convertit en `TwoFaRequired` (Failure).
class TwoFaRequiredException implements Exception {
  const TwoFaRequiredException(this.preToken);
  final String preToken;
}
