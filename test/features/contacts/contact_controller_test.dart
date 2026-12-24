import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/contacts/contact_controller.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';
import 'package:thingconnect/features/devices/device_models.dart';

import '../../helpers/contact_fixtures.dart';
import '../../helpers/device_fixtures.dart';
import '../../helpers/mocks.dart';

void main() {
  late MockContactRepository contactRepository;
  late MockDeviceRepository deviceRepository;

  setUp(() {
    contactRepository = MockContactRepository();
    deviceRepository = MockDeviceRepository();
  });

  ContactController createController({
    List<Contact>? contacts,
    List<PendingContact>? pending,
  }) {
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(
      () => contactRepository.getContacts('TIRZ00000001'),
    ).thenAnswer((_) async => contacts ?? <Contact>[contactFixture()]);
    when(
      () => contactRepository.getPendingContacts(),
    ).thenAnswer((_) async => pending ?? <PendingContact>[]);
    return ContactController(
      contactRepository: contactRepository,
      deviceRepository: deviceRepository,
      initialDeviceId: 'TIRZ00000001',
    );
  }

  test(
    'guest cannot request, approve, delete or modify VoIP contacts',
    () async {
      final device = DeviceSummary.fromJson({
        'device_id': 'DEMO',
        'device_name': '示例',
        'status': 1,
        'share_id': 'share',
      });
      when(
        () => deviceRepository.getDevices(),
      ).thenAnswer((_) async => [device]);
      when(
        () => contactRepository.getContacts('DEMO'),
      ).thenAnswer((_) async => []);
      final c = ContactController(
        contactRepository: contactRepository,
        deviceRepository: deviceRepository,
        initialDeviceId: 'DEMO',
      );
      addTearDown(c.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.guest, isTrue);
      expect(await c.requestContact('other'), isNull);
      expect(
        await c.respondToRequest(
          pendingContactFixture(),
          ContactResponseAction.accept,
        ),
        isFalse,
      );
      expect(await c.deleteContact(contactFixture()), isFalse);
      expect(
        await c.updateRemark(contactFixture(type: ContactType.voip), '测试'),
        isFalse,
      );
      verifyNever(() => contactRepository.getPendingContacts());
    },
  );
  test('pending failure does not hide successfully loaded contacts', () async {
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture()]);
    when(
      () => contactRepository.getContacts('TIRZ00000001'),
    ).thenAnswer((_) async => <Contact>[contactFixture()]);
    when(() => contactRepository.getPendingContacts()).thenThrow(
      AppFailure.business(
        code: 50000,
        message: '待审批服务不可用',
        serviceKind: ServiceKind.call,
      ),
    );

    final controller = ContactController(
      contactRepository: contactRepository,
      deviceRepository: deviceRepository,
      initialDeviceId: 'TIRZ00000001',
    );
    await _flush();

    expect(controller.state.contacts, hasLength(1));
    expect(controller.state.contactsError, isNull);
    expect(controller.state.pendingContacts, isNull);
    expect(controller.state.pendingError, '待审批服务不可用');
    controller.dispose();
  });

  test('switching devices reloads contacts but not pending', () async {
    final secondDevice = deviceFixture(
      deviceId: 'TIRZ00000002',
      deviceName: '书房设备',
    );
    when(
      () => deviceRepository.getDevices(),
    ).thenAnswer((_) async => <DeviceSummary>[deviceFixture(), secondDevice]);
    when(
      () => contactRepository.getContacts('TIRZ00000001'),
    ).thenAnswer((_) async => <Contact>[contactFixture()]);
    when(() => contactRepository.getContacts('TIRZ00000002')).thenAnswer(
      (_) async => <Contact>[contactFixture(id: 12, deviceId: 'TIRZ00000004')],
    );
    when(
      () => contactRepository.getPendingContacts(),
    ).thenAnswer((_) async => <PendingContact>[]);
    final controller = ContactController(
      contactRepository: contactRepository,
      deviceRepository: deviceRepository,
      initialDeviceId: 'TIRZ00000001',
    );
    await _flush();

    await controller.selectDevice('TIRZ00000002');

    expect(controller.state.selectedDeviceId, 'TIRZ00000002');
    expect(controller.state.contacts?.single.deviceId, 'TIRZ00000004');
    verify(() => contactRepository.getPendingContacts()).called(1);
    controller.dispose();
  });

  test('blocks self requests and reports accepted requests', () async {
    final controller = createController();
    await _flush();
    when(
      () => contactRepository.requestContact(
        deviceId: 'TIRZ00000001',
        targetDeviceId: 'TIRZ00000002',
      ),
    ).thenAnswer(
      (_) async => const ContactRequestResult(
        status: ContactRequestStatus.accepted,
        source: ContactSource.auto,
      ),
    );

    expect(await controller.requestContact('tirz00000001'), isNull);
    expect(controller.actionError, '不能添加自己为联系人');
    verifyNever(
      () => contactRepository.requestContact(
        deviceId: 'TIRZ00000001',
        targetDeviceId: 'tirz00000001',
      ),
    );

    final result = await controller.requestContact('TIRZ00000002');
    expect(result?.status, ContactRequestStatus.accepted);
    verify(
      () => contactRepository.requestContact(
        deviceId: 'TIRZ00000001',
        targetDeviceId: 'TIRZ00000002',
      ),
    ).called(1);
    verify(() => contactRepository.getContacts('TIRZ00000001')).called(2);
    verify(() => contactRepository.getPendingContacts()).called(2);
    controller.dispose();
  });

  test('respond, remark, and manual delete refresh both sections', () async {
    final manual = contactFixture();
    final pending = pendingContactFixture();
    final controller = createController(
      contacts: <Contact>[manual],
      pending: <PendingContact>[pending],
    );
    await _flush();
    when(
      () => contactRepository.respondToRequest(
        id: pending.id,
        action: ContactResponseAction.accept,
      ),
    ).thenAnswer((_) async => const ContactResponseResult(status: 'accepted'));
    when(
      () => contactRepository.updateRemark(
        deviceId: 'TIRZ00000001',
        peerId: manual.deviceId,
        remark: '',
      ),
    ).thenAnswer((_) async {});
    when(
      () => contactRepository.deleteContact(manual),
    ).thenAnswer((_) async {});

    expect(
      await controller.respondToRequest(pending, ContactResponseAction.accept),
      isTrue,
    );
    expect(await controller.updateRemark(manual, ''), isTrue);
    expect(await controller.deleteContact(manual), isTrue);

    verify(
      () => contactRepository.respondToRequest(
        id: pending.id,
        action: ContactResponseAction.accept,
      ),
    ).called(1);
    verify(
      () => contactRepository.updateRemark(
        deviceId: 'TIRZ00000001',
        peerId: manual.deviceId,
        remark: '',
      ),
    ).called(1);
    verify(() => contactRepository.deleteContact(manual)).called(1);
    verify(() => contactRepository.getContacts('TIRZ00000001')).called(4);
    verify(() => contactRepository.getPendingContacts()).called(4);
    controller.dispose();
  });

  test('rejects long remarks and protected deletes locally', () async {
    final auto = contactFixture(source: ContactSource.auto);
    final controller = createController(contacts: <Contact>[auto]);
    await _flush();

    final longRemark = List<String>.filled(65, '名').join();
    expect(await controller.updateRemark(auto, longRemark), isFalse);
    expect(controller.actionError, '备注最多 64 个字符');
    expect(await controller.deleteContact(auto), isFalse);
    expect(controller.actionError, contains('受保护'));
    verifyNever(() => contactRepository.deleteContact(auto));
    controller.dispose();
  });
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}
