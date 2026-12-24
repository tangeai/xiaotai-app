import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/agents/voice_preview_player.dart';

const _notProvided = Object();

class AgentWorkspaceState {
  const AgentWorkspaceState({
    required this.deviceId,
    this.binding,
    this.defaultRole,
    this.roles,
    this.searchQuery = '',
    this.isLoading = false,
    this.isRefreshing = false,
    this.mutationKey,
    this.loadError,
    this.actionError,
  });

  final String deviceId;
  final DeviceRoleBinding? binding;
  final AgentRole? defaultRole;
  final List<AgentRole>? roles;
  final String searchQuery;
  final bool isLoading;
  final bool isRefreshing;
  final String? mutationKey;
  final String? loadError;
  final String? actionError;

  bool get hasLoaded => binding != null && defaultRole != null && roles != null;
  bool get isMutating => mutationKey != null;
  String? get effectiveRoleId => binding?.effectiveRoleId;

  List<AgentRole> get filteredRoles {
    final items = roles ?? const <AgentRole>[];
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return items;
    }
    return items
        .where((role) {
          final description = role.userParams['description']?.toString() ?? '';
          return role.name.toLowerCase().contains(query) ||
              description.toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  AgentWorkspaceState copyWith({
    DeviceRoleBinding? binding,
    AgentRole? defaultRole,
    Object? roles = _notProvided,
    String? searchQuery,
    bool? isLoading,
    bool? isRefreshing,
    Object? mutationKey = _notProvided,
    Object? loadError = _notProvided,
    Object? actionError = _notProvided,
  }) {
    return AgentWorkspaceState(
      deviceId: deviceId,
      binding: binding ?? this.binding,
      defaultRole: defaultRole ?? this.defaultRole,
      roles: identical(roles, _notProvided)
          ? this.roles
          : roles as List<AgentRole>?,
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      mutationKey: identical(mutationKey, _notProvided)
          ? this.mutationKey
          : mutationKey as String?,
      loadError: identical(loadError, _notProvided)
          ? this.loadError
          : loadError as String?,
      actionError: identical(actionError, _notProvided)
          ? this.actionError
          : actionError as String?,
    );
  }
}

class AgentWorkspaceController extends StateNotifier<AgentWorkspaceState> {
  AgentWorkspaceController({
    required String deviceId,
    required AgentRepository repository,
  }) : _repository = repository,
       super(AgentWorkspaceState(deviceId: deviceId.trim())) {
    unawaited(load());
  }

  final AgentRepository _repository;
  var _generation = 0;

  Future<bool> load() async {
    final generation = ++_generation;
    final hasPrevious = state.hasLoaded;
    state = state.copyWith(
      isLoading: !hasPrevious,
      isRefreshing: hasPrevious,
      loadError: null,
    );
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _repository.getBinding(state.deviceId),
        _repository.getDefaultRole(),
        _repository.listRoles(),
      ]);
      if (!mounted || generation != _generation) {
        return false;
      }
      state = state.copyWith(
        binding: results[0] as DeviceRoleBinding,
        defaultRole: results[1] as AgentRole,
        roles: List<AgentRole>.unmodifiable(results[2] as List<AgentRole>),
        isLoading: false,
        isRefreshing: false,
      );
      return true;
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(
          isLoading: false,
          isRefreshing: false,
          loadError: AgentErrorMessages.from(error),
        );
      }
      return false;
    }
  }

  Future<bool> refresh() => load();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  Future<bool> bindRole(String roleId) {
    final normalized = roleId.trim();
    if (normalized.isEmpty) {
      state = state.copyWith(actionError: '请选择要绑定的智能体');
      return Future<bool>.value(false);
    }
    return _mutate('bind:$normalized', () async {
      await _repository.bindRole(state.deviceId, normalized);
      final binding = await _repository.getBinding(state.deviceId);
      if (binding.roleId != normalized) {
        state = state.copyWith(binding: binding);
        throw const _AgentFactMismatch('服务端尚未确认角色绑定，请刷新后重试');
      }
      state = state.copyWith(binding: binding);
      await _reloadRoleDirectory(binding);
    });
  }

  Future<bool> restoreDefaultRole() {
    return _mutate('restore-default', () async {
      await _repository.restoreDefaultRole(state.deviceId);
      final binding = await _repository.getBinding(state.deviceId);
      if (binding.roleId != null) {
        state = state.copyWith(binding: binding);
        throw const _AgentFactMismatch('服务端尚未恢复默认角色，请刷新后重试');
      }
      state = state.copyWith(binding: binding);
      await _reloadRoleDirectory(binding);
    });
  }

  Future<bool> deleteRole(String roleId) {
    final normalized = roleId.trim();
    if (normalized.isEmpty) {
      state = state.copyWith(actionError: '要删除的智能体不存在');
      return Future<bool>.value(false);
    }
    return _mutate('delete:$normalized', () async {
      await _repository.deleteRole(normalized);

      var binding = await _repository.getBinding(state.deviceId);
      state = state.copyWith(binding: binding);
      if (binding.roleId == normalized) {
        await _repository.restoreDefaultRole(state.deviceId);
        binding = await _repository.getBinding(state.deviceId);
        state = state.copyWith(binding: binding);
      }
      if (binding.roleId == normalized) {
        throw const _AgentFactMismatch('角色已删除，但设备仍返回原绑定，请刷新后重试');
      }
      await _reloadRoleDirectory(binding);
    });
  }

  Future<void> _reloadRoleDirectory(DeviceRoleBinding binding) async {
    final generation = ++_generation;
    try {
      final results = await Future.wait<Object>(<Future<Object>>[
        _repository.getDefaultRole(),
        _repository.listRoles(),
      ]);
      if (!mounted || generation != _generation) {
        return;
      }
      state = state.copyWith(
        binding: binding,
        defaultRole: results[0] as AgentRole,
        roles: List<AgentRole>.unmodifiable(results[1] as List<AgentRole>),
        loadError: null,
      );
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(loadError: AgentErrorMessages.from(error));
      }
    }
  }

  Future<bool> _mutate(
    String mutationKey,
    Future<void> Function() operation,
  ) async {
    if (state.isMutating) {
      return false;
    }
    state = state.copyWith(mutationKey: mutationKey, actionError: null);
    try {
      await operation();
      if (!mounted) {
        return false;
      }
      state = state.copyWith(mutationKey: null);
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = state.copyWith(
          mutationKey: null,
          actionError: AgentErrorMessages.from(error),
        );
      }
      return false;
    }
  }
}

