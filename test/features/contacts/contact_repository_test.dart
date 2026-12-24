import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';
import 'package:thingconnect/features/contacts/contact_repository.dart';

import '../../helpers/contact_fixtures.dart';
import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test('calls all contact endpoints and preserves type permissions', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requests.add(options);
        final data = switch (options.path) {
          '/v1/call/user/contacts' => <String, Object?>{
            'contacts': <Object?>[
              <String, Object?>{
                'id': 11,
                'device_id': 'TIRZ00000002',
                'type': 'device',
                'remark': '门铃',
                'source': 'manual',
                'online': true,
              },
              <String, Object?>{
                'id': 12,
                'device_id': 'TIRZ00000003',
                'type': 'device',
                'remark': '',
                'source': 'auto',
                'online': false,
              },
              <String, Object?>{
                'id': 13,
                'device_id': 'wx-open-id',
                'type': 'voip',
                'remark': '微信联系人',
                'source': 'voip',
                'wx_open_id': 'wx-open-id',
                'wx_app_id': 'wx-app-id',
                'wx_model_id': 'wx-model-id',
              },
            ],
          },
          '/v1/call/user/contacts/pending' => <String, Object?>{
            'pending': <Object?>[
              <String, Object?>{
                'id': 21,
                'type': 'device',
                'initiator_device': 'TIRZ00000004',
                'target_device': 'TIRZ00000001',
                'created_at': '2026-08-21T12:00:00+08:00',
              },
            ],
          },
          '/v1/call/user/contacts/request' => <String, Object?>{
            'status': 'pending',
            'source': 'manual',
          },
          '/v1/call/user/contacts/respond' => <String, Object?>{
            'status': 'accepted',
          },
          _ => null,
        };
        return (
          statusCode: 200,
          body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': data},
        );
      });
    final repository = ApiContactRepository(ApiClient(dio));

    final contacts = await repository.getContacts('TIRZ00000001');
    final pending = await repository.getPendingContacts();
    final request = await repository.requestContact(
      deviceId: 'TIRZ00000001',
      targetDeviceId: 'TIRZ00000004',
    );
    final response = await repository.respondToRequest(
      id: 21,
      action: ContactResponseAction.accept,
    );
    await repository.updateRemark(
      deviceId: 'TIRZ00000001',
      peerId: 'TIRZ00000002',
      remark: ' 新备注 ',
    );
    await repository.deleteContact(contacts.first);

    expect(contacts, hasLength(3));
    expect(contacts[0].canDelete, isTrue);
    expect(contacts[1].isAuto, isTrue);
    expect(contacts[1].canDelete, isFalse);
    expect(contacts[2].isVoip, isTrue);
    expect(contacts[2].online, isNull);
    expect(contacts[2].canDelete, isFalse);
    expect(contacts[2].wxAppId, 'wx-app-id');
    expect(pending.single.targetDevice, 'TIRZ00000001');
    expect(request.status, ContactRequestStatus.pending);
    expect(response.status, 'accepted');

    expect(
      requests.map((request) => '${request.method} ${request.path}'),
      <String>[
        'GET /v1/call/user/contacts',
        'GET /v1/call/user/contacts/pending',
        'POST /v1/call/user/contacts/request',
        'POST /v1/call/user/contacts/respond',
        'PUT /v1/call/user/contacts/remark',
        'DELETE /v1/call/user/contacts/11',
      ],
    );
    expect(requests.first.queryParameters['device_id'], 'TIRZ00000001');
    expect(
      Map<String, Object?>.from(requests[2].data! as Map),
      <String, Object?>{
        'device_id': 'TIRZ00000001',
        'target_device_id': 'TIRZ00000004',
      },
    );
    expect(
      Map<String, Object?>.from(requests[3].data! as Map),
      <String, Object?>{'id': 21, 'action': 'accept'},
    );
    expect(
      Map<String, Object?>.from(requests[4].data! as Map)['remark'],
      '新备注',
    );
  });

  test('rejects protected deletes before making a request', () async {
    var requestCount = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requestCount += 1;
        return (
          statusCode: 200,
          body: <String, Object?>{'code': 200, 'msg': 'ok'},
        );
      });
    final repository = ApiContactRepository(ApiClient(dio));
    final auto = contactFixture(source: ContactSource.auto);
    final voip = contactFixture(
      type: ContactType.voip,
      source: ContactSource.voip,
      deviceId: 'wx-open-id',
      online: null,
    );

    await expectLater(
      repository.deleteContact(auto),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.businessCode,
          'businessCode',
          40211,
        ),
      ),
    );
    await expectLater(
      repository.deleteContact(voip),
      throwsA(isA<AppFailure>()),
    );
    expect(requestCount, 0);
  });

  test('parses HTTP 200 business failures and maps contact codes', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        return (
          statusCode: 200,
          body: <String, Object?>{
            'code': 40207,
            'msg': 'pending request exists',
          },
        );
      });
    final repository = ApiContactRepository(ApiClient(dio));

    await expectLater(
      repository.getPendingContacts(),
      throwsA(
        isA<AppFailure>()
            .having((error) => error.businessCode, 'businessCode', 40207)
            .having(
              (error) => error.serviceKind,
              'serviceKind',
              ServiceKind.call,
            ),
      ),
    );

    AppFailure failure(int code) => AppFailure.business(
      code: code,
      message: 'server message',
      serviceKind: ServiceKind.call,
    );

    expect(ContactErrorMessages.from(failure(40205)), contains('状态可能已变化'));
    expect(ContactErrorMessages.from(failure(40206)), contains('已经是联系人'));
    expect(ContactErrorMessages.from(failure(40207)), contains('待处理'));
    expect(ContactErrorMessages.from(failure(40209)), '联系人数量已达上限');
    expect(ContactErrorMessages.from(failure(40211)), contains('受保护'));
    expect(ContactErrorMessages.from(failure(40400)), contains('目标设备不存在'));
  });
}
