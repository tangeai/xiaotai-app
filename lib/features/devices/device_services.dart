import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/devices/device_models.dart';

typedef Json = Map<String, Object?>;
Json object(Object? data) => Json.from(data as Map);
List<Json> rows(Object? data) => (data as List).map(object).toList();
String segment(Object? id) {
  if (id is! String || id.isEmpty || id == '.' || id == '..') {
    throw const FormatException();
  }
  return Uri.encodeComponent(id);
}

String? scannedId(String? raw) {
  if (raw == null) return null;
  final match = RegExp(
    r'[?&](?:device_id|deviceid|sn|id)=([^&#]+)',
    caseSensitive: false,
  ).firstMatch(raw);
  try {
    final value = (match == null ? raw : Uri.decodeComponent(match[1]!))
        .trim()
        .toUpperCase();
    return RegExp(r'^[A-Z0-9_-]{4,64}$').hasMatch(value) ? value : null;
  } on ArgumentError {
    return null;
  } on FormatException {
    return null;
  }
}

const sharesPath = '/v1/user/device/shares';
const recordsPath = '/v1/recognition/records';
String recognitionPath(String device) =>
    '/v1/recognition/devices/${segment(device)}/config';
final _invitePattern = RegExp(r'^[A-Za-z0-9_-]{42}[AEIMQUYcgkosw048]$');
String? invitationToken(String? input, String origin) {
  for (final route in ['/device-share#', '/device-share/qr/open#']) {
    final prefix = origin + route;
    final text = input?.trim() ?? '';
    if (text.startsWith(prefix)) {
      final token = text.substring(prefix.length);
      if (_invitePattern.hasMatch(token)) return token;
    }
  }
  return null;
}

String operationFailure(Object error) =>
    switch (error is AppFailure ? error.businessCode : null) {
      40300 => '没有操作权限，请确认设备归属或分享状态',
      40401 => '邀请或分享已失效，请刷新或重新扫码',
      409 => '已收到该设备，请刷新设备列表',
      40901 => '配置已更新，请重新加载后再试',
      41000 => '提醒已过期',
      429 => '操作过于频繁，请稍后再试',
      _ => '操作失败，请检查网络后重试',
    };

final deviceServicesProvider = Provider(
  (ref) => DeviceServices(ref.watch(apiClientProvider)),
);

class DeviceServices {
  const DeviceServices(this.api);
  final ApiClient api;
  Future<Json> read(
    String path, {
    Json? query,
    Map<String, String>? headers,
  }) async => (await api.get(
    path,
    serviceKind: path.startsWith("/v1/ai/") ? ServiceKind.ai : ServiceKind.user,
    decode: object,
    queryParameters: query,
    headers: headers,
  )).data;
  Future<List<Json>> list(String path, {Json? query}) async => (await api.get(
    path,
    serviceKind: path.startsWith("/v1/ai/") ? ServiceKind.ai : ServiceKind.user,
    decode: rows,
    queryParameters: query,
  )).data;
  Future<List<DeviceSummary>> shared({void Function()? onInvalid}) async =>
      (await api.get(
        sharesPath,
        serviceKind: ServiceKind.user,
        decode: (data) => DeviceSummary.decodeList(
          data,
          received: true,
          onInvalid: onInvalid,
        ),
      )).data;
  Future<Json> invite(String id) async {
    final value = (await api.post(
      '$sharesPath/invites',
      serviceKind: ServiceKind.user,
      decode: object,
      data: {'device_id': id},
    )).data;
    if (!_invitePattern.hasMatch(value['token'] as String) ||
        value['expires_at'] is! int) {
      throw const FormatException();
    }
    return value;
  }

  Future<void> claim(String token) async {
    if (!_invitePattern.hasMatch(token)) throw const FormatException();
    await api.post<void>(
      '$sharesPath/claim',
      serviceKind: ServiceKind.user,
      decode: (_) {},
      data: {'token': token},
    );
  }

  Future<void> removeShare(
    String id, {
    required bool received,
    bool claimed = false,
  }) async {
    final category = received
        ? 'received'
        : claimed
        ? 'grants'
        : 'invites';
    try {
      await api.delete<void>(
        '$sharesPath/$category/${segment(id)}',
        serviceKind: ServiceKind.user,
        decode: (_) {},
      );
    } on AppFailure catch (e) {
      if (e.businessCode != 40401) rethrow;
    }
  }

  Future<Json> saveRecognition(
    String id,
    List<Json> selected,
    int revision,
  ) async {
    if (selected.length > 8 ||
        selected.map((x) => x['scheme_id']).toSet().length != selected.length) {
      throw const FormatException();
    }
    return (await api.put(
      recognitionPath(id),
      serviceKind: ServiceKind.ai,
      decode: object,
      data: {
        'expected_revision': revision,
        'enabled': selected.isNotEmpty,
        'schemes': [
          for (final item in selected)
            {
              'scheme_id': item['scheme_id'] as String,
              'scheme_version': item['scheme_version'] as int,
            },
        ],
      },
    )).data;
  }

  String historyPath(String id) => '/v1/ai/device/${segment(id)}/conversations';
  Map<String, String> reference(Json entry) => {
    'X-Conversation-Reference': entry['reference'] as String,
  };
  Future<Json> messages(String id, Json entry) => read(
    '${historyPath(id)}/${segment(entry['id'])}',
    headers: reference(entry),
  );
  Future<void> deleteConversation(String id, Json entry) async {
    await api.delete<void>(
      '${historyPath(id)}/${segment(entry['id'])}',
      headers: reference(entry),
      serviceKind: ServiceKind.ai,
      decode: (_) {},
    );
  }
}

// Match the mini-program's binary thresholds, local time and Unix seconds.
String recordBytes(Object? bytes) {
  if (bytes is! num || bytes <= 0 || !bytes.isFinite) return '';
  if (bytes >= 1048576) return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '$bytes B';
}

String _pad(int n) => n.toString().padLeft(2, '0');
String recordClock(int milliseconds) {
  final seconds = milliseconds < 0 ? 0 : milliseconds ~/ 1000;
  return [
    if (seconds >= 3600) _pad(seconds ~/ 3600),
    _pad(seconds ~/ 60 % 60),
    _pad(seconds % 60),
  ].join(':');
}

String recordStamp(Object? raw, {bool history = false}) {
  final missing = history ? '时间未知' : '—';
  if (raw == null || raw == '' || raw == 0) return missing;
  final date = switch (raw) {
    final String value => DateTime.tryParse(value)?.toLocal(),
    final num value when value.abs() <= 8640000000000 =>
      DateTime.fromMillisecondsSinceEpoch((value * 1000).truncate()),
    _ => null,
  };
  if (date == null) return history ? missing : raw.toString();
  return '${date.year}-${_pad(date.month)}-${_pad(date.day)} ${_pad(date.hour)}:${_pad(date.minute)}:${_pad(date.second)}';
}

String historyStamp(Object? raw) => recordStamp(raw, history: true);
