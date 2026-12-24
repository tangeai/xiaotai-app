import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/core/rtc/microphone_permission_gateway.dart';
import 'package:thingconnect/core/rtc/rtc_runtime.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/core/rtc/tirtc_session.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

import '../test/helpers/device_fixtures.dart';
import '../test/helpers/fake_rtc_session.dart';
import '../test/helpers/in_memory_session_store.dart';
import '../test/helpers/mocks.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_roleInput('fallback'));
    registerFallbackValue(
      const GroupTalkAssignment(roomId: 'fallback', assignmentVersion: 0),
    );
  });

  testWidgets('runs the automated core flow with controlled dependencies', (
    tester,
  ) async {
    var isBound = false;
    final authRepository = MockAuthRepository();
    final deviceRepository = MockDeviceRepository();
    final groupTalkRepository = MockGroupTalkRepository();
    final agentRepository = MockAgentRepository();
    final resourceRepository = MockAiResourceRepository();
    final rtcSession = FakeRtcSession();
    final permissionGateway = _GrantedPermissionGateway();
    final defaultRole = _role('default-role', '系统默认');
    final roles = <AgentRole>[];
    var binding = const DeviceRoleBinding(defaultRoleId: 'default-role');
    var roomSnapshot = _roomSnapshot();

    when(
      () => authRepository.signIn(
        account: (phone: false, value: 'user@example.com'),
        password: 'password',
        captchaToken: null,
      ),
    ).thenAnswer(
      (_) async => const SessionCredentials(token: 'jwt', userId: 'user-1'),
    );
    when(() => deviceRepository.getDevices()).thenAnswer(
      (_) async =>
          isBound ? <DeviceSummary>[deviceFixture()] : <DeviceSummary>[],
    );
    when(
      () => deviceRepository.getQuota(),
    ).thenAnswer((_) async => const DeviceQuota(quota: 1));
    when(() => deviceRepository.bindWithCode('123456')).thenAnswer((_) async {
      isBound = true;
      return const DeviceBindingResult(
        deviceId: 'TIRZ00000001',
        message: 'bind success',
      );
    });
    when(() => deviceRepository.getRtcToken('TIRZ00000001')).thenAnswer(
      (_) async => const RtcToken(
        token: 'short-lived-token',
        appId: 'app-1',
        endpoint: null,
        inCall: false,
      ),
    );
    when(
      () => groupTalkRepository.getSnapshot(any()),
    ).thenAnswer((_) async => roomSnapshot);
    when(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).thenAnswer((_) async {
      roomSnapshot = _roomSnapshot(
        desiredState: 'joined',
        state: 'joined',
        roomId: 'room-1',
        roomCode: '123456',
        onlineCount: 1,
        assignmentVersion: 1,
      );
      return roomSnapshot;
    });
    when(
      () => groupTalkRepository.leaveRoom(
        deviceId: 'TIRZ00000001',
        assignment: any(named: 'assignment'),
      ),
    ).thenAnswer((_) async {
      roomSnapshot = _roomSnapshot();
      return roomSnapshot;
    });
    when(
      () => groupTalkRepository.joinRoom(
        deviceId: any(named: 'deviceId'),
        roomCode: any(named: 'roomCode'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => roomSnapshot);
    when(
      () => agentRepository.getDefaultRole(),
    ).thenAnswer((_) async => defaultRole);
    when(
      () => agentRepository.listRoles(),
    ).thenAnswer((_) async => List<AgentRole>.of(roles));
    when(
      () => agentRepository.getBinding(any()),
    ).thenAnswer((_) async => binding);
    when(
      () => agentRepository.listVoices(),
    ).thenAnswer((_) async => <AgentVoice>[]);
    when(() => agentRepository.getRole(any())).thenAnswer((invocation) async {
      final id = invocation.positionalArguments.single as String;
      return roles.firstWhere((role) => role.id == id);
    });
    when(() => agentRepository.createRole(any())).thenAnswer((
      invocation,
    ) async {
      final input = invocation.positionalArguments.single as RoleInput;
      final role = AgentRole.fromJson(<String, Object?>{
        'id': 'role-new',
        ...input.toJson(),
      });
      roles.add(role);
      return role;
    });
    when(() => agentRepository.bindRole(any(), any())).thenAnswer((
      invocation,
    ) async {
      binding = DeviceRoleBinding(
        defaultRoleId: binding.defaultRoleId,
        roleId: invocation.positionalArguments[1] as String,
      );
    });
    when(
      () => resourceRepository.listKnowledgeIndexes(),
    ).thenAnswer((_) async => <KnowledgeIndex>[]);
    when(
      () => resourceRepository.listMcpTools(),
    ).thenAnswer((_) async => <McpToolSummary>[]);
    when(
      () => resourceRepository.listPlugins(),
    ).thenAnswer((_) async => <DevicePluginSummary>[]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(
            AppConfig(
              apiBaseUri: Uri.parse('https://example.com'),
              httpLogEnabled: false,
            ),
          ),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          authRepositoryProvider.overrideWithValue(authRepository),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
          groupTalkRepositoryProvider.overrideWithValue(groupTalkRepository),
          agentRepositoryProvider.overrideWithValue(agentRepository),
          aiResourceRepositoryProvider.overrideWithValue(resourceRepository),
          captchaConfigProvider.overrideWith(
            (ref) async => const CaptchaConfig(captchaId: ''),
          ),
          rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
          rtcSessionFactoryProvider.overrideWithValue(
            _SingleSessionFactory(rtcSession),
          ),
          microphonePermissionGatewayProvider.overrideWithValue(
            permissionGateway,
          ),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, '账号'),
      'user@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, '密码'),
      'password',
    );
    await tester.tap(find.text('我已阅读并同意'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();
    expect(find.text('添加第一台设备，开始使用小钛'), findsOneWidget);

    await tester.tap(find.text('添加设备'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bind-code')), '123456');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '绑定设备'));
    await tester.pumpAndSettle();
    expect(find.text('绑定成功'), findsOneWidget);

    await tester.tap(find.text('返回设备列表'));
    await tester.pumpAndSettle();
    expect(find.text('客厅学习机'), findsOneWidget);

    await tester.tap(find.byKey(const Key('device-live-action')));
    await tester.pumpAndSettle();
    expect(find.text('已连接，等待媒体'), findsWidgets);

    rtcSession.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        audioPlaying: true,
        videoRendering: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('画面与声音已就绪'), findsOneWidget);

    final talkbackControl = find.byKey(const Key('live-talkback-control'));
    await tester.ensureVisible(talkbackControl);
    final listener = tester.widget<Listener>(talkbackControl);
    listener.onPointerDown!(const PointerDownEvent());
    await tester.pump(const Duration(milliseconds: 300));
    expect(permissionGateway.requestCalls, 1);
    expect(rtcSession.calls, contains('startTalkback'));
    listener.onPointerUp!(const PointerUpEvent());
    await tester.pumpAndSettle();
    expect(rtcSession.calls, contains('stopTalkback'));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('我的设备'), findsOneWidget);
    await tester.runAsync(() async {
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(rtcSession.calls, contains('dispose'));

    await tester.tap(find.byTooltip('更多设备操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-group-talk-summary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group-talk-create-action')), findsOneWidget);
    await tester.tap(find.byKey(const Key('group-talk-create-action')));
    await tester.pumpAndSettle();
    expect(find.text('123456'), findsOneWidget);
    expect(find.text('已加入'), findsOneWidget);

    await tester.tap(find.byKey(const Key('group-talk-leave-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '退出房间').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group-talk-create-action')), findsOneWidget);
    verify(
      () => groupTalkRepository.createRoom(
        deviceId: 'TIRZ00000001',
        password: '',
      ),
    ).called(1);
    verify(
      () => groupTalkRepository.leaveRoom(
        deviceId: 'TIRZ00000001',
        assignment: any(named: 'assignment'),
      ),
    ).called(1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('我的设备'), findsOneWidget);
    expect(roomSnapshot.desiredState, 'left');

    await tester.tap(find.byKey(const Key('device-agent-summary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-new-action')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('agent-name-new')), '旅行助手');
    await tester.enterText(
      find.byKey(const Key('agent-prompt-new')),
      '用简洁中文回答旅行问题',
    );
    await tester.ensureVisible(find.byKey(const Key('agent-save-action')));
    await tester.tap(find.byKey(const Key('agent-save-action')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('agent-bind-action')));
    await tester.tap(find.byKey(const Key('agent-bind-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '切换'));
    await tester.pumpAndSettle();
    expect(binding.roleId, 'role-new');

    await tester.pageBack();
    await tester.pumpAndSettle();
    if (find.byKey(const Key('agent-role-list')).evaluate().isNotEmpty) {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(find.text('我的设备'), findsOneWidget);
    await tester.tap(find.byKey(const Key('device-agent-summary')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('agent-role-list')),
        matching: find.text('旅行助手'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('agent-role-list')),
        matching: find.text('使用中'),
      ),
      findsOneWidget,
    );
  });
}

GroupTalkSnapshot _roomSnapshot({
  String desiredState = 'left',
  String state = 'left',
  Object? roomId,
  String? roomCode,
  int? onlineCount,
  Object? assignmentVersion,
}) {
  return GroupTalkSnapshot.fromJson(<String, Object?>{
    'online': true,
    'desired_state': desiredState,
    'state': state,
    'room_id': roomId,
    'room_code': roomCode,
    'online_count': onlineCount,
    'password_set': false,
    'assignment_version': assignmentVersion,
  });
}

AgentRole _role(String id, String name) {
  return AgentRole.fromJson(<String, Object?>{
    'id': id,
    'name': name,
    'avatar': '',
    'agent_config': <String, Object?>{
      'prompt': '友好地回答问题',
      'welcome_text': '你好',
      'ali_memory': <String, Object?>{'enable': false},
      'ali_rag': null,
      'mcp_tools': <String>[],
      'device_plugins': <String>[],
    },
    'service_config': <String, Object?>{
      'name': name,
      'type': 'custom-compose',
      'config': <String, Object?>{
        'llm': <String, Object?>{
          'provider': 'ali-llm',
          'provider_params': <String, Object?>{'model': 'qwen3.5-flash'},
        },
        'tts': <String, Object?>{
          'provider': 'ali-tts',
          'provider_params': <String, Object?>{'rate': 1.0, 'pitch': 1.0},
        },
      },
    },
    'user_params': <String, Object?>{'description': '测试角色'},
  });
}

RoleInput _roleInput(String name) => _role('fallback-id', name).toInput();

class _FakeRuntime implements RtcRuntime {
  @override
  Future<void> ensureInitialized({required String appId}) async {}

  @override
  Future<RtcLogExportResult> exportAppLogs() async {
    return (saved: true, path: '/tmp/thingconnect-tirtc.log');
  }

  @override
  Future<RtcLogUploadResult> uploadLogs() async => (code: 0, logId: 'log-1');
}

class _SingleSessionFactory implements RtcSessionFactory {
  const _SingleSessionFactory(this.session);

  final RtcSession session;

  @override
  RtcSession create() => session;
}

class _GrantedPermissionGateway implements MicrophonePermissionGateway {
  var requestCalls = 0;

  @override
  Future<bool> openSettings() async => true;

  @override
  Future<MicrophonePermissionResult> request() async {
    requestCalls += 1;
    return MicrophonePermissionResult.granted;
  }
}
