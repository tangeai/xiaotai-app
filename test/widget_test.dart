import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/core/ui/app_empty_view.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';
import 'package:thingconnect/features/auth/auth_controllers.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/auth/captcha_gateway.dart';
import 'package:thingconnect/features/auth/session_controller.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';
import 'package:thingconnect/features/contacts/contact_repository.dart';
import 'package:thingconnect/features/devices/bind_device_page.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

import 'helpers/device_fixtures.dart';
import 'helpers/in_memory_session_store.dart';
import 'helpers/mocks.dart';

final _config = AppConfig(
  apiBaseUri: Uri.parse('https://example.com'),
  httpLogEnabled: false,
);

class _RetryCaptcha implements CaptchaGateway {
  int calls = 0;
  static const proof = CaptchaToken(captchaId: 'web', validate: 'ticket');

  @override
  Future<CaptchaToken?> verify(
    BuildContext context, {
    required String captchaId,
  }) async {
    expect(captchaId, proof.captchaId);
    return ++calls == 1 ? null : proof;
  }
}

Override _captchaConfigOverride() {
  return captchaConfigProvider.overrideWith(
    (ref) async => const CaptchaConfig(captchaId: ''),
  );
}

MockDeviceRepository _deviceRepositoryWith(List<DeviceSummary> devices) {
  final repository = MockDeviceRepository();
  when(() => repository.getDevices()).thenAnswer((_) async => devices);
  return repository;
}

MockGroupTalkRepository _groupTalkRepositoryWith({
  String desiredState = 'left',
  String state = 'left',
}) {
  final repository = MockGroupTalkRepository();
  when(() => repository.getSnapshot(any())).thenAnswer(
    (_) async => GroupTalkSnapshot.fromJson(<String, Object?>{
      'online': true,
      'desired_state': desiredState,
      'state': state,
      if (desiredState == 'joined') 'room_id': 'room-1',
      if (desiredState == 'joined') 'room_code': '123456',
      if (desiredState == 'joined') 'online_count': 2,
      if (desiredState == 'joined') 'assignment_version': 1,
    }),
  );
  return repository;
}

MockAgentRepository _agentRepositoryWith({String? roleId = 'role-current'}) {
  final repository = MockAgentRepository();
  when(() => repository.getDefaultRole()).thenAnswer(
    (_) async => AgentRole.fromJson(<String, Object?>{
      'id': 'default-role',
      'name': '探鸽小钛',
    }),
  );
  when(() => repository.listRoles()).thenAnswer(
    (_) async => <AgentRole>[
      AgentRole.fromJson(<String, Object?>{
        'id': 'role-current',
        'name': '哲学家',
      }),
    ],
  );
  when(() => repository.getBinding(any())).thenAnswer(
    (_) async =>
        DeviceRoleBinding(defaultRoleId: 'default-role', roleId: roleId),
  );
  return repository;
}