final agentWorkspaceControllerProvider = StateNotifierProvider.autoDispose
    .family<AgentWorkspaceController, AgentWorkspaceState, String>((
      ref,
      deviceId,
    ) {
      return AgentWorkspaceController(
        deviceId: deviceId,
        repository: ref.watch(agentRepositoryProvider),
      );
    });

class AgentDraft {
  AgentDraft({
    required this.name,
    required this.description,
    required this.prompt,
    required this.welcomeText,
    required this.voiceId,
    required this.rate,
    required this.pitch,
    required this.model,
    required this.longTermMemoryEnabled,
    required this.knowledgeIndexId,
    required List<String> mcpToolIds,
    required List<String> devicePluginIds,
    required this.avatar,
    this.typeId = '',
    this.revision = 0,
    this.custom = false,
    this.voiceModel = '',
    this.region = 'cn01',
    this.randomWelcome = false,
    this.video,
    required this.source,
  }) : mcpToolIds = List<String>.unmodifiable(mcpToolIds),
       devicePluginIds = List<String>.unmodifiable(devicePluginIds);

  factory AgentDraft.newRole() => AgentDraft(
    name: '',
    description: '',
    prompt: '',
    welcomeText: '你好呀，今天过得怎么样？',
    voiceId: '',
    rate: 1,
    pitch: 1,
    model: supportedModels.first,
    longTermMemoryEnabled: false,
    knowledgeIndexId: null,
    mcpToolIds: const <String>[],
    devicePluginIds: const <String>[],
    avatar: '',
    source: null,
  );

