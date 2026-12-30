import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/live/control_editor.dart';
import 'package:thingconnect/features/live/hardware_controls.dart';

List<HardwareKey> mappings(String mode) =>
    HardwareKey.parse(controlFixture(mode));
Map<String, dynamic> controlFixture(String mode) => {
  'dpad': {
    'visible': true,
    'field': 'motion',
    'mode': mode,
    'values': {
      'up': 'north',
      'right': 'east',
      'left': 'west',
      'down': 'south',
      'stop': 'halt',
    },
  },
  'center': {
    'visible': true,
    'label': '复位',
    'field': 'center',
    'value': 'reset',
    'mode': 'click',
  },
  'keys': [
    for (int i = 1; i <= 7; i++)
      {
        'slot': 'k$i',
        'visible': true,
        'label': 'K$i',
        'field': 'k$i',
        'value': '1',
        'mode': 'click',
      },
  ],
};
void main() {
  for (final cancel in [false, true]) {
    testWidgets('K1–K7 concurrent holds stop independently (cancel=$cancel)', (
      tester,
    ) async {
      final config = controlFixture('hold');
      for (final key in config['keys']) {
        key['mode'] = 'hold';
      }
      final events = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HardwarePanel(
              keys: HardwareKey.parse(config),
              collapsed: false,
              enabled: true,
              send: (key, action) {
                events.add('${key.id}:$action');
                return true;
              },
            ),
          ),
        ),
      );
      Future<TestGesture> press(String key) => tester.startGesture(
        tester.getCenter(find.byKey(Key('hardware-$key'))),
      );
      List<String> expected(String key, int count, {bool stopped = false}) => [
        '$key:hold_start',
        for (int i = 0; i < count; i++) '$key:hold_ping',
        if (stopped) '$key:hold_stop',
      ];
      for (var i = 1; i <= 7; i++) {
        final key = 'k$i';
        final next = 'k${i % 7 + 1}';
        final first = await press(key);
        final second = await press(next);
        void check(
          int pings, {
          bool firstStopped = false,
          bool secondStopped = false,
        }) {
          final primary = expected(
            key,
            firstStopped ? 2 : pings,
            stopped: firstStopped,
          );
          final other = expected(next, pings, stopped: secondStopped);
          expect(events.where((e) => e.startsWith('$key:')), primary);
          expect(events.where((e) => e.startsWith('$next:')), other);
          expect(events, hasLength(primary.length + other.length));
        }

        await tester.pump(const Duration(milliseconds: 199));
        check(0);
        await tester.pump(const Duration(milliseconds: 1));
        check(1);
        await tester.pump(const Duration(milliseconds: 200));
        check(2);
        if (cancel) {
          await first.cancel();
        } else {
          await first.up();
        }
        check(2, firstStopped: true);
        await tester.pump(const Duration(milliseconds: 600));
        check(5, firstStopped: true);
        await second.up();
        check(5, firstStopped: true, secondStopped: true);
        await tester.pump(const Duration(milliseconds: 600));
        check(5, firstStopped: true, secondStopped: true);
        events.clear();
      }
    });
  }

  for (final cancel in [false, true]) {
    testWidgets(
      'direction owner ends (cancel=$cancel) without handing off to an existing touch',
      (tester) async {
        final config = controlFixture('hold');
        config['center']['mode'] = 'hold';
        config['keys'][0]['mode'] = 'hold';
        final events = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HardwarePanel(
                keys: HardwareKey.parse(config),
                collapsed: false,
                enabled: true,
                send: (key, action) {
                  events.add('${key.id}:$action');
                  return true;
                },
              ),
            ),
          ),
        );
        final center = tester.getCenter(
          find.byKey(const Key('direction-wheel')),
        );
        final up = center - const Offset(0, 67);
        final right = center + const Offset(67, 0);
        final first = await tester.startGesture(up);
        final second = await tester.startGesture(right);
        final hub = await tester.startGesture(center);
        final side = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('hardware-k1'))),
        );
        await second.moveTo(center + const Offset(0, 67));
        if (cancel) {
          await first.cancel();
        } else {
          await first.up();
        }
        expect(events.last, 'dpad_up:hold_stop');
        await second.moveTo(up);
        await second.moveTo(right);
        await tester.pump(const Duration(milliseconds: 600));
        await second.up();
        expect(events.where((e) => e.startsWith('dpad_')), [
          'dpad_up:hold_start',
          'dpad_up:hold_stop',
        ]);
        for (final key in ['center', 'k1']) {
          expect(events.where((e) => e == '$key:hold_ping'), hasLength(3));
        }
        final fresh = await tester.startGesture(right);
        expect(events.last, 'dpad_right:hold_start');
        await fresh.up();
        expect(events.last, 'dpad_right:hold_stop');
        await side.up();
        await hub.up();
      },
    );
  }

  testWidgets('200ms slide retains parallel center and side holds', (
    tester,
  ) async {
    final config = controlFixture('hold');
    config['center']['mode'] = 'hold';
    config['keys'][0]['mode'] = 'hold';
    config['keys'][0]['label'] = 'WWWWWWWWWWWWW长文';
    final events = <String>[];
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HardwarePanel(
            keys: HardwareKey.parse(config),
            collapsed: false,
            enabled: true,
            send: (k, a) {
              events.add('${k.id}:$a');
              return true;
            },
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byKey(const Key('direction-wheel')));
    final finger = await tester.startGesture(center - const Offset(0, 67));
    await tester.pump(const Duration(milliseconds: 199));
    expect(events, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    expect(events.last, 'dpad_up:hold_ping');
    final hub = await tester.startGesture(center);
    final side = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('hardware-k1'))),
    );
    await finger.moveTo(center + const Offset(67, 0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      events,
      containsAll(['center:hold_ping', 'k1:hold_ping', 'dpad_right:hold_ping']),
    );
    expect(events.where((e) => e.endsWith('stop')), isEmpty);
    await finger.up();
    await hub.cancel();
    await side.up();
    expect(events.where((e) => e.endsWith('stop')), hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('configuration and hardware confirmations allow cancellation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final config = controlFixture('click');
    config['center']['mode'] = 'confirm';
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: ControlEditor(
            view: {'effective': config, 'can_edit': true},
            device: 'demo',
            deviceName: '示例设备',
            current: () => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('自定义 · 示例设备'), findsOneWidget);
    expect(find.text('方向键'), findsOneWidget);
    expect(find.textContaining('dpad'), findsNothing);
    expect(find.textContaining('K1 · K1'), findsNothing);
    await tester.ensureVisible(find.text('恢复设备默认'));
    await tester.tap(find.text('恢复设备默认'));
    await tester.pumpAndSettle();
    expect(find.text('确定恢复设备默认配置吗？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HardwarePanel(
            keys: HardwareKey.parse(config),
            enabled: true,
            collapsed: false,
            send: (k, a) {
              sent.add(k.value);
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('复位'));
    await tester.pumpAndSettle();
    expect(find.text('确定执行「复位」吗？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
  });

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets('direction sectors and side keys map by slot at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final events = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HardwarePanel(
              keys: mappings('click'),
              collapsed: false,
              enabled: true,
              send: (k, a) {
                events.add(k.value);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final wheel = tester.getRect(find.byKey(const Key('direction-wheel')));
      expect(wheel.size, const Size.square(182));
      expect(
        tester.getSize(find.byKey(const Key('hardware-center'))),
        const Size.square(84),
      );
      for (final offset in [
        const Offset(0, -66),
        const Offset(66, 0),
        const Offset(0, 66),
        const Offset(-66, 0),
        Offset.zero,
      ]) {
        await tester.tapAt(wheel.center + offset);
        await tester.pump();
      }
      expect(events, ['north', 'east', 'south', 'west', 'reset']);
      final label = tester.widget<Text>(find.text('K4'));
      expect(label.maxLines, 2);
      expect(label.overflow, TextOverflow.ellipsis);
      expect(tester.getCenter(find.text('K4')).dx, lessThan(wheel.left));
      expect(tester.getCenter(find.text('K7')).dx, greaterThan(wheel.right));
      expect(tester.getCenter(find.text('K2')).dy, greaterThan(wheel.bottom));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'pointer, keyboard and collapse stop holds without crossing sectors',
    (tester) async {
      final events = <String>[];
      final keys = mappings('hold');
      Widget panel(bool enabled) => MaterialApp(
        home: Scaffold(
          body: HardwarePanel(
            keys: keys,
            collapsed: false,
            enabled: enabled,
            send: (k, a) {
              events.add('${k.id}:$a');
              return true;
            },
          ),
        ),
      );
      await tester.pumpWidget(panel(true));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byKey(const Key('direction-wheel')));
      final g = await tester.startGesture(center - const Offset(0, 67));
      await tester.pump(const Duration(milliseconds: 251));
      await g.moveTo(center);
      await g.up();
      await tester.pump(const Duration(seconds: 1));
      expect(events, [
        'dpad_up:hold_start',
        'dpad_up:hold_ping',
        'dpad_up:hold_stop',
      ]);
      final right = await tester.startGesture(center + const Offset(66, 0));
      await right.cancel();
      expect(events.last, 'dpad_right:hold_stop');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      expect(events.skip(5), ['dpad_left:hold_start', 'dpad_left:hold_stop']);
      final g2 = await tester.startGesture(center + const Offset(0, 67));
      await tester.tap(find.text('收起控制'));
      await tester.pumpAndSettle();
      await g2.up();
      expect(events.last, 'dpad_down:hold_stop');
      await tester.tap(find.text('展开控制'));
      await tester.pumpWidget(panel(false));
      await tester.pumpAndSettle();
      await tester.tapAt(center + const Offset(66, 0));
      expect(events.length, 9);
    },
  );
}
