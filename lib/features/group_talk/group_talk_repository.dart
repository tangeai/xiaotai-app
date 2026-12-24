import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

abstract interface class GroupTalkRepository {
  Future<GroupTalkSnapshot> getSnapshot(String deviceId);

  Future<GroupTalkSnapshot> createRoom({
    required String deviceId,
    required String password,
  });

  Future<GroupTalkSnapshot> joinRoom({
    required String deviceId,
    required String roomCode,
    required String password,
  });

  Future<GroupTalkSnapshot> leaveRoom({
    required String deviceId,
    required GroupTalkAssignment assignment,
  });
}

class ApiGroupTalkRepository implements GroupTalkRepository {
  const ApiGroupTalkRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<GroupTalkSnapshot> getSnapshot(String deviceId) async {
    final response = await _apiClient.get<GroupTalkSnapshot>(
      _devicePath(deviceId),
      serviceKind: ServiceKind.call,
      decode: GroupTalkSnapshot.fromJson,
    );
    return response.data;
  }

  @override
  Future<GroupTalkSnapshot> createRoom({
    required String deviceId,
    required String password,
  }) async {
    _requireOptionalPassword(password);
    return _post(deviceId, 'create', <String, Object?>{'password': password});
  }

  @override
  Future<GroupTalkSnapshot> joinRoom({
    required String deviceId,
    required String roomCode,
    required String password,
  }) async {
    if (!_roomCodePattern.hasMatch(roomCode)) {
      throw const AppFailure(
        kind: FailureKind.validation,
        message: '请输入 6 位数字房间号',
        serviceKind: ServiceKind.call,
      );
    }
    _requireOptionalPassword(password);
    return _post(deviceId, 'join', <String, Object?>{
      'room_code': roomCode,
      'password': password,
    });
  }

  @override
  Future<GroupTalkSnapshot> leaveRoom({
    required String deviceId,
    required GroupTalkAssignment assignment,
  }) {
    return _post(deviceId, 'leave', assignment.toJson());
  }

  Future<GroupTalkSnapshot> _post(
    String deviceId,
    String action,
    Map<String, Object?> data,
  ) async {
    final response = await _apiClient.post<GroupTalkSnapshot>(
      '${_devicePath(deviceId)}/$action',
      serviceKind: ServiceKind.call,
      data: data,
      decode: GroupTalkSnapshot.fromJson,
    );
    return response.data;
  }

  static String _devicePath(String deviceId) {
    return '/v1/call/group/web/device/${Uri.encodeComponent(deviceId)}';
  }

  static void _requireOptionalPassword(String password) {
    if (password.isNotEmpty && !_passwordPattern.hasMatch(password)) {
      throw const AppFailure(
        kind: FailureKind.validation,
        message: '房间密码必须是 4 位数字',
        serviceKind: ServiceKind.call,
      );
    }
  }
}

abstract final class GroupTalkErrorMessages {
  static String from(Object error) {
    if (error is! AppFailure) {
      return '操作失败，请稍后重试';
    }
    return switch (error.kind) {
      FailureKind.network => '网络连接失败，请检查网络后重试',
      FailureKind.timeout => '请求超时，请检查网络后重试',
      FailureKind.unauthorized => '登录状态已失效，请重新登录',
      FailureKind.forbidden => '设备不存在或不属于当前账号',
      FailureKind.parsing => '服务响应格式错误，请稍后重试',
      FailureKind.validation => error.message,
      FailureKind.cancelled => '请求已取消',
      FailureKind.server => '服务暂时不可用，请稍后重试',
      FailureKind.business => switch (error.businessCode) {
        40000 => '输入内容有误，请检查后重试',
        40300 => '设备不存在或不属于当前账号',
        40400 => '房间或设备状态已变化，请刷新后重试',
        _ => '操作失败，请稍后重试',
      },
    };
  }
}

final _passwordPattern = RegExp(r'^[0-9]{4}$');
final _roomCodePattern = RegExp(r'^[0-9]{6}$');

final groupTalkRepositoryProvider = Provider<GroupTalkRepository>((ref) {
  return ApiGroupTalkRepository(ref.watch(apiClientProvider));
});
