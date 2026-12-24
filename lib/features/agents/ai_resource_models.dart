class KnowledgeIndex {
  KnowledgeIndex({
    required this.id,
    required this.name,
    required this.description,
    required List<String> documentIds,
    this.isDefault = false,
  }) : documentIds = List<String>.unmodifiable(documentIds) {
    if (id.isEmpty) {
      throw const FormatException('KnowledgeIndex.id is required');
    }
    if (name.isEmpty) {
      throw const FormatException('KnowledgeIndex.name is required');
    }
  }

  factory KnowledgeIndex.fromJson(Object? json) {
    final map = _requiredObject(json, 'KnowledgeIndex');
    return KnowledgeIndex(
      id: _requiredString(map['id'], 'KnowledgeIndex.id'),
      name: _requiredString(map['name'], 'KnowledgeIndex.name'),
      description: map['description']?.toString() ?? '',
      documentIds: _stringList(
        map['document_ids'],
        'KnowledgeIndex.document_ids',
      ),
      isDefault: map['is_default'] == true,
    );
  }

  final String id;
  final String name;
  final String description;
  final List<String> documentIds;
  final bool isDefault;
}

class KnowledgeDocument {
  const KnowledgeDocument({
    required this.documentId,
    required this.name,
    required this.size,
  });

  factory KnowledgeDocument.fromJson(Object? json) {
    final map = _requiredObject(json, 'KnowledgeDocument');
    final size = map['size'] == null
        ? 0
        : _requiredInt(map['size'], 'KnowledgeDocument.size');
    if (size < 0) {
      throw const FormatException('KnowledgeDocument.size cannot be negative');
    }
    return KnowledgeDocument(
      documentId: _requiredString(
        map['document_id'],
        'KnowledgeDocument.document_id',
      ),
      name: _requiredString(map['name'], 'KnowledgeDocument.name'),
      size: size,
    );
  }

  final String documentId;
  final String name;
  final int size;
}

class KnowledgeUploadResult {
  const KnowledgeUploadResult({required this.fileId});

  factory KnowledgeUploadResult.fromJson(Object? json) {
    final map = _requiredObject(json, 'KnowledgeUploadResult');
    return KnowledgeUploadResult(
      fileId: _requiredString(map['file_id'], 'KnowledgeUploadResult.file_id'),
    );
  }

  /// The current service contract defines file_id as the document_id used in
  /// a subsequent full `document_ids` index update.
  final String fileId;

  String get documentId => fileId;
}

enum McpToolSource { global, application }

class McpToolSummary {
  const McpToolSummary({
    required this.id,
    required this.name,
    required this.source,
  });

  factory McpToolSummary.fromJson(
    Object? json, {
    required McpToolSource source,
  }) {
    final map = _requiredObject(json, 'McpToolSummary');
    return McpToolSummary(
      id: _requiredString(map['id'], 'McpToolSummary.id'),
      name: _requiredString(map['name'], 'McpToolSummary.name'),
      source: source,
    );
  }

  final String id;
  final String name;
  final McpToolSource source;

  @override
  String toString() => 'McpToolSummary(id: $id, name: $name, source: $source)';
}

class McpToolDetail {
  McpToolDetail({
    required this.id,
    required this.source,
    required this.name,
    required this.description,
    required this.enabled,
    required Map<String, Object?>? config,
    this.appId,
  }) : config = config == null ? null : _immutableMap(config) {
    if (id.isEmpty) {
      throw const FormatException('McpToolDetail.id is required');
    }
    if (name.isEmpty) {
      throw const FormatException('McpToolDetail.name is required');
    }
  }

  factory McpToolDetail.fromJson(
    Object? json, {
    required String fallbackId,
    required McpToolSource source,
  }) {
    final map = _requiredObject(json, 'McpToolDetail');
    final config = map['config'];
    if (config != null && config is! Map) {
      throw const FormatException('McpToolDetail.config must be an object');
    }
    final configMap = config is Map ? Map<String, Object?>.from(config) : null;
    return McpToolDetail(
      id: _nullableString(map['id']) ?? fallbackId,
      source: source,
      name:
          _nullableString(configMap?['name']) ??
          _requiredString(map['name'], 'McpToolDetail.name'),
      description:
          configMap?['description']?.toString() ??
          map['description']?.toString() ??
          '',
      enabled: map['enabled'] is bool ? map['enabled']! as bool : true,
      config: configMap,
      appId: _nullableString(map['app_id']),
    );
  }

  final String id;
  final McpToolSource source;
  final String name;
  final String description;
  final bool enabled;
  final String? appId;

  /// The authenticated service currently identifies user-owned application
  /// tools with app_id. Application-list entries without a proven owner stay
  /// read-only because that endpoint can also contain global defaults.
  bool get isWritable => source == McpToolSource.application && appId != null;

  /// May contain a server-returned credential while the edit page is alive.
  /// It is intentionally excluded from [toString] and never used to construct
  /// an update implicitly.
  final Map<String, Object?>? config;

  @override
  String toString() {
    return 'McpToolDetail(id: $id, name: $name, source: $source, '
        'enabled: $enabled, writable: $isWritable, config: <redacted>)';
  }
}

enum McpTransportType {
  sse('sse'),
  streamableHttp('streamableHttp');

  const McpTransportType(this.wireValue);

  final String wireValue;
}

