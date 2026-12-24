import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

import '../../helpers/device_fixtures.dart';
import '../../helpers/mocks.dart';

void main() {
  late MockDeviceRepository repository;

  setUp(() {
    repository = MockDeviceRepository();
  });

  test('loads devices and preserves old data during refresh', () async {
    final refreshed = Completer<List<DeviceSummary>>();
    var callCount = 0;
    when(() => repository.getDevices()).thenAnswer((_) {
      callCount++;
      if (callCount == 1) {
        return Future<List<DeviceSummary>>.value(<DeviceSummary>[
          deviceFixture(),
        ]);
      }
      return refreshed.future;
    });
    final controller = DeviceListController(repository);
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.devices, hasLength(1));

    final refresh = controller.load();
    expect(controller.state.isRefreshing, isTrue);
    expect(controller.state.devices?.single.deviceName, '客厅学习机');

    refreshed.complete(<DeviceSummary>[deviceFixture(deviceName: '书房设备')]);
    expect(await refresh, isTrue);
    expect(controller.state.devices?.single.deviceName, '书房设备');
    controller.dispose();
  });

  test(
    'refresh failure keeps previous devices and exposes retry message',
    () async {
      var callCount = 0;
      when(() => repository.getDevices()).thenAnswer((_) async {
        callCount++;
        if (callCount == 1) {
          return <DeviceSummary>[deviceFixture()];
        }
        throw AppFailure.business(
          code: 50000,
          message: '服务不可用',
          serviceKind: ServiceKind.user,
        );
      });
      final controller = DeviceListController(repository);
      await Future<void>.delayed(Duration.zero);

      expect(await controller.load(), isFalse);
      expect(controller.state.devices, hasLength(1));
      expect(controller.state.refreshErrorMessage, '服务不可用');
      controller.dispose();
    },
  );

  test(
    'rename refreshes the list and reset refreshes list and quota',
    () async {
      var listCallCount = 0;
      when(() => repository.getDevices()).thenAnswer((_) async {
        listCallCount++;
        return listCallCount == 1
            ? <DeviceSummary>[deviceFixture()]
            : <DeviceSummary>[];
      });
      when(
        () => repository.renameDevice(
          deviceId: 'TIRZ00000001',
          deviceName: '书房设备',
        ),
      ).thenAnswer((_) async {});
      when(
        () => repository.resetDevice('TIRZ00000001'),
      ).thenAnswer((_) async {});
      when(
        () => repository.getQuota(),
      ).thenAnswer((_) async => const DeviceQuota(quota: 2));
      final controller = DeviceListController(repository);
      await Future<void>.delayed(Duration.zero);
      final original = controller.state.devices!.single;

      expect(await controller.renameDevice(original, '书房设备'), isTrue);
      expect(controller.state.devices, isEmpty);

      // Restore one item to cover the reset mutation independently.
      controller.dispose();
      listCallCount = 0;
      final resetController = DeviceListController(repository);
      await Future<void>.delayed(Duration.zero);
      final resetTarget = resetController.state.devices!.single;
      expect(await resetController.resetDevice(resetTarget), isTrue);
      expect(resetController.state.devices, isEmpty);
      expect(resetController.state.quota?.quota, 2);
      verify(() => repository.resetDevice('TIRZ00000001')).called(1);
      verify(() => repository.getQuota()).called(1);
      resetController.dispose();
    },
  );

  test(
    'bind controller handles success, validation, and business errors',
    () async {
      when(() => repository.bindWithCode('123456')).thenAnswer(
        (_) async => const DeviceBindingResult(
          deviceId: 'TIRZ00000001',
          message: 'bind success',
        ),
      );
      when(() => repository.bindById('TIRZ00000002')).thenThrow(
        AppFailure.business(
          code: 6004,
          message: 'already bound',
          serviceKind: ServiceKind.user,
        ),
      );
      final controller = BindDeviceController(repository);

      expect(await controller.bindWithCode('123'), isFalse);
      expect(controller.state.errorMessage, '请输入 6 位数字验证码');

      controller.retry();
      expect(await controller.bindWithCode('123456'), isTrue);
      expect(controller.state.result?.deviceId, 'TIRZ00000001');

      controller.selectMode(DeviceBindMode.deviceId);
      expect(await controller.bindById('tirz00000002'), isFalse);
      expect(controller.state.errorCode, 6004);
      expect(controller.state.errorMessage, '该设备已被其他账号绑定，请联系原账号或管理员重置');
      controller.dispose();
    },
  );

  test(
    'loads agent role summaries from default role and device bindings',
    () async {
      final agentRepository = MockAgentRepository();
      when(() => repository.getDevices()).thenAnswer(
        (_) async => <DeviceSummary>[
          deviceFixture(deviceId: 'device-default'),
          deviceFixture(deviceId: 'device-custom'),
        ],
      );
      when(() => agentRepository.getDefaultRole()).thenAnswer(
        (_) async => AgentRole.fromJson(<String, Object?>{
          'id': 'default-role',
          'name': '探鸽小钛',
        }),
      );
      when(() => agentRepository.listRoles()).thenAnswer(
        (_) async => <AgentRole>[
          AgentRole.fromJson(<String, Object?>{
            'id': 'role-custom',
            'name': '哲学家',
          }),
        ],
      );
      when(() => agentRepository.getBinding('device-default')).thenAnswer(
        (_) async => const DeviceRoleBinding(defaultRoleId: 'default-role'),
      );
      when(() => agentRepository.getBinding('device-custom')).thenAnswer(
        (_) async => const DeviceRoleBinding(
          defaultRoleId: 'default-role',
          roleId: 'role-custom',
        ),
      );

      final controller = DeviceListController(
        repository,
        null,
        agentRepository,
      );
      await pumpEventQueue();

      expect(
        controller.state.agentRoleSummaries['device-default']?.label,
        '探鸽小钛（默认）',
      );
      expect(
        controller.state.agentRoleSummaries['device-custom']?.label,
        '当前：哲学家',
      );
      controller.dispose();
    },
  );

  test(
    'loads group talk summaries with at most four concurrent calls',
    () async {
      final groupRepository = MockGroupTalkRepository();
      final devices = List<DeviceSummary>.generate(
        6,
        (index) => deviceFixture(deviceId: 'device-$index'),
      );
      final completions = <String, Completer<GroupTalkSnapshot>>{};
      var active = 0;
      var maxActive = 0;
      when(() => repository.getDevices()).thenAnswer((_) async => devices);
      when(() => groupRepository.getSnapshot(any())).thenAnswer((invocation) {
        final deviceId = invocation.positionalArguments.single as String;
        active++;
        if (active > maxActive) {
          maxActive = active;
        }
        final completion = Completer<GroupTalkSnapshot>();
        completions[deviceId] = completion;
        return completion.future.whenComplete(() => active--);
      });
      final controller = DeviceListController(repository, groupRepository);
      await pumpEventQueue();

      expect(completions, hasLength(4));
      expect(maxActive, 4);
      for (final completion in completions.values.toList()) {
        completion.complete(groupSnapshot());
      }
      await pumpEventQueue();
      expect(completions, hasLength(6));
      for (final entry in completions.entries.toList()) {
        if (!entry.value.isCompleted) {
          entry.value.complete(groupSnapshot());
        }
      }
      await pumpEventQueue();

      expect(maxActive, 4);
      expect(
        controller.state.groupTalkSummaries.values.every(
          (summary) => summary.status == GroupTalkSummaryStatus.loaded,
        ),
        isTrue,
      );
      controller.dispose();
    },
  );

  test(
    'shares the four summary slots across overlapping loads and card refresh',
    () async {
      final groupRepository = MockGroupTalkRepository();
      final devices = List<DeviceSummary>.generate(
        6,
        (index) => deviceFixture(deviceId: 'device-$index'),
      );
      var active = 0;
      var maxActive = 0;
      when(() => repository.getDevices()).thenAnswer((_) async => devices);
      when(() => groupRepository.getSnapshot(any())).thenAnswer((_) async {
        active++;
        if (active > maxActive) {
          maxActive = active;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
        active--;
        return groupSnapshot();
      });
      final controller = DeviceListController(repository, groupRepository);
      await Future<void>.delayed(Duration.zero);

      final overlappingLoad = controller.load();
      await Future<void>.delayed(Duration.zero);
      final cardRefresh = controller.refreshGroupTalkSummary('device-0');
      await Future.wait<bool>(<Future<bool>>[overlappingLoad, cardRefresh]);

      expect(maxActive, 4);
      expect(active, 0);
      controller.dispose();
    },
  );

  test(
    'failed device refresh lets the accepted generation finish summaries',
    () async {
      final groupRepository = MockGroupTalkRepository();
      final completions = <String, Completer<GroupTalkSnapshot>>{};
      var deviceLoads = 0;
      when(() => repository.getDevices()).thenAnswer((_) async {
        deviceLoads++;
        if (deviceLoads == 1) {
          return <DeviceSummary>[
            deviceFixture(deviceId: 'device-0'),
            deviceFixture(deviceId: 'device-1'),
          ];
        }
        throw Exception('device refresh unavailable');
      });
      when(() => groupRepository.getSnapshot(any())).thenAnswer((invocation) {
        final deviceId = invocation.positionalArguments.single as String;
        return (completions[deviceId] = Completer<GroupTalkSnapshot>()).future;
      });
      final controller = DeviceListController(repository, groupRepository);
      await pumpEventQueue();

      expect(completions, hasLength(2));
      expect(await controller.load(), isFalse);
      for (final completion in completions.values) {
        completion.complete(groupSnapshot());
      }
      await pumpEventQueue();

      expect(
        controller.state.groupTalkSummaries.values.every(
          (summary) => summary.status == GroupTalkSummaryStatus.loaded,
        ),
        isTrue,
      );
      controller.dispose();
    },
  );

  test(
    'isolates a failed summary from the device list and other cards',
    () async {
      final groupRepository = MockGroupTalkRepository();
      when(() => repository.getDevices()).thenAnswer(
        (_) async => <DeviceSummary>[
          deviceFixture(deviceId: 'device-ok'),
          deviceFixture(deviceId: 'device-failed'),
        ],
      );
      when(() => groupRepository.getSnapshot('device-ok')).thenAnswer(
        (_) async => groupSnapshot(
          desiredState: 'joined',
          state: 'joined',
          roomId: 'room-1',
          assignmentVersion: 1,
        ),
      );
      when(
        () => groupRepository.getSnapshot('device-failed'),
      ).thenThrow(Exception('summary unavailable'));

      final controller = DeviceListController(repository, groupRepository);
      await pumpEventQueue();

      expect(controller.state.devices, hasLength(2));
      expect(
        controller.state.groupTalkSummaries['device-ok']?.status,
        GroupTalkSummaryStatus.loaded,
      );
      expect(
        controller.state.groupTalkSummaries['device-failed']?.status,
        GroupTalkSummaryStatus.failed,
      );
      controller.dispose();
    },
  );

  test(
    'a late summary from an older list generation cannot overwrite',
    () async {
      final groupRepository = MockGroupTalkRepository();
      final oldResult = Completer<GroupTalkSnapshot>();
      final newResult = Completer<GroupTalkSnapshot>();
      var snapshotCalls = 0;
      when(
        () => repository.getDevices(),
      ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
      when(() => groupRepository.getSnapshot('TIRZ00000001')).thenAnswer((_) {
        snapshotCalls++;
        return snapshotCalls == 1 ? oldResult.future : newResult.future;
      });
      final controller = DeviceListController(repository, groupRepository);
      await pumpEventQueue();

      final newerLoad = controller.load();
      await pumpEventQueue();
      newResult.complete(
        groupSnapshot(
          desiredState: 'joined',
          state: 'joined',
          roomId: 'new-room',
          roomCode: '222222',
          assignmentVersion: 2,
        ),
      );
      expect(await newerLoad, isTrue);
      oldResult.complete(groupSnapshot(roomCode: '111111'));
      await pumpEventQueue();

      expect(
        controller.state.groupTalkSummaries['TIRZ00000001']?.snapshot?.roomCode,
        '222222',
      );
      controller.dispose();
    },
  );
}

GroupTalkSnapshot groupSnapshot({
  String desiredState = 'left',
  String state = 'left',
  Object? roomId,
  String? roomCode,
  Object? assignmentVersion,
}) {
  return GroupTalkSnapshot.fromJson(<String, Object?>{
    'online': true,
    'desired_state': desiredState,
    'state': state,
    'room_id': roomId,
    'room_code': roomCode,
    'assignment_version': assignmentVersion,
  });
}
