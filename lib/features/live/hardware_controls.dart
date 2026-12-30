import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';

class HardwareKey {
  const HardwareKey(
    this.id,
    this.label,
    this.field,
    this.value,
    this.mode,
    this.stop,
    this.confirm,
  );
  final String id, label, field, value, mode, stop, confirm;
  String get group => id.startsWith('dpad_') ? 'dpad' : id;
  static List<HardwareKey> parse(Map? config) {
    final result = <HardwareKey>[];
    void add(String id, Map data) {
      final field = data['field'],
          value = data['value'],
          label = data['label'],
          mode = data['mode'];
      if (data['visible'] != true ||
          field is! String ||
          field.isEmpty ||
          value is! String ||
          label is! String ||
          label.isEmpty ||
          !const ['click', 'hold', 'confirm'].contains(mode)) {
        return;
      }
      final stop = data['stop_value'];
      result.add(
        HardwareKey(
          id,
          label,
          field,
          value,
          mode as String,
          stop is String && stop.isNotEmpty ? stop : 'stop',
          data['confirm_text']?.toString() ?? '',
        ),
      );
    }

    final pad = config?['dpad'];
    if (pad is Map && pad['values'] is Map) {
      final values = pad['values'] as Map;
      for (final pair in [
        ('up', '↑'),
        ('left', '←'),
        ('right', '→'),
        ('down', '↓'),
      ]) {
        add('dpad_${pair.$1}', {
          ...pad,
          'value': values[pair.$1],
          'stop_value': values['stop'],
          'label': pair.$2,
        });
      }
    }
    if (config?['center'] case final Map center) add('center', center);
    if (config?['keys'] case final List keys) {
      for (final item in keys.whereType<Map>()) {
        final slot = item['slot'];
        if (slot is String && RegExp(r'^k[1-7]$').hasMatch(slot)) {
          add(slot, item);
        }
      }
    }
    return result;
  }
}

class HardwarePanel extends StatefulWidget {
  const HardwarePanel({
    required this.keys,
    required this.collapsed,
    required this.enabled,
    required this.send,
    this.edit,
    this.onCollapsedChanged,
    this.active = const {},
    this.interruption,
    this.feedback,
    this.warning = false,
    super.key,
  });
  final List<HardwareKey> keys;
  final VoidCallback? edit;
  final ValueChanged<bool>? onCollapsedChanged;
  final Map<String, bool> active;
  final ValueNotifier<String?>? interruption;
  final String? feedback;
  final bool warning;
  final bool collapsed, enabled;
  final bool Function(HardwareKey, String) send;
  @override
  State<HardwarePanel> createState() => _PanelState();
}

class _PanelState extends State<HardwarePanel> {
  late bool collapsed = widget.collapsed;
  final holds = <String, ({Object source, HardwareKey key, Timer ping})>{};
  bool confirming = false;
  final focus = FocusNode();
  final pressed = ValueNotifier<Set<String>>({});
  void refresh() => pressed.value = {for (final h in holds.values) h.key.id};
  void finish(String group, {bool sendStop = true}) {
    final h = holds.remove(group);
    if (h == null) return;
    h.ping.cancel();
    refresh();
    if (sendStop) widget.send(h.key, 'hold_stop');
  }

  void stop() {
    for (final group in holds.keys.toList()) {
      finish(group);
    }
  }

