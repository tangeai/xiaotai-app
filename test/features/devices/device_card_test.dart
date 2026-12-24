import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/devices/device_card.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

import '../../helpers/device_fixtures.dart';

void main() {
  testWidgets('shows agent and room summaries, then only primary actions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final snapshot = GroupTalkSnapshot.fromJson(<String, Object?>{
      'online': false,
      'desired_state': 'joined',
      'state': 'waiting_device',
      'room_id': 'room-1',
      'room_code': '123456',
      'online_count': 0,
      'password_set': false,
      'assignment_version': 1,
    });

    var openedAgents = false;
    var openedGroupTalk = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: DeviceCard(
              device: deviceFixture(),
              isBusy: false,
              onRename: () {},
              onReset: () {},
              onLive: () {},
              onAgents: () => openedAgents = true,
              onContacts: () {},
              agentRoleSummary: const AgentRoleCardSummary.loaded(
                roleName: '哲学家',
                isDefault: false,
              ),
              groupTalkSummary: GroupTalkCardSummary.loaded(snapshot),
              onGroupTalk: () => openedGroupTalk = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('角色：哲学家'), findsOneWidget);
    expect(find.text('AI 识别'), findsOneWidget);
    expect(find.byKey(const Key('device-live-action')), findsOneWidget);
    expect(find.byKey(const Key('device-contacts-action')), findsOneWidget);
    expect(find.byKey(const Key('device-agent-action')), findsNothing);
    expect(find.byKey(const Key('device-group-talk-action')), findsNothing);
    expect(find.text('离线'), findsOneWidget);
    await tester.tap(find.text('实时查看'));
    await tester.pump();
    expect(find.text('设备离线，请下拉刷新后重试'), findsOneWidget);

    await tester.tap(find.byKey(const Key('device-agent-summary')));
    await tester.tap(find.byTooltip('更多设备操作'));
    await tester.pumpAndSettle();
    expect(find.text('123456'), findsOneWidget);
    await tester.tap(find.byKey(const Key('device-group-talk-summary')));
    await tester.pumpAndSettle();
    expect(openedAgents, isTrue);
    expect(openedGroupTalk, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows an isolated summary error without hiding device data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DeviceCard(
            device: deviceFixture(),
            isBusy: false,
            onRename: () {},
            onReset: () {},
            onLive: () {},
            onAgents: () {},
            onContacts: () {},
            agentRoleSummary: const AgentRoleCardSummary.failed(),
            groupTalkSummary: const GroupTalkCardSummary.failed(),
            onGroupTalk: () {},
          ),
        ),
      ),
    );

    expect(find.text('客厅学习机'), findsOneWidget);
    expect(find.text('AI 角色'), findsOneWidget);
    await tester.tap(find.byTooltip('更多设备操作'));
    await tester.pumpAndSettle();
    expect(find.text('状态获取失败，请刷新'), findsOneWidget);
    expect(find.byKey(const Key('device-group-talk-summary')), findsOneWidget);
  });
  testWidgets('guests can leave but cannot invite, manage or unbind', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: DeviceCard(
              device: DeviceSummary.fromJson({
                'device_id': 'demo',
                'share_id': 'guest',
                'device_name': '共享设备',
                'online': true,
              }),
              isBusy: false,
              onRename: () {},
              onReset: () {},
              onLive: () {},
              onAgents: () {},
              onContacts: () {},
              agentRoleSummary: const AgentRoleCardSummary.loaded(
                roleName: '哲学家',
                isDefault: false,
              ),
              groupTalkSummary: const GroupTalkCardSummary.loading(),
              onGroupTalk: () {},
            ),
          ),
        ),
      ),
    );

    final links = tester.getRect(
      find.byKey(const Key('device-actions-section')),
    );
    final live = tester.getRect(find.byKey(const Key('device-live-action')));
    expect(links.top - live.bottom, closeTo(1 + 3 * 1.15, .1));
    expect(links.height, 44);
    await tester.tap(find.byTooltip('更多设备操作'));
    await tester.pumpAndSettle();
    expect(find.text('退出分享'), findsOneWidget);
    expect(find.text('取消'), findsNothing);
    expect(find.byType(CloseButton), findsOneWidget);
    for (final label in ['管理分享', '分享设备', '解绑设备']) {
      expect(find.text(label), findsNothing);
    }
  });
}
