import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/config/env.dart';

class AuthTokens {
  final String idToken;
  final String accessToken;
  final String refreshToken;

  const AuthTokens({
    required this.idToken,
    required this.accessToken,
    required this.refreshToken,
  });
}

abstract class AuthRepository {
  Future<AuthTokens?> loadStoredTokens();
  Future<AuthTokens> signIn(String email, String password);
  Future<void> signUp(String email, String password);
  Future<void> confirmSignUp(String email, String code);
  Future<AuthTokens?> refresh();
  Future<void> signOut();
}

/// Cognito HTTP JSON-RPC implementation (works identically on Android and Web).
class CognitoHttpAuthRepository implements AuthRepository {
  final _storage = const FlutterSecureStorage();
  final _dio = Dio(
    BaseOptions(
      baseUrl: 'https://cognito-idp.${Env.awsRegion}.amazonaws.com/',
      headers: {'Content-Type': 'application/x-amz-json-1.1'},
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  static const _kId = 'wh_id_token';
  static const _kAccess = 'wh_access_token';
  static const _kRefresh = 'wh_refresh_token';

  Future<Map<String, dynamic>> _call(String target, Map<String, dynamic> body) async {
    if (kDebugMode) debugPrint('[COGNITO REQ] $target');
    try {
      final resp = await _dio.post(
        '',
        data: jsonEncode(body),
        options: Options(headers: {'X-Amz-Target': 'AWSCognitoIdentityProviderService.$target'}),
      );
      if (kDebugMode) debugPrint('[COGNITO RES] ${resp.statusCode} $target');
      return Map<String, dynamic>.from(resp.data is String ? jsonDecode(resp.data) : resp.data);
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint('[COGNITO ERR] ${e.response?.statusCode} $target -> ${e.response?.data ?? e.message}');
      }
      rethrow;
    }
  }

  @override
  Future<AuthTokens?> loadStoredTokens() async {
    final id = await _storage.read(key: _kId);
    final acc = await _storage.read(key: _kAccess);
    final ref = await _storage.read(key: _kRefresh);
    if (id == null || id.isEmpty) return null;
    return AuthTokens(idToken: id, accessToken: acc ?? '', refreshToken: ref ?? '');
  }

  @override
  Future<AuthTokens> signIn(String email, String password) async {
    final res = await _call('InitiateAuth', {
      'AuthFlow': 'USER_PASSWORD_AUTH',
      'ClientId': Env.cognitoClientId,
      'AuthParameters': {'USERNAME': email.trim(), 'PASSWORD': password},
    });
    final auth = Map<String, dynamic>.from(res['AuthenticationResult']);
    final tokens = AuthTokens(
      idToken: auth['IdToken'] as String,
      accessToken: auth['AccessToken'] as String,
      refreshToken: (auth['RefreshToken'] ?? '') as String,
    );
    await _save(tokens);
    return tokens;
  }

  @override
  Future<void> signUp(String email, String password) async {
    await _call('SignUp', {
      'ClientId': Env.cognitoClientId,
      'Username': email.trim(),
      'Password': password,
      'UserAttributes': [
        {'Name': 'email', 'Value': email.trim()},
      ],
    });
  }

  @override
  Future<void> confirmSignUp(String email, String code) async {
    await _call('ConfirmSignUp', {
      'ClientId': Env.cognitoClientId,
      'Username': email.trim(),
      'ConfirmationCode': code.trim(),
    });
  }

  @override
  Future<AuthTokens?> refresh() async {
    final ref = await _storage.read(key: _kRefresh);
    if (ref == null || ref.isEmpty) return null;
    try {
      final res = await _call('InitiateAuth', {
        'AuthFlow': 'REFRESH_TOKEN_AUTH',
        'ClientId': Env.cognitoClientId,
        'AuthParameters': {'REFRESH_TOKEN': ref},
      });
      final auth = Map<String, dynamic>.from(res['AuthenticationResult']);
      final tokens = AuthTokens(
        idToken: auth['IdToken'] as String,
        accessToken: auth['AccessToken'] as String,
        refreshToken: ref,
      );
      await _save(tokens);
      return tokens;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    await _storage.delete(key: _kId);
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }

  Future<void> _save(AuthTokens t) async {
    await _storage.write(key: _kId, value: t.idToken);
    await _storage.write(key: _kAccess, value: t.accessToken);
    if (t.refreshToken.isNotEmpty) {
      await _storage.write(key: _kRefresh, value: t.refreshToken);
    }
  }
}
