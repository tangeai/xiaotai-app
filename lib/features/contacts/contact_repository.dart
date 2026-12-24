import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';

abstract interface class ContactRepository {
  Future<List<Contact>> getContacts(String deviceId);

  Future<List<PendingContact>> getPendingContacts();

  Future<ContactRequestResult> requestContact({
    required String deviceId,
    required String targetDeviceId,
  });

  Future<ContactResponseResult> respondToRequest({
    required int id,
    required ContactResponseAction action,
  });

  Future<void> updateRemark({
    required String deviceId,
    required String peerId,
    required String remark,
  });

  Future<void> deleteContact(Contact contact);
}

class ApiContactRepository implements ContactRepository {
  const ApiContactRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<Contact>> getContacts(String deviceId) async {
    final response = await _apiClient.get<List<Contact>>(
      '/v1/call/user/contacts',
      serviceKind: ServiceKind.call,
      queryParameters: <String, Object?>{'device_id': deviceId.trim()},
      decode: (json) =>
          _decodeList(json, key: 'contacts', decodeItem: Contact.fromJson),
    );
    return response.data;
  }

  @override
  Future<List<PendingContact>> getPendingContacts() async {
    final response = await _apiClient.get<List<PendingContact>>(
      '/v1/call/user/contacts/pending',
      serviceKind: ServiceKind.call,
      decode: (json) => _decodeList(
        json,
        key: 'pending',
        decodeItem: PendingContact.fromJson,
      ),
    );
    return response.data;
  }

  @override
  Future<ContactRequestResult> requestContact({
    required String deviceId,
    required String targetDeviceId,
  }) async {
    final response = await _apiClient.post<ContactRequestResult>(
      '/v1/call/user/contacts/request',
      serviceKind: ServiceKind.call,
      data: <String, Object?>{
        'device_id': deviceId.trim(),
        'target_device_id': targetDeviceId.trim(),
      },
      decode: ContactRequestResult.fromJson,
    );
    return response.data;
  }

  @override
  Future<ContactResponseResult> respondToRequest({
    required int id,
    required ContactResponseAction action,
  }) async {
    final response = await _apiClient.post<ContactResponseResult>(
      '/v1/call/user/contacts/respond',
      serviceKind: ServiceKind.call,
      data: <String, Object?>{'id': id, 'action': action.wireValue},
      decode: ContactResponseResult.fromJson,
    );
    return response.data;
  }

  @override
  Future<void> updateRemark({
    required String deviceId,
    required String peerId,
    required String remark,
  }) async {
    await _apiClient.put<Object?>(
      '/v1/call/user/contacts/remark',
      serviceKind: ServiceKind.call,
      data: <String, Object?>{
        'device_id': deviceId.trim(),
        'peer_id': peerId.trim(),
        'remark': remark.trim(),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<void> deleteContact(Contact contact) async {
    if (!contact.canDelete) {
      throw AppFailure(
        kind: FailureKind.validation,
        message: contact.isAuto ? '同账号联系人受保护，不能删除' : '该联系人不能在 App 内删除',
        businessCode: contact.isAuto ? 40211 : null,
        serviceKind: ServiceKind.call,
      );
    }
    await _apiClient.delete<Object?>(
      '/v1/call/user/contacts/${contact.id}',
      serviceKind: ServiceKind.call,
      decode: (json) => json,
    );
  }
}

abstract final class ContactErrorMessages {
  static String from(Object error) {
    if (error is! AppFailure) {
      return '操作失败，请稍后重试';
    }
    return switch (error.businessCode) {
      40000 => '输入内容有误，请检查设备 ID 或备注',
      40205 => '联系人或申请不存在，状态可能已变化，请刷新后重试',
      40206 => '双方已经是联系人，无需重复添加',
      40207 => '已有待处理的联系人申请，请等待对方审批',
      40209 => '联系人数量已达上限',
      40211 => '同账号联系人受保护，不能删除',
      40300 => '设备或联系人不属于当前账号',
      40400 => '目标设备不存在，请检查设备 ID',
      _ => error.message,
    };
  }
}

List<T> _decodeList<T>(
  Object? json, {
  required String key,
  required T Function(Object? json) decodeItem,
}) {
  if (json is! Map) {
    throw FormatException('$key response must be an object');
  }
  final values = json[key];
  if (values == null) {
    return <T>[];
  }
  if (values is! List) {
    throw FormatException('$key must be an array');
  }
  return values.map(decodeItem).toList(growable: false);
}

final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  return ApiContactRepository(ref.watch(apiClientProvider));
});
