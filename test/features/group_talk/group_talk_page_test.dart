import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_page.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

import '../../helpers/device_fixtures.dart';
import '../../helpers/mocks.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(
      const GroupTalkAssignment(roomId: 'fallback', assignmentVersion: 0),
    );
  });

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
      'renders create and join forms without large-text overflow at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final repositories = _repositories(initial: snapshot());

        await tester.pumpWidget(
          _testApp(
            deviceRepository: repositories.device,
            groupTalkRepository: repositories.groupTalk,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('创建房间'), findsNWidgets(2));
        expect(
          find.byKey(const Key('group-talk-room-code-field')),
          findsNothing,
        );
        await tester.tap(find.byKey(const Key('room-join-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('group-talk-create-action')), findsNothing);
        expect(find.text('加入房间'), findsNWidgets(2));
        expect(
          find.byKey(const Key('group-talk-room-code-field')),
          findsOneWidget,
        );
        final roomCodeField = tester.widget<TextField>(
          find.byKey(const Key('group-talk-room-code-field')),
        );
        expect(roomCodeField.style?.fontSize, 14);
        expect(roomCodeField.decoration?.labelStyle?.fontSize, 14);
        expect(roomCodeField.decoration?.hintStyle?.fontSize, 14);
        final passwordField = tester.widget<TextField>(
          find.byKey(const Key('group-talk-join-password-field')),
        );
        expect(find.text('4 位密码（无密码则留空）'), findsOneWidget);
        expect(passwordField.style?.fontSize, 14);
        expect(passwordField.decoration?.labelStyle?.fontSize, 14);
        expect(passwordField.decoration?.hintStyle?.fontSize, 14);
        expect(find.textContaining('手机不加入房间'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('top refresh retries device ownership after initial failure', (
    tester,
  ) async {
    final deviceRepository = MockDeviceRepository();
    final groupTalkRepository = MockGroupTalkRepository();
    var deviceLoads = 0;
    when(() => deviceRepository.getDevices()).thenAnswer((_) async {
      deviceLoads++;
      if (deviceLoads == 1) {
        throw Exception('temporary device list failure');
      }
      return <DeviceSummary>[deviceFixture()];
    });
    when(
      () => groupTalkRepository.getSnapshot('TIRZ00000001'),
    ).thenAnswer((_) async => snapshot());

    await tester.pumpWidget(
      _testApp(
        deviceRepository: deviceRepository,
        groupTalkRepository: groupTalkRepository,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OutlinedButton), findsOneWidget);
    await tester.tap(find.byKey(const Key('group-talk-refresh-action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('group-talk-create-action')), findsOneWidget);
    verify(() => deviceRepository.getDevices()).called(2);
    verify(() => groupTalkRepository.getSnapshot('TIRZ00000001')).called(1);
  });

  testWidgets('creates a room then shows verified device state', (
    tester,
  ) async {
    final deviceRepository = MockDeviceRepository();
    final groupTalkRepository = MockGroupTalkRepository();
    final device = deviceFixture();
    var getCount = 0;
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[device]);
    when(() => groupTalkRepository.getSnapshot('TIRZ00000001')).thenAnswer((
      _,
    ) async {
      getCount++;
      return getCount == 1
          ? snapshot()
          : snapshot(
              desiredState: 'joined',
              state: 'joined',
              roomId: 'room-1',
              roomCode: '123456',
              onlineCount: 2,
              passwordSet: true,
              assignmentVersion: 7,
            );
    });
    when(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '0123',
      ),
    ).thenAnswer(
      (_) async => snapshot(
        desiredState: 'joined',
        state: 'assigned',
        roomId: 'room-1',
        roomCode: '123456',
        passwordSet: true,
        assignmentVersion: 7,
      ),
    );

    await tester.pumpWidget(
      _testApp(
        deviceRepository: deviceRepository,
        groupTalkRepository: groupTalkRepository,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('group-talk-create-password-toggle')),
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('group-talk-create-password-field')),
      '0123',
    );
    await tester.tap(find.byKey(const Key('group-talk-create-action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('group-talk-room-code')), findsOneWidget);
    expect(find.text('123456'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('group-talk-device-name')))
          .style
          ?.fontSize,
      16,
    );
    expect(
      tester
          .widget<SelectableText>(find.byKey(const Key('group-talk-room-code')))
          .style
          ?.fontSize,
      18,
    );
    expect(tester.widget<Text>(find.text('2 人在线')).style?.fontSize, 12);
    expect(find.text('已加入'), findsOneWidget);
    expect(find.text('2 人在线'), findsOneWidget);
    expect(find.text('已设置房间密码'), findsOneWidget);
    expect(find.textContaining('手机不加入房间'), findsOneWidget);
    verify(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '0123',
      ),
    ).called(1);
    verify(() => groupTalkRepository.getSnapshot('TIRZ00000001')).called(2);
  });

  testWidgets('unverified joined command snapshot is shown as syncing', (
    tester,
  ) async {
    final deviceRepository = MockDeviceRepository();
    final groupTalkRepository = MockGroupTalkRepository();
    var getCount = 0;
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(() => groupTalkRepository.getSnapshot('TIRZ00000001')).thenAnswer((
      _,
    ) async {
      getCount++;
      if (getCount == 1) {
        return snapshot();
      }
      throw Exception('verification unavailable');
    });
    when(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).thenAnswer(
      (_) async => snapshot(
        desiredState: 'joined',
        state: 'joined',
        roomId: 'room-1',
        roomCode: '123456',
        onlineCount: 2,
        assignmentVersion: 7,
      ),
    );

    await tester.pumpWidget(
      _testApp(
        deviceRepository: deviceRepository,
        groupTalkRepository: groupTalkRepository,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-talk-create-action')));
    await tester.pumpAndSettle();

    expect(find.text('正在同步'), findsOneWidget);
    expect(find.text('正在同步设备状态，请稍候。'), findsOneWidget);
    expect(find.text('已加入'), findsNothing);
    expect(find.text('设备已进入房间，可以收听并按住设备说话键发言。'), findsNothing);
    expect(find.textContaining('操作已成功，状态更新失败'), findsOneWidget);
  });

  testWidgets('blocks pop during both command and verification phases', (
    tester,
  ) async {
    final deviceRepository = MockDeviceRepository();
    final groupTalkRepository = MockGroupTalkRepository();
    final command = Completer<GroupTalkSnapshot>();
    final verification = Completer<GroupTalkSnapshot>();
    var getCount = 0;
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(() => groupTalkRepository.getSnapshot('TIRZ00000001')).thenAnswer((_) {
      getCount++;
      return getCount == 1
          ? Future<GroupTalkSnapshot>.value(snapshot())
          : verification.future;
    });
    when(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).thenAnswer((_) => command.future);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
          groupTalkRepositoryProvider.overrideWithValue(groupTalkRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          initialRoute: '/group',
          routes: <String, WidgetBuilder>{
            '/': (context) => const Scaffold(body: Text('设备列表')),
            '/group': (context) => GroupTalkPage(
              deviceId: 'TIRZ00000001',
              device: deviceFixture(),
            ),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-talk-create-action')));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('group-talk-page')), findsOneWidget);

    command.complete(
      snapshot(
        desiredState: 'joined',
        state: 'assigned',
        roomId: 'room-1',
        roomCode: '123456',
        assignmentVersion: 1,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(getCount, 2);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('group-talk-page')), findsOneWidget);

    verification.complete(
      snapshot(
        desiredState: 'joined',
        state: 'joined',
        roomId: 'room-1',
        roomCode: '123456',
        assignmentVersion: 1,
      ),
    );
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('设备列表'), findsOneWidget);
    verify(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).called(1);
    verify(() => groupTalkRepository.getSnapshot('TIRZ00000001')).called(2);
  });

  testWidgets('current room remains reachable at 200 percent text scale', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repositories = _repositories(
      initial: snapshot(
        desiredState: 'joined',
        state: 'connect_failed',
        roomId: 'room-1',
        roomCode: '123456',
        onlineCount: 2,
        assignmentVersion: 1,
      ),
    );

    await tester.pumpWidget(
      _testApp(
        deviceRepository: repositories.device,
        groupTalkRepository: repositories.groupTalk,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('加入失败，将重试'), findsOneWidget);
    expect(find.byKey(const Key('group-talk-leave-action')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('freezes leave identity and returns to available actions', (
    tester,
  ) async {
    final deviceRepository = MockDeviceRepository();
    final groupTalkRepository = MockGroupTalkRepository();
    final device = deviceFixture();
    var getCount = 0;
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[device]);
    when(() => groupTalkRepository.getSnapshot('TIRZ00000001')).thenAnswer((
      _,
    ) async {
      getCount++;
      return getCount == 1
          ? snapshot(
              desiredState: 'joined',
              state: 'joined',
              roomId: 'room-1',
              roomCode: '654321',
              onlineCount: 1,
              assignmentVersion: 3,
            )
          : snapshot();
    });
    when(
      () => groupTalkRepository.leaveRoom(
        deviceId: 'TIRZ00000001',
        assignment: any(named: 'assignment'),
      ),
    ).thenAnswer((_) async => snapshot());

    await tester.pumpWidget(
      _testApp(
        deviceRepository: deviceRepository,
        groupTalkRepository: groupTalkRepository,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-talk-leave-action')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('退出房间'),
      ),
      findsNWidgets(2),
    );
    expect(find.textContaining('654321'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, '退出房间').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('group-talk-create-action')), findsOneWidget);
    final captured =
        verify(
              () => groupTalkRepository.leaveRoom(
                deviceId: 'TIRZ00000001',
                assignment: captureAny(named: 'assignment'),
              ),
            ).captured.single
            as GroupTalkAssignment;
    expect(captured.toJson(), <String, Object>{
      'room_id': 'room-1',
      'assignment_version': 3,
    });
  });
}

({MockDeviceRepository device, MockGroupTalkRepository groupTalk})
_repositories({required GroupTalkSnapshot initial}) {
  final deviceRepository = MockDeviceRepository();
  final groupTalkRepository = MockGroupTalkRepository();
  when(
    () => deviceRepository.getDevices(),
  ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
  when(
    () => groupTalkRepository.getSnapshot(any()),
  ).thenAnswer((_) async => initial);
  return (device: deviceRepository, groupTalk: groupTalkRepository);
}

Widget _testApp({
  required DeviceRepository deviceRepository,
  required GroupTalkRepository groupTalkRepository,
}) {
  return ProviderScope(
    overrides: <Override>[
      deviceRepositoryProvider.overrideWithValue(deviceRepository),
      groupTalkRepositoryProvider.overrideWithValue(groupTalkRepository),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      home: GroupTalkPage(deviceId: 'TIRZ00000001', device: deviceFixture()),
    ),
  );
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
