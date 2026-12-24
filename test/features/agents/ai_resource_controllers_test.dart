import 'dart:async';
import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/agents/ai_resource_controllers.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';

void main() {
  test('resource catalog loads only editor resources by default', () async {
    final repository = _FakeAiResourceRepository()
      ..knowledgeListError = AppFailure.business(
        code: 50200,
        message: 'knowledge unavailable',
        serviceKind: ServiceKind.ai,
      )
      ..mcpTools = <McpToolSummary>[
        const McpToolSummary(
          id: 'tool-1',
          name: '天气',
          source: McpToolSource.global,
        ),
      ]
      ..plugins = <DevicePluginSummary>[
        const DevicePluginSummary(id: 'plugin-1', name: '开灯'),
      ];
    final controller = AiResourceCatalogController(repository);
    await _flush();

    expect(controller.state.knowledgeIndexes, isNull);
    expect(controller.state.knowledgeError, contains('AI 服务'));
    expect(controller.state.mcpTools?.single.id, 'tool-1');
    expect(controller.state.mcpError, isNull);
    expect(controller.state.plugins?.single.id, 'plugin-1');
    expect(controller.state.pluginsError, isNull);
    expect(repository.listPluginsCalls, 1);
    controller.dispose();
  });

  group('KnowledgeController', () {
    test('keeps uploaded file when association fails and can retry', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[
          _index(documentIds: <String>['old-doc']),
        ]
        ..uploadResult = const KnowledgeUploadResult(fileId: 'new-doc')
        ..setDocumentsErrors.add(
          AppFailure.business(
            code: 50200,
            message: 'association failed',
            serviceKind: ServiceKind.ai,
          ),
        );
      final controller = KnowledgeController(repository);
      await _flush();

      expect(await controller.uploadFile('/tmp/example.txt'), isFalse);
      expect(
        controller.state.upload.phase,
        KnowledgeUploadPhase.uploadedButAssociationFailed,
      );
      expect(controller.state.upload.documentId, 'new-doc');
      expect(repository.uploadCalls, 1);
      expect(repository.setDocumentsCalls, 1);

      expect(await controller.retryAssociation(), isTrue);
      expect(controller.state.upload.phase, KnowledgeUploadPhase.complete);
      expect(repository.uploadCalls, 1, reason: 'retry must not upload twice');
      expect(repository.lastDocumentIds, <String>['old-doc', 'new-doc']);
      controller.dispose();
    });

    test('marks user cancellation separately from upload failure', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..waitForUploadCancellation = true;
      final controller = KnowledgeController(repository);
      await _flush();

      final upload = controller.uploadFile('/tmp/example.txt');
      await Future<void>.delayed(Duration.zero);
      controller.cancelUpload();

      expect(await upload, isFalse);
      expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
      expect(controller.state.upload.error, isNull);
      controller.dispose();
    });

    test('cancels an active upload when disposed', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..waitForUploadCancellation = true;
      final controller = KnowledgeController(repository);
      await _flush();

      final upload = controller.uploadFile('/tmp/example.txt');
      await Future<void>.delayed(Duration.zero);
      final token = repository.lastCancelToken!;
      controller.dispose();
      expect(token.isCancelled, isTrue);
      expect(await upload, isFalse);
    });

    test(
      'cancel stays terminal when upload completes normally afterward',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[_index()]
          ..waitForUploadReleaseNormally = true;
        final controller = KnowledgeController(repository);
        await _flush();

        final upload = controller.uploadFile('/tmp/example.txt');
        await repository.uploadStarted.future;
        controller.cancelUpload();
        expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
        repository.uploadRelease.complete();

        expect(await upload, isFalse);
        expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
        expect(controller.state.operationInFlight, isFalse);
        expect(repository.setDocumentsCalls, 0);
        controller.dispose();
      },
    );

    test('dispose ignores a normally completing upload', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..waitForUploadReleaseNormally = true;
      final controller = KnowledgeController(repository);
      await _flush();

      final upload = controller.uploadFile('/tmp/example.txt');
      await repository.uploadStarted.future;
      controller.dispose();
      repository.uploadRelease.complete();

      expect(await upload, isFalse);
      expect(repository.setDocumentsCalls, 0);
    });

    test('cancels while associating and does not send the index PUT', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..waitForAssociationCancellation = true;
      final controller = KnowledgeController(repository);
      await _flush();

      final operation = controller.uploadFile('/tmp/example.txt');
      await repository.associationStarted.future;
      expect(controller.state.upload.phase, KnowledgeUploadPhase.associating);
      controller.cancelUpload();

      expect(await operation, isFalse);
      expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
      expect(repository.setDocumentsCalls, 0);
      controller.dispose();
    });

    test(
      'cancel stays terminal when association PUT completes normally',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[_index()]
          ..waitForSetDocumentsReleaseNormally = true;
        final controller = KnowledgeController(repository);
        await _flush();

        final operation = controller.uploadFile('/tmp/example.txt');
        await repository.setDocumentsStarted.future;
        controller.cancelUpload();
        expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
        expect(controller.state.isBusy, isTrue);

        repository.indexes = <KnowledgeIndex>[
          KnowledgeIndex(
            id: 'index-2',
            name: '服务端新知识库',
            description: '',
            documentIds: <String>[],
          ),
        ];
        await controller.loadIndexes();
        await controller.selectIndex('index-2');
        expect(await controller.deleteIndex('index-1'), isFalse);

        expect(controller.state.selectedIndexId, 'index-1');
        expect(controller.state.indexes?.single.id, 'index-1');
        expect(repository.deleteKnowledgeCalls, 0);
        repository.setDocumentsRelease.complete();

        expect(await operation, isFalse);
        expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
        expect(controller.state.operationInFlight, isFalse);
        expect(controller.state.selectedIndexId, 'index-2');
        expect(controller.state.indexes?.single.name, '服务端新知识库');
        controller.dispose();
      },
    );

    test('reassociation cancel survives a normally completing PUT', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..files = const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'orphan-doc',
            name: 'orphan.txt',
            size: 1,
          ),
        ]
        ..waitForSetDocumentsReleaseNormally = true;
      final controller = KnowledgeController(repository);
      await _flush();

      final operation = controller.associateFile('orphan-doc');
      await repository.setDocumentsStarted.future;
      controller.cancelUpload();
      repository.setDocumentsRelease.complete();

      expect(await operation, isFalse);
      expect(controller.state.upload.phase, KnowledgeUploadPhase.cancelled);
      expect(controller.state.operationInFlight, isFalse);
      controller.dispose();
    });

    test(
      'disposing during association cancels the shared operation token',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[_index()]
          ..waitForAssociationCancellation = true;
        final controller = KnowledgeController(repository);
        await _flush();

        final operation = controller.uploadFile('/tmp/example.txt');
        await repository.associationStarted.future;
        final token = repository.lastCancelToken!;
        controller.dispose();

        expect(token.isCancelled, isTrue);
        expect(await operation, isFalse);
        expect(repository.setDocumentsCalls, 0);
      },
    );

    test(
      'uploaded file can be recovered and associated after reopen',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[_index()]
          ..uploadResult = const KnowledgeUploadResult(fileId: 'orphan-doc')
          ..setDocumentsErrors.add(
            AppFailure.business(
              code: 50200,
              message: 'association failed',
              serviceKind: ServiceKind.ai,
            ),
          );
        final first = KnowledgeController(repository);
        await _flush();
        expect(await first.uploadFile('/tmp/example.txt'), isFalse);
        first.dispose();

        final reopened = KnowledgeController(repository);
        await _flush();
        expect(
          reopened.state.files?.map((file) => file.documentId),
          contains('orphan-doc'),
        );
        expect(await reopened.associateFile('orphan-doc'), isTrue);
        expect(repository.lastDocumentIds, <String>['orphan-doc']);
        reopened.dispose();
      },
    );

    test('latches 429 index quota without retrying the service', () async {
      final repository = _FakeAiResourceRepository()
        ..createKnowledgeError = AppFailure.business(
          code: 42900,
          message: 'quota reached',
          serviceKind: ServiceKind.ai,
        );
      final controller = KnowledgeController(repository);
      await _flush();

      final first = await controller.createIndex(
        name: '保留名称',
        description: '保留描述',
      );
      expect(first.status, KnowledgeIndexCreationStatus.failed);
      expect(controller.state.actionBusinessCode, 42900);
      expect(controller.state.indexCreationQuotaReached, isTrue);
      final repeated = await controller.createIndex(
        name: '保留名称',
        description: '保留描述',
      );
      expect(repeated.status, KnowledgeIndexCreationStatus.failed);
      expect(repository.createKnowledgeCalls, 1);
      controller.dispose();
    });

    test(
      'creation selects the new index despite the internal mutation lock',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[_index()];
        final controller = KnowledgeController(repository);
        await _flush();
        expect(controller.state.selectedIndexId, 'index-1');

        final creation = await controller.createIndex(
          name: '新知识库',
          description: '',
        );
        expect(creation.status, KnowledgeIndexCreationStatus.confirmed);
        expect(creation.id, 'created-index');

        expect(controller.state.selectedIndexId, 'created-index');
        expect(controller.state.indexes?.last.id, 'created-index');
        controller.dispose();
      },
    );

    test('creation does not select an unconfirmed new index', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()];
      final controller = KnowledgeController(repository);
      await _flush();
      repository.knowledgeListError = Exception('refresh failed');

      final creation = await controller.createIndex(
        name: '未确认知识库',
        description: '',
      );
      expect(
        creation.status,
        KnowledgeIndexCreationStatus.submittedUnconfirmed,
      );
      expect(creation.id, 'created-index');
      expect(controller.state.selectedIndexId, 'index-1');
      expect(controller.state.indexesConfirmed, isFalse);
      expect(controller.state.actionError, contains('目录确认失败'));
      expect(controller.state.pendingCreatedIndexId, 'created-index');

      final repeated = await controller.createIndex(
        name: '重复知识库',
        description: '',
      );
      expect(
        repeated.status,
        KnowledgeIndexCreationStatus.submittedUnconfirmed,
      );
      expect(repository.createKnowledgeCalls, 1);

      repository.knowledgeListError = null;
      await controller.loadIndexes();
      expect(controller.state.pendingCreatedIndexId, isNull);
      expect(controller.state.selectedIndexId, 'created-index');
      controller.dispose();
    });

    test('local validation clears an earlier stale business code', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..files = const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'owned-doc',
            name: 'owned.txt',
            size: 1,
          ),
        ]
        ..deleteFileError = AppFailure.business(
          code: 40400,
          message: 'gone',
          serviceKind: ServiceKind.ai,
        );
      final controller = KnowledgeController(repository);
      await _flush();

      expect(await controller.deleteFile('owned-doc'), isFalse);
      expect(controller.state.actionBusinessCode, 40400);

      final creation = await controller.createIndex(name: '', description: '');
      expect(creation.status, KnowledgeIndexCreationStatus.failed);
      expect(controller.state.actionError, '请输入知识库名称');
      expect(controller.state.actionBusinessCode, isNull);
      expect(repository.createKnowledgeCalls, 0);
      controller.dispose();
    });

    test('default index rejects every document and index mutation', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index(isDefault: true)]
        ..documents = const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'platform-doc',
            name: 'platform.md',
            size: 1,
          ),
        ];
      final controller = KnowledgeController(repository);
      await _flush();

      expect(
        await controller.updateIndex('index-1', name: '改名', description: ''),
        isFalse,
      );
      expect(await controller.deleteIndex('index-1'), isFalse);
      expect(await controller.uploadFile('/tmp/example.txt'), isFalse);
      expect(await controller.associateFile('platform-doc'), isFalse);
      expect(await controller.removeDocument('platform-doc'), isFalse);
      expect(await controller.deleteFile('platform-doc'), isFalse);
      expect(repository.updateKnowledgeCalls, 0);
      expect(repository.deleteKnowledgeCalls, 0);
      expect(repository.uploadCalls, 0);
      expect(repository.setDocumentsCalls, 0);
      expect(repository.deleteFileCalls, 0);
      controller.dispose();
    });

    test(
      'stale association refreshes indexes while retaining orphan file',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[_index()]
          ..setDocumentsErrors.add(
            AppFailure.business(
              code: 40400,
              message: 'gone',
              serviceKind: ServiceKind.ai,
            ),
          );
        final controller = KnowledgeController(repository);
        await _flush();

        expect(await controller.uploadFile('/tmp/example.txt'), isFalse);

        expect(controller.state.indexes, isEmpty);
        expect(controller.state.selectedIndexId, isNull);
        expect(controller.state.actionBusinessCode, 40400);
        expect(
          controller.state.upload.phase,
          KnowledgeUploadPhase.uploadedButAssociationFailed,
        );
        expect(
          controller.state.files?.map((file) => file.documentId),
          contains('uploaded-doc'),
        );
        controller.dispose();
      },
    );

    test('stale owned-file deletion refreshes the file inventory', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..files = const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'owned-doc',
            name: 'owned.txt',
            size: 1,
          ),
        ]
        ..deleteFileError = AppFailure.business(
          code: 40400,
          message: 'gone',
          serviceKind: ServiceKind.ai,
        );
      final controller = KnowledgeController(repository);
      await _flush();

      expect(await controller.deleteFile('owned-doc'), isFalse);

      expect(controller.state.files, isEmpty);
      expect(controller.state.actionBusinessCode, 40400);
      expect(repository.deleteFileCalls, 1);
      controller.dispose();
    });

    test(
      'stale mutation stays locked until catalog reconciliation ends',
      () async {
        final repository = _FakeAiResourceRepository()
          ..indexes = <KnowledgeIndex>[
            _index(documentIds: const <String>['owned-doc']),
          ]
          ..documents = const <KnowledgeDocument>[
            KnowledgeDocument(
              documentId: 'owned-doc',
              name: 'owned.txt',
              size: 1,
            ),
          ]
          ..setDocumentsErrors.add(
            AppFailure.business(
              code: 40400,
              message: 'gone',
              serviceKind: ServiceKind.ai,
            ),
          );
        final controller = KnowledgeController(repository);
        await _flush();
        repository.waitForKnowledgeListRelease = true;

        final removal = controller.removeDocument('owned-doc');
        await repository.knowledgeListStarted.future;
        expect(controller.state.isBusy, isTrue);
        expect(await controller.deleteIndex('index-1'), isFalse);
        expect(repository.deleteKnowledgeCalls, 0);

        repository.knowledgeListRelease.complete();
        expect(await removal, isFalse);
        expect(controller.state.isBusy, isFalse);
        expect(controller.state.indexes, isEmpty);
        controller.dispose();
      },
    );

    test('active mutation blocks upload and reassociation', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[_index()]
        ..files = const <KnowledgeDocument>[
          KnowledgeDocument(
            documentId: 'owned-doc',
            name: 'owned.txt',
            size: 1,
          ),
        ]
        ..waitForDeleteKnowledgeRelease = true;
      final controller = KnowledgeController(repository);
      await _flush();

      final deletion = controller.deleteIndex('index-1');
      await repository.deleteKnowledgeStarted.future;

      expect(await controller.uploadFile('/tmp/example.txt'), isFalse);
      expect(await controller.associateFile('owned-doc'), isFalse);
      expect(repository.uploadCalls, 0);
      expect(repository.setDocumentsCalls, 0);

      repository.deleteKnowledgeRelease.complete();
      expect(await deletion, isTrue);
      controller.dispose();
    });

    test('active upload blocks switching the selected index', () async {
      final repository = _FakeAiResourceRepository()
        ..indexes = <KnowledgeIndex>[
          _index(),
          KnowledgeIndex(
            id: 'index-2',
            name: '另一个知识库',
            description: '',
            documentIds: const <String>[],
          ),
        ]
        ..waitForUploadReleaseNormally = true;
      final controller = KnowledgeController(repository);
      await _flush();
      expect(controller.state.selectedIndexId, 'index-1');

      final upload = controller.uploadFile('/tmp/example.txt');
      await repository.uploadStarted.future;
      repository.indexes = <KnowledgeIndex>[
        KnowledgeIndex(
          id: 'index-2',
          name: '另一个知识库',
          description: '',
          documentIds: const <String>[],
        ),
      ];
      await controller.loadIndexes();
      await controller.selectIndex('index-2');

      expect(controller.state.selectedIndexId, 'index-1');
      expect(
        controller.state.indexes?.map((index) => index.id),
        contains('index-1'),
      );
      controller.cancelUpload();
      repository.uploadRelease.complete();
      expect(await upload, isFalse);
      controller.dispose();
    });
  });

  test(
    'MCP detail secret is returned transiently and never enters state',
    () async {
      const secret = 'super-secret-bearer';
      final repository = _FakeAiResourceRepository()
        ..mcpTools = <McpToolSummary>[
          const McpToolSummary(
            id: 'tool-1',
            name: '私有工具',
            source: McpToolSource.application,
          ),
        ]
        ..mcpDetail = McpToolDetail(
          id: 'tool-1',
          source: McpToolSource.application,
          name: '私有工具',
          description: '',
          enabled: true,
          config: const <String, Object?>{
            'authentication': <String, Object?>{
              'type': 'BearerToken',
              'bearer_token': secret,
            },
          },
        );
      final controller = McpToolsController(repository);
      await _flush();

      final detail = await controller.getForEditing('tool-1');
      expect(detail?.config.toString(), contains(secret));
      expect(controller.state.tools?.single.id, 'tool-1');
      expect(controller.state.toString(), isNot(contains(secret)));
      expect(controller.state.actionError, isNull);
      controller.dispose();
    },
  );

  test('MCP create quota stays latched after a 429 response', () async {
    final repository = _FakeAiResourceRepository()
      ..createMcpError = AppFailure.business(
        code: 42900,
        message: 'quota reached',
        serviceKind: ServiceKind.ai,
      );
    final controller = McpToolsController(repository);
    await _flush();
    final input = McpToolInput(
      name: '工具',
      url: 'https://example.com/mcp',
      description: '',
      transportType: McpTransportType.streamableHttp,
      enabled: true,
    );

    expect(await controller.create(input), isFalse);
    expect(controller.state.actionBusinessCode, 42900);
    expect(controller.state.creationQuotaReached, isTrue);
    expect(await controller.create(input), isFalse);
    expect(repository.createMcpCalls, 1);
    controller.dispose();
  });

  test('device plugin controller exposes only read operations', () async {
    final repository = _FakeAiResourceRepository()
      ..plugins = <DevicePluginSummary>[
        const DevicePluginSummary(id: 'plugin-1', name: '开灯'),
      ]
      ..pluginDetail = DevicePluginDetail.fromJson(<String, Object?>{
        'id': 'plugin-1',
        'name': '开灯',
        'description': '',
        'action': 'turn_on',
        'input_params': <Object?>[],
        'return_params': <Object?>[],
      }, fallbackId: 'plugin-1');
    final controller = DevicePluginsController(repository);
    await _flush();

    expect(controller.state.plugins?.single.id, 'plugin-1');
    expect((await controller.getDetail('plugin-1'))?.action, 'turn_on');
    expect(repository.deletePluginCalls, 0);
    controller.dispose();
  });
}

