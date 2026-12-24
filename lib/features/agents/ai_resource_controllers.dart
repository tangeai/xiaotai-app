import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';

const _notProvided = Object();

class AiResourceCatalogState {
  const AiResourceCatalogState({
    this.knowledgeIndexes,
    this.mcpTools,
    this.plugins,
    this.isLoadingKnowledge = false,
    this.isLoadingMcp = false,
    this.isLoadingPlugins = false,
    this.knowledgeError,
    this.mcpError,
    this.pluginsError,
  });

  final List<KnowledgeIndex>? knowledgeIndexes;
  final List<McpToolSummary>? mcpTools;
  final List<DevicePluginSummary>? plugins;
  final bool isLoadingKnowledge;
  final bool isLoadingMcp;
  final bool isLoadingPlugins;
  final String? knowledgeError;
  final String? mcpError;
  final String? pluginsError;

  AiResourceCatalogState copyWith({
    Object? knowledgeIndexes = _notProvided,
    Object? mcpTools = _notProvided,
    Object? plugins = _notProvided,
    bool? isLoadingKnowledge,
    bool? isLoadingMcp,
    bool? isLoadingPlugins,
    Object? knowledgeError = _notProvided,
    Object? mcpError = _notProvided,
    Object? pluginsError = _notProvided,
  }) {
    return AiResourceCatalogState(
      knowledgeIndexes: identical(knowledgeIndexes, _notProvided)
          ? this.knowledgeIndexes
          : knowledgeIndexes as List<KnowledgeIndex>?,
      mcpTools: identical(mcpTools, _notProvided)
          ? this.mcpTools
          : mcpTools as List<McpToolSummary>?,
      plugins: identical(plugins, _notProvided)
          ? this.plugins
          : plugins as List<DevicePluginSummary>?,
      isLoadingKnowledge: isLoadingKnowledge ?? this.isLoadingKnowledge,
      isLoadingMcp: isLoadingMcp ?? this.isLoadingMcp,
      isLoadingPlugins: isLoadingPlugins ?? this.isLoadingPlugins,
      knowledgeError: identical(knowledgeError, _notProvided)
          ? this.knowledgeError
          : knowledgeError as String?,
      mcpError: identical(mcpError, _notProvided)
          ? this.mcpError
          : mcpError as String?,
      pluginsError: identical(pluginsError, _notProvided)
          ? this.pluginsError
          : pluginsError as String?,
    );
  }
}

