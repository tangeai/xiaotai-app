class AgentRole {
  AgentRole({
    required this.id,
    required this.name,
    required this.avatar,
    this.region = '',
    required Map<String, Object?> agentConfig,
    required Map<String, Object?> serviceConfig,
    required Map<String, Object?> userParams,
  }) : agentConfig = _immutableMap(agentConfig),
       serviceConfig = _immutableMap(serviceConfig),
       userParams = _immutableMap(userParams) {
    if (id.isEmpty) {
      throw const FormatException('AgentRole.id is required');
    }
    if (name.isEmpty) {
      throw const FormatException('AgentRole.name is required');
    }
    _validateSpeechRange(this.serviceConfig);
  }

  factory AgentRole.fromJson(Object? json) {
    final map = _requiredObject(json, 'AgentRole');
    return AgentRole(
      id: _requiredString(map['id'], 'AgentRole.id'),
      name: _requiredString(map['name'], 'AgentRole.name'),
      region: map['region']?.toString() ?? '',
      avatar: map['avatar']?.toString() ?? '',
      agentConfig: _optionalObject(map['agent_config'], 'agent_config'),
      serviceConfig: _optionalObject(map['service_config'], 'service_config'),
      userParams: _optionalObject(map['user_params'], 'user_params'),
    );
  }

  final String id;
  final String name;
  final String avatar;
  final String region;
  final Map<String, Object?> agentConfig;
  final Map<String, Object?> serviceConfig;
  final Map<String, Object?> userParams;

  RoleInput toInput() => RoleInput(
    name: name,
    avatar: avatar,
    region: region,
    agentConfig: agentConfig,
    serviceConfig: serviceConfig,
    userParams: userParams,
  );
}

class RoleInput {
  RoleInput({
    required this.name,
    this.avatar = '',
    this.region = '',
    required Map<String, Object?> agentConfig,
    required Map<String, Object?> serviceConfig,
    required Map<String, Object?> userParams,
  }) : agentConfig = _immutableMap(agentConfig),
       serviceConfig = _immutableMap(serviceConfig),
       userParams = _immutableMap(userParams) {
    if (name.trim().isEmpty) {
      throw const FormatException('RoleInput.name is required');
    }
    _validateSpeechRange(this.serviceConfig);
  }

  factory RoleInput.fromJson(Object? json) {
    final map = _requiredObject(json, 'RoleInput');
    return RoleInput(
      name: _requiredString(map['name'], 'RoleInput.name'),
      region: map['region']?.toString() ?? '',
      avatar: map['avatar']?.toString() ?? '',
      agentConfig: _optionalObject(map['agent_config'], 'agent_config'),
      serviceConfig: _optionalObject(map['service_config'], 'service_config'),
      userParams: _optionalObject(map['user_params'], 'user_params'),
    );
  }

  final String name;
  final String avatar;
  final String region;
  final Map<String, Object?> agentConfig;
  final Map<String, Object?> serviceConfig;
  final Map<String, Object?> userParams;

  RoleInput copyWith({
    String? name,
    String? avatar,
    Map<String, Object?>? agentConfig,
    Map<String, Object?>? serviceConfig,
    Map<String, Object?>? userParams,
  }) {
    return RoleInput(
      name: name ?? this.name,
      avatar: avatar ?? this.avatar,
      region: region,
      agentConfig: agentConfig ?? this.agentConfig,
      serviceConfig: serviceConfig ?? this.serviceConfig,
      userParams: userParams ?? this.userParams,
    );
  }

  /// Returns a new input while preserving every unrelated and unknown config
  /// field. A null [indexId] deliberately writes `ali_rag: null`; omission is
  /// not equivalent to clearing the server-side association.
  RoleInput withKnowledgeIndex(String? indexId) {
    final nextAgentConfig = _mutableMap(agentConfig);
    if (indexId == null) {
      nextAgentConfig['ali_rag'] = null;
    } else {
      final current = nextAgentConfig['ali_rag'];
      final rag = current is Map
          ? Map<String, Object?>.from(current)
          : <String, Object?>{};
      rag['index_id'] = indexId;
      nextAgentConfig['ali_rag'] = rag;
    }
    return copyWith(agentConfig: nextAgentConfig);
  }

  Map<String, Object?> toJson() {
    final serializedAgentConfig = _mutableMap(agentConfig);
    serializedAgentConfig.putIfAbsent('ali_rag', () => null);
    return <String, Object?>{
      'name': name,
      'avatar': avatar,
      if (region.isNotEmpty) 'region': region,
      'agent_config': serializedAgentConfig,
      'service_config': _mutableMap(serviceConfig),
      'user_params': _mutableMap(userParams),
    };
  }
}

class DeviceRoleBinding {
  const DeviceRoleBinding({this.defaultRoleId, this.roleId});

  factory DeviceRoleBinding.fromJson(Object? json) {
    final map = _requiredObject(json, 'DeviceRoleBinding');
    return DeviceRoleBinding(
      defaultRoleId: _nullableString(map['default_role_id']),
      roleId: _nullableString(map['role_id']),
    );
  }