KnowledgeIndex _index({
  List<String> documentIds = const <String>[],
  bool isDefault = false,
}) {
  return KnowledgeIndex(
    id: 'index-1',
    name: '知识库',
    description: '',
    documentIds: documentIds,
    isDefault: isDefault,
  );
}

class _FakeAiResourceRepository implements AiResourceRepository {
  List<KnowledgeIndex> indexes = <KnowledgeIndex>[];
  List<KnowledgeDocument> documents = <KnowledgeDocument>[];
  List<KnowledgeDocument> files = <KnowledgeDocument>[];
  List<McpToolSummary> mcpTools = <McpToolSummary>[];
  List<DevicePluginSummary> plugins = <DevicePluginSummary>[];
  McpToolDetail? mcpDetail;
  DevicePluginDetail? pluginDetail;
  KnowledgeUploadResult uploadResult = const KnowledgeUploadResult(
    fileId: 'uploaded-doc',
  );
  Object? knowledgeListError;
  Object? createKnowledgeError;
  Object? createMcpError;
  Object? deleteFileError;
  final Queue<Object> setDocumentsErrors = Queue<Object>();
  bool waitForUploadCancellation = false;
  bool waitForUploadReleaseNormally = false;
  bool waitForAssociationCancellation = false;
  bool waitForSetDocumentsReleaseNormally = false;
  bool waitForDeleteKnowledgeRelease = false;
  bool waitForKnowledgeListRelease = false;
  final Completer<void> uploadStarted = Completer<void>();
  final Completer<void> uploadRelease = Completer<void>();
  final Completer<void> associationStarted = Completer<void>();
  final Completer<void> setDocumentsStarted = Completer<void>();
  final Completer<void> setDocumentsRelease = Completer<void>();
  final Completer<void> deleteKnowledgeStarted = Completer<void>();
  final Completer<void> deleteKnowledgeRelease = Completer<void>();
  final Completer<void> knowledgeListStarted = Completer<void>();
  final Completer<void> knowledgeListRelease = Completer<void>();
  CancelToken? lastCancelToken;
  List<String>? lastDocumentIds;
  var uploadCalls = 0;
  var setDocumentsCalls = 0;
  var deletePluginCalls = 0;
  var createKnowledgeCalls = 0;
  var createMcpCalls = 0;
  var updateKnowledgeCalls = 0;
  var deleteKnowledgeCalls = 0;
  var deleteFileCalls = 0;
  var listPluginsCalls = 0;

