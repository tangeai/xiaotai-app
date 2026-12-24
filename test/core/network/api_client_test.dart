import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/safe_http_log_interceptor.dart';
import 'package:thingconnect/core/network/service_kind.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test('HTTP 429 without a business envelope retains the rate limit', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (_) => (statusCode: 429, body: null),
      );
    await expectLater(
      ApiClient(dio).post<Object?>(
        '/v1/user/send-code',
        serviceKind: ServiceKind.user,
        decode: (json) => json,
      ),
      throwsA(isA<AppFailure>().having((e) => e.httpStatus, 'httpStatus', 429)),
    );
  });
  test('preserves envelope metadata for successful responses', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 200,
          body: <String, Object?>{
            'code': 200,
            'msg': 'ok',
            'data': <String, Object?>{'id': 'device-1'},
          },
        ),
      );
    final client = ApiClient(dio);

    final envelope = await client.get<String>(
      '/v1/user/device/list',
      serviceKind: ServiceKind.user,
      decode: (json) => (json as Map<String, Object?>)['id']! as String,
    );

    expect(envelope.data, 'device-1');
    expect(envelope.serviceKind, ServiceKind.user);
    expect(envelope.httpStatus, 200);
    expect(envelope.requestId, 'request-1');
  });

  test('treats HTTP 200 call-server business codes as failures', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 200,
          body: <String, Object?>{
            'code': 40205,
            'msg': 'contact not found',
            'data': null,
          },
        ),
      );
    final client = ApiClient(dio);

    expect(
      () => client.get<Object?>(
        '/call/contacts',
        serviceKind: ServiceKind.call,
        decode: (json) => json,
      ),
      throwsA(
        isA<AppFailure>()
            .having((failure) => failure.businessCode, 'businessCode', 40205)
            .having(
              (failure) => failure.serviceKind,
              'serviceKind',
              ServiceKind.call,
            ),
      ),
    );
  });

  test('reports malformed AI responses as parsing failures', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (statusCode: 200, body: <String>['invalid']),
      );
    final client = ApiClient(dio);

    expect(
      () => client.get<Object?>(
        '/ai/roles',
        serviceKind: ServiceKind.ai,
        decode: (json) => json,
      ),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.kind,
          'kind',
          FailureKind.parsing,
        ),
      ),
    );
  });

  test(
    'forwards controlled multipart options without changing decoding',
    () async {
      RequestOptions? captured;
      final progress = <(int, int)>[];
      final cancelToken = CancelToken();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          captured = options;
          options.onSendProgress?.call(4, 8);
          return (
            statusCode: 200,
            body: <String, Object?>{
              'code': 200,
              'msg': 'ok',
              'data': <String, Object?>{'file_id': 'file-1'},
            },
          );
        });
      final client = ApiClient(dio);
      final formData = FormData.fromMap(<String, Object?>{
        'file': MultipartFile.fromString('fixture', filename: 'fixture.txt'),
      });

      final envelope = await client.post<String>(
        '/v1/ai/knowledge/files',
        serviceKind: ServiceKind.ai,
        data: formData,
        contentType: Headers.multipartFormDataContentType,
        onSendProgress: (sent, total) => progress.add((sent, total)),
        cancelToken: cancelToken,
        decode: (json) => (json as Map)['file_id']! as String,
      );

      expect(envelope.data, 'file-1');
      expect(captured?.data, same(formData));
      expect(captured?.contentType, startsWith('multipart/form-data'));
      expect(captured?.cancelToken, same(cancelToken));
      expect(progress, <(int, int)>[(4, 8)]);
    },
  );

  test(
    'does not retain sensitive request data in transport failures',
    () async {
      const secret = 'never-log-this-bearer';
      final logs = <String>[];
      AppLogger.setObserverForTesting(logs.add);
      addTearDown(() => AppLogger.setObserverForTesting(null));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            error: StateError('socket unavailable'),
          );
        });
      dio.interceptors.add(SafeHttpLogInterceptor());
      final client = ApiClient(dio);

      AppFailure? failure;
      try {
        await client.post<Object?>(
          '/v1/ai/mcp/app-tools',
          serviceKind: ServiceKind.ai,
          data: <String, Object?>{
            'config': <String, Object?>{
              'authentication': <String, Object?>{
                'type': 'BearerToken',
                'bearer_token': secret,
              },
            },
          },
          decode: (json) => json,
        );
      } on AppFailure catch (error) {
        failure = error;
      }

      expect(failure, isNotNull);
      expect(failure!.kind, FailureKind.network);
      expect(failure.cause, DioExceptionType.connectionError);
      expect(failure.toString(), isNot(contains(secret)));
      expect(failure.cause.toString(), isNot(contains(secret)));
      expect(logs.join('\n'), contains('HTTP error'));
      expect(logs.join('\n'), isNot(contains(secret)));
    },
  );

  test('does not retain AI messages that echo private input', () async {
    const secret = 'private-role-prompt-or-token';
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 200,
          body: <String, Object?>{
            'code': 40000,
            'msg': 'invalid input: $secret',
            'data': null,
          },
        ),
      );
    final client = ApiClient(dio);

    AppFailure? failure;
    try {
      await client.post<Object?>(
        '/v1/ai/roles',
        serviceKind: ServiceKind.ai,
        data: const <String, Object?>{'prompt': secret},
        decode: (json) => json,
      );
    } on AppFailure catch (error) {
      failure = error;
    }

    expect(failure?.businessCode, 40000);
    expect(failure?.message, isNot(contains(secret)));
    expect(failure.toString(), isNot(contains(secret)));
  });
}