class AiResourceCatalogController
    extends StateNotifier<AiResourceCatalogState> {
  AiResourceCatalogController(this._repository)
    : super(const AiResourceCatalogState()) {
    unawaited(load());
  }

  final AiResourceRepository _repository;
  var _knowledgeGeneration = 0;
  var _mcpGeneration = 0;
  var _pluginsGeneration = 0;

  Future<void> load() async {
    await Future.wait<void>(<Future<void>>[
      refreshKnowledge(),
      refreshMcp(),
      refreshPlugins(),
    ]);
  }

  Future<void> refreshKnowledge() async {
    final generation = ++_knowledgeGeneration;
    state = state.copyWith(isLoadingKnowledge: true, knowledgeError: null);
    try {
      final items = await _repository.listKnowledgeIndexes();
      if (mounted && generation == _knowledgeGeneration) {
        state = state.copyWith(
          knowledgeIndexes: List<KnowledgeIndex>.unmodifiable(items),
          isLoadingKnowledge: false,
        );
      }
    } on Object catch (error) {
      if (mounted && generation == _knowledgeGeneration) {
        state = state.copyWith(
          isLoadingKnowledge: false,
          knowledgeError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> refreshMcp() async {
    final generation = ++_mcpGeneration;
    state = state.copyWith(isLoadingMcp: true, mcpError: null);
    try {
      final items = await _repository.listMcpTools();
      if (mounted && generation == _mcpGeneration) {
        state = state.copyWith(
          mcpTools: List<McpToolSummary>.unmodifiable(items),
          isLoadingMcp: false,
        );
      }
    } on Object catch (error) {
      if (mounted && generation == _mcpGeneration) {
        state = state.copyWith(
          isLoadingMcp: false,
          mcpError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> refreshPlugins() async {
    final generation = ++_pluginsGeneration;
    state = state.copyWith(isLoadingPlugins: true, pluginsError: null);
    try {
      final items = await _repository.listPlugins();
      if (mounted && generation == _pluginsGeneration) {
        state = state.copyWith(
          plugins: List<DevicePluginSummary>.unmodifiable(items),
          isLoadingPlugins: false,
        );
      }
    } on Object catch (error) {
      if (mounted && generation == _pluginsGeneration) {
        state = state.copyWith(
          isLoadingPlugins: false,
          pluginsError: AgentErrorMessages.from(error),
        );
      }
    }
  }
}

final aiResourceCatalogControllerProvider =
    StateNotifierProvider.autoDispose<
      AiResourceCatalogController,
      AiResourceCatalogState
    >((ref) {
      return AiResourceCatalogController(
        ref.watch(aiResourceRepositoryProvider),
      );
    });

enum KnowledgeUploadPhase {
  idle,
  uploading,
  associating,
  cancelled,
  uploadFailed,
  uploadedButAssociationFailed,
  complete,
}

enum KnowledgeIndexCreationStatus { confirmed, submittedUnconfirmed, failed }

typedef KnowledgeIndexCreationResult = ({
  KnowledgeIndexCreationStatus status,
  String? id,
});

class KnowledgeUploadState {
  const KnowledgeUploadState({
    this.phase = KnowledgeUploadPhase.idle,
    this.progress = 0,
    this.indexId,
    this.documentId,
    this.error,
  });

  final KnowledgeUploadPhase phase;
  final double progress;
  final String? indexId;
  final String? documentId;
  final String? error;

  bool get isActive =>
      phase == KnowledgeUploadPhase.uploading ||
      phase == KnowledgeUploadPhase.associating;
}

class KnowledgeState {
  const KnowledgeState({
    this.indexes,
    this.selectedIndexId,
    this.documents,
    this.files,
    this.isLoadingIndexes = false,
    this.isLoadingDocuments = false,
    this.isLoadingFiles = false,
    this.mutationKey,
    this.indexesError,
    this.documentsError,
    this.filesError,
    this.actionError,
    this.actionBusinessCode,
    this.indexCreationQuotaReached = false,
    this.pendingCreatedIndexId,
    this.operationInFlight = false,
    this.upload = const KnowledgeUploadState(),
  });

  final List<KnowledgeIndex>? indexes;
  final String? selectedIndexId;
  final List<KnowledgeDocument>? documents;
  final List<KnowledgeDocument>? files;
  final bool isLoadingIndexes;
  final bool isLoadingDocuments;
  final bool isLoadingFiles;
  final String? mutationKey;
  final String? indexesError;
  final String? documentsError;
  final String? filesError;
  final String? actionError;
  final int? actionBusinessCode;
  final bool indexCreationQuotaReached;
  final String? pendingCreatedIndexId;
  final bool operationInFlight;
  final KnowledgeUploadState upload;

  bool get isMutating => mutationKey != null;
  bool get isBusy => isMutating || operationInFlight;
  bool get indexesConfirmed =>
      indexes != null && !isLoadingIndexes && indexesError == null;
  bool get documentsConfirmed =>
      documents != null && !isLoadingDocuments && documentsError == null;
  bool get filesConfirmed =>
      files != null && !isLoadingFiles && filesError == null;

  KnowledgeState copyWith({
    Object? indexes = _notProvided,
    Object? selectedIndexId = _notProvided,
    Object? documents = _notProvided,
    Object? files = _notProvided,
    bool? isLoadingIndexes,
    bool? isLoadingDocuments,
    bool? isLoadingFiles,
    Object? mutationKey = _notProvided,
    Object? indexesError = _notProvided,
    Object? documentsError = _notProvided,
    Object? filesError = _notProvided,
    Object? actionError = _notProvided,
    Object? actionBusinessCode = _notProvided,
    bool? indexCreationQuotaReached,
    Object? pendingCreatedIndexId = _notProvided,
    bool? operationInFlight,
    KnowledgeUploadState? upload,
  }) {
    return KnowledgeState(
      indexes: identical(indexes, _notProvided)
          ? this.indexes
          : indexes as List<KnowledgeIndex>?,
      selectedIndexId: identical(selectedIndexId, _notProvided)
          ? this.selectedIndexId
          : selectedIndexId as String?,
      documents: identical(documents, _notProvided)
          ? this.documents
          : documents as List<KnowledgeDocument>?,
      files: identical(files, _notProvided)
          ? this.files
          : files as List<KnowledgeDocument>?,
      isLoadingIndexes: isLoadingIndexes ?? this.isLoadingIndexes,
      isLoadingDocuments: isLoadingDocuments ?? this.isLoadingDocuments,
      isLoadingFiles: isLoadingFiles ?? this.isLoadingFiles,
      mutationKey: identical(mutationKey, _notProvided)
          ? this.mutationKey
          : mutationKey as String?,
      indexesError: identical(indexesError, _notProvided)
          ? this.indexesError
          : indexesError as String?,
      documentsError: identical(documentsError, _notProvided)
          ? this.documentsError
          : documentsError as String?,
      filesError: identical(filesError, _notProvided)
          ? this.filesError
          : filesError as String?,
      actionError: identical(actionError, _notProvided)
          ? this.actionError
          : actionError as String?,
      actionBusinessCode: identical(actionBusinessCode, _notProvided)
          ? this.actionBusinessCode
          : actionBusinessCode as int?,
      indexCreationQuotaReached:
          indexCreationQuotaReached ?? this.indexCreationQuotaReached,
      pendingCreatedIndexId: identical(pendingCreatedIndexId, _notProvided)
          ? this.pendingCreatedIndexId
          : pendingCreatedIndexId as String?,
      operationInFlight: operationInFlight ?? this.operationInFlight,
      upload: upload ?? this.upload,
    );
  }
}

class KnowledgeController extends StateNotifier<KnowledgeState> {
  KnowledgeController(this._repository) : super(const KnowledgeState()) {
    unawaited(loadIndexes());
    unawaited(loadFiles());
  }

  final AiResourceRepository _repository;
  var _indexesGeneration = 0;
  var _documentsGeneration = 0;
  var _filesGeneration = 0;
  var _operationGeneration = 0;
  CancelToken? _operationCancelToken;

  String? get actionError => state.actionError;
  int? get actionBusinessCode => state.actionBusinessCode;

  Future<void> loadIndexes() => _loadIndexes();

  Future<void> _loadIndexes({bool allowBusy = false}) async {
    if (!allowBusy && state.isBusy) {
      return;
    }
    final generation = ++_indexesGeneration;
    state = state.copyWith(isLoadingIndexes: true, indexesError: null);
    try {
      final indexes = await _repository.listKnowledgeIndexes();
      if (!mounted || generation != _indexesGeneration) {
        return;
      }
      final selectedStillExists = indexes.any(
        (item) => item.id == state.selectedIndexId,
      );
      final pendingCreatedIndexId = state.pendingCreatedIndexId;
      final pendingCreationConfirmed =
          pendingCreatedIndexId != null &&
          indexes.any((item) => item.id == pendingCreatedIndexId);
      final selected = pendingCreationConfirmed
          ? pendingCreatedIndexId
          : selectedStillExists
          ? state.selectedIndexId
          : indexes.firstOrNull?.id;
      state = state.copyWith(
        indexes: List<KnowledgeIndex>.unmodifiable(indexes),
        selectedIndexId: selected,
        pendingCreatedIndexId: pendingCreationConfirmed
            ? null
            : pendingCreatedIndexId,
        documents: selected == null ? const <KnowledgeDocument>[] : null,
        isLoadingIndexes: false,
      );
      if (selected != null) {
        await _loadDocuments(selected, allowBusy: true);
      }
    } on Object catch (error) {
      if (mounted && generation == _indexesGeneration) {
        state = state.copyWith(
          isLoadingIndexes: false,
          indexesError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> selectIndex(String id) => _selectIndex(id);

  Future<void> _selectIndex(String id, {bool allowBusy = false}) async {
    if (!state.indexesConfirmed ||
        state.indexes!.every((index) => index.id != id) ||
        state.selectedIndexId == id ||
        (!allowBusy && (!state.indexesConfirmed || state.isBusy))) {
      return;
    }
    state = state.copyWith(selectedIndexId: id, documents: null);
    await _loadDocuments(id, allowBusy: allowBusy);
  }

  Future<void> loadDocuments([String? indexId]) => _loadDocuments(indexId);

  Future<void> _loadDocuments(String? indexId, {bool allowBusy = false}) async {
    if (!allowBusy && (!state.indexesConfirmed || state.isBusy)) {
      return;
    }
    final selected = indexId ?? state.selectedIndexId;
    if (selected == null) {
      state = state.copyWith(
        documents: const <KnowledgeDocument>[],
        isLoadingDocuments: false,
        documentsError: null,
      );
      return;
    }
    final generation = ++_documentsGeneration;
    state = state.copyWith(isLoadingDocuments: true, documentsError: null);
    try {
      final documents = await _repository.listKnowledgeDocuments(selected);
      if (mounted &&
          generation == _documentsGeneration &&
          state.selectedIndexId == selected) {
        state = state.copyWith(
          documents: List<KnowledgeDocument>.unmodifiable(documents),
          isLoadingDocuments: false,
        );
      }
    } on Object catch (error) {
      if (mounted &&
          generation == _documentsGeneration &&
          state.selectedIndexId == selected) {
        state = state.copyWith(
          isLoadingDocuments: false,
          documentsError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  Future<void> loadFiles() => _loadFiles();

  Future<void> _loadFiles({bool allowBusy = false}) async {
    if (!allowBusy && state.isBusy) {
      return;
    }
    final generation = ++_filesGeneration;
    state = state.copyWith(isLoadingFiles: true, filesError: null);
    try {
      final files = await _repository.listKnowledgeFiles();
      if (mounted && generation == _filesGeneration) {
        state = state.copyWith(
          files: List<KnowledgeDocument>.unmodifiable(files),
          isLoadingFiles: false,
        );
      }
    } on Object catch (error) {
      if (mounted && generation == _filesGeneration) {
        state = state.copyWith(
          isLoadingFiles: false,
          filesError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  Future<KnowledgeIndexCreationResult> createIndex({
    required String name,
    required String description,
  }) async {
    _resetActionTerminal();
    final pendingCreatedIndexId = state.pendingCreatedIndexId;
    if (pendingCreatedIndexId != null) {
      state = state.copyWith(actionError: '知识库已提交创建，正在等待目录确认，请先刷新');
      return (
        status: KnowledgeIndexCreationStatus.submittedUnconfirmed,
        id: pendingCreatedIndexId,
      );
    }
    if (!state.indexesConfirmed) {
      _rejectLocalAction('知识库目录尚未确认，请刷新后重试');
      return (status: KnowledgeIndexCreationStatus.failed, id: null);
    }
    if (state.indexCreationQuotaReached) {
      state = state.copyWith(
        actionError: '资源额度已用尽，暂时无法继续创建',
        actionBusinessCode: 42900,
      );
      return (status: KnowledgeIndexCreationStatus.failed, id: null);
    }
    if (name.trim().isEmpty) {
      _rejectLocalAction('请输入知识库名称');
      return (status: KnowledgeIndexCreationStatus.failed, id: null);
    }
    String? createdId;
    final succeeded = await _mutate('create-index', () async {
      createdId = await _repository.createKnowledgeIndex(
        name: name,
        description: description,
      );
      if (mounted) {
        state = state.copyWith(pendingCreatedIndexId: createdId);
      }
      await _loadIndexes(allowBusy: true);
      if (mounted && state.pendingCreatedIndexId == createdId) {
        state = state.copyWith(actionError: '知识库已创建，但目录确认失败，请刷新后再使用');
      }
    });
    final createdConfirmed =
        createdId != null &&
        state.indexesConfirmed &&
        state.indexes!.any((index) => index.id == createdId);
    if (!succeeded || createdId == null) {
      return (status: KnowledgeIndexCreationStatus.failed, id: null);
    }
    return (
      status: createdConfirmed
          ? KnowledgeIndexCreationStatus.confirmed
          : KnowledgeIndexCreationStatus.submittedUnconfirmed,
      id: createdId,
    );
  }

  Future<bool> updateIndex(
    String id, {
    required String name,
    required String description,
  }) {
    _resetActionTerminal();
    if (!_canWriteIndex(id)) {
      return Future<bool>.value(false);
    }
    if (name.trim().isEmpty) {
      _rejectLocalAction('请输入知识库名称');
      return Future<bool>.value(false);
    }
    return _mutate('update-index:$id', () async {
      await _repository.updateKnowledgeIndex(
        id,
        name: name,
        description: description,
      );
      await _loadIndexes(allowBusy: true);
    });
  }

  Future<bool> deleteIndex(String id) {
    _resetActionTerminal();
    if (!_canWriteIndex(id)) {
      return Future<bool>.value(false);
    }
    return _mutate('delete-index:$id', () async {
      await _repository.deleteKnowledgeIndex(id);
      if (state.selectedIndexId == id) {
        state = state.copyWith(selectedIndexId: null, documents: null);
      }
      await _loadIndexes(allowBusy: true);
    });
  }

  Future<bool> uploadFile(String path, {String? indexId}) async {
    _resetActionTerminal();
    if (_operationCancelToken != null || state.isBusy) {
      _rejectLocalAction('当前操作尚未完成');
      return false;
    }
    final targetIndexId = indexId ?? state.selectedIndexId;
    if (targetIndexId == null) {
      _rejectLocalAction('请先选择知识库');
      return false;
    }
    if (!_canWriteIndex(targetIndexId)) {
      return false;
    }
    final cancelToken = CancelToken();
    final operationGeneration = ++_operationGeneration;
    _operationCancelToken = cancelToken;
    KnowledgeUploadResult? uploaded;
    state = state.copyWith(
      actionError: null,
      actionBusinessCode: null,
      operationInFlight: true,
      upload: KnowledgeUploadState(
        phase: KnowledgeUploadPhase.uploading,
        indexId: targetIndexId,
      ),
    );
    try {
      uploaded = await _repository.uploadKnowledgeFile(
        path,
        cancelToken: cancelToken,
        onSendProgress: (sent, total) {
          if (!_isCurrentOperation(cancelToken, operationGeneration) ||
              cancelToken.isCancelled) {
            return;
          }
          final next = total <= 0 ? 0.0 : (sent / total).clamp(0.0, 1.0);
          if (next >= state.upload.progress) {
            state = state.copyWith(
              upload: KnowledgeUploadState(
                phase: KnowledgeUploadPhase.uploading,
                progress: next,
                indexId: targetIndexId,
              ),
            );
          }
        },
      );
      if (!_isCurrentOperation(cancelToken, operationGeneration) ||
          cancelToken.isCancelled) {
        return false;
      }
      state = state.copyWith(
        upload: KnowledgeUploadState(
          phase: KnowledgeUploadPhase.associating,
          progress: 1,
          indexId: targetIndexId,
          documentId: uploaded.documentId,
        ),
      );
      final index = await _repository.getKnowledgeIndex(
        targetIndexId,
        cancelToken: cancelToken,
      );
      if (!_isCurrentOperation(cancelToken, operationGeneration) ||
          cancelToken.isCancelled) {
        return false;
      }
      final documentIds = <String>{
        ...index.documentIds,
        uploaded.documentId,
      }.toList(growable: false);
      await _repository.setKnowledgeDocuments(
        targetIndexId,
        documentIds,
        cancelToken: cancelToken,
      );
      if (!_isCurrentOperation(cancelToken, operationGeneration) ||
          cancelToken.isCancelled) {
        return false;
      }
      state = state.copyWith(
        upload: KnowledgeUploadState(
          phase: KnowledgeUploadPhase.complete,
          progress: 1,
          indexId: targetIndexId,
          documentId: uploaded.documentId,
        ),
      );
      await _loadIndexes(allowBusy: true);
      return true;
    } on Object catch (error) {
      if (!_isCurrentOperation(cancelToken, operationGeneration)) {
        return false;
      }
      final cancelled =
          cancelToken.isCancelled ||
          (error is AppFailure && error.kind == FailureKind.cancelled) ||
          error is DioException && error.type == DioExceptionType.cancel;
      final phase = cancelled
          ? KnowledgeUploadPhase.cancelled
          : uploaded == null
          ? KnowledgeUploadPhase.uploadFailed
          : KnowledgeUploadPhase.uploadedButAssociationFailed;
      state = state.copyWith(
        actionError: cancelled ? null : AgentErrorMessages.from(error),
        actionBusinessCode: cancelled
            ? null
            : AgentErrorMessages.businessCode(error),
        upload: KnowledgeUploadState(
          phase: phase,
          progress: state.upload.progress,
          indexId: targetIndexId,
          documentId: uploaded?.documentId,
          error: cancelled ? null : AgentErrorMessages.from(error),
        ),
      );
      if (!cancelled && _isStaleResourceFailure(error)) {
        await _loadIndexes(allowBusy: true);
      }
      return false;
    } finally {
      final ownsOperation = identical(_operationCancelToken, cancelToken);
      if (ownsOperation && mounted && cancelToken.isCancelled) {
        await Future.wait<void>(<Future<void>>[
          _loadIndexes(allowBusy: true),
          _loadFiles(allowBusy: true),
        ]);
      } else if (mounted && uploaded != null) {
        await _loadFiles(allowBusy: true);
      }
      if (ownsOperation) {
        _operationCancelToken = null;
        if (mounted) {
          state = state.copyWith(operationInFlight: false);
        }
      }
    }
  }

  Future<bool> retryAssociation() async {
    _resetActionTerminal();
    final upload = state.upload;
    final indexId = upload.indexId;
    final documentId = upload.documentId;
    if (upload.phase != KnowledgeUploadPhase.uploadedButAssociationFailed ||
        indexId == null ||
        documentId == null) {
      _rejectLocalAction('没有可重试的文件关联');
      return false;
    }
    if (!_canWriteIndex(indexId)) {
      return false;
    }
    return associateFile(documentId, indexId: indexId);
  }

  void cancelUpload() {
    final token = _operationCancelToken;
    if (token == null) return;
    token.cancel('user_cancelled');
    if (mounted && state.upload.isActive) {
      state = state.copyWith(
        upload: KnowledgeUploadState(
          phase: KnowledgeUploadPhase.cancelled,
          progress: state.upload.progress,
          indexId: state.upload.indexId,
          documentId: state.upload.documentId,
        ),
      );
    }
  }

  Future<bool> associateFile(String documentId, {String? indexId}) async {
    _resetActionTerminal();
    if (_operationCancelToken != null || state.isBusy) {
      _rejectLocalAction('当前操作尚未完成');
      return false;
    }
    final targetIndexId = indexId ?? state.selectedIndexId;
    if (targetIndexId == null) {
      _rejectLocalAction('请先选择知识库');
      return false;
    }
    if (!_canWriteIndex(targetIndexId)) {
      return false;
    }
    if (!_canUseFile(documentId)) {
      return false;
    }
    final cancelToken = CancelToken();
    final operationGeneration = ++_operationGeneration;
    _operationCancelToken = cancelToken;
    state = state.copyWith(
      actionError: null,
      actionBusinessCode: null,
      operationInFlight: true,
      upload: KnowledgeUploadState(
        phase: KnowledgeUploadPhase.associating,
        progress: 1,
        indexId: targetIndexId,
        documentId: documentId,
      ),
    );
    try {
      final index = await _repository.getKnowledgeIndex(
        targetIndexId,
        cancelToken: cancelToken,
      );
      if (!_isCurrentOperation(cancelToken, operationGeneration) ||
          cancelToken.isCancelled) {
        return false;
      }
      await _repository.setKnowledgeDocuments(
        targetIndexId,
        <String>{...index.documentIds, documentId}.toList(growable: false),
        cancelToken: cancelToken,
      );
      if (!_isCurrentOperation(cancelToken, operationGeneration) ||
          cancelToken.isCancelled) {
        return false;
      }
      state = state.copyWith(
        upload: KnowledgeUploadState(
          phase: KnowledgeUploadPhase.complete,
          progress: 1,
          indexId: targetIndexId,
          documentId: documentId,
        ),
      );
      await _loadIndexes(allowBusy: true);
      return true;
    } on Object catch (error) {
      if (!_isCurrentOperation(cancelToken, operationGeneration)) {
        return false;
      }
      final cancelled =
          cancelToken.isCancelled ||
          (error is AppFailure && error.kind == FailureKind.cancelled) ||
          error is DioException && error.type == DioExceptionType.cancel;
      state = state.copyWith(
        actionError: cancelled ? null : AgentErrorMessages.from(error),
        actionBusinessCode: cancelled
            ? null
            : AgentErrorMessages.businessCode(error),
        upload: KnowledgeUploadState(
          phase: cancelled
              ? KnowledgeUploadPhase.cancelled
              : KnowledgeUploadPhase.uploadedButAssociationFailed,
          progress: 1,
          indexId: targetIndexId,
          documentId: documentId,
          error: cancelled ? null : AgentErrorMessages.from(error),
        ),
      );
      if (!cancelled && _isStaleResourceFailure(error)) {
        await Future.wait<void>(<Future<void>>[
          _loadIndexes(allowBusy: true),
          _loadFiles(allowBusy: true),
        ]);
      }
      return false;
    } finally {
      final ownsOperation = identical(_operationCancelToken, cancelToken);
      if (ownsOperation && mounted && cancelToken.isCancelled) {
        await Future.wait<void>(<Future<void>>[
          _loadIndexes(allowBusy: true),
          _loadFiles(allowBusy: true),
        ]);
      }
      if (ownsOperation) {
        _operationCancelToken = null;
        if (mounted) {
          state = state.copyWith(operationInFlight: false);
        }
      }
    }
  }

  Future<bool> removeDocument(String documentId) {
    _resetActionTerminal();
    final indexId = state.selectedIndexId;
    if (indexId == null) {
      _rejectLocalAction('请先选择知识库');
      return Future<bool>.value(false);
    }
    if (!_canWriteIndex(indexId)) {
      return Future<bool>.value(false);
    }
    if (!_canUseDocument(documentId)) {
      return Future<bool>.value(false);
    }
    return _mutate('remove-document:$documentId', () async {
      final index = await _repository.getKnowledgeIndex(indexId);
      final documentIds = index.documentIds
          .where((id) => id != documentId)
          .toList(growable: false);
      await _repository.setKnowledgeDocuments(indexId, documentIds);
      await _loadIndexes(allowBusy: true);
    });
  }

  Future<bool> deleteFile(String documentId) {
    _resetActionTerminal();
    if (!_canUseFile(documentId)) {
      return Future<bool>.value(false);
    }
    return _mutate('delete-file:$documentId', () async {
      await _repository.deleteKnowledgeFile(documentId);
      await _loadIndexes(allowBusy: true);
      await _loadFiles(allowBusy: true);
    }, refreshFilesOnStale: true);
  }

  Future<bool> _mutate(
    String mutationKey,
    Future<void> Function() operation, {
    bool refreshFilesOnStale = false,
  }) async {
    if (!state.indexesConfirmed) {
      _rejectLocalAction('知识库目录尚未确认，请刷新后重试');
      return false;
    }
    if (state.isBusy) {
      _rejectLocalAction('当前操作尚未完成');
      return false;
    }
    state = state.copyWith(
      mutationKey: mutationKey,
      actionError: null,
      actionBusinessCode: null,
    );
    try {
      await operation();
      if (!mounted) {
        return false;
      }
      state = state.copyWith(mutationKey: null);
      return true;
    } on Object catch (error) {
      if (mounted) {
        final businessCode = AgentErrorMessages.businessCode(error);
        state = state.copyWith(
          actionError: AgentErrorMessages.from(error),
          actionBusinessCode: businessCode,
          indexCreationQuotaReached: mutationKey == 'create-index'
              ? businessCode == 42900
              : state.indexCreationQuotaReached,
        );
        if (businessCode == 40300 || businessCode == 40400) {
          if (refreshFilesOnStale) {
            await Future.wait<void>(<Future<void>>[
              _loadIndexes(allowBusy: true),
              _loadFiles(allowBusy: true),
            ]);
          } else {
            await _loadIndexes(allowBusy: true);
          }
        }
        if (mounted && state.mutationKey == mutationKey) {
          state = state.copyWith(mutationKey: null);
        }
      }
      return false;
    }
  }

  bool _isCurrentOperation(CancelToken token, int generation) {
    return mounted &&
        identical(_operationCancelToken, token) &&
        generation == _operationGeneration;
  }

  bool _isStaleResourceFailure(Object error) {
    final businessCode = AgentErrorMessages.businessCode(error);
    return businessCode == 40300 || businessCode == 40400;
  }

  bool canUseIndex(String id) {
    return state.indexesConfirmed &&
        state.indexes!.any((index) => index.id == id);
  }

  bool _canUseDocument(String id) {
    if (!state.documentsConfirmed ||
        state.documents!.every((document) => document.documentId != id)) {
      _rejectLocalAction('知识库文件目录尚未确认，请刷新后重试');
      return false;
    }
    return true;
  }

  bool _canUseFile(String id) {
    if (!state.filesConfirmed ||
        state.files!.every((file) => file.documentId != id)) {
      _rejectLocalAction('本人文件目录尚未确认，请刷新后重试');
      return false;
    }
    return true;
  }

  bool _canWriteIndex(String id) {
    if (!state.indexesConfirmed) {
      _rejectLocalAction('知识库目录尚未确认，请刷新后重试');
      return false;
    }
    final index = state.indexes?.cast<KnowledgeIndex?>().firstWhere(
      (item) => item?.id == id,
      orElse: () => null,
    );
    if (index == null) {
      _rejectLocalAction('知识库状态已变化，请刷新后重试');
      return false;
    }
    if (index.isDefault) {
      _rejectLocalAction('平台默认知识库只读，不能修改文件关联');
      return false;
    }
    return true;
  }

  void _resetActionTerminal() {
    if (mounted) {
      state = state.copyWith(actionError: null, actionBusinessCode: null);
    }
  }

  void _rejectLocalAction(String message) {
    if (mounted) {
      state = state.copyWith(actionError: message, actionBusinessCode: null);
    }
  }

  @override
  void dispose() {
    ++_operationGeneration;
    _operationCancelToken?.cancel('controller_disposed');
    _operationCancelToken = null;
    ++_indexesGeneration;
    ++_documentsGeneration;
    ++_filesGeneration;
    super.dispose();
  }
}

final knowledgeControllerProvider =
    StateNotifierProvider.autoDispose<KnowledgeController, KnowledgeState>((
      ref,
    ) {
      return KnowledgeController(ref.watch(aiResourceRepositoryProvider));
    });

class McpToolsState {
  const McpToolsState({
    this.tools,
    this.isLoading = false,
    this.mutationKey,
    this.loadError,
    this.actionError,
    this.actionBusinessCode,
    this.creationQuotaReached = false,
  });

  final List<McpToolSummary>? tools;
  final bool isLoading;
  final String? mutationKey;
  final String? loadError;
  final String? actionError;
  final int? actionBusinessCode;
  final bool creationQuotaReached;

  bool get isMutating => mutationKey != null;
  bool get catalogConfirmed => tools != null && !isLoading && loadError == null;

  McpToolsState copyWith({
    Object? tools = _notProvided,
    bool? isLoading,
    Object? mutationKey = _notProvided,
    Object? loadError = _notProvided,
    Object? actionError = _notProvided,
    Object? actionBusinessCode = _notProvided,
    bool? creationQuotaReached,
  }) {
    return McpToolsState(
      tools: identical(tools, _notProvided)
          ? this.tools
          : tools as List<McpToolSummary>?,
      isLoading: isLoading ?? this.isLoading,
      mutationKey: identical(mutationKey, _notProvided)
          ? this.mutationKey
          : mutationKey as String?,
      loadError: identical(loadError, _notProvided)
          ? this.loadError
          : loadError as String?,
      actionError: identical(actionError, _notProvided)
          ? this.actionError
          : actionError as String?,
      actionBusinessCode: identical(actionBusinessCode, _notProvided)
          ? this.actionBusinessCode
          : actionBusinessCode as int?,
      creationQuotaReached: creationQuotaReached ?? this.creationQuotaReached,
    );
  }
}

class McpToolsController extends StateNotifier<McpToolsState> {
  McpToolsController(this._repository) : super(const McpToolsState()) {
    unawaited(load());
  }

  final AiResourceRepository _repository;
  var _generation = 0;
  var _detailGeneration = 0;

  String? get actionError => state.actionError;
  int? get actionBusinessCode => state.actionBusinessCode;

  Future<void> load() async {
    cancelDetailIntent();
    final generation = ++_generation;
    state = state.copyWith(isLoading: true, loadError: null);
    try {
      final tools = await _repository.listMcpTools();
      if (mounted && generation == _generation) {
        cancelDetailIntent();
        state = state.copyWith(
          tools: List<McpToolSummary>.unmodifiable(tools),
          isLoading: false,
        );
      }
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(
          isLoading: false,
          loadError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  /// The detail is returned directly to the short-lived edit page and is never
  /// retained in provider state, so a server-returned Bearer token cannot leak
  /// into list state or state diagnostics.
  Future<McpToolDetail?> getForEditing(String id, {bool global = false}) async {
    // load() flips this flag synchronously. This closes the same-frame window
    // where an old card callback can still run before Riverpod rebuilds it as
    // disabled.
    final current = state.tools?.cast<McpToolSummary?>().firstWhere(
      (tool) => tool?.id == id,
      orElse: () => null,
    );
    if (!state.catalogConfirmed ||
        current == null ||
        (current.source == McpToolSource.global) != global) {
      return null;
    }
    final generation = ++_detailGeneration;
    state = state.copyWith(actionError: null, actionBusinessCode: null);
    try {
      final detail = await _repository.getMcpTool(id, global: global);
      if (!mounted || generation != _detailGeneration) {
        return null;
      }
      return detail;
    } on Object catch (error) {
      if (mounted && generation == _detailGeneration) {
        final businessCode = AgentErrorMessages.businessCode(error);
        state = state.copyWith(
          actionError: AgentErrorMessages.from(error),
          actionBusinessCode: businessCode,
        );
        if (businessCode == 40300 || businessCode == 40400) {
          await load();
        }
      }
      return null;
    }
  }

  void cancelDetailIntent() {
    ++_detailGeneration;
  }

  Future<bool> create(McpToolInput input) {
    if (state.creationQuotaReached) {
      return Future<bool>.value(false);
    }
    return _mutate('create', () async {
      await _repository.createMcpTool(input);
      await load();
    });
  }

  Future<bool> update(String id, McpToolInput input) {
    return _mutate('update:$id', () async {
      await _repository.updateMcpTool(id, input);
      await load();
    });
  }

  Future<bool> delete(String id) {
    return _mutate('delete:$id', () async {
      await _repository.deleteMcpTool(id);
      await load();
    });
  }

  Future<bool> _mutate(
    String mutationKey,
    Future<void> Function() operation,
  ) async {
    if (!state.catalogConfirmed) {
      state = state.copyWith(actionError: 'MCP 工具目录尚未确认，请刷新后重试');
      return false;
    }
    if (state.isMutating) {
      return false;
    }
    state = state.copyWith(
      mutationKey: mutationKey,
      actionError: null,
      actionBusinessCode: null,
    );
    try {
      await operation();
      if (!mounted) {
        return false;
      }
      state = state.copyWith(mutationKey: null);
      return true;
    } on Object catch (error) {
      if (mounted) {
        final businessCode = AgentErrorMessages.businessCode(error);
        state = state.copyWith(
          mutationKey: null,
          actionError: AgentErrorMessages.from(error),
          actionBusinessCode: businessCode,
          creationQuotaReached: mutationKey == 'create'
              ? businessCode == 42900
              : state.creationQuotaReached,
        );
        if (businessCode == 40300 || businessCode == 40400) {
          await load();
        }
      }
      return false;
    }
  }
}

final mcpToolsControllerProvider =
    StateNotifierProvider.autoDispose<McpToolsController, McpToolsState>((ref) {
      return McpToolsController(ref.watch(aiResourceRepositoryProvider));
    });

class DevicePluginsState {
  const DevicePluginsState({
    this.plugins,
    this.isLoading = false,
    this.loadError,
    this.detailError,
  });

  final List<DevicePluginSummary>? plugins;
  final bool isLoading;
  final String? loadError;
  final String? detailError;

  bool get catalogConfirmed =>
      plugins != null && !isLoading && loadError == null;

  DevicePluginsState copyWith({
    Object? plugins = _notProvided,
    bool? isLoading,
    Object? loadError = _notProvided,
    Object? detailError = _notProvided,
  }) {
    return DevicePluginsState(
      plugins: identical(plugins, _notProvided)
          ? this.plugins
          : plugins as List<DevicePluginSummary>?,
      isLoading: isLoading ?? this.isLoading,
      loadError: identical(loadError, _notProvided)
          ? this.loadError
          : loadError as String?,
      detailError: identical(detailError, _notProvided)
          ? this.detailError
          : detailError as String?,
    );
  }
}

class DevicePluginsController extends StateNotifier<DevicePluginsState> {
  DevicePluginsController(this._repository)
    : super(const DevicePluginsState()) {
    unawaited(load());
  }

  final AiResourceRepository _repository;
  var _generation = 0;
  var _detailGeneration = 0;

  Future<void> load() async {
    ++_detailGeneration;
    final generation = ++_generation;
    state = state.copyWith(isLoading: true, loadError: null);
    try {
      final plugins = await _repository.listPlugins();
      if (mounted && generation == _generation) {
        ++_detailGeneration;
        state = state.copyWith(
          plugins: List<DevicePluginSummary>.unmodifiable(plugins),
          isLoading: false,
        );
      }
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(
          isLoading: false,
          loadError: AgentErrorMessages.from(error),
        );
      }
    }
  }

  Future<DevicePluginDetail?> getDetail(String id) async {
    // See McpToolsController.getForEditing: UI callbacks from the previous
    // frame must not start a detail request after a refresh has begun.
    if (!state.catalogConfirmed ||
        state.plugins!.every((plugin) => plugin.id != id)) {
      return null;
    }
    final generation = ++_detailGeneration;
    state = state.copyWith(detailError: null);
    try {
      final detail = await _repository.getPlugin(id);
      if (!mounted || generation != _detailGeneration) {
        return null;
      }
      return detail;
    } on Object catch (error) {
      if (mounted && generation == _detailGeneration) {
        final businessCode = AgentErrorMessages.businessCode(error);
        state = state.copyWith(detailError: AgentErrorMessages.from(error));
        if (businessCode == 40300 || businessCode == 40400) {
          await load();
        }
      }
      return null;
    }
  }
}

final devicePluginsControllerProvider =
    StateNotifierProvider.autoDispose<
      DevicePluginsController,
      DevicePluginsState
    >((ref) {
      return DevicePluginsController(ref.watch(aiResourceRepositoryProvider));
    });