  @override
  Future<String> createKnowledgeIndex({
    required String name,
    required String description,
  }) async {
    createKnowledgeCalls++;
    final error = createKnowledgeError;
    if (error != null) {
      throw error;
    }
    final created = KnowledgeIndex(
      id: 'created-index',
      name: name,
      description: description,
      documentIds: const <String>[],
    );
    indexes = <KnowledgeIndex>[...indexes, created];
    return created.id;
  }

  @override
  Future<McpToolDetail> createMcpTool(McpToolInput input) async {
    createMcpCalls++;
    final error = createMcpError;
    if (error != null) {
      throw error;
    }
    final detail = McpToolDetail(
      id: 'created-tool',
      source: McpToolSource.application,
      name: input.name,
      description: input.description,
      enabled: input.enabled,
      config: input.toJson()['config']! as Map<String, Object?>,
    );
    mcpTools = <McpToolSummary>[
      ...mcpTools,
      McpToolSummary(id: detail.id, name: detail.name, source: detail.source),
    ];
    return detail;
  }

  @override
  Future<void> deleteKnowledgeFile(String documentId) async {
    deleteFileCalls++;
    final error = deleteFileError;
    if (error != null) {
      files = files
          .where((item) => item.documentId != documentId)
          .toList(growable: false);
      throw error;
    }
    documents = documents
        .where((item) => item.documentId != documentId)
        .toList(growable: false);
    files = files
        .where((item) => item.documentId != documentId)
        .toList(growable: false);
  }

