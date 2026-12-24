import 'dart:async';

import 'package:flutter/material.dart';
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
    this.active = const {},
    this.feedback,
    this.warning = false,
    super.key,
  });
  final List<HardwareKey> keys;
  final VoidCallback? edit;
  final Map<String, bool> active;
  final String? feedback;
  final bool warning;
  final bool collapsed, enabled;
  final bool Function(HardwareKey, String) send;
  @override
  State<HardwarePanel> createState() => _PanelState();
}

class _PanelState extends State<HardwarePanel> {
  late bool collapsed = widget.collapsed;
  Timer? ping;
  HardwareKey? held;
  int? pointer;
  void stop() {
    final key = held;
    held = null;
    pointer = null;
    ping?.cancel();
    if (key != null) widget.send(key, 'hold_stop');
  }

  @override
  void didUpdateWidget(HardwarePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || oldWidget.keys != widget.keys) stop();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  bool send(HardwareKey key, String action) {
    if (widget.send(key, action)) return true;
    stop();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('控制发送失败，请检查连接')));
    return false;
  }

  Widget button(HardwareKey key) {
    if (key.mode != 'hold') {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: widget.active[key.id] == true
              ? const Color(0xffc4efd6)
              : null,
        ),
        onPressed: !widget.enabled
            ? null
            : () async {
                if (key.mode == 'confirm' &&
                    !await showAppConfirmDialog(
                      context,
                      title: key.label,
                      message: key.confirm.isEmpty ? '确认执行此操作？' : key.confirm,
                    )) {
                  return;
                }
                if (mounted && widget.enabled && !collapsed) send(key, 'click');
              },
        child: Text(key.label),
      );
    }
    return Listener(
      onPointerDown: (event) {
        if (!widget.enabled || held != null || !send(key, 'hold_start')) return;
        held = key;
        pointer = event.pointer;
        ping = Timer.periodic(
          const Duration(milliseconds: 250),
          (_) => send(key, 'hold_ping'),
        );
      },
      onPointerMove: (event) {
        if (pointer == event.pointer &&
            !(const Rect.fromLTWH(
              0,
              0,
              72,
              44,
            )).contains(event.localPosition)) {
          stop();
        }
      },
      onPointerUp: (event) {
        if (pointer == event.pointer) stop();
      },
      onPointerCancel: (event) {
        if (pointer == event.pointer) stop();
      },
      child: Container(
        alignment: Alignment.center,
        width: 72,
        height: 44,
        decoration: BoxDecoration(
          color: widget.active[key.id] == true
              ? const Color(0xffc4efd6)
              : widget.enabled
              ? const Color(0xffe9efeb)
              : Colors.black12,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(key.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.keys.isNotEmpty)
              TextButton(
                onPressed: () {
                  stop();
                  setState(() => collapsed = !collapsed);
                },
                child: Text(collapsed ? '展开控制' : '收起控制'),
              ),
            if (widget.edit != null)
              IconButton(
                tooltip: '控制设置',
                icon: const Icon(Icons.tune),
                onPressed: widget.enabled
                    ? () {
                        stop();
                        widget.edit!();
                      }
                    : null,
              ),
          ],
        ),
        if (widget.feedback != null)
          Text(
            widget.feedback!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: widget.warning ? Colors.red : Colors.green),
          ),
        if (!collapsed)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  MediaQuery.sizeOf(context).height *
                  (MediaQuery.sizeOf(context).height < 500 ? 0.46 : 0.23),
            ),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: widget.keys.map(button).toList(),
              ),
            ),
          ),
      ],
    ),
  );
}
