import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_services.dart';

abstract interface class DeviceRepository {
  DeviceServices? get services;
  Future<DeviceQuota> getQuota();

  Future<List<DeviceSummary>> getDevices();

  Future<void> renameDevice({
    required String deviceId,
    required String deviceName,
  });

  Future<DeviceBindingResult> bindWithCode(String code);

  Future<DeviceBindingResult> bindById(String deviceId);

  Future<void> resetDevice(String deviceId);

  Future<RtcToken> getRtcToken(String deviceId);
}

class ApiDeviceRepository implements DeviceRepository {
  const ApiDeviceRepository(this._apiClient);

  final ApiClient _apiClient;
  @override
  DeviceServices get services => DeviceServices(_apiClient);

  @override
  Future<DeviceQuota> getQuota() async {
    final response = await _apiClient.get<DeviceQuota>(
      '/v1/user/quota',
      serviceKind: ServiceKind.user,
      decode: DeviceQuota.fromJson,
    );
    return response.data;
  }

  @override
  Future<List<DeviceSummary>> getDevices() async {
    final response = await _apiClient.get<List<DeviceSummary>>(
      '/v1/user/device/list',
      serviceKind: ServiceKind.user,
      decode: (json) => DeviceSummary.decodeList(json, received: false),
    );
    return response.data;
  }

  @override
  Future<void> renameDevice({
    required String deviceId,
    required String deviceName,
  }) async {
    await _apiClient.put<Object?>(
      '/v1/user/device/name',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        'device_id': deviceId.trim(),
        'device_name': deviceName.trim(),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<DeviceBindingResult> bindWithCode(String code) async {
    final response = await _apiClient.post<DeviceBindingResult>(
      '/v1/user/device/bind',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{'code': code.trim()},
      decode: DeviceBindingResult.fromJson,
    );
    return response.data;
  }

  @override
  Future<DeviceBindingResult> bindById(String deviceId) async {
    final response = await _apiClient.post<DeviceBindingResult>(
      '/v1/user/device/bind-by-id',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{'device_id': deviceId.trim().toUpperCase()},
      decode: DeviceBindingResult.fromJson,
    );
    return response.data;
  }

  @override
  Future<void> resetDevice(String deviceId) async {
    await _apiClient.delete<Object?>(
      '/v1/user/device/reset',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{'device_id': deviceId},
      decode: (json) => json,
    );
  }

  @override
  Future<RtcToken> getRtcToken(String deviceId) async {
    final response = await _apiClient.post<RtcToken>(
      '/v1/user/device/watch',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{'device_id': deviceId},
      decode: RtcToken.fromJson,
    );
    return response.data;
  }
}

abstract final class DeviceErrorMessages {
  static String from(Object error) {
    if (error is! AppFailure) {
      return '操作失败，请稍后重试';
    }
    return switch (error.businessCode) {
      4001 => '验证码错误，请检查设备播报的数字',
      4002 => '验证码错误或已过期，请重新触发设备获取验证码',
      4003 => '设备额度已用尽，请联系管理员申请扩容',
      4004 || 4040 => '设备 ID 不存在，请检查后重试',
      5001 => '网络波动导致授权超时，请稍后重试',
      6002 => '设备离线，请重新上电联网后重试',
      6003 => '该设备已绑定，请勿重复添加',
      6004 => '该设备已被其他账号绑定，请联系原账号或管理员重置',
      6011 || 6013 => '设备身份信息不匹配，请联系管理员处理',
      6015 => '该设备的 MAC 已绑定本账号下其他设备',
      40300 => '设备不存在或不属于当前账号',
      40000 => '输入内容有误，请检查后重试',
      _ => error.message,
    };
  }
}

final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  return ApiDeviceRepository(ref.watch(apiClientProvider));
});

extension DeviceDirectory on DeviceRepository {
  // Only fetch received shares if the target is missing from the owner list.
  Future<List<DeviceSummary>> includingReceived(String target) async {
    final api = services;
    final List<DeviceSummary> owned;
    try {
      owned = await getDevices();
    } catch (_) {
      if (target.isEmpty || api == null) rethrow;
      final received = await api.shared();
      final matches = received.where(
        (d) => d.deviceId == target && d.status == 1,
      );
      if (matches.isEmpty) rethrow;
      return matches.toList();
    }
    if (target.isEmpty ||
        owned.any((d) => d.deviceId == target && d.status == 1)) {
      return owned;
    }
    if (api == null) return owned;
    final received = await api.shared();
    return [
      ...owned.where((d) => d.deviceId != target),
      ...received.where((d) => d.deviceId == target && d.status == 1),
    ];
  }
}
