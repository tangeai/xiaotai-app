import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/auth_interceptor.dart';
import 'package:thingconnect/core/storage/session_store.dart';

import '../../helpers/in_memory_session_store.dart';
import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test(
    'adds bearer token and coalesces repeated HTTP 401 notifications',
    () async {
      var unauthorizedCount = 0;
      final seenHeaders = <String?>[];
      final store = InMemorySessionStore(
        credentials: const SessionCredentials(token: 'jwt-token', userId: 'u1'),
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          seenHeaders.add(options.headers['Authorization']?.toString());
          return (
            statusCode: 401,
            body: <String, Object?>{'code': 401, 'msg': 'unauthorized'},
          );
        })
        ..interceptors.add(
          AuthInterceptor(
            sessionStore: store,
            onUnauthorized: () async {
              unauthorizedCount += 1;
            },
          ),
        );

      Future<void> send() async {
        try {
          await dio.get<Object?>('/protected');
        } on DioException {
          // Expected from the stubbed 401 response.
        }
      }

      await Future.wait<void>(<Future<void>>[send(), send(), send()]);
      await Future<void>.delayed(Duration.zero);

      expect(seenHeaders, everyElement('Bearer jwt-token'));
      expect(unauthorizedCount, 1);
    },
  );

  test('notifies for a business 401 returned with HTTP 200', () async {
    var unauthorizedCount = 0;
    final store = InMemorySessionStore(
      credentials: const SessionCredentials(token: 'jwt-token', userId: 'u1'),
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 200,
          body: <String, Object?>{'code': 401, 'msg': 'unauthorized'},
        ),
      )
      ..interceptors.add(
        AuthInterceptor(
          sessionStore: store,
          onUnauthorized: () async {
            unauthorizedCount += 1;
          },
        ),
      );

    await dio.get<Object?>('/protected');
    await Future<void>.delayed(Duration.zero);

    expect(unauthorizedCount, 1);
  });
}