  factory AgentDraft.fromRole(AgentRole role) {
    final agentConfig = role.agentConfig;
    final serviceConfig = _mapAt(role.serviceConfig, 'config');
    final llmParams = _mapAt(_mapAt(serviceConfig, 'llm'), 'provider_params');
    final ttsParams = _mapAt(_mapAt(serviceConfig, 'tts'), 'provider_params');
    final seed = _mapAt(serviceConfig, 'tts')['provider'] == 've-seed-tts-2';
    final audio = _mapAt(ttsParams, 'audio');
    final memory = _mapAt(agentConfig, 'ali_memory');
    final rag = _mapAt(agentConfig, 'ali_rag');
    return AgentDraft(
      name: role.name,
      description: role.userParams['description']?.toString() ?? '',
      prompt: agentConfig['prompt']?.toString() ?? '',
      welcomeText:
          (agentConfig['welcome_prompt']?.toString().trim() ?? '').isNotEmpty
          ? agentConfig['welcome_prompt'].toString()
          : agentConfig['welcome_text']?.toString() ?? '',
      voiceId:
          (seed ? audio['voice_type'] : ttsParams['voice'])?.toString() ??
          role.userParams['voice']?.toString() ??
          '',
      rate: seed
          ? _doubleValue(audio['speech_rate']) ?? 0
          : _doubleValue(ttsParams['rate']) ?? 1,
      pitch: seed
          ? _doubleValue(audio['pitch_rate']) ?? 0
          : _doubleValue(ttsParams['pitch']) ?? 1,
      model: llmParams['model']?.toString() ?? '',
      longTermMemoryEnabled: memory['enable'] == true,
      knowledgeIndexId: _nullableString(rag['index_id']),
      mcpToolIds: _stringList(agentConfig['mcp_tools']),
      devicePluginIds: _stringList(agentConfig['device_plugins']),
      avatar: role.avatar,
      typeId: role.userParams['role_type_id']?.toString() ?? '',
      revision: role.userParams['role_type_revision'] as int? ?? 0,
      custom: role.userParams['role_type_custom'] == true,
      voiceModel: seed ? 'seed-tts-2.0' : ttsParams['model']?.toString() ?? '',
      region: role.region,
      randomWelcome:
          (agentConfig['welcome_prompt']?.toString().trim() ?? '').isNotEmpty,
      video: _mapAt(agentConfig, 'video')['enable'] as bool?,
      source: role.toInput(),
    );
  }

  static const supportedModels = <String>[
    'qwen3.5-flash',
    'qwen3.7-flash',
    'qwen3.7-plus',
    'doubao-seed-2-0-mini-260428',
    '',
  ];

  final String name;
  final String description;
  final String prompt;
  final String welcomeText;
  final String voiceId;
  final double rate;
  final double pitch;
  final String model;
  final bool longTermMemoryEnabled;
  final String? knowledgeIndexId;
  final List<String> mcpToolIds;
  final List<String> devicePluginIds;
  final String avatar;
  final String typeId;
  final int revision;
  final bool custom;
  final String voiceModel;
  final String region;
  final bool randomWelcome;
  final bool? video;
  final RoleInput? source;

  Map<String, String> validate() {
    final errors = <String, String>{};
    if (name.trim().isEmpty) {
      errors['name'] = '请输入智能体名称';
    }
    if (prompt.trim().isEmpty) {
      errors['prompt'] = '请输入角色设定';
    }
    if (randomWelcome && welcomeText.trim().isEmpty) {
      errors['welcome'] = '请输入 AI 欢迎语提示词';
    }
    if (voiceModel == 'seed-tts-2.0') {
      if (rate % 1 != 0 || rate < -50 || rate > 100) {
        errors['rate'] = '语速应为 -50 至 100 的整数';
      }
      if (pitch % 1 != 0 || pitch < -12 || pitch > 12) {
        errors['pitch'] = '音调应为 -12 至 12 的整数';
      }
    } else {
      if (!_validSpeechValue(rate)) {
        errors['rate'] = '语速必须为 0.5 到 2.0，步进为 0.1';
      }
      if (!_validSpeechValue(pitch)) {
        errors['pitch'] = '音调必须为 0.5 到 2.0，步进为 0.1';
      }
    }
    if (!supportedModels.contains(model)) {
      errors['model'] = '请选择支持的模型';
    }
    return Map<String, String>.unmodifiable(errors);
  }