  @override
  Future<void> deleteKnowledgeIndex(String id) async {
    deleteKnowledgeCalls++;
    if (waitForDeleteKnowledgeRelease) {
      if (!deleteKnowledgeStarted.isCompleted) {
        deleteKnowledgeStarted.complete();
      }
      await deleteKnowledgeRelease.future;
    }
    indexes = indexes.where((item) => item.id != id).toList(growable: false);
  }

  @override
  Future<void> deleteMcpTool(String id) async {
    mcpTools = mcpTools.where((item) => item.id != id).toList(growable: false);
  }

  @override
  Future<void> deletePlugin(String id) async {
    deletePluginCalls++;
  }

  @override
  Future<KnowledgeIndex> getKnowledgeIndex(
    String id, {
    CancelToken? cancelToken,
  }) async {
    if (waitForAssociationCancellation) {
      if (!associationStarted.isCompleted) {
        associationStarted.complete();
      }
      throw await cancelToken!.whenCancel;
    }
    return indexes.firstWhere((item) => item.id == id);
  }

  @override
  Future<McpToolDetail> getMcpTool(String id, {bool global = false}) async {
    return mcpDetail!;
  }

  @override
  Future<DevicePluginDetail> getPlugin(String id) async => pluginDetail!;

  @override
  Future<List<KnowledgeDocument>> listKnowledgeDocuments(String id) async =>
      documents;

