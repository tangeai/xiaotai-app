import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:tirtc_flutter/tirtc_flutter.dart';

enum RtcLogLevel { debug, info, warning, error }

typedef RtcLogDirectoryProvider = Future<Directory> Function();
typedef RtcLogFileSaver =
    Future<String?> Function(Uint8List bytes, String fileName);

abstract final class RtcLog {
  static final RtcLocalLogStore _localStore = RtcLocalLogStore();

  static void d(String tag, String message) {
    _write(RtcLogLevel.debug, tag, message);
  }

  static void i(String tag, String message) {
    _write(RtcLogLevel.info, tag, message);
  }

  static void w(String tag, String message) {
    _write(RtcLogLevel.warning, tag, message);
  }

  static void e(String tag, String message) {
    _write(RtcLogLevel.error, tag, message);
  }

  static Future<String?> export() => _localStore.export();

  static void _write(RtcLogLevel level, String tag, String message) {
    final safeTag = AppLogger.sanitize(tag).toString();
    final safeMessage = AppLogger.sanitize(message).toString();
    try {
      switch (level) {
        case RtcLogLevel.debug:
          TiRtcLogging.d(safeTag, safeMessage);
        case RtcLogLevel.info:
          TiRtcLogging.i(safeTag, safeMessage);
        case RtcLogLevel.warning:
          TiRtcLogging.w(safeTag, safeMessage);
        case RtcLogLevel.error:
          TiRtcLogging.e(safeTag, safeMessage);
      }
    } finally {
      unawaited(
        _localStore.write(level, safeTag, safeMessage).catchError((
          Object error,
          StackTrace stackTrace,
        ) {
          debugPrint('Unable to persist RTC application log: $error');
        }),
      );
    }
  }
}

class RtcLocalLogStore {
  RtcLocalLogStore({
    RtcLogDirectoryProvider? directoryProvider,
    RtcLogFileSaver? fileSaver,
    DateTime Function()? clock,
    this.maxFileBytes = 2 * 1024 * 1024,
  }) : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory,
       _fileSaver = fileSaver ?? _saveWithFilePicker,
       _clock = clock ?? DateTime.now;

  static const _directoryName = 'thingconnect/logs';
  static const _currentFileName = 'tirtc-app.log';
  static const _previousFileName = 'tirtc-app.previous.log';

  final RtcLogDirectoryProvider _directoryProvider;
  final RtcLogFileSaver _fileSaver;
  final DateTime Function() _clock;
  final int maxFileBytes;

  Future<void> _queue = Future<void>.value();
  Future<Directory>? _logDirectory;

  Future<void> write(RtcLogLevel level, String tag, String message) {
    final timestamp = _clock().toIso8601String();
    final line = '$timestamp [${_levelName(level)}] [$tag] $message\n';
    return _schedule(() => _append(line));
  }

  Future<String?> export() async {
    final bytes = await _schedule(_buildSnapshot);
    return _fileSaver(bytes, 'thingconnect-tirtc-${_fileStamp(_clock())}.log');
  }

  Future<T> _schedule<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _append(String line) async {
    final directory = await _resolveLogDirectory();
    final current = File('${directory.path}/$_currentFileName');
    final lineBytes = utf8.encode(line).length;
    if (await current.exists() &&
        await current.length() + lineBytes > maxFileBytes) {
      final previous = File('${directory.path}/$_previousFileName');
      if (await previous.exists()) {
        await previous.delete();
      }
      await current.rename(previous.path);
    }
    await current.writeAsString(line, mode: FileMode.append);
  }

  Future<Uint8List> _buildSnapshot() async {
    final directory = await _resolveLogDirectory();
    final buffer = StringBuffer()
      ..writeln('# XiaoTai.Chat TiRTC application log')
      ..writeln('# Contains application-side logs mirrored to TiRtcLogging.')
      ..writeln('# TiRTC SDK internal native logs are not included.')
      ..writeln('# Exported at ${_clock().toIso8601String()}');

    await _appendFile(
      buffer,
      File('${directory.path}/$_previousFileName'),
      'previous',
    );
    await _appendFile(
      buffer,
      File('${directory.path}/$_currentFileName'),
      'current',
    );
    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  Future<void> _appendFile(
    StringBuffer buffer,
    File file,
    String section,
  ) async {
    if (!await file.exists()) {
      return;
    }
    buffer
      ..writeln()
      ..writeln('# --- $section ---')
      ..write(await file.readAsString());
  }

  Future<Directory> _resolveLogDirectory() async {
    final existing = _logDirectory;
    if (existing != null) {
      return existing;
    }
    final pending = _createLogDirectory();
    _logDirectory = pending;
    try {
      return await pending;
    } on Object {
      if (identical(_logDirectory, pending)) {
        _logDirectory = null;
      }
      rethrow;
    }
  }

  Future<Directory> _createLogDirectory() async {
    final supportDirectory = await _directoryProvider();
    return Directory(
      '${supportDirectory.path}/$_directoryName',
    ).create(recursive: true);
  }

  static Future<String?> _saveWithFilePicker(Uint8List bytes, String fileName) {
    return FilePicker.platform.saveFile(
      dialogTitle: '保存 TiRTC 本地日志',
      fileName: fileName,
      bytes: bytes,
    );
  }

  static String _levelName(RtcLogLevel level) => switch (level) {
    RtcLogLevel.debug => 'DEBUG',
    RtcLogLevel.info => 'INFO',
    RtcLogLevel.warning => 'WARN',
    RtcLogLevel.error => 'ERROR',
  };

  static String _fileStamp(DateTime value) {
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${value.year}${twoDigits(value.month)}${twoDigits(value.day)}-'
        '${twoDigits(value.hour)}${twoDigits(value.minute)}'
        '${twoDigits(value.second)}';
  }
}
