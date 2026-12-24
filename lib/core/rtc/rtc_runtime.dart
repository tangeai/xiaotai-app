import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/core/rtc/rtc_logger.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:tirtc_flutter/tirtc_flutter.dart';

const _tiRtcLogTag = 'thingconnect_flutter';

typedef RtcLogUploadResult = ({int code, String? logId});
typedef RtcLogExportResult = ({bool saved, String? path});

abstract interface class RtcRuntime {
  Future<void> ensureInitialized({required String appId});

  Future<RtcLogUploadResult> uploadLogs();

  Future<RtcLogExportResult> exportAppLogs();
}

abstract interface class RtcRuntimeAdapter {
  Future<int> initialize({
    required String appId,
    required bool consoleLogEnabled,
  });

  String errorToString(int code);
}

class TiRtcRuntimeAdapter implements RtcRuntimeAdapter {
  const TiRtcRuntimeAdapter();

  @override
  Future<int> initialize({
    required String appId,
    required bool consoleLogEnabled,
  }) async {
    RtcLog.i(
      _tiRtcLogTag,
      'event=runtime_initialize_requested '
      'console_log_enabled=$consoleLogEnabled',
    );
    late final int code;
    try {
      code = await TiRtc.init(
        TiRtcInitOptions(appId: appId, consoleLogEnabled: consoleLogEnabled),
      );
    } on Object {
      RtcLog.e(_tiRtcLogTag, 'event=runtime_initialize_exception');
      rethrow;
    }
    if (code == 0) {
      RtcLog.i(_tiRtcLogTag, 'event=runtime_initialized');
    } else {
      RtcLog.w(
        _tiRtcLogTag,
        'event=runtime_initialize_failed code=$code '
        'native_error=${TiRtc.errorToString(code)}',
      );
    }
    return code;
  }

  @override
  String errorToString(int code) => TiRtc.errorToString(code);
}

class TiRtcRuntime implements RtcRuntime {
  TiRtcRuntime(this._adapter, {this.consoleLogEnabled = kDebugMode});

  final RtcRuntimeAdapter _adapter;
  final bool consoleLogEnabled;

  String? _initializedAppId;
  String? _pendingAppId;
  Future<void>? _initialization;

  @override
  Future<void> ensureInitialized({required String appId}) {
    final normalizedAppId = appId.trim();
    if (normalizedAppId.isEmpty) {
      RtcLog.e(
        _tiRtcLogTag,
        'event=runtime_initialize_rejected reason=empty_app_id',
      );
      return Future<void>.error(
        const RtcException(
          stage: 'initialize',
          message: 'RTC App ID 为空，无法初始化实时服务',
        ),
      );
    }

    final initializedAppId = _initializedAppId;
    if (initializedAppId != null) {
      if (initializedAppId == normalizedAppId) {
        RtcLog.i(_tiRtcLogTag, 'event=runtime_reused');
        return Future<void>.value();
      }
      RtcLog.e(
        _tiRtcLogTag,
        'event=runtime_initialize_rejected reason=configuration_mismatch',
      );
      return Future<void>.error(_configurationMismatch());
    }

    final initialization = _initialization;
    if (initialization != null) {
      if (_pendingAppId == normalizedAppId) {
        RtcLog.i(_tiRtcLogTag, 'event=runtime_initialize_joined');
        return initialization;
      }
      RtcLog.e(
        _tiRtcLogTag,
        'event=runtime_initialize_rejected '
        'reason=pending_configuration_mismatch',
      );
      return Future<void>.error(_configurationMismatch());
    }

    _pendingAppId = normalizedAppId;
    final future = _initialize(normalizedAppId);
    _initialization = future;
    return future;
  }

  @override
  Future<RtcLogUploadResult> uploadLogs() async {
    RtcLog.i(_tiRtcLogTag, 'event=log_upload_requested');
    try {
      final result = await TiRtcLogging.upload();
      if (result.code == 0 && (result.logId?.isNotEmpty ?? false)) {
        RtcLog.i(_tiRtcLogTag, 'event=log_upload_succeeded');
      } else {
        RtcLog.w(_tiRtcLogTag, 'event=log_upload_failed code=${result.code}');
      }
      return result;
    } on Object {
      RtcLog.e(_tiRtcLogTag, 'event=log_upload_exception');
      rethrow;
    }
  }

  @override
  Future<RtcLogExportResult> exportAppLogs() async {
    RtcLog.i(_tiRtcLogTag, 'event=local_log_export_requested');
    try {
      final path = await RtcLog.export();
      if (path == null) {
        RtcLog.i(_tiRtcLogTag, 'event=local_log_export_cancelled');
        return (saved: false, path: null);
      }
      RtcLog.i(_tiRtcLogTag, 'event=local_log_export_succeeded');
      return (saved: true, path: path);
    } on Object {
      RtcLog.e(_tiRtcLogTag, 'event=local_log_export_exception');
      rethrow;
    }
  }

  Future<void> _initialize(String appId) async {
    try {
      final code = await _adapter.initialize(
        appId: appId,
        consoleLogEnabled: consoleLogEnabled,
      );
      if (code != 0) {
        AppLogger.warning(
          'RTC runtime initialization failed',
          data: <String, Object?>{
            'error_code': code,
            'native_error': _adapter.errorToString(code),
          },
        );
        throw RtcException(
          stage: 'initialize',
          code: code,
          message: '实时服务初始化失败，请稍后重试',
        );
      }
      _initializedAppId = appId;
      AppLogger.info('RTC runtime initialized');
    } finally {
      _initialization = null;
      _pendingAppId = null;
    }
  }

  RtcException _configurationMismatch() {
    return const RtcException(
      stage: 'initialize',
      message: 'RTC 已使用其他应用配置初始化，请重启应用后重试',
    );
  }
}

final rtcRuntimeProvider = Provider<RtcRuntime>((ref) {
  return TiRtcRuntime(const TiRtcRuntimeAdapter());
});