  RoleInput toRoleInput() {
    final errors = validate();
    if (errors.isNotEmpty) {
      throw FormatException(errors.values.first);
    }

    final root = source?.toJson() ?? <String, Object?>{};
    final agentConfig = _mutableMap(root['agent_config']);
    agentConfig['prompt'] = prompt.trim();
    agentConfig['welcome_text'] = randomWelcome ? '' : welcomeText.trim();
    if (randomWelcome || agentConfig.containsKey('welcome_prompt')) {
      agentConfig['welcome_prompt'] = randomWelcome ? welcomeText.trim() : '';
    }
    if (video != null) {
      agentConfig['video'] = {..._mapAt(agentConfig, 'video'), 'enable': video};
    }
    final memory = _mutableMap(agentConfig['ali_memory']);
    memory['enable'] = longTermMemoryEnabled;
    agentConfig['ali_memory'] = memory;
    if (knowledgeIndexId == null) {
      agentConfig['ali_rag'] = null;
    } else {
      final rag = _mutableMap(agentConfig['ali_rag']);
      rag['index_id'] = knowledgeIndexId;
      agentConfig['ali_rag'] = rag;
    }
    agentConfig['mcp_tools'] = List<String>.of(mcpToolIds, growable: false);
    agentConfig['device_plugins'] = List<String>.of(
      devicePluginIds,
      growable: false,
    );

    final serviceConfig = _mutableMap(root['service_config']);
    serviceConfig['name'] = name.trim();
    serviceConfig.putIfAbsent('type', () => 'custom-compose');
    final service = _mutableMap(serviceConfig['config']);
    final llm = _mutableMap(service['llm']);
    final provider = model.startsWith('doubao-') ? 'doubao' : 'ali-llm';
    if (llm['provider'] != null &&
        llm['provider'] != provider &&
        const ['doubao', 'ali-llm'].contains(llm['provider'])) {
      llm.clear();
    }
    llm.putIfAbsent('provider', () => provider);
    final llmParams = _mutableMap(llm['provider_params']);
    llmParams['model'] = model;
    llm['provider_params'] = llmParams;
    final oldModel = _mapAt(_mapAt(service, 'llm'), 'provider_params')['model'];
    if (source != null && (oldModel ?? '') == model) {
      // Leave inherited configuration and credentials untouched.
    } else if (model.isEmpty) {
      service.remove('llm');
    } else {
      service['llm'] = llm;
    }
    final tts = _mutableMap(service['tts']);
    final seed = voiceModel == 'seed-tts-2.0';
    final ttsProvider = seed ? 've-seed-tts-2' : 'ali-tts';
    if (const ['ali-tts', 've-seed-tts-2'].contains(tts['provider']) &&
        tts['provider'] != ttsProvider) {
      tts.clear();
    }
    tts.putIfAbsent('provider', () => ttsProvider);
    final ttsParams = _mutableMap(tts['provider_params']);
    if (seed) {
      ttsParams['model'] = voiceModel;
      ttsParams['audio'] = {
        ..._mutableMap(ttsParams['audio']),
        'voice_type': voiceId.trim(),
        'speech_rate': rate.toInt(),
        'pitch_rate': pitch.toInt(),
      };
    } else {
      if (voiceId.trim().isEmpty) {
        ttsParams.remove('voice');
      } else {
        ttsParams['voice'] = voiceId.trim();
        if (voiceModel.isNotEmpty) ttsParams['model'] = voiceModel;
      }
      ttsParams['rate'] = rate;
      ttsParams['pitch'] = pitch;
    }
    tts['provider_params'] = ttsParams;
    if (tts['provider'] == ttsProvider) service['tts'] = tts;
    serviceConfig['config'] = service;

    final userParams = _mutableMap(root['user_params']);
    if (typeId.isNotEmpty) {
      userParams.addAll({
        'role_type_id': typeId,
        'role_type_revision': revision,
        'role_type_custom': custom,
      });
    }
    userParams['description'] = description.trim();
    if (voiceId.trim().isEmpty) {
      userParams.remove('voice');
    } else {
      userParams['voice'] = voiceId.trim();
    }

    return RoleInput(
      region: source == null ? region : '',
      name: name.trim(),
      avatar: avatar,
      agentConfig: agentConfig,
      serviceConfig: serviceConfig,
      userParams: userParams,
    );
  }

