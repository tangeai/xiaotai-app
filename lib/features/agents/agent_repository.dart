import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/agents/agent_models.dart';

abstract interface class AgentRepository {
  Future<List<AgentRole>> listRoles();

  Future<AgentRole> getDefaultRole();

  Future<AgentRole> getRole(String id);

  Future<AgentRole> createRole(RoleInput input);

  Future<AgentRole> updateRole(String id, RoleInput input);

  Future<void> deleteRole(String id);

  Future<DeviceRoleBinding> getBinding(String deviceId);

  Future<void> bindRole(String deviceId, String roleId);

  Future<void> restoreDefaultRole(String deviceId);

  Future<List<AgentVoice>> listVoices({String? language});
}

class ApiAgentRepository implements AgentRepository {
  const ApiAgentRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<AgentRole>> listRoles() async {
    final response = await _apiClient.get<List<AgentRole>>(
      '/v1/ai/roles',
      serviceKind: ServiceKind.ai,
      decode: (json) => _decodeItems(json, AgentRole.fromJson),
    );
    return response.data;
  }

  @override
  Future<AgentRole> getDefaultRole() async {
    final response = await _apiClient.get<AgentRole>(
      '/v1/ai/roles/default',
      serviceKind: ServiceKind.ai,
      decode: AgentRole.fromJson,
    );
    return response.data;
  }

  @override
  Future<AgentRole> getRole(String id) async {
    final response = await _apiClient.get<AgentRole>(
      '/v1/ai/roles/$id',
      serviceKind: ServiceKind.ai,
      decode: AgentRole.fromJson,
    );
    return response.data;
  }

  @override
  Future<AgentRole> createRole(RoleInput input) async {
    final response = await _apiClient.post<AgentRole>(
      '/v1/ai/roles',
      serviceKind: ServiceKind.ai,
      data: input.toJson(),
      decode: AgentRole.fromJson,
    );
    return response.data;
  }

  @override
  Future<AgentRole> updateRole(String id, RoleInput input) async {
    final response = await _apiClient.put<AgentRole>(
      '/v1/ai/roles/$id',
      serviceKind: ServiceKind.ai,
      data: input.toJson(),
      decode: AgentRole.fromJson,
    );
    return response.data;
  }

  @override
  Future<void> deleteRole(String id) async {
    await _apiClient.delete<Object?>(
      '/v1/ai/roles/$id',
      serviceKind: ServiceKind.ai,
      decode: (json) => json,
    );
  }

  @override
  Future<DeviceRoleBinding> getBinding(String deviceId) async {
    final response = await _apiClient.get<DeviceRoleBinding>(
      '/v1/ai/device/$deviceId/role',
      serviceKind: ServiceKind.ai,
      decode: DeviceRoleBinding.fromJson,
    );
    return response.data;
  }

  @override
  Future<void> bindRole(String deviceId, String roleId) async {
    await _apiClient.put<Object?>(
      '/v1/ai/device/$deviceId/role',
      serviceKind: ServiceKind.ai,
      data: <String, Object?>{'role_id': roleId},
      decode: (json) => json,
    );
  }

  @override
  Future<void> restoreDefaultRole(String deviceId) async {
    await _apiClient.delete<Object?>(
      '/v1/ai/device/$deviceId/role',
      serviceKind: ServiceKind.ai,
      decode: (json) => json,
    );
  }

  @override
  Future<List<AgentVoice>> listVoices({String? language}) async {
    final normalizedLanguage = language?.trim();
    final response = await _apiClient.get<List<AgentVoice>>(
      '/v1/ai/voices',
      serviceKind: ServiceKind.ai,
      queryParameters: normalizedLanguage == null || normalizedLanguage.isEmpty
          ? null
          : <String, Object?>{'language': normalizedLanguage},
      decode: (json) => _decodeItems(json, AgentVoice.fromJson),
    );
    return response.data;
  }
}

List<T> _decodeItems<T>(Object? json, T Function(Object? json) decodeItem) {
  if (json is! Map) {
    throw const FormatException('List data must be an object');
  }
  final items = json['items'];
  if (items is! List) {
    throw const FormatException('List data.items must be an array');
  }
  return items.map(decodeItem).toList(growable: false);
}

final agentRepositoryProvider = Provider<AgentRepository>((ref) {
  return ApiAgentRepository(ref.watch(apiClientProvider));
});
