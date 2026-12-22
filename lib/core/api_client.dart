import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'config.dart';
import 'debug_log.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? errors;

  ApiException(this.message, {this.statusCode, this.errors});

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const String _tokenKey = 'ozie_token';
  static const String _sessionKey = 'ozie_session';
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  String? _token;

  /// Called when a logged-in request gets 401 (token expired/revoked).
  void Function()? onUnauthorized;

  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
      contentType: Headers.jsonContentType,
      headers: {
        'Accept': 'application/json',
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        'X-Requested-With': 'XMLHttpRequest',
      },
    ),
  );

  bool get hasToken => _token != null && _token!.isNotEmpty;

  /// Current bearer token (for WebView / non-Dio requests that need auth).
  String? get token => _token;

  Future<void> loadToken() async {
    try {
      _token = await _storage
          .read(key: _tokenKey)
          .timeout(const Duration(seconds: 4));
    } catch (e) {
      // Encrypted storage can throw after APK reinstall / Android backup restore.
      DebugLog.warn('loadToken failed -> resetting token: $e', tag: 'AUTH');
      _token = null;
      try {
        await _storage.delete(key: _tokenKey).timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  Future<void> saveToken(String token) async {
    _token = token;
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<void> clearToken() async {
    _token = null;
    await _storage.delete(key: _tokenKey);
    try {
      await _storage.delete(key: _sessionKey);
    } catch (_) {}
  }

  Future<void> saveSession(Map<String, dynamic> data) async {
    try {
      await _storage.write(key: _sessionKey, value: jsonEncode(data));
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> loadSession() async {
    try {
      final raw = await _storage
          .read(key: _sessionKey)
          .timeout(const Duration(seconds: 4));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  /// Appends filters as `&k=v` so they do not wipe `?route=` on the base URL.
  String _withQuery(String path, Map<String, dynamic>? query) {
    if (query == null || query.isEmpty) return path;
    final parts = <String>[];
    query.forEach((k, v) {
      if (v == null) return;
      final s = '$v';
      if (s.isEmpty) return;
      parts.add('${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(s)}');
    });
    if (parts.isEmpty) return path;
    return '$path&${parts.join('&')}';
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? query,
    String? tokenOverride,
    Duration? receiveTimeout,
    bool triggerOnUnauthorized = true,
  }) =>
      _send(
        'GET',
        _withQuery(path, query),
        tokenOverride: tokenOverride,
        receiveTimeout: receiveTimeout,
        triggerOnUnauthorized: triggerOnUnauthorized,
      );

  Future<({List<int> bytes, String contentType})> getBytesWithMeta(
    String path, {
    Map<String, dynamic>? query,
    Duration? receiveTimeout,
    bool triggerOnUnauthorized = true,
  }) async {
    try {
      final res = await _dio.request<List<int>>(
        _withQuery(path, query),
        options: Options(
          method: 'GET',
          responseType: ResponseType.bytes,
          receiveTimeout: receiveTimeout,
          headers: hasToken ? {'Authorization': 'Bearer $_token'} : null,
        ),
      );
      final bytes = res.data;
      if (bytes == null || bytes.isEmpty) {
        throw ApiException('The requested document is empty.');
      }
      final contentType = (res.headers.value('content-type') ?? '').trim();
      return (bytes: bytes, contentType: contentType);
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final data = e.response?.data;
      dynamic decoded = data;
      if (data is List<int>) {
        try {
          decoded = jsonDecode(utf8.decode(data));
        } catch (_) {}
      }
      if (code == 401 && hasToken) {
        await clearToken();
        if (triggerOnUnauthorized) onUnauthorized?.call();
      }
      final serverMsg = _serverMessage(decoded);
      if (serverMsg != null) {
        throw ApiException(serverMsg, statusCode: code);
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError) {
        throw ApiException('Network error. Check your internet connection.');
      }
      throw ApiException(
        'Could not download the requested document${code != null ? ' ($code)' : ''}.',
        statusCode: code,
      );
    }
  }

  Future<List<int>> getBytes(
    String path, {
    Map<String, dynamic>? query,
    Duration? receiveTimeout,
    bool triggerOnUnauthorized = true,
  }) async =>
      (await getBytesWithMeta(
        path,
        query: query,
        receiveTimeout: receiveTimeout,
        triggerOnUnauthorized: triggerOnUnauthorized,
      ))
          .bytes;

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
    bool auth = true,
    bool form = false,
    FormData? formData,
    String? tokenOverride,
    Duration? receiveTimeout,
  }) =>
      _send('POST', _withQuery(path, query),
          body: body,
          formData: formData,
          auth: auth,
          form: form,
          tokenOverride: tokenOverride,
          receiveTimeout: receiveTimeout);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
    bool form = false,
    FormData? formData,
    String? tokenOverride,
    Duration? receiveTimeout,
    bool triggerOnUnauthorized = true,
  }) async {
    final sw = Stopwatch()..start();
    DebugLog.log('-> $method $path', tag: 'API');
    try {
      // tokenOverride = separate login (e.g. delivery boy test login).
      final headers = <String, dynamic>{
        if (tokenOverride != null && tokenOverride.isNotEmpty)
          'Authorization': 'Bearer $tokenOverride'
        else if (auth && hasToken)
          'Authorization': 'Bearer $_token',
      };
      final res = await _dio.request<dynamic>(
        path,
        data: method == 'POST' ? (formData ?? body ?? <String, dynamic>{}) : null,
        options: Options(
          method: method,
          receiveTimeout: receiveTimeout,
          contentType: formData != null
              ? Headers.multipartFormDataContentType
              : form
                  ? Headers.formUrlEncodedContentType
                  : Headers.jsonContentType,
          headers: headers,
        ),
      );
      var data = res.data;
      if (data is String && data.isNotEmpty) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        if (map['success'] == false) {
          final msg = (map['message'] as String?) ?? 'Request failed.';
          DebugLog.warn(
            '<- ${res.statusCode} $method $path (${sw.elapsedMilliseconds}ms) success=false msg="$msg"',
            tag: 'API',
          );
          throw ApiException(
            msg,
            statusCode: res.statusCode,
            errors: map['errors'] is Map
                ? Map<String, dynamic>.from(map['errors'] as Map)
                : null,
          );
        }
        DebugLog.log(
          '<- ${res.statusCode} $method $path (${sw.elapsedMilliseconds}ms)',
          tag: 'API',
        );
        return map;
      }
      final preview = data?.toString() ?? 'null';
      DebugLog.warn(
        '<- ${res.statusCode} $method $path unexpected body: '
        '${preview.length > 160 ? preview.substring(0, 160) : preview}',
        tag: 'API',
      );
      throw ApiException('Unexpected server response.');
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final data = e.response?.data;
      final preview = data is String && data.length > 240
          ? data.substring(0, 240)
          : '$data';
      DebugLog.error(
        'API $method $path (${sw.elapsedMilliseconds}ms)',
        'type=${e.type.name} code=$code err=${e.error} body=$preview',
        null,
        'API',
      );
      if (kDebugMode) {
        debugPrint('[API] ${e.requestOptions.method} ${e.requestOptions.uri}\n'
            '      type=${e.type} code=$code\n'
            '      error=${e.error}\n'
            '      body=${data is String && data.length > 300 ? data.substring(0, 300) : data}');
      }

      if (code == 401 && auth && hasToken && tokenOverride == null) {
        DebugLog.warn('401 Unauthorized on $path -> clearing token', tag: 'AUTH');
        await clearToken();
        if (triggerOnUnauthorized) onUnauthorized?.call();
      }

      final serverMsg = _serverMessage(data);
      if (serverMsg != null) {
        final errs = data is Map ? data['errors'] : null;
        throw ApiException(
          serverMsg,
          statusCode: code,
          errors: errs is Map<String, dynamic> ? errs : null,
        );
      }

      if (e.type == DioExceptionType.receiveTimeout) {
        // Server reachable but slow (e.g. AI voice/text processing).
        throw ApiException('Server took too long to respond. Please try again.');
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionError) {
        throw ApiException('Network error. Check your internet connection.');
      }

      throw ApiException(
        'Server error${code != null ? ' ($code)' : ''}. Please try again.',
        statusCode: code,
      );
    }
  }

  /// Best human message from an error body: {message}, {error: "x"} or
  /// {error: {message: "x"}} (OpenAI style, if the server passes it through).
  static String? _serverMessage(dynamic data) {
    if (data is! Map) return null;
    final m = data['message'];
    if (m is String && m.trim().isNotEmpty) return m;
    final err = data['error'];
    if (err is String && err.trim().isNotEmpty) return err;
    if (err is Map && err['message'] is String) return err['message'] as String;
    return null;
  }
}