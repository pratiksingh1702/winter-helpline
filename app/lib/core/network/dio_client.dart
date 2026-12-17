import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../config/env.dart';
import 'api_exception.dart';

typedef TokenGetter = Future<String?> Function();
typedef TokenRefresher = Future<String?> Function();

/// Creates the single Dio instance with timeouts, auth, retry (GET only), and error mapping.
Dio createDioClient({
  required TokenGetter getIdToken,
  required TokenRefresher refreshIdToken,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: Env.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: {'Content-Type': 'application/json'},
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final isPublic = options.path.startsWith('/v1/public/');
        if (!isPublic && options.extra['skipAuth'] != true) {
          final tok = await getIdToken();
          if (tok != null && tok.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $tok';
          }
        }
        if (kDebugMode) {
          debugPrint('[HTTP REQ] ${options.method} ${options.uri}');
        }
        handler.next(options);
      },
      onResponse: (response, handler) {
        if (kDebugMode) {
          debugPrint(
            '[HTTP RES] ${response.statusCode} ${response.requestOptions.method} ${response.requestOptions.path} -> ${_redactData(response.data)}',
          );
        }
        handler.next(response);
      },
      onError: (err, handler) async {
        final req = err.requestOptions;
        final status = err.response?.statusCode ?? 0;
        if (kDebugMode) {
          debugPrint(
            '[HTTP ERR] $status ${req.method} ${req.path} -> ${err.message} | data=${_redactData(err.response?.data)}',
          );
        }

        // Retry 401 once after refreshing Cognito token
        if (status == 401 && req.extra['retriedAuth'] != true && !req.path.startsWith('/v1/public/')) {
          final newTok = await refreshIdToken();
          if (newTok != null && newTok.isNotEmpty) {
            req.extra['retriedAuth'] = true;
            req.headers['Authorization'] = 'Bearer $newTok';
            try {
              final resp = await dio.fetch(req);
              return handler.resolve(resp);
            } on DioException catch (e2) {
              return handler.next(e2);
            }
          }
        }

        // Retry idempotent GETs on network failure (max 2)
        final retryCount = (req.extra['getRetries'] as int?) ?? 0;
        if (req.method == 'GET' && err.response == null && retryCount < 2) {
          req.extra['getRetries'] = retryCount + 1;
          try {
            final resp = await dio.fetch(req);
            return handler.resolve(resp);
          } on DioException catch (e2) {
            return handler.next(e2);
          }
        }

        final data = err.response?.data;
        if (data is Map && data['error'] is Map) {
          final eMap = data['error'] as Map;
          return handler.reject(
            DioException(
              requestOptions: req,
              response: err.response,
              error: ApiException(
                statusCode: status,
                code: (eMap['code'] ?? 'INTERNAL').toString(),
                message: (eMap['message'] ?? 'Request failed').toString(),
              ),
            ),
          );
        }
        handler.next(err);
      },
    ),
  );

  return dio;
}

dynamic _redactData(dynamic data) {
  if (data is Map) {
    return data.map((k, v) {
      final key = k.toString().toLowerCase();
      if (key.contains('token') || key.contains('phone') || key.contains('password')) {
        return MapEntry(k, '[REDACTED]');
      }
      return MapEntry(k, _redactData(v));
    });
  }
  if (data is List) {
    return data.map(_redactData).toList();
  }
  return data;
}