  final String? defaultRoleId;
  final String? roleId;

  String? get effectiveRoleId => roleId ?? defaultRoleId;
}

enum AgentRoleSummaryStatus { loading, loaded, failed }

class AgentRoleCardSummary {
  const AgentRoleCardSummary._({
    required this.status,
    this.roleName,
    this.isDefault = false,
  });

  const AgentRoleCardSummary.loading()
    : this._(status: AgentRoleSummaryStatus.loading);

  const AgentRoleCardSummary.loaded({
    required String roleName,
    required bool isDefault,
  }) : this._(
         status: AgentRoleSummaryStatus.loaded,
         roleName: roleName,
         isDefault: isDefault,
       );

  const AgentRoleCardSummary.failed()
    : this._(status: AgentRoleSummaryStatus.failed);

  final AgentRoleSummaryStatus status;
  final String? roleName;
  final bool isDefault;

  String get label {
    return switch (status) {
      AgentRoleSummaryStatus.loading => '正在加载 AI 角色…',
      AgentRoleSummaryStatus.failed => '角色获取失败，请刷新',
      AgentRoleSummaryStatus.loaded =>
        isDefault ? '${roleName ?? '探鸽小钛'}（默认）' : '当前：$roleName',
    };
  }
}

class AgentVoice {
  AgentVoice({
    required this.id,
    required this.name,
    required List<String> languages,
    required this.sampleUrl,
    this.model = '',
  }) : languages = List<String>.unmodifiable(languages) {
    if (id.isEmpty) {
      throw const FormatException('AgentVoice.id is required');
    }
    if (name.isEmpty) {
      throw const FormatException('AgentVoice.name is required');
    }
  }

  factory AgentVoice.fromJson(Object? json) {
    final map = _requiredObject(json, 'AgentVoice');
    final rawLanguages = map['languages'];
    if (rawLanguages != null && rawLanguages is! List) {
      throw const FormatException('AgentVoice.languages must be an array');
    }
    return AgentVoice(
      id: _requiredString(map['id'], 'AgentVoice.id'),
      name: _requiredString(map['name'], 'AgentVoice.name'),
      languages: rawLanguages is List
          ? rawLanguages.map((value) => value.toString()).toList()
          : const <String>[],
      model: map['model']?.toString() ?? '',
      sampleUrl: _nullableString(map['sample_url']),
    );
  }

  final String id;
  final String name;
  final List<String> languages;
  final String? sampleUrl;
  final String model;

  bool get hasHttpsSample {
    final uri = Uri.tryParse(sampleUrl ?? '');
    return uri != null && uri.scheme == 'https' && uri.hasAuthority;
  }
}

Map<String, Object?> _requiredObject(Object? value, String name) {
  if (value is! Map) {
    throw FormatException('$name must be an object');
  }
  return Map<String, Object?>.from(value);
}

Map<String, Object?> _optionalObject(Object? value, String name) {
  if (value == null) {
    return <String, Object?>{};
  }
  return _requiredObject(value, name);
}

String _requiredString(Object? value, String name) {
  final result = value?.toString().trim() ?? '';
  if (result.isEmpty) {
    throw FormatException('$name is required');
  }
  return result;
}

String? _nullableString(Object? value) {
  final result = value?.toString().trim() ?? '';
  return result.isEmpty ? null : result;
}

Map<String, Object?> _immutableMap(Map<String, Object?> source) {
  return Map<String, Object?>.unmodifiable(
    source.map((key, value) => MapEntry(key, _immutableValue(value))),
  );
}

Object? _immutableValue(Object? value) {
  if (value is Map) {
    return _immutableMap(Map<String, Object?>.from(value));
  }
  if (value is List) {
    return List<Object?>.unmodifiable(value.map(_immutableValue));
  }
  return value;
}

Map<String, Object?> _mutableMap(Map<String, Object?> source) {
  return source.map((key, value) => MapEntry(key, _mutableValue(value)));
}

Object? _mutableValue(Object? value) {
  if (value is Map) {
    return _mutableMap(Map<String, Object?>.from(value));
  }
  if (value is List) {
    return value.map(_mutableValue).toList();
  }
  return value;
}

void _validateSpeechRange(Map<String, Object?> serviceConfig) {
  final config = serviceConfig['config'];
  if (config is! Map) {
    return;
  }
  final tts = config['tts'];
  if (tts is! Map) {
    return;
  }
  final providerParams = tts['provider_params'];
  if (providerParams is! Map) {
    return;
  }
  for (final field in const <String>['rate', 'pitch']) {
    final raw = providerParams[field];
    if (raw == null) {
      continue;
    }
    final value = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
    if (value == null || !value.isFinite || value < 0.5 || value > 2.0) {
      throw FormatException('RoleInput.$field must be between 0.5 and 2.0');
    }
  }
}
