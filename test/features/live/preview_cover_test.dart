import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/rtc/rtc_runtime.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/core/rtc/tirtc_session.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/live/live_page.dart';

import '../../helpers/fake_rtc_session.dart';
import '../../helpers/mocks.dart';

class _GridSession extends FakeRtcSession {
  @override
  Widget buildVideoView() =>
      const CustomPaint(key: Key('grid'), painter: _Grid());
}

class _Grid extends CustomPainter {
  const _Grid();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.blue);
    final line = Paint()
      ..color = Colors.blue.shade700
      ..strokeWidth = 3;
    for (double x = 0; x < size.width; x += 100) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (double y = 0; y < size.height; y += 100) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    canvas.drawCircle(
      size.center(Offset.zero),
      80,
      Paint()..color = Colors.yellow,
    );
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

void main() {
  for (final screen in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(820, 1080),
  ]) {
    for (final rotation in [0, 90, 180, 270]) {
      testWidgets('cover and stable video $screen rotation $rotation', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = screen;
        tester.view.padding = FakeViewPadding(
          top: screen.width == 320 ? 0 : 48,
          bottom: 20,
        );
        addTearDown(tester.view.reset);
        final repo = MockDeviceRepository();
        when(() => repo.getRtcToken('fixture')).thenAnswer(
          (_) async => RtcToken(
            appId: 'fixture',
            token: 'fixture',
            endpoint: null,
            inCall: false,
            streamProfile: StreamProfile(
              cameraRotation: rotation,
              aspectRatio: 1,
              horizontalMirror: true,
              verticalMirror: false,
              objectFit: 'fill',
            ),
            controls: const {
              'center': {
                'visible': true,
                'field': 'button',
                'label': 'A',
                'mode': 'click',
                'value': 'go',
              },
            },
          ),
        );
        final session = _GridSession();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              deviceRepositoryProvider.overrideWithValue(repo),
              rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
              rtcSessionFactoryProvider.overrideWithValue(
                _SingleSessionFactory(session),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              initialRoute: '/live',
              routes: {
                '/': (_) => const SizedBox(),
                '/live': (_) => const LivePage(deviceId: 'fixture'),
              },
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(rotation == 90 ? 1.6 : 1),
                ),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        final grid = find.byKey(const Key('grid'));
        final element = tester.element(grid);
        final stage = find.byKey(const Key('live-video-stage'));
        for (final ratio in [16 / 9, 9 / 16]) {
          session.emit(
            RtcSessionState(
              phase: RtcSessionPhase.connected,
              videoRendering: true,
              videoAspectRatio: ratio,
            ),
          );
          await tester.pumpAndSettle();
          final r = tester.getRect(stage);
          final bar = find.byType(AppBar);
          final nav = tester.getRect(bar);
          expect(
            tester.widget<AppBar>(bar).backgroundColor,
            const Color(0xfff4f6f5),
          );
          expect(tester.widget<AppBar>(bar).foregroundColor, AppColors.ink);
          expect(nav.top, 0);
          expect(
            nav.bottom,
            tester.view.padding.top + AppTheme.light.appBarTheme.toolbarHeight!,
          );
          expect(r.topLeft, nav.bottomLeft);
          expect(tester.getTopLeft(find.text('LIVE')).dy, greaterThan(r.top));
          expect(
            tester.getBottomRight(find.text('LIVE')).dy,
            lessThan(r.bottom),
          );
          expect(find.byType(BackButton).hitTestable(), findsOneWidget);
          expect(find.byTooltip('更多').hitTestable(), findsOneWidget);
          expect(
            find.descendant(of: bar, matching: find.text('已连接')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: bar, matching: find.text('fixture')),
            findsOneWidget,
          );
          expect(r.width, screen.width);
          final fitted = tester.widget<FittedBox>(
            find.ancestor(of: grid, matching: find.byType(FittedBox)).first,
          );
          expect(fitted.fit, BoxFit.cover);
          expect(fitted.clipBehavior, Clip.hardEdge);
          final panel = find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_LiveControlPanel',
          );
          expect(r.bottom, closeTo(tester.getTopLeft(panel).dy, .001));
          expect(
            r.bottom,
            lessThanOrEqualTo(
              tester
                  .getTopLeft(find.byKey(const Key('live-talkback-control')))
                  .dy,
            ),
          );
          expect(
            tester.getTopLeft(find.byTooltip('更多')).dy,
            greaterThanOrEqualTo(tester.view.padding.top),
          );
          final box = tester.renderObject<RenderBox>(grid);
          expect(box.size.aspectRatio, closeTo(ratio, 0.0001));
          final mid = box.size.center(Offset.zero);
          final origin = box.localToGlobal(mid);
          final radiusX =
              (box.localToGlobal(mid + const Offset(80, 0)) - origin).distance;
          final radiusY =
              (box.localToGlobal(mid + const Offset(0, 80)) - origin).distance;
          expect(radiusX, closeTo(radiusY, 0.001));
          expect((origin - r.center).distance, lessThan(0.001));
          for (final edge in [
            r.topLeft,
            r.topRight,
            r.bottomLeft,
            r.bottomRight,
          ]) {
            expect(
              (Offset.zero & box.size)
                  .inflate(.01)
                  .contains(box.globalToLocal(edge)),
              isTrue,
            );
          }
          await tester.tap(find.text('收起控制'));
          await tester.pumpAndSettle();
          expect(tester.getSize(stage).aspectRatio, closeTo(.75, .001));
          expect(
            tester.getTopLeft(stage).dy,
            greaterThanOrEqualTo(
              tester.view.padding.top +
                  AppTheme.light.appBarTheme.toolbarHeight!,
            ),
          );
          expect(tester.element(grid), same(element));
          await tester.tap(find.text('展开控制'));
          await tester.pumpAndSettle();
          expect(tester.element(grid), same(element));
          expect(tester.getRect(stage), r);
        }
        await tester.tap(find.byTooltip('更多'));
        await tester.pumpAndSettle();
        expect(find.text('连接诊断'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        tester.view.physicalSize = const Size(844, 390);
        await tester.pumpAndSettle();
        expect(tester.getSize(stage).aspectRatio, closeTo(.75, .001));
        expect(tester.element(grid), same(element));
        expect(session.calls.where((v) => v == 'start').length, 1);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(stage, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _FakeRuntime implements RtcRuntime {
  var uploadCalls = 0;
  var exportCalls = 0;

  @override
  Future<void> ensureInitialized({required String appId}) async {}

  @override
  Future<RtcLogExportResult> exportAppLogs() async {
    exportCalls += 1;
    return (saved: true, path: '/tmp/thingconnect-tirtc.log');
  }

  @override
  Future<RtcLogUploadResult> uploadLogs() async {
    uploadCalls += 1;
    return (code: 0, logId: 'sdk-log-1');
  }
}

class _SingleSessionFactory implements RtcSessionFactory {
  _SingleSessionFactory(this.session);

  final RtcSession session;

  @override
  RtcSession create() => session;
}