class McpToolInput {
  McpToolInput({
    required this.name,
    required this.url,
    required this.description,
    required this.transportType,
    required this.enabled,
    this.bearerToken,
  }) {
    if (name.trim().isEmpty) {
      throw const FormatException('McpToolInput.name is required');
    }
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const FormatException('McpToolInput.url must be an absolute URL');
    }
    if (bearerToken != null && bearerToken!.trim().isEmpty) {
      throw const FormatException('McpToolInput.bearerToken cannot be empty');
    }
  }

  final String name;
  final String url;
  final String description;
  final McpTransportType transportType;
  final bool enabled;

  /// A non-null value is always serialized. Callers editing a Bearer-auth tool
  /// must obtain a newly entered token rather than relying on omission to keep
  /// an old server-side secret.
  final String? bearerToken;

  Map<String, Object?> toJson() => <String, Object?>{
    'config': <String, Object?>{
      'name': name.trim(),
      'url': url.trim(),
      'description': description.trim(),
      'type': transportType.wireValue,
      'authentication': bearerToken == null
          ? null
          : <String, Object?>{
              'type': 'BearerToken',
              'bearer_token': bearerToken,
            },
    },
    'enabled': enabled,
  };

  @override
  String toString() {
    return 'McpToolInput(name: $name, url: $url, '
        'transportType: $transportType, enabled: $enabled, '
        'bearerToken: ${bearerToken == null ? 'none' : '<redacted>'})';
  }
}

class DevicePluginSummary {
  const DevicePluginSummary({required this.id, required this.name});

  factory DevicePluginSummary.fromJson(Object? json) {
    final map = _requiredObject(json, 'DevicePluginSummary');
    return DevicePluginSummary(
      id: _requiredString(map['id'], 'DevicePluginSummary.id'),
      name: _requiredString(map['name'], 'DevicePluginSummary.name'),
    );
  }

  final String id;
  final String name;
}

class DevicePluginParameter {
  DevicePluginParameter({
    required this.name,
    required this.type,
    required this.description,
    required this.required,
    required this.defaultValue,
    required List<String> enumValues,
    required Map<String, Object?> rawFields,
  }) : enumValues = List<String>.unmodifiable(enumValues),
       rawFields = _immutableMap(rawFields);

  factory DevicePluginParameter.fromJson(Object? json) {
    final map = _requiredObject(json, 'DevicePluginParameter');
    return DevicePluginParameter(
      name: map['name']?.toString() ?? '',
      type: map['type']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      required: map['required'] == true,
      defaultValue: map['default_value'],
      enumValues: _stringList(map['enum'], 'DevicePluginParameter.enum'),
      rawFields: map,
    );
  }

  final String name;

  /// Kept as a raw string because `number` versus `integer` is not a frozen
  /// write contract. Readers must tolerate new values.
  final String type;
  final String description;
  final bool required;
  final Object? defaultValue;
  final List<String> enumValues;
  final Map<String, Object?> rawFields;
}

class DevicePluginDetail {
  DevicePluginDetail({
    required this.id,
    required this.name,
    required this.description,
    required this.action,
    required List<DevicePluginParameter> inputParams,
    required List<DevicePluginParameter> returnParams,
    required Map<String, Object?> rawFields,
  }) : inputParams = List<DevicePluginParameter>.unmodifiable(inputParams),
       returnParams = List<DevicePluginParameter>.unmodifiable(returnParams),
       rawFields = _immutableMap(rawFields) {
    if (id.isEmpty) {
      throw const FormatException('DevicePluginDetail.id is required');
    }
  }

  factory DevicePluginDetail.fromJson(
    Object? json, {
    required String fallbackId,
  }) {
    final map = _requiredObject(json, 'DevicePluginDetail');
    return DevicePluginDetail(
      id: _nullableString(map['id']) ?? fallbackId,
      name: _requiredString(map['name'], 'DevicePluginDetail.name'),
      description: map['description']?.toString() ?? '',
      action: map['action']?.toString() ?? '',
      inputParams: _pluginParameters(map['input_params'], 'input_params'),
      returnParams: _pluginParameters(map['return_params'], 'return_params'),
      rawFields: map,
    );
  }

  final String id;
  final String name;
  final String description;
  final String action;
  final List<DevicePluginParameter> inputParams;
  final List<DevicePluginParameter> returnParams;
  final Map<String, Object?> rawFields;
}

Map<String, Object?> _requiredObject(Object? value, String name) {
  if (value is! Map) {
    throw FormatException('$name must be an object');
  }
  return Map<String, Object?>.from(value);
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

int _requiredInt(Object? value, String name) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  final result = int.tryParse(value?.toString() ?? '');
  if (result == null) {
    throw FormatException('$name must be an integer');
  }
  return result;
}

List<String> _stringList(Object? value, String name) {
  if (value == null) {
    return <String>[];
  }
  if (value is! List) {
    throw FormatException('$name must be an array');
  }
  return value.map((item) => item.toString()).toList(growable: false);
}

List<DevicePluginParameter> _pluginParameters(Object? value, String name) {
  if (value == null) {
    return <DevicePluginParameter>[];
  }
  if (value is! List) {
    throw FormatException('DevicePluginDetail.$name must be an array');
  }
  return value.map(DevicePluginParameter.fromJson).toList(growable: false);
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
