import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test('uses encoded paths and exact create join and leave bodies', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requests.add(options);
        return (
          statusCode: 200,
          body: <String, Object?>{
            'code': 200,
            'msg': 'ok',
            'data': <String, Object?>{
              'online': true,
              'desired_state': 'joined',
              'state': 'joined',
              'room_id': 'room-1',
              'room_code': '123456',
              'online_count': 2,
              'password_set': true,
              'assignment_version': 9,
            },
          },
        );
      });
    final repository = ApiGroupTalkRepository(ApiClient(dio));

    await repository.getSnapshot('device/a b');
    await repository.createRoom(deviceId: 'device/a b', password: '0123');
    await repository.joinRoom(
      deviceId: 'device/a b',
      roomCode: '123456',
      password: '',
    );
    await repository.leaveRoom(
      deviceId: 'device/a b',
      assignment: const GroupTalkAssignment(
        roomId: 'room-1',
        assignmentVersion: 9,
      ),
    );

    expect(
      requests.map((request) => '${request.method} ${request.path}'),
      <String>[
        'GET /v1/call/group/web/device/device%2Fa%20b',
        'POST /v1/call/group/web/device/device%2Fa%20b/create',
        'POST /v1/call/group/web/device/device%2Fa%20b/join',
        'POST /v1/call/group/web/device/device%2Fa%20b/leave',
      ],
    );
    expect(
      Map<String, Object?>.from(requests[1].data! as Map),
      <String, Object?>{'password': '0123'},
    );
    expect(
      Map<String, Object?>.from(requests[2].data! as Map),
      <String, Object?>{'room_code': '123456', 'password': ''},
    );
    expect(
      Map<String, Object?>.from(requests[3].data! as Map),
      <String, Object?>{'room_id': 'room-1', 'assignment_version': 9},
    );
    expect(requests[1].queryParameters, isEmpty);
  });

  test('rejects invalid input before issuing a request', () async {
    var requestCount = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requestCount++;
        return (statusCode: 500, body: null);
      });
    final repository = ApiGroupTalkRepository(ApiClient(dio));

    await expectLater(
      repository.createRoom(deviceId: 'device-1', password: '１２３４'),
      throwsA(isA<AppFailure>()),
    );
    await expectLater(
      repository.joinRoom(
        deviceId: 'device-1',
        roomCode: ' 123456',
        password: '',
      ),
      throwsA(isA<AppFailure>()),
    );
    expect(requestCount, 0);
  });

  test(
    'preserves business failure metadata through the shared client',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          return (
            statusCode: 409,
            body: <String, Object?>{
              'code': 40000,
              'msg': '房间状态已变化',
              'data': null,
            },
          );
        });
      final repository = ApiGroupTalkRepository(ApiClient(dio));

      await expectLater(
        repository.getSnapshot('device-1'),
        throwsA(
          isA<AppFailure>()
              .having((error) => error.businessCode, 'businessCode', 40000)
              .having((error) => error.httpStatus, 'httpStatus', 409)
              .having((error) => error.requestId, 'requestId', 'request-1'),
        ),
      );
    },
  );
}