  AgentDraft copyWith({
    String? name,
    String? description,
    String? prompt,
    String? typeId,
    int? revision,
    bool? custom,
    String? voiceModel,
    String? region,
    bool? randomWelcome,
    bool? video,
    String? welcomeText,
    String? voiceId,
    double? rate,
    double? pitch,
    String? model,
    bool? longTermMemoryEnabled,
    Object? knowledgeIndexId = _notProvided,
    List<String>? mcpToolIds,
    List<String>? devicePluginIds,
    String? avatar,
  }) {
    return AgentDraft(
      name: name ?? this.name,
      description: description ?? this.description,
      prompt: prompt ?? this.prompt,
      typeId: typeId ?? this.typeId,
      revision: revision ?? this.revision,
      custom: custom ?? this.custom,
      voiceModel: voiceModel ?? this.voiceModel,
      region: region ?? this.region,
      randomWelcome: randomWelcome ?? this.randomWelcome,
      video: video ?? this.video,
      welcomeText: welcomeText ?? this.welcomeText,
      voiceId: voiceId ?? this.voiceId,
      rate: rate ?? this.rate,
      pitch: pitch ?? this.pitch,
      model: model ?? this.model,
      longTermMemoryEnabled:
          longTermMemoryEnabled ?? this.longTermMemoryEnabled,
      knowledgeIndexId: identical(knowledgeIndexId, _notProvided)
          ? this.knowledgeIndexId
          : knowledgeIndexId as String?,
      mcpToolIds: mcpToolIds ?? this.mcpToolIds,
      devicePluginIds: devicePluginIds ?? this.devicePluginIds,
      avatar: avatar ?? this.avatar,
      source: source,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AgentDraft &&
        other.name == name &&
        other.description == description &&
        other.prompt == prompt &&
        other.typeId == typeId &&
        other.revision == revision &&
        other.custom == custom &&
        other.voiceModel == voiceModel &&
        other.region == region &&
        other.randomWelcome == randomWelcome &&
        other.video == video &&
        other.welcomeText == welcomeText &&
        other.voiceId == voiceId &&
        other.rate == rate &&
        other.pitch == pitch &&
        other.model == model &&
        other.longTermMemoryEnabled == longTermMemoryEnabled &&
        other.knowledgeIndexId == knowledgeIndexId &&
        listEquals(other.mcpToolIds, mcpToolIds) &&
        listEquals(other.devicePluginIds, devicePluginIds) &&
        other.avatar == avatar;
  }

  @override
  int get hashCode => Object.hash(
    name,
    description,
    prompt,
    typeId,
    revision,
    custom,
    voiceModel,
    region,
    randomWelcome,
    video,
    welcomeText,
    voiceId,
    rate,
    pitch,
    model,
    longTermMemoryEnabled,
    knowledgeIndexId,
    Object.hashAll(mcpToolIds),
    Object.hashAll(devicePluginIds),
    avatar,
  );
}

class AgentEditorKey {
  const AgentEditorKey({required this.deviceId, this.roleId});

  final String deviceId;
  final String? roleId;

  @override
  bool operator ==(Object other) {
    return other is AgentEditorKey &&
        other.deviceId == deviceId &&
        other.roleId == roleId;
  }

