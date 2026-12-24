import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_controller.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

import '../../helpers/device_fixtures.dart';
import '../../helpers/mocks.dart';

void main() {
  late MockDeviceRepository deviceRepository;
  late MockGroupTalkRepository groupTalkRepository;

  setUpAll(() {
    registerFallbackValue(
      const GroupTalkAssignment(roomId: 'fallback', assignmentVersion: 0),
    );
  });

  setUp(() {
    deviceRepository = MockDeviceRepository();
    groupTalkRepository = MockGroupTalkRepository();
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(
      () => groupTalkRepository.getSnapshot(any()),
    ).thenAnswer((_) async => snapshot());
  });

  GroupTalkController createController() {
    return GroupTalkController(
      deviceId: 'TIRZ00000001',
      groupTalkRepository: groupTalkRepository,
      deviceRepository: deviceRepository,
    );
  }

  test('confirms device ownership before loading the room snapshot', () async {
    final controller = createController();
    await pumpEventQueue();

    expect(controller.state.device?.deviceId, 'TIRZ00000001');
    expect(controller.state.snapshot?.state, GroupTalkRoomState.left);
    verifyInOrder(<dynamic Function()>[
      () => deviceRepository.getDevices(),
      () => groupTalkRepository.getSnapshot('TIRZ00000001'),
    ]);
    controller.dispose();
  });

  test('rejects invalid input without calling a write endpoint', () async {
    final controller = createController();
    await pumpEventQueue();

    expect(
      await controller.createRoom(usePassword: true, password: '１２３４'),
      isFalse,
    );
    expect(controller.state.actionErrorMessage, '请输入 4 位数字密码');
    expect(
      await controller.joinRoom(roomCode: '123456 ', password: ''),
      isFalse,
    );
    expect(controller.state.actionErrorMessage, '请输入 6 位数字房间号');
    verifyNever(
      () => groupTalkRepository.createRoom(
        deviceId: any(named: 'deviceId'),
        password: any(named: 'password'),
      ),
    );
    verifyNever(
      () => groupTalkRepository.joinRoom(
        deviceId: any(named: 'deviceId'),
        roomCode: any(named: 'roomCode'),
        password: any(named: 'password'),
      ),
    );
    controller.dispose();
  });

  test('accepts one write and performs exactly one verification GET', () async {
    final command = Completer<GroupTalkSnapshot>();
    when(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).thenAnswer((_) => command.future);
    final controller = createController();
    await pumpEventQueue();
    clearInteractions(groupTalkRepository);

    final first = controller.createRoom(usePassword: false, password: '9999');
    final duplicate = controller.createRoom(
      usePassword: false,
      password: '9999',
    );
    expect(await duplicate, isFalse);
    command.complete(
      snapshot(
        desiredState: 'joined',
        state: 'assigned',
        roomId: 'room-1',
        roomCode: '123456',
        assignmentVersion: 1,
      ),
    );
    expect(await first, isTrue);

    verify(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).called(1);
    verify(() => groupTalkRepository.getSnapshot('TIRZ00000001')).called(1);
    expect(controller.state.isSubmitting, isFalse);
    controller.dispose();
  });

  test('keeps the accepted command snapshot when verification fails', () async {
    var getCount = 0;
    when(() => groupTalkRepository.getSnapshot(any())).thenAnswer((_) async {
      getCount++;
      if (getCount == 1) {
        return snapshot();
      }
      throw const AppFailure(
        kind: FailureKind.timeout,
        message: 'timeout',
        serviceKind: ServiceKind.call,
      );
    });
    when(
      () => groupTalkRepository.joinRoom(
        deviceId: 'TIRZ00000001',
        roomCode: '123456',
        password: '0123',
      ),
    ).thenAnswer(
      (_) async => snapshot(
        desiredState: 'joined',
        state: 'assigned',
        roomId: 'room-2',
        roomCode: '123456',
        assignmentVersion: 2,
      ),
    );
    final controller = createController();
    await pumpEventQueue();

    expect(
      await controller.joinRoom(roomCode: '123456', password: '0123'),
      isTrue,
    );
    expect(controller.state.snapshot?.roomId, 'room-2');
    expect(controller.state.isSnapshotVerified, isFalse);
    expect(controller.state.syncWarningMessage, '操作已成功，状态更新失败；请返回设备列表刷新后重试。');
    controller.dispose();
  });

  test('refuses a frozen leave target after the assignment changes', () async {
    var getCount = 0;
    when(() => groupTalkRepository.getSnapshot(any())).thenAnswer((_) async {
      getCount++;
      return snapshot(
        desiredState: 'joined',
        state: 'joined',
        roomId: getCount == 1 ? 'room-old' : 'room-new',
        roomCode: getCount == 1 ? '111111' : '222222',
        assignmentVersion: getCount,
      );
    });
    final controller = createController();
    await pumpEventQueue();
    final frozen = controller.captureLeaveTarget()!;

    expect(await controller.refreshSnapshot(), isTrue);
    expect(await controller.leaveRoom(frozen), isFalse);
    expect(controller.state.actionErrorMessage, '房间状态已变化，请刷新后重新确认');
    verifyNever(
      () => groupTalkRepository.leaveRoom(
        deviceId: any(named: 'deviceId'),
        assignment: any(named: 'assignment'),
      ),
    );
    controller.dispose();
  });

  test('does not poll after initial load', () async {
    final controller = createController();
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    verify(() => groupTalkRepository.getSnapshot('TIRZ00000001')).called(1);
    controller.dispose();
  });
}

GroupTalkSnapshot snapshot({
  bool online = true,
  String desiredState = 'left',
  String state = 'left',
  Object? roomId,
  String? roomCode,
  int? onlineCount,
  bool? passwordSet,
  Object? assignmentVersion,
}) {
  return GroupTalkSnapshot.fromJson(<String, Object?>{
    'online': online,
    'desired_state': desiredState,
    'state': state,
    'room_id': roomId,
    'room_code': roomCode,
    'online_count': onlineCount,
    'password_set': passwordSet,
    'assignment_version': assignmentVersion,
  });
}
