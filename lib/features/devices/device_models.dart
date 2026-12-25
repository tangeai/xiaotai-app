class DeviceQuota {
  const DeviceQuota({required this.quota});

  factory DeviceQuota.fromJson(Object? json) {
    final map = _asMap(json, 'DeviceQuota');
    return DeviceQuota(quota: _asInt(map['quota']));
  }

  final int quota;

  bool get hasCapacity => quota > 0;
}

class DeviceSummary {
  static List<DeviceSummary> decodeList(
    Object? data, {
    required bool received,
    void Function()? onInvalid,
  }) {
    if (data is! List) throw const FormatException('Expected device list');
    final devices = <DeviceSummary>[];
    var invalid = false;
    for (final row in data) {
      if (row is! Map ||
          row['device_id'] is! String ||
          (row['device_id'] as String).trim().isEmpty ||
          (row['profiles'] != null && row['profiles'] is! Map) ||
          (row['hardware'] != null && row['hardware'] is! Map) ||
          (received &&
              (row['share_id'] is! String ||
                  (row['share_id'] as String).trim().isEmpty)) ||
          (!received && row['share_id'] != null)) {
        invalid = true;
        continue;
      }
      final device = DeviceSummary.fromJson(row);
      if (device.status == 1 || (received && !row.containsKey('status'))) {
        devices.add(device);
      }
    }
    if (invalid) {
      if (devices.isEmpty) throw const FormatException('Invalid device list');
      onInvalid?.call();
    }
    return devices;
  }

  const DeviceSummary({
    required this.deviceId,
    this.shareId,
    this.info = const {},
    required this.deviceName,
    required this.status,
    required this.mac,
    required this.bindTime,
    required this.online,
    required this.upVideoMediaType,
    required this.downVideoMediaType,
    required this.downAudioMediaType,
    required this.audioRate,
    required this.cameraRotation,
    required this.aspectRatio,
    required this.horizontalMirror,
    required this.verticalMirror,
    required this.objectFit,
    required this.hasCamera,
    required this.hasScreen,
    required this.voipRoomType,
  });

  factory DeviceSummary.fromJson(Object? json) {
    final map = _asMap(json, 'DeviceSummary');
    final deviceId = _asString(map['device_id']);
    if (deviceId.isEmpty) {
      throw const FormatException('DeviceSummary.device_id is required');
    }
    return DeviceSummary(
      deviceId: deviceId,
      shareId: _asNullableString(map['share_id']),
      info: {
        for (final key in [
          'hardware',
          'profiles',
          'firmware_family',
          'firmware_version',
          'build_number',
          'watch_lease_v1',
        ])
          if (map.containsKey(key)) key: map[key],
      },
      deviceName: _asString(map['device_name']),
      status: _asInt(map['status']),
      mac: _asString(map['mac']),
      bindTime: _asDateTime(map['bind_time']),
      online: _asBool(map['online']),
      upVideoMediaType: _asString(map['up_video_mt']),
      downVideoMediaType: _asString(map['down_video_mt']),
      downAudioMediaType: _asString(map['down_audio_mt']),
      audioRate: _asInt(map['audio_rate']),
      cameraRotation: _asNullableInt(map['camera_rotation']),
      aspectRatio: _asNullableDouble(map['aspect_ratio']),
      horizontalMirror: _asNullableBool(map['hor_mirror']),
      verticalMirror: _asNullableBool(map['vert_mirror']),
      objectFit: _asNullableString(map['object_fit']),
      hasCamera: _asBool(map['has_camera']),
      hasScreen: _asBool(map['has_screen']),
      voipRoomType: _asString(map['voip_room_type']),
    );
  }

  final String deviceId;
  final String? shareId;
  final Map<String, Object?> info;
  bool get shared => shareId != null;
  final String deviceName;
  final int status;
  final String mac;
  final DateTime? bindTime;
  final bool online;
  final String upVideoMediaType;
  final String downVideoMediaType;
  final String downAudioMediaType;
  final int audioRate;
  final int? cameraRotation;
  final double? aspectRatio;
  final bool? horizontalMirror;
  final bool? verticalMirror;
  final String? objectFit;
  final bool hasCamera;
  final bool hasScreen;
  final String voipRoomType;

  String get displayName => deviceName.isEmpty ? '未命名设备' : deviceName;