  @override
  int get hashCode => Object.hash(deviceId, roleId);
}

class AgentEditorState {
  const AgentEditorState({
    required this.draft,
    this.role,
    this.voices,
    this.voiceLanguage,
    this.isLoadingVoices = false,
    this.voicesError,
    this.isLoading = false,
    this.isSaving = false,
    this.loadError,
    this.loadBusinessCode,
    this.actionError,
    this.actionBusinessCode,
    this.createQuotaReached = false,
    this.validationErrors = const <String, String>{},
    this.savedRoleId,
    this.previewVoiceId,
    this.isPreviewing = false,
    this.previewError,
    this.isDirty = false,
  });

  final AgentDraft draft;
  final AgentRole? role;
  final List<AgentVoice>? voices;
  final String? voiceLanguage;
  final bool isLoadingVoices;
  final String? voicesError;
  final bool isLoading;
  final bool isSaving;
  final String? loadError;
  final int? loadBusinessCode;
  final String? actionError;
  final int? actionBusinessCode;
  final bool createQuotaReached;
  final Map<String, String> validationErrors;
  final String? savedRoleId;
  final String? previewVoiceId;
  final bool isPreviewing;
  final String? previewError;
  final bool isDirty;

  AgentEditorState copyWith({
    AgentDraft? draft,
    Object? role = _notProvided,
    Object? voices = _notProvided,
    Object? voiceLanguage = _notProvided,
    bool? isLoadingVoices,
    Object? voicesError = _notProvided,
    bool? isLoading,
    bool? isSaving,
    Object? loadError = _notProvided,
    Object? loadBusinessCode = _notProvided,
    Object? actionError = _notProvided,
    Object? actionBusinessCode = _notProvided,
    bool? createQuotaReached,
    Map<String, String>? validationErrors,
    Object? savedRoleId = _notProvided,
    Object? previewVoiceId = _notProvided,
    bool? isPreviewing,
    Object? previewError = _notProvided,
    bool? isDirty,
  }) {
    return AgentEditorState(
      draft: draft ?? this.draft,
      role: identical(role, _notProvided) ? this.role : role as AgentRole?,
      voices: identical(voices, _notProvided)
          ? this.voices
          : voices as List<AgentVoice>?,
      voiceLanguage: identical(voiceLanguage, _notProvided)
          ? this.voiceLanguage
          : voiceLanguage as String?,
      isLoadingVoices: isLoadingVoices ?? this.isLoadingVoices,
      voicesError: identical(voicesError, _notProvided)
          ? this.voicesError
          : voicesError as String?,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      loadError: identical(loadError, _notProvided)
          ? this.loadError
          : loadError as String?,
      loadBusinessCode: identical(loadBusinessCode, _notProvided)
          ? this.loadBusinessCode
          : loadBusinessCode as int?,
      actionError: identical(actionError, _notProvided)
          ? this.actionError
          : actionError as String?,
      actionBusinessCode: identical(actionBusinessCode, _notProvided)
          ? this.actionBusinessCode
          : actionBusinessCode as int?,
      createQuotaReached: createQuotaReached ?? this.createQuotaReached,
      validationErrors: validationErrors ?? this.validationErrors,
      savedRoleId: identical(savedRoleId, _notProvided)
          ? this.savedRoleId
          : savedRoleId as String?,
      previewVoiceId: identical(previewVoiceId, _notProvided)
          ? this.previewVoiceId
          : previewVoiceId as String?,
      isPreviewing: isPreviewing ?? this.isPreviewing,
      previewError: identical(previewError, _notProvided)
          ? this.previewError
          : previewError as String?,
      isDirty: isDirty ?? this.isDirty,
    );
  }
}

class AgentEditorController extends StateNotifier<AgentEditorState> {
  AgentEditorController({
    required this.key,
    required AgentRepository repository,
    required VoicePreviewPlayer previewPlayer,
    required Future<void> Function() onSaved,
  }) : _repository = repository,
       _previewPlayer = previewPlayer,
       _onSaved = onSaved,
       _baseline = AgentDraft.newRole(),
       super(
         AgentEditorState(
           draft: AgentDraft.newRole(),
           isLoading: key.roleId != null,
         ),
       ) {
    if (key.roleId != null) {
      unawaited(load());
    }
    unawaited(loadVoices());
  }

