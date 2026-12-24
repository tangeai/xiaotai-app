import 'package:thingconnect/features/contacts/contact_models.dart';

Contact contactFixture({
  int id = 10,
  String deviceId = 'TIRZ00000002',
  ContactType type = ContactType.device,
  ContactSource source = ContactSource.manual,
  String remark = '门铃',
  bool? online = true,
  String? wxAppId,
}) {
  return Contact(
    id: id,
    deviceId: deviceId,
    type: type,
    remark: remark,
    source: source,
    online: online,
    wxOpenId: type == ContactType.voip ? deviceId : null,
    wxAppId: wxAppId,
    wxModelId: type == ContactType.voip ? 'model-1' : null,
  );
}

PendingContact pendingContactFixture({
  int id = 20,
  String initiatorDevice = 'TIRZ00000003',
  String targetDevice = 'TIRZ00000001',
}) {
  return PendingContact(
    id: id,
    type: ContactType.device,
    initiatorDevice: initiatorDevice,
    targetDevice: targetDevice,
    createdAt: DateTime(2026, 8, 21, 12),
  );
}