  @override
  Future<List<KnowledgeDocument>> listKnowledgeFiles() async => files;

  @override
  Future<List<KnowledgeIndex>> listKnowledgeIndexes() async {
    if (waitForKnowledgeListRelease) {
      if (!knowledgeListStarted.isCompleted) {
        knowledgeListStarted.complete();
      }
      await knowledgeListRelease.future;
    }
    final error = knowledgeListError;
    if (error != null) {
      throw error;
    }
    return indexes;
  }

  @override
  Future<List<McpToolSummary>> listMcpTools() async => mcpTools;

  @override
  Future<List<DevicePluginSummary>> listPlugins() async {
    listPluginsCalls++;
    return plugins;
  }

  @override
  Future<void> setKnowledgeDocuments(
    String id,
    List<String> documentIds, {
    CancelToken? cancelToken,
  }) async {
    setDocumentsCalls++;
    if (waitForSetDocumentsReleaseNormally) {
      if (!setDocumentsStarted.isCompleted) {
        setDocumentsStarted.complete();
      }
      await setDocumentsRelease.future;
    }
    if (setDocumentsErrors.isNotEmpty) {
      final error = setDocumentsErrors.removeFirst();
      if (error is AppFailure &&
          (error.businessCode == 40300 || error.businessCode == 40400)) {
        indexes = <KnowledgeIndex>[];
      }
      throw error;
    }
    lastDocumentIds = List<String>.of(documentIds);
    indexes = <KnowledgeIndex>[
      for (final item in indexes)
        if (item.id == id)
          KnowledgeIndex(
            id: item.id,
            name: item.name,
            description: item.description,
            documentIds: documentIds,
          )
        else
          item,
    ];
  }

