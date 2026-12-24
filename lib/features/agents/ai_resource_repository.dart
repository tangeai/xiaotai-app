import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';

abstract interface class AiResourceRepository {
  Future<List<KnowledgeIndex>> listKnowledgeIndexes();

  Future<KnowledgeIndex> getKnowledgeIndex(
    String id, {
    CancelToken? cancelToken,
  });

  Future<String> createKnowledgeIndex({
    required String name,
    required String description,
  });

  Future<void> updateKnowledgeIndex(
    String id, {
    String? name,
    String? description,
  });

  Future<void> deleteKnowledgeIndex(String id);

  Future<List<KnowledgeDocument>> listKnowledgeDocuments(String id);

  Future<List<KnowledgeDocument>> listKnowledgeFiles();

  Future<KnowledgeUploadResult> uploadKnowledgeFile(
    String path, {
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  });

  Future<void> setKnowledgeDocuments(
    String id,
    List<String> documentIds, {
    CancelToken? cancelToken,
  });

  Future<void> deleteKnowledgeFile(String documentId);

  Future<List<McpToolSummary>> listMcpTools();

  Future<McpToolDetail> getMcpTool(String id, {bool global = false});

  Future<McpToolDetail> createMcpTool(McpToolInput input);

  Future<McpToolDetail> updateMcpTool(String id, McpToolInput input);

  Future<void> deleteMcpTool(String id);

  Future<List<DevicePluginSummary>> listPlugins();

  Future<DevicePluginDetail> getPlugin(String id);

  Future<void> deletePlugin(String id);
}

class ApiAiResourceRepository implements AiResourceRepository {
  const ApiAiResourceRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<KnowledgeIndex>> listKnowledgeIndexes() async {
    final response = await _apiClient.get<List<KnowledgeIndex>>(
      '/v1/ai/knowledge/indexes',
      serviceKind: ServiceKind.ai,
      queryParameters: const <String, Object?>{'page': 1, 'page_size': 100},
      decode: (json) => _decodeItems(json, KnowledgeIndex.fromJson),
    );
    return response.data;
  }

  @override
  Future<KnowledgeIndex> getKnowledgeIndex(
    String id, {
    CancelToken? cancelToken,
  }) async {
    final response = await _apiClient.get<KnowledgeIndex>(
      '/v1/ai/knowledge/indexes/$id',
      serviceKind: ServiceKind.ai,
      cancelToken: cancelToken,
      decode: KnowledgeIndex.fromJson,
    );
    return response.data;
  }

  @override
  Future<String> createKnowledgeIndex({
    required String name,
    required String description,
  }) async {
    final response = await _apiClient.post<String>(
      '/v1/ai/knowledge/indexes',
      serviceKind: ServiceKind.ai,
      data: <String, Object?>{
        'name': name.trim(),
        'description': description.trim(),
      },
      decode: (json) {
        if (json is! Map) {
          throw const FormatException(
            'Knowledge index creation data must be an object',
          );
        }
        final indexId = json['index_id']?.toString().trim() ?? '';
        if (indexId.isEmpty) {
          throw const FormatException('index_id is required');
        }
        return indexId;
      },
    );
    return response.data;
  }

