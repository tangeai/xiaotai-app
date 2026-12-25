import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/auth/captcha_gateway.dart';

class _Harness {
  ValueChanged<String>? receive;
  int taps = 0;
  final submissions = <String>[];

  Future<void> mount(WidgetTester tester, {String id = 'web'}) async {
    final gateway = WebViewCaptchaGateway(
      baseUri: Uri.parse('https://example.com'),
      viewBuilder: (callback) {
        receive = callback;
        return const Text('WebView');
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () async {
                    final proof = await gateway.verify(context, captchaId: id);
                    if (proof != null) submissions.add(proof.validate);
                  },
                  child: const Text('start'),
                ),
                TextButton(onPressed: () => taps++, child: const Text('page')),
              ],
            ),
          ),
        ),
      ),
    );
    await start(tester);
  }

  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.text('start'));
    await tester.pump();
  }

  void expectHidden() {
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('安全验证'), findsNothing);
    expect(find.byTooltip('关闭'), findsNothing);
    expect(find.byKey(const ValueKey('captcha-barrier')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('WebView'), findsNothing);
  }
}

const _ready = '{"type":"ready"}';
const _challenge = '{"type":"challenge"}';
const _success = '{"type":"success","validate":"ticket"}';

void main() {
  testWidgets(
    'iOS keeps the same painted view offscreen until challenge',
    (tester) async {
      final h = _Harness();
      await h.mount(tester);
      final view = find.text('WebView');
      final element = tester.element(view);
      final screen =
          Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
      h.receive!(_ready);
      await tester.pump();
      expect(tester.getSize(view).isEmpty, isFalse);
      expect(screen.overlaps(tester.getRect(view)), isFalse);
      expect(view.hitTestable(), findsNothing);
      expect(find.text('安全验证'), findsNothing);
      expect(find.byKey(const ValueKey('captcha-barrier')), findsNothing);
      await tester.tap(find.text('page'));
      expect(h.taps, 1);
      h.receive!(_challenge);
      await tester.pumpAndSettle();
      expect(tester.element(view), same(element));
      expect(view.hitTestable(), findsOneWidget);
      expect(find.text('安全验证'), findsOneWidget);
      h.receive!(_success);
      h.receive!(_success);
      await tester.pumpAndSettle();
      expect(h.submissions, ['ticket']);
      h.expectHidden();
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets(
    'iOS silent success keeps the dialog offscreen and submits once',
    (tester) async {
      final h = _Harness();
      await h.mount(tester);
      h.receive!(_ready);
      await tester.pump(const Duration(seconds: 30));
      expect(tester.getRect(find.byType(Dialog)).bottom, lessThanOrEqualTo(0));
      expect(find.byKey(const ValueKey('captcha-barrier')), findsNothing);
      await tester.tap(find.text('page'));
      expect(h.taps, 1);
      h.receive!(_success);
      h.receive!(_success);
      await tester.pumpAndSettle();
      h.expectHidden();
      expect(h.submissions, ['ticket']);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets('disabled verification creates no view', (tester) async {
    final h = _Harness();
    await h.mount(tester, id: '');
    expect(h.receive, isNull);
    h.expectHidden();
  });

  for (final delay in [Duration.zero, const Duration(seconds: 30)]) {
    testWidgets('silent success after $delay never blocks the page', (
      tester,
    ) async {
      final h = _Harness();
      await h.mount(tester);
      h.expectHidden();
      h.receive!(_ready);
      await tester.pump(delay);
      h.expectHidden();
      await tester.tap(find.text('page'));
      expect(h.taps, 1);
      h.receive!(_success);
      h.receive!(_success);
      await tester.pumpAndSettle();
      h.expectHidden();
      expect(h.submissions, ['ticket']);
    });
  }

  testWidgets(
    'only challenge presents UI, back cancels and retry is isolated',
    (tester) async {
      final h = _Harness();
      await h.mount(tester);
      h.receive!(_ready);
      h.receive!(_challenge);
      await tester.pumpAndSettle();
      expect(find.text('安全验证'), findsOneWidget);
      expect(find.text('WebView'), findsOneWidget);
      expect(find.byKey(const ValueKey('captcha-barrier')), findsOneWidget);
      final old = h.receive!;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      h.expectHidden();
      expect(h.submissions, isEmpty);
      await h.start(tester);
      old(_success);
      h.receive!(_ready);
      h.receive!(_challenge);
      await tester.pump();
      expect(h.submissions, isEmpty);
      h.receive!(_success);
      await tester.pumpAndSettle();
      h.expectHidden();
      expect(h.submissions, ['ticket']);
      expect(find.text('page'), findsOneWidget);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  for (final event in [
    '{"type":"error"}',
    '{"type":"success","validate":""}',
    'timeout',
  ]) {
    testWidgets('failure stays on the page: $event', (tester) async {
      final h = _Harness();
      await h.mount(tester);
      if (event == 'timeout') {
        h.receive!(_ready);
        await tester.pump(const Duration(minutes: 2));
      } else {
        h.receive!(event);
      }
      await tester.pumpAndSettle();
      h.expectHidden();
      expect(find.text('安全验证失败或超时，请重试'), findsOneWidget);
      expect(h.submissions, isEmpty);
    });
  }
}
