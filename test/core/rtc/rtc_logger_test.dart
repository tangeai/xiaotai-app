import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/rtc/rtc_logger.dart';

void main() {
  test('exports readable application logs in chronological order', () async {
    final directory = await Directory.systemTemp.createTemp('rtc-log-test-');
    addTearDown(() => directory.delete(recursive: true));
    Uint8List? exportedBytes;
    String? exportedFileName;
    final store = RtcLocalLogStore(
      directoryProvider: () async => directory,
      fileSaver: (bytes, fileName) async {
        exportedBytes = bytes;
        exportedFileName = fileName;
        return '/saved/$fileName';
      },
      clock: () => DateTime(2026, 8, 24, 18, 30, 45),
    );

    await store.write(
      RtcLogLevel.info,
      'thingconnect_flutter',
      'event=session_created session_id=1',
    );
    await store.write(
      RtcLogLevel.error,
      'thingconnect_flutter',
      'event=connect_failed error_code=6001',
    );

    final path = await store.export();
    final content = String.fromCharCodes(exportedBytes!);

    expect(path, '/saved/thingconnect-tirtc-20260824-183045.log');
    expect(exportedFileName, 'thingconnect-tirtc-20260824-183045.log');
    expect(
      content,
      contains('[INFO] [thingconnect_flutter] event=session_created'),
    );
    expect(
      content,
      contains('[ERROR] [thingconnect_flutter] event=connect_failed'),
    );
    expect(
      content.indexOf('event=session_created'),
      lessThan(content.indexOf('event=connect_failed')),
    );
    expect(
      content,
      contains('TiRTC SDK internal native logs are not included'),
    );
  });

  test('keeps one previous file when the current log rotates', () async {
    final directory = await Directory.systemTemp.createTemp('rtc-log-test-');
    addTearDown(() => directory.delete(recursive: true));
    Uint8List? exportedBytes;
    final store = RtcLocalLogStore(
      directoryProvider: () async => directory,
      fileSaver: (bytes, fileName) async {
        exportedBytes = bytes;
        return '/saved/$fileName';
      },
      clock: () => DateTime(2026, 8, 24),
      maxFileBytes: 100,
    );

    await store.write(RtcLogLevel.info, 'rtc', 'event=first ${'a' * 60}');
    await store.write(RtcLogLevel.info, 'rtc', 'event=second ${'b' * 60}');
    await store.export();
    final content = String.fromCharCodes(exportedBytes!);

    expect(content, contains('event=first'));
    expect(content, contains('event=second'));
    expect(content, contains('# --- previous ---'));
    expect(content, contains('# --- current ---'));
  });
}
