import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/devices/device_id_scanner_page.dart';

void main() {
  group('normalizeScannedDeviceId', () {
    test('trims and uppercases a valid scanned device ID', () {
      expect(normalizeScannedDeviceId('  tirz00000009\n'), 'TIRZ00000009');
    });

    test('rejects empty, malformed, and oversized scanned values', () {
      expect(normalizeScannedDeviceId(null), isNull);
      expect(normalizeScannedDeviceId(''), isNull);
      expect(normalizeScannedDeviceId('https://example.com/device/1'), isNull);
      expect(normalizeScannedDeviceId('A' * 65), isNull);
    });
  });
}
