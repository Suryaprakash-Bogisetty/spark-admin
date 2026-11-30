import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// API error (`{"error": {code, message, details, requestId}}`) or a network failure.
class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.details = const {}, this.requestId, this.status});

  factory ApiException.fromDio(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) {
      final err = (data['error'] as Map).cast<String, dynamic>();
      return ApiException(
        err['code'] as String? ?? 'UNKNOWN_ERROR',
        err['message'] as String? ?? '',
        details: (err['details'] as Map?)?.cast<String, dynamic>() ?? const {},
        requestId: err['requestId'] as String?,
        status: e.response?.statusCode,
      );
    }
    return ApiException(
      e.response == null ? 'NETWORK_ERROR' : 'UNKNOWN_ERROR',
      e.response == null ? "Can't reach the Spark API" : 'Unexpected response (${e.response?.statusCode})',
      status: e.response?.statusCode,
    );
  }

  static const sessionEnding = {
    'AUTH_REQUIRED',
    'AUTH_TOKEN_INVALID',
    'AUTH_SESSION_REVOKED',
    'AUTH_REFRESH_INVALID',
    'AUTH_REFRESH_REUSED',
    'ACCOUNT_SUSPENDED',
  };

  final String code;
  final String message;
  final Map<String, dynamic> details;
  final String? requestId;
  final int? status;

  /// What staff see: the server message plus the request id for support.
  String get display => requestId == null ? message : '$message (ref $requestId)';

  @override
  String toString() => 'ApiException($code, $message)';
}

/// Tokens in browser local storage. The portal is staff-only and served over plain HTTP in
/// development (no WebCrypto), so it doesn't use the app's encrypted store.
class TokenStore {
  TokenStore(this._prefs);

  static const _access = 'spark_admin.access';
  static const _refresh = 'spark_admin.refresh';
  final SharedPreferences _prefs;

  String? get accessToken => _prefs.getString(_access);
  String? get refreshToken => _prefs.getString(_refresh);

  Future<void> save(String access, String refresh) async {
    await _prefs.setString(_access, access);
    await _prefs.setString(_refresh, refresh);
  }

  Future<void> clear() async {
    await _prefs.remove(_access);
    await _prefs.remove(_refresh);
  }
}

/// Dio client for `/api/v1` with bearer token and refresh-once on AUTH_TOKEN_EXPIRED.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required this.store,
    required this.onSessionEnded,
    HttpClientAdapter? adapter,
  }) : serverRoot = baseUrl {
    final options = BaseOptions(
      baseUrl: '$baseUrl/api/v1',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
    );
    _plain = Dio(options);
    _dio = Dio(options);
    if (adapter != null) {
      _plain.httpClientAdapter = adapter;
      _dio.httpClientAdapter = adapter;
    }
    _dio.interceptors.add(QueuedInterceptorsWrapper(onRequest: _onRequest, onError: _onError));
  }

  final TokenStore store;
  final void Function() onSessionEnded;
  final String serverRoot;
  late final Dio _dio;
  late final Dio _plain;

  String resolve(String path) => path.startsWith('http') ? path : '$serverRoot$path';

  void _onRequest(RequestOptions o, RequestInterceptorHandler h) {
    final token = store.accessToken;
    if (o.extra['auth'] != false && token != null) o.headers['Authorization'] = 'Bearer $token';
    h.next(o);
  }

  Future<void> _onError(DioException err, ErrorInterceptorHandler h) async {
    final data = err.response?.data;
    final code = data is Map && data['error'] is Map ? (data['error'] as Map)['code'] as String? : null;
    final o = err.requestOptions;
    if (code == 'AUTH_TOKEN_EXPIRED' && o.extra['retried'] != true && store.refreshToken != null) {
      final sentWith = o.headers['Authorization'];
      try {
        if (sentWith == 'Bearer ${store.accessToken}') {
          final r = await _plain.post<dynamic>('/auth/refresh', data: {'refreshToken': store.refreshToken});
          final body = (r.data as Map).cast<String, dynamic>();
          await store.save(body['accessToken'] as String, body['refreshToken'] as String);
        }
        o
          ..extra['retried'] = true
          ..headers['Authorization'] = 'Bearer ${store.accessToken}';
        return h.resolve(await _plain.fetch<dynamic>(o));
      } on DioException catch (e) {
        await store.clear();
        onSessionEnded();
        return h.next(e);
      }
    }
    if (code != null && ApiException.sessionEnding.contains(code) && o.extra['auth'] != false) {
      await store.clear();
      onSessionEnded();
    }
    h.next(err);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get<dynamic>(path, queryParameters: query?..removeWhere((_, v) => v == null)));

  Future<dynamic> post(String path, {Object? body, bool auth = true}) =>
      _send(() => _dio.post<dynamic>(path, data: body, options: Options(extra: {'auth': auth})));

  Future<dynamic> put(String path, {Object? body}) => _send(() => _dio.put<dynamic>(path, data: body));

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      return (await call()).data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