  final AgentEditorKey key;
  final AgentRepository _repository;
  final VoicePreviewPlayer _previewPlayer;
  final Future<void> Function() _onSaved;
  AgentDraft _baseline;
  var _generation = 0;
  var _voicesGeneration = 0;
  var _previewGeneration = 0;

  bool get isDirty => state.isDirty;
  AgentDraft get currentDraft => state.draft;

  Future<bool> load() async {
    final roleId = key.roleId;
    if (roleId == null) {
      return true;
    }
    final generation = ++_generation;
    state = state.copyWith(
      isLoading: true,
      loadError: null,
      loadBusinessCode: null,
    );
    try {
      final role = await _repository.getRole(roleId);
      if (!mounted || generation != _generation) {
        return false;
      }
      final draft = AgentDraft.fromRole(role);
      _baseline = draft;
      state = state.copyWith(
        role: role,
        draft: draft,
        savedRoleId: role.id,
        isLoading: false,
        validationErrors: const <String, String>{},
        isDirty: false,
      );
      return true;
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        state = state.copyWith(
          isLoading: false,
          loadError: AgentErrorMessages.from(error),
          loadBusinessCode: AgentErrorMessages.businessCode(error),
        );
      }
      return false;
    }
  }

  void updateDraft(AgentDraft draft) {
    if (state.isSaving) {
      return;
    }
    state = state.copyWith(
      draft: draft,
      validationErrors: const <String, String>{},
      actionError: null,
      actionBusinessCode: null,
      isDirty: draft != _baseline,
    );
  }

  Future<bool> loadVoices({String? language}) async {
    final normalizedLanguage = language?.trim();
    final requestedLanguage =
        normalizedLanguage == null || normalizedLanguage.isEmpty
        ? null
        : normalizedLanguage;
    final generation = ++_voicesGeneration;
    state = state.copyWith(
      voiceLanguage: requestedLanguage,
      isLoadingVoices: true,
      voicesError: null,
    );
    try {
      final voices = await _repository.listVoices(language: requestedLanguage);
      if (!mounted || generation != _voicesGeneration) {
        return false;
      }
      state = state.copyWith(
        voices: List<AgentVoice>.unmodifiable(voices),
        isLoadingVoices: false,
      );
      return true;
    } on Object catch (error) {
      if (mounted && generation == _voicesGeneration) {
        state = state.copyWith(
          isLoadingVoices: false,
          voicesError: AgentErrorMessages.from(error),
        );
      }
      return false;
    }
  }

  Future<AgentRole?> save() async {
    if (state.isSaving || (key.roleId == null && state.createQuotaReached)) {
      return null;
    }
    final validationErrors = state.draft.validate();
    if (validationErrors.isNotEmpty) {
      state = state.copyWith(validationErrors: validationErrors);
      return null;
    }
    state = state.copyWith(
      isSaving: true,
      actionError: null,
      actionBusinessCode: null,
      validationErrors: const <String, String>{},
    );
    try {
      final input = state.draft.toRoleInput();
      final roleId = state.savedRoleId ?? key.roleId;
      final saved = roleId == null
          ? await _repository.createRole(input)
          : await _repository.updateRole(roleId, input);
      if (!mounted) {
        return null;
      }
      final draft = AgentDraft.fromRole(saved);
      _baseline = draft;
      state = state.copyWith(
        role: saved,
        draft: draft,
        savedRoleId: saved.id,
        isDirty: false,
      );
      await _onSaved();
      if (mounted) {
        state = state.copyWith(isSaving: false);
      }
      return saved;
    } on Object catch (error) {
      if (mounted) {
        state = state.copyWith(
          isSaving: false,
          actionError: AgentErrorMessages.from(error),
          actionBusinessCode: AgentErrorMessages.businessCode(error),
          createQuotaReached:
              key.roleId == null &&
              AgentErrorMessages.businessCode(error) == 42900,
        );
      }
      return null;
    }
  }

