enum GroupTalkRoomState {
  assigned,
  waitingDevice,
  suspended,
  connecting,
  joined,
  connectFailed,
  left,
  roomClosed,
  unknown;

  factory GroupTalkRoomState.fromWire(String value) {
    return switch (value) {
      'assigned' => GroupTalkRoomState.assigned,
      'waiting_device' => GroupTalkRoomState.waitingDevice,
      'suspended' => GroupTalkRoomState.suspended,
      'connecting' => GroupTalkRoomState.connecting,
      'joined' => GroupTalkRoomState.joined,
      'connect_failed' => GroupTalkRoomState.connectFailed,
      'left' => GroupTalkRoomState.left,
      'room_closed' => GroupTalkRoomState.roomClosed,
      _ => GroupTalkRoomState.unknown,
    };
  }

  String get label => switch (this) {
    GroupTalkRoomState.assigned => '已安排加入',
    GroupTalkRoomState.waitingDevice => '设备离线',
    GroupTalkRoomState.suspended => '设备忙，空闲后加入',
    GroupTalkRoomState.connecting => '正在加入',
    GroupTalkRoomState.joined => '已加入',
    GroupTalkRoomState.connectFailed => '加入失败，将重试',
    GroupTalkRoomState.left => '已退出',
    GroupTalkRoomState.roomClosed => '房间已解散',
    GroupTalkRoomState.unknown => '正在同步',
  };

  String get helpText => switch (this) {
    GroupTalkRoomState.assigned => '加入请求已保存，设备正在处理。',
    GroupTalkRoomState.waitingDevice => '请开机联网，联网后自动加入。',
    GroupTalkRoomState.suspended => '设备正在通话，结束后会自动回到房间。',
    GroupTalkRoomState.connecting => '设备正在连接房间，请稍候。',
    GroupTalkRoomState.joined => '设备已进入房间，可以收听并按住设备说话键发言。',
    GroupTalkRoomState.connectFailed => '设备暂未连接成功，正在自动重试，请检查设备网络。',
    GroupTalkRoomState.left => '设备当前未加入房间。',
    GroupTalkRoomState.roomClosed => '可重新创建或加入其他房间。',
    GroupTalkRoomState.unknown => '正在同步设备状态，请稍候。',
  };
}

class GroupTalkAssignment {
  const GroupTalkAssignment({
    required this.roomId,
    required this.assignmentVersion,
  });

  final Object roomId;
  final Object assignmentVersion;

  Map<String, Object> toJson() => <String, Object>{
    'room_id': roomId,
    'assignment_version': assignmentVersion,
  };

  bool matches(GroupTalkSnapshot snapshot) {
    final current = snapshot.assignment;
    return current != null &&
        current.roomId == roomId &&
        current.assignmentVersion == assignmentVersion;
  }
}

class GroupTalkSnapshot {
  const GroupTalkSnapshot({
    required this.online,
    required this.desiredState,
    required this.rawState,
    required this.roomId,
    required this.roomCode,
    required this.onlineCount,
    required this.passwordSet,
    required this.assignmentVersion,
  });

  factory GroupTalkSnapshot.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('GroupTalkSnapshot must be an object');
    }
    final map = Map<String, Object?>.from(json);
    final desiredState = _readString(map['desired_state']);
    final roomId = _readIdentity(map['room_id'], 'room_id');
    final assignmentVersion = _readIdentity(
      map['assignment_version'],
      'assignment_version',
    );
    if (desiredState == 'joined' &&
        (roomId == null || assignmentVersion == null)) {
      throw const FormatException(
        'Joined group talk snapshot requires leave identity',
      );
    }
    return GroupTalkSnapshot(
      online: _readBool(map['online']) ?? false,
      desiredState: desiredState,
      rawState: _readString(map['state']),
      roomId: roomId,
      roomCode: _readNullableString(map['room_code']),
      onlineCount: _readNullableInt(map['online_count']),
      passwordSet: _readBool(map['password_set']),
      assignmentVersion: assignmentVersion,
    );
  }

  final bool online;
  final String desiredState;
  final String rawState;
  final Object? roomId;
  final String? roomCode;
  final int? onlineCount;
  final bool? passwordSet;
  final Object? assignmentVersion;

  GroupTalkRoomState get state => GroupTalkRoomState.fromWire(rawState);
  bool get wantsToJoin => desiredState == 'joined';

  GroupTalkAssignment? get assignment {
    final currentRoomId = roomId;
    final currentVersion = assignmentVersion;
    if (currentRoomId == null || currentVersion == null) {
      return null;
    }
    return GroupTalkAssignment(
      roomId: currentRoomId,
      assignmentVersion: currentVersion,
    );
  }
}

enum GroupTalkSummaryStatus { loading, loaded, failed }

class GroupTalkCardSummary {
  const GroupTalkCardSummary._({required this.status, this.snapshot});

  const GroupTalkCardSummary.loading()
    : this._(status: GroupTalkSummaryStatus.loading);

  const GroupTalkCardSummary.loaded(GroupTalkSnapshot snapshot)
    : this._(status: GroupTalkSummaryStatus.loaded, snapshot: snapshot);

  const GroupTalkCardSummary.failed()
    : this._(status: GroupTalkSummaryStatus.failed);

  final GroupTalkSummaryStatus status;
  final GroupTalkSnapshot? snapshot;

  bool get showsRelationshipDot => snapshot?.wantsToJoin ?? false;

  String get label {
    if (status == GroupTalkSummaryStatus.loading) {
      return '正在加载多人对讲状态…';
    }
    if (status == GroupTalkSummaryStatus.failed) {
      return '状态获取失败，请刷新';
    }
    final value = snapshot!;
    if (!value.wantsToJoin) {
      return value.state == GroupTalkRoomState.roomClosed
          ? '房间已解散，可重新建房或加入'
          : '当前未加入房间';
    }
    final code = value.roomCode ?? '房间号待更新';
    if (value.state == GroupTalkRoomState.joined) {
      return '$code · ${value.onlineCount ?? 0} 人在线';
    }
    if (value.state == GroupTalkRoomState.waitingDevice) {
      return code;
    }
    return '$code · ${value.state.label}';
  }
}

Object? _readIdentity(Object? value, String field) {
  if (value == null) {
    return null;
  }
  if (value is String) {
    if (value.isEmpty) {
      return null;
    }
    return value;
  }
  if (value is num && value.isFinite) {
    return value;
  }
  throw FormatException('GroupTalkSnapshot.$field must be a scalar');
}

String _readString(Object? value) => value?.toString() ?? '';

String? _readNullableString(Object? value) {
  final result = _readString(value);
  return result.isEmpty ? null : result;
}

int? _readNullableInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num && value.isFinite) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '');
}

bool? _readBool(Object? value) {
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
