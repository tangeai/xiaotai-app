import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

void main() {
  test('parses all known states and keeps an unknown raw state', () {
    const states = <String, GroupTalkRoomState>{
      'assigned': GroupTalkRoomState.assigned,
      'waiting_device': GroupTalkRoomState.waitingDevice,
      'suspended': GroupTalkRoomState.suspended,
      'connecting': GroupTalkRoomState.connecting,
      'joined': GroupTalkRoomState.joined,
      'connect_failed': GroupTalkRoomState.connectFailed,
      'left': GroupTalkRoomState.left,
      'room_closed': GroupTalkRoomState.roomClosed,
      'future_state': GroupTalkRoomState.unknown,
    };

    for (final entry in states.entries) {
      final snapshot = GroupTalkSnapshot.fromJson(<String, Object?>{
        'online': true,
        'desired_state': entry.key == 'joined' ? 'joined' : 'left',
        'state': entry.key,
        if (entry.key == 'joined') 'room_id': 'room-1',
        if (entry.key == 'joined') 'assignment_version': 7,
        'future_field': 'ignored',
      });
      expect(snapshot.state, entry.value);
      expect(snapshot.rawState, entry.key);
    }
  });

  test('preserves leave identity without scalar conversion', () {
    final snapshot = GroupTalkSnapshot.fromJson(<String, Object?>{
      'online': false,
      'desired_state': 'joined',
      'state': 'waiting_device',
      'room_id': '00042',
      'room_code': '012345',
      'online_count': null,
      'password_set': true,
      'assignment_version': 9007199254740991,
    });

    expect(snapshot.assignment?.toJson(), <String, Object>{
      'room_id': '00042',
      'assignment_version': 9007199254740991,
    });
    expect(snapshot.roomCode, '012345');
    expect(snapshot.passwordSet, isTrue);
  });

  test(
    'rejects unsafe response shapes and joined snapshots without identity',
    () {
      expect(
        () => GroupTalkSnapshot.fromJson(<Object?>[]),
        throwsFormatException,
      );
      expect(
        () => GroupTalkSnapshot.fromJson(<String, Object?>{
          'desired_state': 'joined',
          'state': 'assigned',
          'room_id': 'room-1',
        }),
        throwsFormatException,
      );
      expect(
        () => GroupTalkSnapshot.fromJson(<String, Object?>{
          'desired_state': 'joined',
          'state': 'assigned',
          'room_id': <String, Object?>{'unsafe': true},
          'assignment_version': 1,
        }),
        throwsFormatException,
      );
    },
  );

  test('card summary follows desired state and verified compact labels', () {
    GroupTalkSnapshot snapshot({
      String desiredState = 'left',
      String state = 'left',
      String? roomCode,
      int? onlineCount,
    }) {
      return GroupTalkSnapshot.fromJson(<String, Object?>{
        'desired_state': desiredState,
        'state': state,
        'room_code': roomCode,
        'online_count': onlineCount,
        if (desiredState == 'joined') 'room_id': 'room-1',
        if (desiredState == 'joined') 'assignment_version': 1,
      });
    }

    expect(GroupTalkCardSummary.loaded(snapshot()).label, '当前未加入房间');
    expect(
      GroupTalkCardSummary.loaded(snapshot(state: 'room_closed')).label,
      '房间已解散，可重新建房或加入',
    );
    expect(
      GroupTalkCardSummary.loaded(
        snapshot(desiredState: 'joined', state: 'joined', roomCode: '123456'),
      ).label,
      '123456 · 0 人在线',
    );
    expect(
      GroupTalkCardSummary.loaded(
        snapshot(
          desiredState: 'joined',
          state: 'waiting_device',
          roomCode: '123456',
        ),
      ).label,
      '123456',
    );
    expect(const GroupTalkCardSummary.failed().label, '状态获取失败，请刷新');
  });
}