void main() {
  for (final guest in [false, true]) {
    testWidgets('device removal requires confirmation, guest=$guest', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final device = DeviceSummary.fromJson({
        'device_id': 'TIRZ00000001',
        'device_name': '示例设备',
        'online': true,
        if (guest) 'share_id': 'guest',
      });
      const credentials = SessionCredentials(token: 'demo', userId: 'demo');
      final devices = _deviceRepositoryWith([device]);
      final token = Completer<RtcToken>();
      when(
        () => devices.getRtcToken(device.deviceId),
      ).thenAnswer((_) => token.future);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWithValue(_config),
            _captchaConfigOverride(),
            sessionStoreProvider.overrideWithValue(
              InMemorySessionStore(credentials: credentials),
            ),
            deviceRepositoryProvider.overrideWithValue(devices),
            groupTalkRepositoryProvider.overrideWithValue(
              _groupTalkRepositoryWith(),
            ),
            agentRepositoryProvider.overrideWithValue(_agentRepositoryWith()),
          ],
          child: const ThingConnectApp(),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ThingConnectApp)),
      );
      if (guest) {
        await tester.tap(find.byKey(const Key('device-agent-summary')));
        await tester.pumpAndSettle();
        expect(find.text('当前使用的角色'), findsOneWidget);
        expect(find.byKey(const Key('agent-new-action')), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('更多设备操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(guest ? '退出分享' : '解绑设备'));
      await tester.pumpAndSettle();
      if (!guest) {
        final confirm = find.widgetWithText(FilledButton, '解绑');
        final material = tester.widget<Material>(
          find.descendant(of: confirm, matching: find.byType(Material)).first,
        );
        expect(material.textStyle!.color, const Color(0xffc8332b));
      }
      expect(find.text('取消'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      verifyNever(() => devices.resetDevice(any()));
      expect(find.text('示例设备'), findsWidgets);
      final router = container.read(appRouterProvider);
      final session = container.read(sessionControllerProvider.notifier);
      unawaited(router.push<void>(AppRoutes.bindDevice));
      await tester.pumpAndSettle();
      await session.handleUnauthorized(session.authorization.generation);
      await tester.pumpAndSettle();
      expect(find.text('会话已失效，请重新登录'), findsOneWidget);
      await session.completeSignIn(
        guest
            ? const SessionCredentials(token: 'demo2', userId: 'another')
            : credentials,
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(BindDevicePage),
        guest ? findsNothing : findsOneWidget,
      );
      if (!guest) {
        router.pop();
        await tester.pumpAndSettle();
        unawaited(
          router.push<void>(
            AppRoutes.liveDevicePath(device.deviceId),
            extra: device,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const Key('live-video-stage')), findsOneWidget);
        await session.handleUnauthorized(session.authorization.generation);
        await tester.pumpAndSettle();
        expect(find.text('会话已失效，请重新登录'), findsOneWidget);
        await session.completeSignIn(credentials);
        await tester.pumpAndSettle();
        expect(find.text('我的设备'), findsOneWidget);
        verify(() => devices.getRtcToken(device.deviceId)).called(1);
      }
    });
  }

  testWidgets('English registration accepts email only and never calls SMS', (
    tester,
  ) async {
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    final repository = MockAuthRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_config),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          authRepositoryProvider.overrideWithValue(repository),
          _captchaConfigOverride(),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, '邮箱'),
      '+8613800138000',
    );
    await tester.tap(find.text('我已阅读并同意'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '发送验证码'));
    await tester.pumpAndSettle();
    expect(find.text('请使用邮箱注册'), findsOneWidget);
    verifyNever(
      () => repository.sendRegistrationCode(
        account: (phone: true, value: '+8613800138000'),
      ),
    );
  });
  testWidgets('phone registration binds codes, retries and signs in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localeTestValue = const Locale('zh', 'CN');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MockAuthRepository();
    final gateway = _RetryCaptcha();
    const account = (phone: true, value: '+8613800138000');
    when(
      () => repository.sendRegistrationCode(
        account: account,
        captchaToken: _RetryCaptcha.proof,
      ),
    ).thenAnswer((_) async {});
    when(() => repository.verifyRegistration(account, '000001')).thenThrow(
      AppFailure.business(
        code: 40013,
        message: 'invalid',
        serviceKind: ServiceKind.user,
      ),
    );
    when(
      () => repository.verifyRegistration(account, '000002'),
    ).thenAnswer((_) async => 'verified');
    when(
      () => repository.register(
        account: account,
        password: 'password',
        registrationToken: 'verified',
      ),
    ).thenAnswer(
      (_) async => const SessionCredentials(token: 'jwt', userId: '1'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_config),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          authRepositoryProvider.overrideWithValue(repository),
          captchaConfigProvider.overrideWith(
            (ref) async => const CaptchaConfig(captchaId: 'web'),
          ),
          captchaGatewayProvider.overrideWithValue(gateway),
          deviceRepositoryProvider.overrideWithValue(
            _deviceRepositoryWith(<DeviceSummary>[]),
          ),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    Future<void> enter(String label, String value) async {
      await tester.enterText(find.widgetWithText(TextFormField, label), value);
      await tester.pump();
    }

    await tap('注册');
    await tester.tap(find.text('我已阅读并同意'));
    await tester.pumpAndSettle();

    await enter('账号', '13800138000');
    await tap('发送验证码');
    expect(gateway.calls, 1);
    await tap('发送验证码');
    expect(gateway.calls, 2);
    await enter('验证码', '123456');
    await tap('更换账号');
    expect(find.text('123456'), findsNothing);

    await enter('账号', '13800138000');
    final accountFinder = find.widgetWithText(TextFormField, '账号');
    final editable = find.descendant(
      of: accountFinder,
      matching: find.byType(EditableText),
    );
    final original = tester.state<EditableTextState>(editable);
    expect(original.widget.focusNode.hasFocus, isTrue);
    await enter('账号', '13800138000@example.org');
    expect(tester.state<EditableTextState>(editable), same(original));
    expect(original.widget.focusNode.hasFocus, isTrue);
    expect(find.textContaining('后重试'), findsNothing);
    expect(find.widgetWithText(TextFormField, '验证码'), findsNothing);
    await enter('账号', '+8613800138000');
    expect(find.textContaining('后重试'), findsOneWidget);
    await enter('验证码', '000001');
    await tap('验证并继续');
    expect(find.text('验证码错误或已过期'), findsOneWidget);
    await enter('验证码', '000002');
    await tap('验证并继续');
    await enter('密码', 'password');
    await enter('确认密码', 'password');
    await tester.tap(find.widgetWithText(FilledButton, '注册并登录'));
    await tester.pumpAndSettle();
    expect(find.text('我的设备'), findsOneWidget);
  });

  for (final phone in [false, true]) {
    for (final purpose in VerificationCodePurpose.values) {
      testWidgets('return and resume $purpose phone=$phone', (tester) async {
        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.localeTestValue = const Locale('zh', 'CN');
        addTearDown(tester.platformDispatcher.clearLocaleTestValue);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final reset = purpose == VerificationCodePurpose.passwordReset;
        final repository = MockAuthRepository();
        final gateway = _RetryCaptcha()..calls = 1;
        final account = (
          phone: phone,
          value: phone ? '+8613800138000' : 'user@example.org',
        );
        var now = DateTime.utc(2026);
        final history = VerificationHistory(now: () => now);

        if (reset) {
          when(
            () => repository.sendPasswordResetCode(
              account: account,
              captchaToken: _RetryCaptcha.proof,
            ),
          ).thenAnswer((_) async {});
          when(
            () => repository.resetPassword(
              account: account,
              password: 'abcdef',
              code: '111111',
            ),
          ).thenThrow(
            AppFailure.business(
              code: 40013,
              message: 'invalid',
              serviceKind: ServiceKind.user,
            ),
          );
          when(
            () => repository.resetPassword(
              account: account,
              password: 'abcdef',
              code: '222222',
            ),
          ).thenAnswer((_) async {});
        } else {
          when(
            () => repository.sendRegistrationCode(
              account: account,
              captchaToken: _RetryCaptcha.proof,
            ),
          ).thenAnswer((_) async {});
          when(
            () => repository.verifyRegistration(account, '111111'),
          ).thenAnswer((_) async => 'grant');
        }
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appConfigProvider.overrideWithValue(_config),
              sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
              authRepositoryProvider.overrideWithValue(repository),
              captchaConfigProvider.overrideWith(
                (ref) async => const CaptchaConfig(captchaId: 'web'),
              ),
              captchaGatewayProvider.overrideWithValue(gateway),
              verificationHistoryProvider(purpose).overrideWith((ref) {
                ref.onDispose(history.dispose);
                return history;
              }),
            ],
            child: const ThingConnectApp(),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(String label) async {
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
        }

        Future<void> enter(String label, String value) async {
          await tester.enterText(
            find.widgetWithText(TextFormField, label),
            value,
          );
          await tester.pump();
        }

        Future<void> open(bool recovery, {bool initial = false}) async {
          await tap(recovery ? '忘记密码？' : '注册');
          if (!recovery) await tester.tap(find.text('我已阅读并同意'));
          await tester.pumpAndSettle();

          await enter(
            '账号',
            initial
                ? (phone ? '13800138000' : 'User@Example.org')
                : account.value,
          );
        }

        await open(reset, initial: true);
        await tap(reset ? '获取验证码' : '发送验证码');
        expect(find.text('60s 后重试'), findsOneWidget);
        await tap(reset ? '返回登录' : '登录');
        await open(!reset);
        expect(find.text(!reset ? '获取验证码' : '发送验证码'), findsOneWidget);
        await tap(!reset ? '返回登录' : '登录');
        now = now.add(const Duration(seconds: 10));
        await open(reset);
        expect(find.text('50s 后重试'), findsOneWidget);
        await enter('验证码', '111111');
        if (!reset) {
          await tap('验证并继续');
          expect(find.text('更换账号 · ${account.masked}'), findsOneWidget);
          return;
        }
        await enter('密码', 'abcdef');
        await enter('确认密码', 'abcdef');
        Future<void> submit() async {
          await tester.tap(find.widgetWithText(FilledButton, '重置密码'));
          await tester.pumpAndSettle();
        }

        await submit();
        expect(find.text('验证码错误或已过期'), findsOneWidget);
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        now = now.add(const Duration(seconds: 51));
        for (final state in [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
        await tap('获取验证码');
        expect(find.text('验证码错误或已过期'), findsNothing);
        expect(
          find.textContaining(phone ? '请留意短信' : '验证码将发送至该邮箱'),
          findsOneWidget,
        );
        await enter('验证码', '222222');
        await submit();
        expect(find.text('注册'), findsOneWidget);
      });
    }
  }

  testWidgets('fills the device ID field from the scanner result', (
    tester,
  ) async {
    final repository = MockDeviceRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          deviceRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: BindDevicePage(scannerLauncher: (_) async => 'tirz00000009'),
        ),
      ),
    );

    await tester.tap(find.text('设备 ID 绑定'));
    await tester.pump();
    expect(find.byTooltip('扫描设备 ID'), findsOneWidget);

    await tester.tap(find.byTooltip('扫描设备 ID'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, '设备 ID'),
    );
    expect(field.controller?.text, 'TIRZ00000009');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '添加设备'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('shows login shell after restoring an empty session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_config),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          _captchaConfigOverride(),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('连接设备，随时相伴'), findsOneWidget);
    expect(find.text('小钛'), findsOneWidget);
    expect(find.byKey(const Key('auth-brand')), findsOneWidget);
    expect(find.text('用手机号'), findsNothing);
    expect(find.text('账号'), findsOneWidget);
    expect(find.text('密码'), findsOneWidget);

    final emailField = find.widgetWithText(TextFormField, '账号');
    await tester.tap(emailField);
    await tester.pump();
    expect(tester.state<FormFieldState<String>>(emailField).errorText, isNull);

    await tester.enterText(emailField, 'user');
    await tester.pump();
    expect(tester.state<FormFieldState<String>>(emailField).errorText, isNull);

    final passwordField = find.widgetWithText(TextFormField, '密码');
    await tester.tap(passwordField);
    await tester.pump();
    expect(tester.state<FormFieldState<String>>(emailField).errorText, isNull);
    expect(
      tester.state<FormFieldState<String>>(passwordField).errorText,
      isNull,
    );

    await tester.tap(find.text('我已阅读并同意'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pump();
    expect(find.text('请输入正确的邮箱地址'), findsOneWidget);
    expect(tester.state<FormFieldState<String>>(emailField).errorText, isNull);
    expect(
      tester.state<FormFieldState<String>>(passwordField).errorText,
      isNull,
    );

    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    expect(find.text('注册'), findsOneWidget);
    expect(find.text('发送验证码'), findsOneWidget);
    expect(find.text('验证码'), findsNothing);
    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('忘记密码？'));
    await tester.pumpAndSettle();
    expect(find.text('找回密码'), findsOneWidget);
    expect(find.text('重置密码'), findsOneWidget);
  });

  testWidgets('both legal documents load and return to the signed-out form', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(_config),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          _captchaConfigOverride(),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();
    for (final link in ['《用户协议》', '《隐私政策》']) {
      await tester.tap(find.text(link));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Markdown>(find.byType(Markdown)).data.trim(),
        isNotEmpty,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
    }
  });

  testWidgets('routes an authenticated session to devices', (tester) async {
    final deviceRepository = _deviceRepositoryWith(<DeviceSummary>[]);
    final store = InMemorySessionStore(
      credentials: const SessionCredentials(
        token: 'fixture',
        userId: 'fixture',
      ),
    );
    final auth = MockAuthRepository();
    when(() => auth.currentAccount()).thenAnswer(
      (_) async => authAccount(phone: false, input: 'user@example.org'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          authRepositoryProvider.overrideWithValue(auth),
          appConfigProvider.overrideWithValue(_config),
          _captchaConfigOverride(),
          sessionStoreProvider.overrideWithValue(store),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('我的设备'), findsOneWidget);
    expect(find.text('小钛'), findsOneWidget);
    expect(find.byKey(const Key('device-page-brand')), findsOneWidget);
    expect(find.text('添加第一台设备，开始使用小钛'), findsOneWidget);
    expect(find.text('添加设备'), findsOneWidget);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('user@example.org'), findsOneWidget);
    await tester.tap(find.text('修改密码'));
    await tester.pumpAndSettle();
    expect(find.text('重置密码'), findsOneWidget);
    await tester.tap(find.text('返回我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出登录'));
    await tester.pumpAndSettle();
    expect(find.text('确定退出登录'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('我的账号'), findsOneWidget);
    await tester.tap(find.text('设备'));
    await tester.pumpAndSettle();
    expect(find.text('我的设备'), findsOneWidget);
    expect(await store.read(), isNotNull);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出登录'));
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, '退出登录');
    expect(
      tester
          .widget<Material>(
            find.descendant(of: confirm, matching: find.byType(Material)).first,
          )
          .color,
      const Color(0xff07c160),
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(await store.read(), isNull);
    expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
  });

  for (final input in [
    'user@example.com',
    '13800138000@example.org',
    '13800138000',
    '+8613800138000',
  ]) {
    testWidgets('single field signs in with $input', (tester) async {
      final repository = MockAuthRepository();
      final deviceRepository = _deviceRepositoryWith(<DeviceSummary>[]);
      when(
        () => repository.signIn(
          account: input.contains('@')
              ? (phone: false, value: input)
              : (phone: true, value: '+8613800138000'),
          password: 'password',
          captchaToken: null,
        ),
      ).thenAnswer(
        (_) async => const SessionCredentials(token: 'jwt', userId: 'user-1'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            appConfigProvider.overrideWithValue(_config),
            sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
            authRepositoryProvider.overrideWithValue(repository),
            deviceRepositoryProvider.overrideWithValue(deviceRepository),
            _captchaConfigOverride(),
          ],
          child: const ThingConnectApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, '账号'), input);
      await tester.enterText(
        find.widgetWithText(TextFormField, '密码'),
        'password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '登录'));
      await tester.pumpAndSettle();
      expect(find.text('请先阅读并同意用户协议和隐私政策'), findsOneWidget);
      verifyZeroInteractions(repository);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我已阅读并同意'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '登录'));
      await tester.pumpAndSettle();

      expect(find.text('我的设备'), findsOneWidget);
      expect(find.text('添加第一台设备，开始使用小钛'), findsOneWidget);
    });
  }

  testWidgets('cancelled captcha blocks login until a successful retry', (
    tester,
  ) async {
    final repository = MockAuthRepository();
    final gateway = _RetryCaptcha();
    final deviceRepository = _deviceRepositoryWith(<DeviceSummary>[]);
    when(
      () => repository.signIn(
        account: (phone: false, value: 'user@example.com'),
        password: 'password',
        captchaToken: _RetryCaptcha.proof,
      ),
    ).thenAnswer(
      (_) async => const SessionCredentials(token: 'jwt', userId: 'user-1'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_config),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          authRepositoryProvider.overrideWithValue(repository),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
          captchaConfigProvider.overrideWith(
            (ref) async => const CaptchaConfig(captchaId: 'web'),
          ),
          captchaGatewayProvider.overrideWithValue(gateway),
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

    verifyZeroInteractions(repository);
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();
    expect(gateway.calls, 2);
    verify(
      () => repository.signIn(
        account: (phone: false, value: 'user@example.com'),
        password: 'password',
        captchaToken: _RetryCaptcha.proof,
      ),
    ).called(1);
    expect(find.text('我的设备'), findsOneWidget);
    expect(find.text('添加第一台设备，开始使用小钛'), findsOneWidget);
  });

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets(
      'device list handles a long name, tabs and rename errors at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = _deviceRepositoryWith([
          deviceFixture(deviceName: '家里书房靠窗的那台学习机器人'),
        ]);
        when(
          () => repository.renameDevice(
            deviceId: 'TIRZ00000001',
            deviceName: '书房设备',
          ),
        ).thenAnswer((_) async {});
        final auth = MockAuthRepository();
        var attempts = 0;
        when(() => auth.currentAccount()).thenAnswer((_) async {
          if (++attempts == 1) throw const FormatException();
          return authAccount(phone: true, input: '13800138000');
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appConfigProvider.overrideWithValue(_config),
              _captchaConfigOverride(),
              authRepositoryProvider.overrideWithValue(auth),
              sessionStoreProvider.overrideWithValue(
                InMemorySessionStore(
                  credentials: const SessionCredentials(
                    token: 'jwt',
                    userId: 'user-1',
                  ),
                ),
              ),
              deviceRepositoryProvider.overrideWithValue(repository),
              groupTalkRepositoryProvider.overrideWithValue(
                _groupTalkRepositoryWith(),
              ),
              agentRepositoryProvider.overrideWithValue(_agentRepositoryWith()),
            ],
            child: const ThingConnectApp(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('我的'));
        await tester.pumpAndSettle();
        expect(find.text('账号信息暂不可用'), findsOneWidget);
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        expect(find.text('13800138000'), findsOneWidget);
        await tester.tap(find.text('设备'));
        await tester.pumpAndSettle();
        verify(() => repository.getDevices()).called(1);
        await tester.tap(find.byTooltip('更多设备操作'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('修改设备名称'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '🌿' * 14);
        await tester.tap(find.text('保存名称'));
        await tester.pumpAndSettle();
        expect(find.text('设备名称最多 13 个字符'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '🌿' * 13);
        await tester.pump();
        expect(find.text('设备名称最多 13 个字符'), findsNothing);
        expect(find.text('13 / 13'), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('继续编辑'));
        await tester.pumpAndSettle();
        expect(find.text('🌿' * 13), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('放弃修改'));
        await tester.pumpAndSettle();
        verifyNever(
          () => repository.renameDevice(
            deviceId: any(named: 'deviceId'),
            deviceName: any(named: 'deviceName'),
          ),
        );
        expect(find.text('实时查看'), findsOneWidget);
        await tester.tap(find.byTooltip('更多设备操作'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('修改设备名称'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '书房设备');
        await tester.tap(find.text('保存名称'));
        await tester.pumpAndSettle();
        expect(find.text('设备名称已保存'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('renders device details and opens the bind flow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _deviceRepositoryWith(<DeviceSummary>[deviceFixture()]);
    final groupTalkRepository = _groupTalkRepositoryWith();
    final agentRepository = _agentRepositoryWith();
    when(
      repository.getQuota,
    ).thenAnswer((_) async => const DeviceQuota(quota: 0));
    when(() => repository.bindWithCode('123456')).thenAnswer(
      (_) async => const DeviceBindingResult(
        deviceId: 'TIRZ00000002',
        message: 'bind success',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_config),
          _captchaConfigOverride(),
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(
              credentials: const SessionCredentials(
                token: 'jwt',
                userId: 'user-1',
              ),
            ),
          ),
          deviceRepositoryProvider.overrideWithValue(repository),
          groupTalkRepositoryProvider.overrideWithValue(groupTalkRepository),
          agentRepositoryProvider.overrideWithValue(agentRepository),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('客厅学习机'), findsOneWidget);
    expect(find.textContaining('TIRZ00000001'), findsOneWidget);
    expect(find.text('在线'), findsOneWidget);
    expect(tester.widget<Text>(find.text('我的设备')).style?.fontSize, 18);
    expect(tester.widget<Text>(find.text('客厅学习机')).style?.fontSize, 16);
    expect(
      tester.widget<Text>(find.textContaining('TIRZ00000001')).style?.fontSize,
      12,
    );
    expect(tester.widget<Text>(find.text('在线')).style?.fontSize, 10);
    expect(
      tester.widget<Text>(find.text('在线')).style?.color,
      const Color(0xff087a41),
    );
    expect(AppColors.primary, const Color(0xFF07C160));
    expect(AppColors.success, const Color(0xFF087A41));
    expect(
      Theme.of(tester.element(find.text('我的设备'))).colorScheme.primary,
      AppColors.primary,
    );
    expect(find.text('视频'), findsNothing);
    expect(find.text('带屏'), findsNothing);
    expect(find.text('实时查看'), findsOneWidget);
    expect(
      tester.widget(find.byKey(const Key('device-live-action'))),
      isA<OutlinedButton>(),
    );
    expect(find.byKey(const Key('device-live-icon')), findsOneWidget);
    expect(find.text('角色：哲学家'), findsOneWidget);
    expect(find.text('（1 台）'), findsOneWidget);
    expect(find.text('多人对讲'), findsOneWidget);
    expect(find.byTooltip('扫一扫'), findsOneWidget);
    expect(find.text('AI 角色'), findsOneWidget);
    expect(find.text('AI 识别'), findsOneWidget);
    final headerActions = tester.getRect(
      find.byKey(const Key('device-header-actions')),
    );
    final deviceCard = tester.getRect(
      find.byKey(const ValueKey<String>('TIRZ00000001')),
    );
    expect(headerActions.right, closeTo(deviceCard.right, 1));

    final nameRow = tester.getRect(find.byKey(const Key('device-name-row')));
    final moreButton = tester.getRect(
      find.byKey(const Key('device-more-action')),
    );
    final idRow = tester.getRect(find.byKey(const Key('device-id-row')));
    final onlineStatus = tester.getRect(
      find.byKey(const Key('device-online-status')),
    );
    final agentSummary = tester.getRect(
      find.byKey(const Key('device-agent-summary')),
    );
    final recognition = tester.getRect(
      find.byKey(const Key('device-recognition-action')),
    );
    final liveAction = tester.getRect(
      find.byKey(const Key('device-live-action')),
    );
    final contactsAction = tester.getRect(
      find.byKey(const Key('device-contacts-action')),
    );
    final deviceVisual = tester.getRect(find.byKey(const Key('device-visual')));
    expect(deviceVisual.width, closeTo(44 * 390 / 375, 0.1));
    expect(deviceVisual.contains(onlineStatus.center), isTrue);
    expect(nameRow.bottom, lessThan(idRow.top));
    expect(moreButton.height, greaterThanOrEqualTo(44));
    expect(contactsAction.right, closeTo(moreButton.right, 1));
    expect(agentSummary.right, closeTo(recognition.left, 0.01));
    expect(recognition.right, closeTo(contactsAction.left, 0.01));
    expect(liveAction.height, 44);
    expect(agentSummary.height, 44);
    expect(agentSummary.top - liveAction.bottom, closeTo(11.4, 0.1));
    expect(
      tester
          .getSize(
            find
                .ancestor(of: find.text('我的'), matching: find.byType(InkWell))
                .first,
          )
          .height,
      49,
    );

    await tester.tap(find.byTooltip('更多设备操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('设备信息'));
    await tester.pumpAndSettle();
    expect(find.text('设备能力'), findsOneWidget);
    await tester.ensureVisible(find.text('关闭'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('添加设备'));
    await tester.pumpAndSettle();
    expect(find.text('设备额度已用尽，请联系管理员申请扩容'), findsOneWidget);
    expect(find.byType(BindDevicePage), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    when(
      repository.getQuota,
    ).thenAnswer((_) async => const DeviceQuota(quota: 1));
    await tester.tap(find.text('添加设备'));
    await tester.pumpAndSettle();
    expect(find.text('添加设备'), findsWidgets);
    expect(find.text('使用绑定码'), findsOneWidget);
    await tester.tap(find.text('设备 ID 绑定'));
    await tester.pump();
    expect(find.widgetWithText(TextField, '设备 ID'), findsOneWidget);
    expect(find.byTooltip('扫描设备 ID'), findsOneWidget);
    await tester.tap(find.text('使用绑定码'));
    await tester.pump();
    expect(find.byKey(const Key('bind-code')), findsOneWidget);
    expect(find.text('给已安装小钛固件的设备通电。'), findsNothing);
    expect(find.byKey(const Key('bind-digit-5')), findsOneWidget);
    await tester.tap(find.text('如何获取绑定码？'));
    await tester.pumpAndSettle();
    expect(find.text('给已安装小钛固件的设备通电。'), findsOneWidget);
    await tester.tap(find.text('如何获取绑定码？'));
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('bind-code'));
    expect(find.bySemanticsLabel('设备绑定码（6 位数字）'), findsOneWidget);
    final before = tester.view.physicalSize;
    final ratio = tester.view.devicePixelRatio;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    for (final width in [320.0, 390.0, 430.0]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byKey(const Key('bind-digit-5'))).right,
        lessThan(width),
      );
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.devicePixelRatio = ratio;
    tester.view.physicalSize = before;
    await tester.pumpAndSettle();
    await tester.enterText(input, '1 23-45x678');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, '123456');
    await tester.enterText(input, '12345');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '绑定设备'))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const Key('bind-code')), '123456');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '绑定设备'));
    await tester.pumpAndSettle();

    expect(find.text('绑定成功'), findsOneWidget);
    expect(find.textContaining('TIRZ00000002'), findsOneWidget);
  });

  testWidgets('opens contacts for the selected device card', (tester) async {
    final deviceRepository = _deviceRepositoryWith(<DeviceSummary>[
      deviceFixture(),
    ]);
    final contactRepository = MockContactRepository();
    final groupTalkRepository = _groupTalkRepositoryWith();
    final agentRepository = _agentRepositoryWith();
    when(
      () => contactRepository.getContacts('TIRZ00000001'),
    ).thenAnswer((_) async => <Contact>[]);
    when(
      () => contactRepository.getPendingContacts(),
    ).thenAnswer((_) async => <PendingContact>[]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_config),
          _captchaConfigOverride(),
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(
              credentials: const SessionCredentials(
                token: 'jwt',
                userId: 'user-1',
              ),
            ),
          ),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
          groupTalkRepositoryProvider.overrideWithValue(groupTalkRepository),
          agentRepositoryProvider.overrideWithValue(agentRepository),
          contactRepositoryProvider.overrideWithValue(contactRepository),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('联系人'));
    await tester.pumpAndSettle();

    expect(find.text('设备联系人'), findsOneWidget);
    expect(find.textContaining('客厅学习机'), findsOneWidget);
    expect(find.text('还没有联系人'), findsOneWidget);
    verify(() => contactRepository.getContacts('TIRZ00000001')).called(1);
  });

  testWidgets('opens group talk and refreshes the card summary on return', (
    tester,
  ) async {
    final deviceRepository = _deviceRepositoryWith(<DeviceSummary>[
      deviceFixture(),
    ]);
    final groupTalkRepository = _groupTalkRepositoryWith();
    final agentRepository = _agentRepositoryWith();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(_config),
          _captchaConfigOverride(),
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(
              credentials: const SessionCredentials(
                token: 'jwt',
                userId: 'user-1',
              ),
            ),
          ),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
          groupTalkRepositoryProvider.overrideWithValue(groupTalkRepository),
          agentRepositoryProvider.overrideWithValue(agentRepository),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('更多设备操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('device-group-talk-summary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group-talk-page')), findsOneWidget);
    expect(find.text('创建房间'), findsNWidgets(2));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('我的设备'), findsOneWidget);
    verify(() => groupTalkRepository.getSnapshot('TIRZ00000001')).called(3);
  });

  testWidgets('renders reusable empty and error states', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              Expanded(child: AppEmptyView(title: '没有内容')),
              Expanded(child: AppErrorView(message: '加载失败')),
            ],
          ),
        ),
      ),
    );

    expect(find.text('没有内容'), findsOneWidget);
    expect(find.text('加载失败'), findsOneWidget);
  });
}
