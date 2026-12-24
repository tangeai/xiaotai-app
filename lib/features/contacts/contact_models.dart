enum ContactType { device, voip, unknown }

enum ContactSource { manual, auto, voip, unknown }

enum ContactRequestStatus { accepted, pending, unknown }

enum ContactResponseAction {
  accept('accept'),
  reject('reject');

  const ContactResponseAction(this.wireValue);

  final String wireValue;
}

class Contact {
  const Contact({
    required this.id,
    required this.deviceId,
    required this.type,
    required this.remark,
    required this.source,
    required this.online,
    required this.wxOpenId,
    required this.wxAppId,
    required this.wxModelId,
  });

  factory Contact.fromJson(Object? json) {
    final map = _asMap(json, 'Contact');
    final deviceId = _asString(map['device_id']);
    if (deviceId.isEmpty) {
      throw const FormatException('Contact.device_id is required');
    }
    final type = _contactType(map['type']);
    final source = _contactSource(map['source'], type: type);
    return Contact(
      id: _asInt(map['id']),
      deviceId: deviceId,
      type: type,
      remark: _asString(map['remark']),
      source: source,
      online: _asNullableBool(map['online']),
      wxOpenId: _asNullableString(map['wx_open_id']),
      wxAppId: _asNullableString(map['wx_app_id']),
      wxModelId: _asNullableString(map['wx_model_id']),
    );
  }

  final int id;
  final String deviceId;
  final ContactType type;
  final String remark;
  final ContactSource source;
  final bool? online;
  final String? wxOpenId;
  final String? wxAppId;
  final String? wxModelId;

  bool get isDevice => type == ContactType.device;
  bool get isVoip => type == ContactType.voip;
  bool get isAuto => isDevice && source == ContactSource.auto;
  bool get isManual => isDevice && source == ContactSource.manual;
  bool get canEditRemark => deviceId.isNotEmpty;
  bool get canDelete => isManual && id > 0;

  Contact copyWith({String? remark}) {
    return Contact(
      id: id,
      deviceId: deviceId,
      type: type,
      remark: remark ?? this.remark,
      source: source,
      online: online,
      wxOpenId: wxOpenId,
      wxAppId: wxAppId,
      wxModelId: wxModelId,
    );
  }
}

class PendingContact {
  const PendingContact({
    required this.id,
    required this.type,
    required this.initiatorDevice,
    required this.targetDevice,
    required this.createdAt,
  });

  factory PendingContact.fromJson(Object? json) {
    final map = _asMap(json, 'PendingContact');
    final id = _asInt(map['id']);
    final initiatorDevice = _asString(map['initiator_device']);
    final targetDevice = _asString(map['target_device']);
    if (id <= 0 || initiatorDevice.isEmpty || targetDevice.isEmpty) {
      throw const FormatException('PendingContact fields are incomplete');
    }
    return PendingContact(
      id: id,
      type: _contactType(map['type']),
      initiatorDevice: initiatorDevice,
      targetDevice: targetDevice,
      createdAt: _asDateTime(map['created_at']),
    );
  }

  final int id;
  final ContactType type;
  final String initiatorDevice;
  final String targetDevice;
  final DateTime? createdAt;
}

class ContactRequestResult {
  const ContactRequestResult({required this.status, required this.source});

  factory ContactRequestResult.fromJson(Object? json) {
    final map = _asMap(json, 'ContactRequestResult');
    return ContactRequestResult(
      status: switch (_asString(map['status'])) {
        'accepted' => ContactRequestStatus.accepted,
        'pending' => ContactRequestStatus.pending,
        _ => ContactRequestStatus.unknown,
      },
      source: _contactSource(map['source']),
    );
  }

  final ContactRequestStatus status;
  final ContactSource source;
}

class ContactResponseResult {
  const ContactResponseResult({required this.status});

  factory ContactResponseResult.fromJson(Object? json) {
    final map = _asMap(json, 'ContactResponseResult');
    return ContactResponseResult(status: _asString(map['status']));
  }

  final String status;
}

ContactType _contactType(Object? value) {
  return switch (_asString(value)) {
    'device' => ContactType.device,
    'voip' => ContactType.voip,
    _ => ContactType.unknown,
  };
}

ContactSource _contactSource(Object? value, {ContactType? type}) {
  final source = switch (_asString(value)) {
    'manual' => ContactSource.manual,
    'auto' => ContactSource.auto,
    'voip' => ContactSource.voip,
    _ => ContactSource.unknown,
  };
  if (source == ContactSource.unknown && type == ContactType.voip) {
    return ContactSource.voip;
  }
  return source;
}

Map<String, Object?> _asMap(Object? value, String modelName) {
  if (value is! Map) {
    throw FormatException('$modelName must be an object');
  }
  return Map<String, Object?>.from(value);
}

String _asString(Object? value) => value?.toString() ?? '';

String? _asNullableString(Object? value) {
  final result = _asString(value);
  return result.isEmpty ? null : result;
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool? _asNullableBool(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  return switch (value?.toString().toLowerCase()) {
    'true' || '1' => true,
    'false' || '0' => false,
    _ => null,
  };
}

DateTime? _asDateTime(Object? value) {
  final raw = _asString(value);
  return raw.isEmpty ? null : DateTime.tryParse(raw);
}
