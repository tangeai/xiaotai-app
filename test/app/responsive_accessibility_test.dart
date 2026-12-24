import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_repository.dart';

import '../helpers/device_fixtures.dart';
import '../helpers/in_memory_session_store.dart';
import '../helpers/mocks.dart';

void main() {
  final config = AppConfig(
    apiBaseUri: Uri.parse('https://example.com'),
    httpLogEnabled: false,
  );

  Override captchaOverride() {
    return captchaConfigProvider.overrideWith(
      (ref) async => const CaptchaConfig(captchaId: ''),
    );
  }

  void configureDisplay(
    WidgetTester tester, {
    required Size size,
    required double textScaleFactor,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScaleFactor;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('first launch opens registration and footer switches modes', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(config),
          sessionStoreProvider.overrideWithValue(
            InMemorySessionStore(returning: false),
          ),
          captchaOverride(),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('验证账号'), findsNothing);
    expect(find.text('发送验证码'), findsOneWidget);
    await tester.tap(find.text('已有账号？ 去登录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('去注册'));
    await tester.pumpAndSettle();
    expect(find.text('发送验证码'), findsOneWidget);
  });
  testWidgets('login remains usable on a compact screen with large text', (
    tester,
  ) async {
    configureDisplay(tester, size: const Size(320, 568), textScaleFactor: 1.4);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(config),
          sessionStoreProvider.overrideWithValue(InMemorySessionStore()),
          captchaOverride(),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('连接设备，随时相伴'), findsOneWidget);
    expect(find.text('小钛'), findsOneWidget);
    final brandBottom = tester
        .getBottomLeft(find.byKey(const Key('auth-brand')))
        .dy;
    final brandLeft = tester.getTopLeft(find.byKey(const Key('auth-brand'))).dx;
    final formTopLeft = tester.getTopLeft(find.byType(Form));
    expect(brandBottom, lessThan(formTopLeft.dy));
    expect(brandLeft, closeTo(formTopLeft.dx, 1));
    final brandText = tester.widget<Text>(find.text('小钛'));
    final pageTitle = tester.widget<Text>(find.text('连接设备，随时相伴'));
    expect(brandText.style?.fontSize, greaterThan(pageTitle.style!.fontSize!));
    expect(find.widgetWithText(TextFormField, '账号'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '密码'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '登录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'device page supports tablet layout and exposes button semantics',
    (tester) async {
      configureDisplay(
        tester,
        size: const Size(1024, 768),
        textScaleFactor: 1.3,
      );
      final repository = MockDeviceRepository();
      final groupTalkRepository = MockGroupTalkRepository();
      when(() => repository.getDevices()).thenAnswer(
        (_) async => <DeviceSummary>[
          deviceFixture(),
          deviceFixture(deviceId: 'TIRZ00000002', deviceName: '书房摄像头'),
        ],
      );
      when(() => groupTalkRepository.getSnapshot(any())).thenAnswer(
        (_) async => GroupTalkSnapshot.fromJson(const <String, Object?>{
          'online': true,
          'desired_state': 'left',
          'state': 'left',
        }),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            appConfigProvider.overrideWithValue(config),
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
            captchaOverride(),
          ],
          child: const ThingConnectApp(),
        ),
      );
      await tester.pumpAndSettle();
      final semantics = tester.ensureSemantics();

      expect(find.text('客厅学习机'), findsOneWidget);
      expect(find.text('书房摄像头'), findsOneWidget);
      expect(find.byKey(const Key('device-page-brand')), findsOneWidget);
      expect(find.text('我的'), findsOneWidget);
      expect(find.bySemanticsLabel('添加设备'), findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