  @override
  Future<void> updateKnowledgeIndex(
    String id, {
    String? name,
    String? description,
  }) async {
    if (name == null && description == null) {
      throw const FormatException(
        'Knowledge index update requires name or description',
      );
    }
    await _apiClient.put<Object?>(
      '/v1/ai/knowledge/indexes/$id',
      serviceKind: ServiceKind.ai,
      data: <String, Object?>{
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<void> deleteKnowledgeIndex(String id) async {
    await _apiClient.delete<Object?>(
      '/v1/ai/knowledge/indexes/$id',
      serviceKind: ServiceKind.ai,
      decode: (json) => json,
    );
  }

  @override
  Future<List<KnowledgeDocument>> listKnowledgeDocuments(String id) async {
    final response = await _apiClient.get<List<KnowledgeDocument>>(
      '/v1/ai/knowledge/indexes/$id/documents',
      serviceKind: ServiceKind.ai,
      queryParameters: const <String, Object?>{'page': 1, 'page_size': 100},
      decode: (json) => _decodeItems(json, KnowledgeDocument.fromJson),
    );
    return response.data;
  }

  @override
  Future<List<KnowledgeDocument>> listKnowledgeFiles() async {
    final response = await _apiClient.get<List<KnowledgeDocument>>(
      '/v1/ai/knowledge/files',
      serviceKind: ServiceKind.ai,
      queryParameters: const <String, Object?>{'page': 1, 'page_size': 100},
      decode: (json) => _decodeItems(json, KnowledgeDocument.fromJson),
    );
    return response.data;
  }

  @override
  Future<KnowledgeUploadResult> uploadKnowledgeFile(
    String path, {
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    final formData = FormData.fromMap(<String, Object?>{
      'file': await MultipartFile.fromFile(path),
    });
    final response = await _apiClient.post<KnowledgeUploadResult>(
      '/v1/ai/knowledge/files',
      serviceKind: ServiceKind.ai,
      data: formData,
      contentType: Headers.multipartFormDataContentType,
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
      receiveTimeout: const Duration(minutes: 2),
      decode: KnowledgeUploadResult.fromJson,
    );
    return response.data;
  }

  @override
  Future<void> setKnowledgeDocuments(
    String id,
    List<String> documentIds, {
    CancelToken? cancelToken,
  }) async {
    await _apiClient.put<Object?>(
      '/v1/ai/knowledge/indexes/$id',
      serviceKind: ServiceKind.ai,
      data: <String, Object?>{
        'document_ids': List<String>.of(documentIds, growable: false),
      },
      cancelToken: cancelToken,
      decode: (json) => json,
    );
  }

  @override
  Future<void> deleteKnowledgeFile(String documentId) async {
    await _apiClient.delete<Object?>(
      '/v1/ai/knowledge/files/$documentId',
      serviceKind: ServiceKind.ai,
      decode: (json) => json,
    );
  }

  @override
  Future<List<McpToolSummary>> listMcpTools() async {
    final globalResponse = await _apiClient.get<List<McpToolSummary>>(
      '/v1/ai/mcp/tools',
      serviceKind: ServiceKind.ai,
      decode: (json) => _decodeItems(
        json,
        (item) => McpToolSummary.fromJson(item, source: McpToolSource.global),
      ),
    );
    final appResponse = await _apiClient.get<List<McpToolSummary>>(
      '/v1/ai/mcp/app-tools',
      serviceKind: ServiceKind.ai,
      decode: (json) => _decodeItems(
        json,
        (item) =>
            McpToolSummary.fromJson(item, source: McpToolSource.application),
      ),
    );
    return <McpToolSummary>[...globalResponse.data, ...appResponse.data];
  }

  @override
  Future<McpToolDetail> getMcpTool(String id, {bool global = false}) async {
    final source = global ? McpToolSource.global : McpToolSource.application;
    final path = global ? '/v1/ai/mcp/tools/$id' : '/v1/ai/mcp/app-tools/$id';
    final response = await _apiClient.get<McpToolDetail>(
      path,
      serviceKind: ServiceKind.ai,
      decode: (json) =>
          McpToolDetail.fromJson(json, fallbackId: id, source: source),
    );
    return response.data;
  }

  @override
  Future<McpToolDetail> createMcpTool(McpToolInput input) async {
    final response = await _apiClient.post<McpToolDetail>(
      '/v1/ai/mcp/app-tools',
      serviceKind: ServiceKind.ai,
      data: input.toJson(),
      decode: (json) => McpToolDetail.fromJson(
        json,
        fallbackId: '',
        source: McpToolSource.application,
      ),
    );
    return response.data;
  }

  @override
  Future<McpToolDetail> updateMcpTool(String id, McpToolInput input) async {
    final response = await _apiClient.put<McpToolDetail>(
      '/v1/ai/mcp/app-tools/$id',
      serviceKind: ServiceKind.ai,
      data: input.toJson(),
      decode: (json) => McpToolDetail.fromJson(
        json,
        fallbackId: id,
        source: McpToolSource.application,
      ),
    );
    return response.data;
  }

  @override
  Future<void> deleteMcpTool(String id) async {
    await _apiClient.delete<Object?>(
      '/v1/ai/mcp/app-tools/$id',
      serviceKind: ServiceKind.ai,
      decode: (json) => json,
    );
  }

  @override
  Future<List<DevicePluginSummary>> listPlugins() async {
    final response = await _apiClient.get<List<DevicePluginSummary>>(
      '/v1/ai/plugins',
      serviceKind: ServiceKind.ai,
      decode: (json) => _decodeItems(json, DevicePluginSummary.fromJson),
    );
    return response.data;
  }

  @override
  Future<DevicePluginDetail> getPlugin(String id) async {
    final response = await _apiClient.get<DevicePluginDetail>(
      '/v1/ai/plugins/$id',
      serviceKind: ServiceKind.ai,
      decode: (json) => DevicePluginDetail.fromJson(json, fallbackId: id),
    );
    return response.data;
  }

  @override
  Future<void> deletePlugin(String id) async {
    await _apiClient.delete<Object?>(
      '/v1/ai/plugins/$id',
      serviceKind: ServiceKind.ai,
      decode: (json) => json,
    );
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

final aiResourceRepositoryProvider = Provider<AiResourceRepository>((ref) {
  return ApiAiResourceRepository(ref.watch(apiClientProvider));
});
