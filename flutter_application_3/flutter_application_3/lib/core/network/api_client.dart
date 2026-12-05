import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

/// HTTP client for the backend.
///
/// * The access token lives in memory only.
/// * On a 401 the client performs ONE refresh (shared by concurrent requests),
///   persists the rotated refresh token and retries the request once.
/// * If refresh fails, [onSessionExpired] is called and the error is rethrown.
///
/// Authorization is never decided here: the backend enforces every rule.
class ApiClient {
  ApiClient({required this.storage, Dio? dio, String? baseUrl})
      : dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
              connectTimeout: AppConfig.requestTimeout,
              receiveTimeout: AppConfig.requestTimeout,
              sendTimeout: const Duration(minutes: 2),
              headers: {'Accept': 'application/json'},
            )) {
    this.dio.interceptors.add(InterceptorsWrapper(onRequest: _onRequest, onError: _onError));
  }

  final Dio dio;
  final TokenStorage storage;
  String? _accessToken;
  Future<Map<String, dynamic>?>? _refreshing;

  /// Called with the fresh auth payload after a silent refresh.
  void Function(Map<String, dynamic> auth)? onRefreshed;

  /// Called when the session can no longer be renewed.
  void Function()? onSessionExpired;

  bool get hasAccessToken => _accessToken != null;

  Future<void> setSession(String accessToken, String refreshToken) async {
    _accessToken = accessToken;
    await storage.writeRefreshToken(refreshToken);
  }

  Future<void> clearSession() async {
    _accessToken = null;
    await storage.clear();
  }

  void _onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _accessToken;
    if (token != null && options.extra['anonymous'] != true) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final isAuthCall = options.path.startsWith('/api/auth/') && !options.path.endsWith('/me');
    if (err.response?.statusCode == 401 && options.extra['retried'] != true && !isAuthCall && _accessToken != null) {
      final auth = await refreshSession();
      if (auth != null) {
        options.extra['retried'] = true;
        options.headers['Authorization'] = 'Bearer $_accessToken';
        try {
          final response = await dio.fetch(options);
          return handler.resolve(response);
        } on DioException catch (e) {
          return handler.next(e);
        }
      }
      onSessionExpired?.call();
    }
    handler.next(err);
  }

  /// Exchanges the stored refresh token for a new pair. Concurrent callers share one request.
  Future<Map<String, dynamic>?> refreshSession() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<Map<String, dynamic>?> _doRefresh() async {
    final refresh = await storage.readRefreshToken();
    if (refresh == null || refresh.isEmpty) return null;
    try {
      final r = await dio.post('/api/auth/refresh',
          data: {'refreshToken': refresh}, options: Options(extra: {'anonymous': true}));
      final data = Map<String, dynamic>.from(r.data as Map);
      await setSession(data['accessToken'] as String, data['refreshToken'] as String);
      onRefreshed?.call(data);
      return data;
    } on DioException catch (e) {
      // Only a definitive rejection ends the session; a network error keeps the stored token.
      if (e.response?.statusCode == 401 || e.response?.statusCode == 400) await clearSession();
      return null;
    }
  }

  // ------------------------------------------------------------ verbs

  Future<T> _wrap<T>(Future<Response> Function() call) async {
    try {
      final r = await call();
      // 204 No Content arrives as null/'' — return true so callers can tell success from failure (runAction returns null on failure).
      final d = r.data;
      return (d == null || d == '' ? true : d) as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _wrap(() => dio.get(path, queryParameters: _clean(query)));

  Future<dynamic> post(String path, [Object? body, bool anonymous = false]) =>
      _wrap(() => dio.post(path, data: body ?? const {}, options: Options(extra: {'anonymous': anonymous})));

  Future<dynamic> put(String path, Object body) => _wrap(() => dio.put(path, data: body));

  Future<dynamic> delete(String path) => _wrap(() => dio.delete(path));

  Future<Map<String, dynamic>> getMap(String path, {Map<String, dynamic>? query}) async =>
      Map<String, dynamic>.from(await get(path, query: query) as Map);

  Future<List<Map<String, dynamic>>> getList(String path, {Map<String, dynamic>? query}) async =>
      ((await get(path, query: query)) as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<Map<String, dynamic>> postMap(String path, [Object? body]) async =>
      Map<String, dynamic>.from(await post(path, body) as Map);

  Future<Map<String, dynamic>> putMap(String path, Object body) async =>
      Map<String, dynamic>.from(await put(path, body) as Map);

  /// Multipart upload of a single file field named "file".
  Future<Map<String, dynamic>> upload(String path, Uint8List bytes, String fileName,
      {void Function(double progress)? onProgress}) async {
    try {
      final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: fileName)});
      final r = await dio.post(path, data: form, onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      });
      return Map<String, dynamic>.from(r.data as Map);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Downloads a protected file (the bearer token is attached) and returns its bytes and name.
  Future<({Uint8List bytes, String fileName, String contentType})> download(String path,
      {Map<String, dynamic>? query}) async {
    try {
      final r = await dio.get<List<int>>(path,
          queryParameters: _clean(query), options: Options(responseType: ResponseType.bytes));
      final disposition = r.headers.value('content-disposition') ?? '';
      final match = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''', caseSensitive: false).firstMatch(disposition);
      final name = match != null ? Uri.decodeComponent(match.group(1)!) : path.split('/').last;
      return (
        bytes: Uint8List.fromList(r.data ?? const []),
        fileName: name,
        contentType: r.headers.value('content-type') ?? 'application/octet-stream'
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    final out = <String, dynamic>{};
    q.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.trim().isEmpty) return;
      out[k] = v is DateTime ? v.toUtc().toIso8601String() : v;
    });
    return out;
  }
}