  @override
  Future<void> updateKnowledgeIndex(
    String id, {
    String? name,
    String? description,
  }) async {
    updateKnowledgeCalls++;
    indexes = <KnowledgeIndex>[
      for (final item in indexes)
        if (item.id == id)
          KnowledgeIndex(
            id: item.id,
            name: name ?? item.name,
            description: description ?? item.description,
            documentIds: item.documentIds,
          )
        else
          item,
    ];
  }

  @override
  Future<McpToolDetail> updateMcpTool(String id, McpToolInput input) async {
    return McpToolDetail(
      id: id,
      source: McpToolSource.application,
      name: input.name,
      description: input.description,
      enabled: input.enabled,
      config: input.toJson()['config']! as Map<String, Object?>,
    );
  }

  @override
  Future<KnowledgeUploadResult> uploadKnowledgeFile(
    String path, {
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    uploadCalls++;
    lastCancelToken = cancelToken;
    onSendProgress?.call(5, 10);
    if (waitForUploadReleaseNormally) {
      if (!uploadStarted.isCompleted) {
        uploadStarted.complete();
      }
      await uploadRelease.future;
    }
    if (waitForUploadCancellation) {
      throw await cancelToken!.whenCancel;
    }
    onSendProgress?.call(10, 10);
    files = <KnowledgeDocument>[
      ...files.where((item) => item.documentId != uploadResult.documentId),
      KnowledgeDocument(
        documentId: uploadResult.documentId,
        name: 'example.txt',
        size: 10,
      ),
    ];
    return uploadResult;
  }
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}
