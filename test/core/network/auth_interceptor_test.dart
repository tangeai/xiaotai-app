import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/auth_interceptor.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

import '../../helpers/in_memory_session_store.dart';
import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test(
    'adds bearer token and coalesces repeated HTTP 401 notifications',
    () async {
      final seenHeaders = <String?>[];
      final store = InMemorySessionStore(
        credentials: const SessionCredentials(token: 'jwt-token', userId: 'u1'),
      );
      final session = SessionController(store);
      addTearDown(session.dispose);
      await session.restore();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          seenHeaders.add(options.headers['Authorization']?.toString());
          return (
            statusCode: 401,
            body: <String, Object?>{'code': 401, 'msg': 'unauthorized'},
          );
        })
        ..interceptors.add(AuthInterceptor(session));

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
      expect(store.clearCount, 1);
      expect(await store.read(), isNull);
    },
  );

  test('notifies for a business 401 returned with HTTP 200', () async {
    final store = InMemorySessionStore(
      credentials: const SessionCredentials(token: 'jwt-token', userId: 'u1'),
    );
    final session = SessionController(store);
    addTearDown(session.dispose);
    await session.restore();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 200,
          body: <String, Object?>{'code': 401, 'msg': 'unauthorized'},
        ),
      )
      ..interceptors.add(AuthInterceptor(session));

    await dio.get<Object?>('/protected');
    await Future<void>.delayed(Duration.zero);

    expect(store.clearCount, 1);
    expect(await store.read(), isNull);
  });

  for (final sameAccount in [true, false]) {
    test(
      'late 401 cannot end a later login (same credentials: $sameAccount)',
      () async {
        const old = SessionCredentials(token: 'first', userId: '1');
        final next = sameAccount
            ? old
            : const SessionCredentials(token: 'second', userId: '2');
        final store = InMemorySessionStore(credentials: old);
        final session = SessionController(store);
        addTearDown(session.dispose);
        await session.restore();
        final arrived = Completer<void>();
        final release = Completer<void>();
        var count = 0;
        final dio =
            Dio(
                BaseOptions(
                  baseUrl: 'https://example.invalid',
                  validateStatus: (_) => true,
                ),
              )
              ..httpClientAdapter = StubHttpClientAdapter(
                (_) => (statusCode: 401, body: {'code': 401}),
              )
              ..interceptors.add(AuthInterceptor(session))
              ..interceptors.add(
                InterceptorsWrapper(
                  onRequest: (options, handler) async {
                    if (++count <= 2) {
                      if (count == 2) arrived.complete();
                      await release.future;
                    }
                    handler.next(options);
                  },
                ),
              );
        final requests = Future.wait([
          dio.get<void>('/devices'),
          dio.get<void>('/quota'),
        ]);
        await arrived.future;
        await session.signOut();
        await session.completeSignIn(next);
        release.complete();
        await requests;
        await Future<void>.delayed(Duration.zero);
        expect(await store.read(), same(next));
        expect(session.state.credentials, same(next));
        await dio.get<void>('/current');
        await Future<void>.delayed(Duration.zero);
        expect(await store.read(), isNull);
      },
    );
  }
}