  DeviceSummary copyWith({String? deviceName}) {
    return DeviceSummary(
      deviceId: deviceId,
      shareId: shareId,
      info: info,
      deviceName: deviceName ?? this.deviceName,
      status: status,
      mac: mac,
      bindTime: bindTime,
      online: online,
      upVideoMediaType: upVideoMediaType,
      downVideoMediaType: downVideoMediaType,
      downAudioMediaType: downAudioMediaType,
      audioRate: audioRate,
      cameraRotation: cameraRotation,
      aspectRatio: aspectRatio,
      horizontalMirror: horizontalMirror,
      verticalMirror: verticalMirror,
      objectFit: objectFit,
      hasCamera: hasCamera,
      hasScreen: hasScreen,
      voipRoomType: voipRoomType,
    );
  }
}

class DeviceBindingResult {
  const DeviceBindingResult({required this.deviceId, required this.message});

  factory DeviceBindingResult.fromJson(Object? json) {
    final map = _asMap(json, 'DeviceBindingResult');
    final deviceId = _asString(map['device_id']);
    if (deviceId.isEmpty) {
      throw const FormatException('DeviceBindingResult.device_id is required');
    }
    return DeviceBindingResult(
      deviceId: deviceId,
      message: _asString(map['msg']),
    );
  }

  final String deviceId;
  final String message;
}

class RtcToken {
  const RtcToken({
    required this.token,
    required this.appId,
    required this.endpoint,
    required this.inCall,
    this.watchGrant,
    this.controls,
    this.controlView,
    this.streamProfile,
  });

  factory RtcToken.fromJson(Object? json) {
    final map = _asMap(json, 'RtcToken');
    final token = _asString(map['token']);
    final appId = _asString(map['app_id']);
    if (token.isEmpty || appId.isEmpty) {
      throw const FormatException('RtcToken credentials are incomplete');
    }
    final profiles = map['profiles'];
    final profileMap = profiles is Map
        ? Map<String, Object?>.from(profiles)
        : null;
    final stream = profileMap?['stream'];
    if (stream is Map &&
        stream['watch_lease_v1'] == true &&
        _asString(map['watch_grant']).trim().isEmpty) {
      throw const FormatException('Missing admission grant');
    }
    return RtcToken(
      watchGrant: _asNullableString(map['watch_grant']),
      controlView: map['player_controls'] is Map
          ? Map<String, Object?>.from(map['player_controls'] as Map)
          : null,
      controls: map['player_controls'] is Map
          ? (map['player_controls'] as Map)['effective'] as Map?
          : null,
      token: token,
      appId: appId,
      endpoint: _asNullableString(map['endpoint']),
      inCall: _asBool(map['in_call']),
      streamProfile: stream is Map
          ? StreamProfile.fromJson(Map<String, Object?>.from(stream))
          : null,
    );
  }

  final String? watchGrant;
  final Map? controls;
  final Map<String, Object?>? controlView;
  final String token;
  final String appId;
  final String? endpoint;
  final bool inCall;
  final StreamProfile? streamProfile;
}

class StreamProfile {
  const StreamProfile({
    required this.cameraRotation,
    required this.aspectRatio,
    required this.horizontalMirror,
    required this.verticalMirror,
    required this.objectFit,
  });

  factory StreamProfile.fromJson(Object? json) {
    final map = _asMap(json, 'StreamProfile');
    return StreamProfile(
      cameraRotation: _asNullableInt(map['camera_rotation']),
      aspectRatio: _asAspectRatio(map['aspect_ratio']),
      horizontalMirror: _asBool(map['hor_mirror']),
      verticalMirror: _asBool(map['vert_mirror']),
      objectFit: _asNullableString(map['object_fit']),
    );
  }

  final int? cameraRotation;
  final double? aspectRatio;
  final bool horizontalMirror;
  final bool verticalMirror;
  final String? objectFit;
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

int _asInt(Object? value) => _asNullableInt(value) ?? 0;

int? _asNullableInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '');
}

double? _asNullableDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value?.toString() ?? '');
}

double? _asAspectRatio(Object? value) {
  final numeric = _asNullableDouble(value);
  if (numeric != null && numeric.isFinite && numeric > 0) {
    return numeric;
  }
  final match = RegExp(r'^(\d+):(\d+)$').firstMatch(_asString(value).trim());
  if (match == null) {
    return null;
  }
  final width = int.parse(match.group(1)!);
  final height = int.parse(match.group(2)!);
  if (width < 1 || width > 9999 || height < 1 || height > 9999) {
    return null;
  }
  return width / height;
}

bool _asBool(Object? value) => _asNullableBool(value) ?? false;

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
