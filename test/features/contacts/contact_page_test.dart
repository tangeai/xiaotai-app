import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';
import 'package:thingconnect/features/contacts/contact_page.dart';
import 'package:thingconnect/features/contacts/contact_repository.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';

import '../../helpers/contact_fixtures.dart';
import '../../helpers/device_fixtures.dart';
import '../../helpers/mocks.dart';

void main() {
  testWidgets('renders pending, manual, auto, and VoIP permissions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final contactRepository = MockContactRepository();
    final deviceRepository = MockDeviceRepository();
    final contacts = <Contact>[
      contactFixture(id: 11, remark: '门铃'),
      contactFixture(
        id: 12,
        deviceId: 'TIRZ00000003',
        source: ContactSource.auto,
        remark: '',
        online: false,
      ),
      contactFixture(
        id: 13,
        deviceId: 'wx-open-id',
        type: ContactType.voip,
        source: ContactSource.voip,
        remark: '微信联系人',
        online: null,
        wxAppId: 'wx-app-id',
      ),
    ];
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(
      () => contactRepository.getContacts('TIRZ00000001'),
    ).thenAnswer((_) async => contacts);
    when(
      () => contactRepository.getPendingContacts(),
    ).thenAnswer((_) async => <PendingContact>[pendingContactFixture()]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          contactRepositoryProvider.overrideWithValue(contactRepository),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ContactPage(initialDeviceId: 'TIRZ00000001'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final previousSize = tester.view.physicalSize;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final width in [320.0, 390.0, 430.0]) {
      tester.view.physicalSize = Size(width, 844);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text('添加')).dy,
        greaterThan(tester.getTopLeft(find.text('全部')).dy),
      );
    }
    tester.view.physicalSize = previousSize;
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
    expect(find.text('设备联系人'), findsOneWidget);
    expect(find.text('添加'), findsOneWidget);
    expect(find.text('待审批'), findsOneWidget);
    expect(find.text('联系人'), findsOneWidget);
    expect(tester.widget<Text>(find.text('设备联系人')).style?.fontSize, 18);
    expect(tester.widget<Text>(find.text('当前设备')).style?.fontSize, 14);
    final contactSectionTitle = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is AppSectionHeader && widget.title == '联系人',
      ),
      matching: find.text('联系人'),
    );
    expect(tester.widget<Text>(contactSectionTitle).style?.fontSize, 14);
    expect(find.text('同账号'), findsOneWidget);
    expect(find.text('VoIP'), findsOneWidget);
    expect(find.byKey(const Key('contact-accept-20')), findsOneWidget);
    expect(find.byKey(const Key('contact-reject-20')), findsOneWidget);
    expect(find.byKey(const Key('contact-menu-11')), findsOneWidget);
    expect(find.byKey(const Key('contact-menu-12')), findsOneWidget);
    expect(find.byKey(const Key('contact-menu-13')), findsOneWidget);
    expect(find.text('ID: TIRZ00000002'), findsOneWidget);
    expect(find.byKey(const Key('contact-online-status-11')), findsOneWidget);
    expect(find.byKey(const Key('contact-online-status-13')), findsNothing);

    final nameRow = tester.getRect(
      find.byKey(const Key('contact-name-row-11')),
    );
    final moreButton = tester.getRect(find.byKey(const Key('contact-menu-11')));
    final idRow = tester.getRect(find.byKey(const Key('contact-id-row-11')));
    final onlineStatus = tester.getRect(
      find.byKey(const Key('contact-online-status-11')),
    );
    expect(moreButton.center.dy, closeTo(nameRow.center.dy, 1));
    expect(moreButton.right, closeTo(nameRow.right, 1));
    expect(onlineStatus.center.dy, closeTo(idRow.center.dy, 1));
    expect(onlineStatus.right, closeTo(idRow.right, 1));

    await tester.tap(find.text('我的设备'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contact-menu-11')), findsNothing);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '门铃');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contact-menu-12')), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
    expect(find.text('添加联系人'), findsOneWidget);
    expect(tester.widget<Text>(find.text('添加联系人')).style?.fontSize, 18);
    expect(find.byKey(const Key('contact-target-field')), findsOneWidget);
    Navigator.of(
      tester.element(find.byKey(const Key('contact-target-field'))),
    ).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('contact-menu-11')));
    await tester.pumpAndSettle();
    expect(find.text('修改备注'), findsOneWidget);
    expect(find.text('删除联系人'), findsOneWidget);
    await tester.tap(find.text('删除联系人'));
    await tester.pumpAndSettle();
    expect(find.text('删除联系人？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('修改备注'), findsOneWidget);
    Navigator.of(tester.element(find.text('修改备注'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('contact-menu-12')));
    await tester.pumpAndSettle();
    expect(find.text('修改备注'), findsOneWidget);
    expect(find.text('删除联系人'), findsNothing);
  });

  testWidgets('shows actionable errors for independently loaded lists', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final contactRepository = MockContactRepository();
    final deviceRepository = MockDeviceRepository();
    const failure = AppFailure(
      kind: FailureKind.parsing,
      message: '服务响应格式错误',
      serviceKind: ServiceKind.call,
    );
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(
      () => contactRepository.getContacts('TIRZ00000001'),
    ).thenThrow(failure);
    when(() => contactRepository.getPendingContacts()).thenThrow(failure);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          contactRepositoryProvider.overrideWithValue(contactRepository),
          deviceRepositoryProvider.overrideWithValue(deviceRepository),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ContactPage(initialDeviceId: 'TIRZ00000001'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('没有待审批的申请'), findsNothing);
    expect(find.text('还没有联系人'), findsNothing);
    expect(find.text('服务响应格式错误'), findsNWidgets(2));
    expect(find.text('重试'), findsNWidgets(2));
  });
}
