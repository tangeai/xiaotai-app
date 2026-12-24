import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/devices/device_repository.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test(
    'calls every device endpoint and parses card and live profile fields',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          requests.add(options);
          final data = switch (options.path) {
            '/v1/user/quota' => <String, Object?>{'quota': 2},
            '/v1/user/device/list' => <Object?>[
              <String, Object?>{
                'device_id': 'TIRZ00000001',
                'device_name': '客厅学习机',
                'status': 1,
                'mac': 'AA:BB:CC:DD:EE:FF',
                'bind_time': '2026-06-18T12:00:00',
                'online': true,
                'future_optional_field': 'ignored safely',
              },
            ],
            '/v1/user/device/bind' ||
            '/v1/user/device/bind-by-id' => <String, Object?>{
              'device_id': 'TIRZ00000001',
              'msg': 'bind success',
            },
            '/v1/user/device/rtc-token' => <String, Object?>{
              'token': 'rtc-token',
              'app_id': 'app-id',
              'endpoint': 'wss://rtc.example.com',
              'in_call': true,
              'profiles': <String, Object?>{
                'stream': <String, Object?>{
                  'camera_rotation': 90,
                  'aspect_ratio': '16:9',
                  'hor_mirror': true,
                  'vert_mirror': false,
                  'object_fit': 'cover',
                },
              },
            },
            _ => <String, Object?>{'msg': 'ok'},
          };
          return (
            statusCode: 200,
            body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': data},
          );
        });
      final repository = ApiDeviceRepository(ApiClient(dio));

      final quota = await repository.getQuota();
      final devices = await repository.getDevices();
      await repository.renameDevice(
        deviceId: 'TIRZ00000001',
        deviceName: ' 书房设备 ',
      );
      await repository.bindWithCode('123456');
      await repository.bindById('tirz00000001');
      await repository.resetDevice('TIRZ00000001');
      final rtcToken = await repository.getRtcToken('TIRZ00000001');

      expect(quota.quota, 2);
      expect(devices, hasLength(1));
      final device = devices.single;
      expect(device.deviceName, '客厅学习机');
      expect(device.online, isTrue);
      expect(rtcToken.appId, 'app-id');
      expect(rtcToken.inCall, isTrue);
      expect(rtcToken.streamProfile?.cameraRotation, 90);
      expect(rtcToken.streamProfile?.aspectRatio, closeTo(16 / 9, 0.0001));
      expect(rtcToken.streamProfile?.horizontalMirror, isTrue);
      expect(rtcToken.streamProfile?.verticalMirror, isFalse);
      expect(rtcToken.streamProfile?.objectFit, 'cover');

      expect(
        requests.map((request) => '${request.method} ${request.path}'),
        <String>[
          'GET /v1/user/quota',
          'GET /v1/user/device/list',
          'PUT /v1/user/device/name',
          'POST /v1/user/device/bind',
          'POST /v1/user/device/bind-by-id',
          'DELETE /v1/user/device/reset',
          'GET /v1/user/device/rtc-token',
        ],
      );
      expect(
        Map<String, Object?>.from(requests[2].data! as Map),
        <String, Object?>{'device_id': 'TIRZ00000001', 'device_name': '书房设备'},
      );
      expect(
        Map<String, Object?>.from(requests[4].data! as Map)['device_id'],
        'TIRZ00000001',
      );
      expect(requests.last.queryParameters['device_id'], 'TIRZ00000001');
    },
  );

  test('maps device business errors to actionable messages', () {
    AppFailure failure(int code) => AppFailure.business(
      code: code,
      message: 'server message',
      serviceKind: ServiceKind.user,
    );

    expect(DeviceErrorMessages.from(failure(4002)), '验证码错误或已过期，请重新触发设备获取验证码');
    expect(DeviceErrorMessages.from(failure(5001)), '网络波动导致授权超时，请稍后重试');
    expect(DeviceErrorMessages.from(failure(6002)), '设备离线，请重新上电联网后重试');
    expect(DeviceErrorMessages.from(failure(6004)), '该设备已被其他账号绑定，请联系原账号或管理员重置');
    expect(DeviceErrorMessages.from(failure(4040)), '设备 ID 不存在，请检查后重试');
  });
}
