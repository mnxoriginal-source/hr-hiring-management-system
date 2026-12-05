import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_application_3/core/network/api_client.dart';
import 'package:flutter_application_3/core/network/api_exception.dart';
import 'package:flutter_application_3/core/storage/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory refresh token store.
class MemoryTokenStorage extends TokenStorage {
  String? value;
  @override
  Future<String?> readRefreshToken() async => value;
  @override
  Future<void> writeRefreshToken(String token) async => value = token;
  @override
  Future<void> clear() async => value = null;
}

typedef Handler = ResponseBody Function(RequestOptions o);

/// Dio adapter that answers from a function and records every request.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final Handler handler;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(int status, Object? body) => ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

(ApiClient, FakeAdapter, MemoryTokenStorage) build(Handler h) {
  final storage = MemoryTokenStorage();
  final dio = Dio(BaseOptions(baseUrl: 'http://api.test'));
  final adapter = FakeAdapter(h);
  dio.httpClientAdapter = adapter;
  return (ApiClient(storage: storage, dio: dio), adapter, storage);
}

void main() {
  test('attaches the bearer token, but not on anonymous calls', () async {
    final (api, adapter, _) = build((o) => json(200, {'ok': true}));
    await api.setSession('access-1', 'refresh-1');
    await api.get('/api/jobs/manage');
    await api.post('/api/auth/login', {'email': 'x'}, true);
    expect(adapter.requests[0].headers['Authorization'], 'Bearer access-1');
    expect(adapter.requests[1].headers.containsKey('Authorization'), isFalse);
  });

  test('a 204 No Content counts as success (true), so callers can tell it from failure', () async {
    final (api, _, _) = build((o) => json(204, null));
    expect(await api.post('/api/notifications/read-all'), isTrue);
  });

  test('on 401 it refreshes once, stores the rotated token and retries', () async {
    var calls = 0;
    final (api, adapter, storage) = build((o) {
      if (o.path == '/api/auth/refresh') {
        return json(200, {'accessToken': 'access-2', 'refreshToken': 'refresh-2', 'user': {'id': 1}});
      }
      calls++;
      return o.headers['Authorization'] == 'Bearer access-2' ? json(200, {'value': 42}) : json(401, {'title': 'Unauthorized'});
    });
    Map<String, dynamic>? refreshed;
    api.onRefreshed = (a) => refreshed = a;
    await api.setSession('expired', 'refresh-1');

    final r = await api.getMap('/api/candidates/me');

    expect(r['value'], 42);
    expect(calls, 2);
    expect(storage.value, 'refresh-2');
    expect(refreshed?['accessToken'], 'access-2');
    expect(adapter.requests.where((x) => x.path == '/api/auth/refresh').length, 1);
  });

  test('concurrent 401s share a single refresh request', () async {
    final (api, adapter, _) = build((o) {
      if (o.path == '/api/auth/refresh') return json(200, {'accessToken': 'new', 'refreshToken': 'r2'});
      return o.headers['Authorization'] == 'Bearer new' ? json(200, {'ok': true}) : json(401, null);
    });
    await api.setSession('old', 'r1');
    await Future.wait([api.get('/a'), api.get('/b'), api.get('/c')]);
    expect(adapter.requests.where((x) => x.path == '/api/auth/refresh').length, 1);
  });

  test('when refresh is rejected the session ends and the stored token is removed', () async {
    final (api, _, storage) = build((o) => o.path == '/api/auth/refresh' ? json(401, null) : json(401, null));
    var expired = false;
    api.onSessionExpired = () => expired = true;
    await api.setSession('old', 'revoked');

    await expectLater(api.get('/api/candidates/me'), throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)));
    expect(expired, isTrue);
    expect(storage.value, isNull);
  });

  test('server ProblemDetails become a readable ApiException with code and field errors', () async {
    final (api, _, _) = build((o) => json(400, {
          'title': 'One or more validation errors occurred.',
          'code': 'validation',
          'errors': {
            'Email': ['Enter a valid email address.']
          },
        }));
    try {
      await api.post('/api/auth/register', {});
      fail('expected an exception');
    } on ApiException catch (e) {
      expect(e.statusCode, 400);
      expect(e.code, 'validation');
      expect(e.fieldError('email'), 'Enter a valid email address.');
      expect(e.message, 'Enter a valid email address.');
    }
  });

  test('a 409 conflict keeps the server detail', () async {
    final (api, _, _) = build((o) => json(409, {'title': 'Conflict', 'detail': 'This email address is already registered.', 'code': 'email_taken'}));
    await expectLater(
        api.post('/api/auth/register', {}),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'email_taken')
            .having((e) => e.message, 'message', 'This email address is already registered.')));
  });

  test('download returns bytes and the server file name', () async {
    final (api, _, _) = build((o) => ResponseBody.fromBytes([1, 2, 3], 200, headers: {
          'content-type': ['application/pdf'],
          'content-disposition': ['attachment; filename="Pipeline-report.pdf"'],
        }));
    final f = await api.download('/api/reports/export');
    expect(f.bytes, [1, 2, 3]);
    expect(f.fileName, 'Pipeline-report.pdf');
    expect(f.contentType, 'application/pdf');
  });
}