  void start(HardwareKey key, Object source) {
    finish(key.group, sendStop: false);
    if (!widget.send(key, 'hold_start')) return;
    final ping = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!widget.send(key, 'hold_ping')) finish(key.group);
    });
    holds[key.group] = (source: source, key: key, ping: ping);
    refresh();
  }

  @override
  void didUpdateWidget(HardwarePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled ||
        oldWidget.keys != widget.keys ||
        widget.collapsed != oldWidget.collapsed) {
      stop();
      collapsed = widget.collapsed;
    }
    if (oldWidget.interruption != widget.interruption) {
      oldWidget.interruption?.removeListener(interrupted);
      widget.interruption?.addListener(interrupted);
    }
  }

  void interrupted() {
    final group = widget.interruption?.value;
    if (group != null) finish(group, sendStop: false);
  }

  @override
  void initState() {
    super.initState();
    widget.interruption?.addListener(interrupted);
  }

  @override
  void dispose() {
    widget.interruption?.removeListener(interrupted);
    stop();
    focus.dispose();
    pressed.dispose();
    super.dispose();
  }

  Future<void> invoke(HardwareKey key, Object source) async {
    if (!widget.enabled ||
        collapsed ||
        confirming ||
        holds.containsKey(key.group)) {
      return;
    }
    if (key.mode == 'hold') {
      start(key, source);
      return;
    }
    if (key.mode == 'confirm') {
      confirming = true;
      final confirmed = await showAppConfirmDialog(
        context,
        title: key.label,
        message: key.confirm.isEmpty ? '确定执行「${key.label}」吗？' : key.confirm,
      );
      confirming = false;
      if (!confirmed ||
          !mounted ||
          !widget.enabled ||
          collapsed ||
          !widget.keys.contains(key)) {
        return;
      }
    }
    widget.send(key, 'click');
  }

  void release(Object source) {
    for (final h in holds.values.toList()) {
      if (h.source == source) finish(h.key.group);
    }
  }

  KeyEventResult shortcut(FocusNode _, KeyEvent event) {
    final code = event.logicalKey;
    if (event is KeyUpEvent) {
      release(code);
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (collapsed ||
        !widget.enabled ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    final id = {
      LogicalKeyboardKey.arrowUp: 'dpad_up',
      LogicalKeyboardKey.keyW: 'dpad_up',
      LogicalKeyboardKey.arrowRight: 'dpad_right',
      LogicalKeyboardKey.keyD: 'dpad_right',
      LogicalKeyboardKey.arrowDown: 'dpad_down',
      LogicalKeyboardKey.keyS: 'dpad_down',
      LogicalKeyboardKey.arrowLeft: 'dpad_left',
      LogicalKeyboardKey.keyA: 'dpad_left',
      LogicalKeyboardKey.space: 'center',
    }[code];
    final key = widget.keys.where((k) => k.id == id).firstOrNull;
    if (key == null) return KeyEventResult.ignored;
    if (event is KeyDownEvent) unawaited(invoke(key, code));
    return KeyEventResult.handled;
  }

  Widget button(HardwareKey key, {int? direction}) {
    final hold = key.mode == 'hold';
    final center = key.id == 'center';
    final label = direction == null
        ? key.label
        : const ['上', '右', '下', '左'][direction];
    final child = ValueListenableBuilder<Set<String>>(
      valueListenable: pressed,
      builder: (context, down, _) {
        final active = down.contains(key.id) || widget.active[key.id] == true;
        final color = !widget.enabled
            ? Colors.black26
            : active
            ? Colors.white
            : AppColors.ink;
        return Semantics(
          button: true,
          label: label,
          enabled: widget.enabled,
          selected: active,
          excludeSemantics: true,
          onTap: hold || !widget.enabled ? null : () => invoke(key, 'tap'),
          child: Material(
            color: !widget.enabled
                ? AppColors.controlSurface
                : active
                ? AppColors.brandInk
                : center
                ? AppColors.primarySoft
                : AppColors.controlSurface,
            shape: center
                ? const CircleBorder(
                    side: BorderSide(color: Colors.white, width: 2),
                  )
                : RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      direction == null ? 8 : 0,
                    ),
                  ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: hold || !widget.enabled ? null : () => invoke(key, 'tap'),
              child: Align(
                alignment: direction == null
                    ? Alignment.center
                    : const [
                        Alignment(0, -.89),
                        Alignment(.89, 0),
                        Alignment(0, .89),
                        Alignment(-.89, 0),
                      ][direction],
                child: direction != null
                    ? RotatedBox(
                        quarterTurns: direction,
                        child: Icon(
                          Icons.arrow_drop_up,
                          size: 34,
                          color: color,
                        ),
                      )
                    : Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: center ? 12 : 2,
                        ),
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.1,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
    return Builder(
      builder: (context) => Listener(
        key: ValueKey('hardware-${key.id}'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (e.buttons != 1 || !widget.enabled) return;
          focus.requestFocus();
          if (hold) unawaited(invoke(key, e.pointer));
        },
        onPointerUp: (e) => release(e.pointer),
        onPointerCancel: (e) => release(e.pointer),
        onPointerMove: (e) {
          if (direction != null || holds[key.group]?.source != e.pointer) {
            return;
          }
          final size = context.size!;
          if (!(Offset.zero & size).contains(e.localPosition)) {
            release(e.pointer);
          }
        },
        child: hold && widget.enabled
            ? RawGestureDetector(
                gestures: {
                  EagerGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        EagerGestureRecognizer
                      >(EagerGestureRecognizer.new, (_) {}),
                },
                child: child,
              )
            : child,
      ),
    );
  }

  Widget layout() {
    final keys = {for (final key in widget.keys) key.id: key};
    const names = ['dpad_up', 'dpad_right', 'dpad_down', 'dpad_left'];
    final directions = names.any(keys.containsKey);
    final pad = directions || keys.containsKey('center');
    final others = widget.keys.where((k) => k.id.startsWith('k'));
    final first = others.where((k) => int.parse(k.id.substring(1)) <= 3);
    final side = others.where((k) => int.parse(k.id.substring(1)) > 3);
    Widget column(List<String> ids) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          for (final id in ids)
            if (keys[id] case final key?)
              SizedBox(height: 87, width: double.infinity, child: button(key)),
        ],
      ),
    );
    Widget row(Iterable<HardwareKey> list) => Row(
      spacing: 6,
      children: [
        for (final k in list)
          Expanded(child: SizedBox(height: 48, child: button(k))),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (pad)
            Row(
              spacing: 4,
              children: [
                column(['k4', 'k5']),
                SizedBox.square(
                  key: const Key('direction-wheel'),
                  dimension: directions ? 182 : 84,
                  child: Listener(
                    onPointerMove: (event) {
                      final current = holds['dpad'];
                      if (current == null || current.source != event.pointer) {
                        return;
                      }
                      final v = event.localPosition - const Offset(91, 91);
                      if (v.distance < 42 || v.distance > 91) {
                        finish('dpad');
                        return;
                      }
                      final index =
                          ((v.direction + math.pi / 2) / (math.pi / 2))
                              .round() %
                          4;
                      final next = keys[names[index]];
                      if (next == null || next.mode != 'hold') {
                        finish('dpad');
                        return;
                      }
                      if (next != current.key) start(next, event.pointer);
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final (index, id) in names.indexed)
                          if (keys[id] case final key?)
                            Positioned.fill(
                              child: ClipPath(
                                clipper: _Sector(index),
                                child: Align(
                                  alignment: Alignment.center,
                                  child: button(key, direction: index),
                                ),
                              ),
                            ),
                        if (keys['center'] case final center?)
                          ClipOval(
                            child: SizedBox.square(
                              dimension: 84,
                              child: button(center),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                column(['k6', 'k7']),
              ],
            )
          else if (side.isNotEmpty)
            row(side),
          if (first.isNotEmpty) row(first),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focus,
    autofocus: true,
    onKeyEvent: shortcut,
    onFocusChange: (hasFocus) {
      if (!hasFocus) stop();
    },
    child: ColoredBox(
      color: Colors.white,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '设备控制',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              if (widget.edit != null)
                TextButton.icon(
                  label: const Text('自定义'),
                  icon: const Icon(Icons.settings, size: 16),
                  onPressed: widget.enabled
                      ? () {
                          stop();
                          widget.edit!();
                        }
                      : null,
                ),
              if (widget.keys.isNotEmpty)
                TextButton(
                  onPressed: () {
                    stop();
                    setState(() => collapsed = !collapsed);
                    widget.onCollapsedChanged?.call(collapsed);
                  },
                  child: Text(collapsed ? '展开控制' : '收起控制'),
                ),
            ],
          ),
          if (!collapsed) layout(),
        ],
      ),
    ),
  );
}

// An annular sector excludes the hub even when the center mapping is hidden.
class _Sector extends CustomClipper<Path> {
  const _Sector(this.index);
  final int index;
  @override
  Path getClip(Size size) {
    final center = size.center(Offset.zero);
    final start = (index - 1.5) * math.pi / 2 + .012;
    const sweep = math.pi / 2 - .024;
    return Path()
      ..arcTo(Rect.fromCircle(center: center, radius: 91), start, sweep, true)
      ..arcTo(
        Rect.fromCircle(center: center, radius: 42),
        start + sweep,
        -sweep,
        false,
      )
      ..close();
  }

  @override
  bool shouldReclip(_Sector oldClipper) => oldClipper.index != index;
}