  Future<bool> previewVoice(AgentVoice voice) async {
    if (!voice.hasHttpsSample) {
      state = state.copyWith(previewError: '该音色没有可用的 HTTPS 试听地址');
      return false;
    }
    if (state.isPreviewing && state.previewVoiceId == voice.id) {
      await stopVoicePreview();
      return true;
    }
    final generation = ++_previewGeneration;
    await _previewPlayer.stop();
    if (!mounted || generation != _previewGeneration) {
      return false;
    }
    state = state.copyWith(
      previewVoiceId: voice.id,
      isPreviewing: true,
      previewError: null,
    );
    try {
      await _previewPlayer.play(Uri.parse(voice.sampleUrl!));
      if (mounted && generation == _previewGeneration) {
        state = state.copyWith(isPreviewing: false, previewVoiceId: null);
      }
      return true;
    } on Object {
      if (mounted && generation == _previewGeneration) {
        state = state.copyWith(
          isPreviewing: false,
          previewVoiceId: null,
          previewError: '音色试听失败，请稍后重试',
        );
      }
      return false;
    }
  }

  Future<void> stopVoicePreview() async {
    final generation = ++_previewGeneration;
    await _previewPlayer.stop();
    if (mounted && generation == _previewGeneration) {
      state = state.copyWith(isPreviewing: false, previewVoiceId: null);
    }
  }

  @override
  void dispose() {
    ++_generation;
    ++_voicesGeneration;
    ++_previewGeneration;
    unawaited(_previewPlayer.dispose());
    super.dispose();
  }
}

final agentEditorControllerProvider = StateNotifierProvider.autoDispose
    .family<AgentEditorController, AgentEditorState, AgentEditorKey>((
      ref,
      key,
    ) {
      final controller = AgentEditorController(
        key: key,
        repository: ref.watch(agentRepositoryProvider),
        previewPlayer: ref.watch(voicePreviewPlayerFactoryProvider)(),
        onSaved: () async {
          await ref
              .read(agentWorkspaceControllerProvider(key.deviceId).notifier)
              .refresh();
        },
      );
      return controller;
    });

abstract final class AgentErrorMessages {
  static int? businessCode(Object error) =>
      error is AppFailure ? error.businessCode : null;

  static String from(Object error) {
    if (error is _AgentFactMismatch) {
      return error.message;
    }
    if (error is! AppFailure) {
      return '操作失败，请稍后重试';
    }
    return switch (error.businessCode) {
      40000 => '输入内容有误，请检查后重试',
      40300 => '没有权限访问该资源，请返回列表刷新',
      40400 => '资源已不存在，请返回列表刷新',
      42900 => '资源额度已用尽，暂时无法继续创建',
      50200 => 'AI 服务暂时不可用，请稍后重试',
      50000 => '服务暂时不可用，请稍后重试',
      // Unknown backend messages are not rendered verbatim because they can
      // echo user input or credentials. Known business codes above remain
      // actionable without retaining response text in presentation state.
      _ => '操作失败，请稍后重试',
    };
  }
}

class _AgentFactMismatch implements Exception {
  const _AgentFactMismatch(this.message);

  final String message;
}

Map<String, Object?> _mapAt(Map<String, Object?> map, String key) {
  final value = map[key];
  return value is Map ? Map<String, Object?>.from(value) : <String, Object?>{};
}

Map<String, Object?> _mutableMap(Object? value) {
  if (value is! Map) {
    return <String, Object?>{};
  }
  return Map<String, Object?>.from(
    value,
  ).map((key, item) => MapEntry(key, _mutableValue(item)));
}

Object? _mutableValue(Object? value) {
  if (value is Map) {
    return _mutableMap(value);
  }
  if (value is List) {
    return value.map(_mutableValue).toList();
  }
  return value;
}

List<String> _stringList(Object? value) {
  return value is List
      ? value.map((item) => item.toString()).toList(growable: false)
      : const <String>[];
}

String? _nullableString(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

double? _doubleValue(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value?.toString() ?? '');
}

bool _validSpeechValue(double value) {
  if (!value.isFinite || value < 0.5 || value > 2) {
    return false;
  }
  return ((value * 10).roundToDouble() - value * 10).abs() < 0.000001;
}
