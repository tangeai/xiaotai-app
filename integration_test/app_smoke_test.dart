import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:thingconnect/app/app.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launches the application shell', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appConfigProvider.overrideWithValue(
            AppConfig(
              apiBaseUri: Uri.parse('https://example.com'),
              httpLogEnabled: false,
            ),
          ),
          sessionStoreProvider.overrideWithValue(_EmptySessionStore()),
          captchaConfigProvider.overrideWith(
            (ref) async => const CaptchaConfig(captchaId: ''),
          ),
        ],
        child: const ThingConnectApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('连接设备，随时相伴'), findsOneWidget);
    expect(find.text('小钛'), findsOneWidget);
  });
}

class _EmptySessionStore implements SessionStore {
  @override
  Future<bool> hasSignedIn() async => false;
  @override
  Future<void> clear() async {}

  @override
  Future<SessionCredentials?> read() async => null;

  @override
  Future<void> write(SessionCredentials credentials) async {}
}
