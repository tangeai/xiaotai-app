import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/app/app_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppConfig', () {
    test('loads the bundled application configuration', () async {
      final config = await AppConfig.load();

      expect(config.apiBaseUri.toString(), 'https://xiaotai.chat');
      expect(config.httpLogEnabled, isTrue);
    });

    test('parses a valid configuration', () {
      final config = AppConfig.parse(
        apiBaseUrl: 'https://xiaotai.chat/',
        httpLogEnabled: true,
      );

      expect(config.apiBaseUri.toString(), 'https://xiaotai.chat');
      expect(config.httpLogEnabled, isTrue);
    });

    test('rejects a missing base URL with a readable message', () {
      expect(
        () => AppConfig.parse(apiBaseUrl: '', httpLogEnabled: false),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('apiBaseUrl is required'),
          ),
        ),
      );
    });

    test('rejects an invalid HTTP log setting', () {
      expect(
        () => AppConfig.fromJson(<String, dynamic>{
          'apiBaseUrl': 'https://example.com',
          'httpLogEnabled': 'yes',
        }),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('httpLogEnabled'),
          ),
        ),
      );
    });

    test('rejects credentials and query data in the base URL', () {
      expect(
        () => AppConfig.parse(
          apiBaseUrl: 'https://user:secret@example.com?token=value',
          httpLogEnabled: false,
        ),
        throwsFormatException,
      );
    });

    test('exposes only safe release diagnostics', () {
      final config = AppConfig.parse(
        apiBaseUrl: 'https://xiaotai.chat',
        httpLogEnabled: true,
      );

      expect(config.safeLogData, <String, Object?>{
        'api_base_url': 'https://xiaotai.chat',
        'http_log_enabled': true,
      });
    });
  });
}
