import 'dart:async';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/live/control_editor.dart';
import 'package:thingconnect/features/live/hardware_controls.dart';
import 'package:thingconnect/features/live/live_controller.dart';
import 'package:thingconnect/features/live/live_state.dart';

class LivePage extends ConsumerStatefulWidget {
  const LivePage({required this.deviceId, this.device, super.key});

  final String deviceId;
  final DeviceSummary? device;

  @override
  ConsumerState<LivePage> createState() => _LivePageState();
}

class _LivePageState extends ConsumerState<LivePage>
    with WidgetsBindingObserver {
  late final LiveController _controller;
  Future<void> _edit() async {
    final view = _controller.controlView;
    final epoch = _controller.generation;
    if (view == null || view['can_edit'] != true) return;
    final result = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(
        builder: (_) => ControlEditor(
          view: view,
          device: widget.deviceId,
          current: () =>
              mounted &&
              epoch == _controller.generation &&
              ref.read(liveControllerProvider(widget.deviceId)).isConnected,
        ),
      ),
    );
    if (mounted && result != null) _controller.updateControls(epoch, result);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ref.read(liveControllerProvider(widget.deviceId).notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_controller.connect());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        unawaited(_controller.pause());
      case AppLifecycleState.resumed:
        unawaited(_controller.resume());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.leavePage());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(liveControllerProvider(widget.deviceId));
    final hardware =
        (state.isConnected &&
            (_controller.hardware.isNotEmpty ||
                _controller.controlView?['can_edit'] == true))
        ? HardwarePanel(
            key: ObjectKey(_controller.hardware),
            edit: _controller.controlView?['can_edit'] == true ? _edit : null,
            feedback: _controller.feedback,
            warning: _controller.warning,
            active: _controller.activeControls,
            keys: _controller.hardware,
            collapsed: _controller.collapsed,
            onCollapsedChanged: (collapsed) {
              setState(() => _controller.collapsed = collapsed);
            },
            enabled: !state.inCall && !state.talking,
            send: _controller.sendControl,
          )
        : null;
    final horizontal =
        MediaQuery.sizeOf(context).height < 500 &&
        MediaQuery.sizeOf(context).width >= 560;
    final cover =
        !horizontal &&
        hardware != null &&
        hardware.keys.isNotEmpty &&
        !hardware.collapsed;
    final title = widget.device?.displayName ?? widget.deviceId;

    return Scaffold(
      backgroundColor: const Color(0xfff4f6f5),
      appBar: AppBar(
        backgroundColor: const Color(0xfff4f6f5),
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 4,
        title: Tooltip(
          message: title,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        actions: <Widget>[
          _ConnectionBadge(state: state),
          PopupMenuButton<String>(
            tooltip: '更多',
            color: AppColors.liveSurface,
            onSelected: (value) {
              if (value == 'diagnostics') {
                _showDiagnostics(context, state);
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'diagnostics',
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 19,
                      color: Colors.white,
                    ),
                    SizedBox(width: 10),
                    Text('连接诊断', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ],
            icon: const Icon(Icons.more_vert_rounded, color: AppColors.ink),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                children: <Widget>[
                  if (state.inCall && !cover) const _InCallBanner(),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: cover
                            ? const BoxConstraints.expand()
                            : const BoxConstraints(maxWidth: 980),
                        child: Padding(
                          padding: cover
                              ? EdgeInsets.zero
                              : const EdgeInsets.all(10),
                          child: _VideoSurface(
                            cover: cover,
                            videoAspectRatio: _controller.videoAspectRatio,
                            state: state,
                            device: widget.device,
                            hasVideoView: _controller.hasVideoView,
                            videoView: _controller.buildVideoView(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _LiveControlPanel(state: state, controller: _controller),
                  if (!horizontal && hardware != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .46,
                      ),
                      child: SingleChildScrollView(child: hardware),
                    ),
                ],
              ),
            ),
            if (horizontal && hardware != null)
              SizedBox(
                width: MediaQuery.sizeOf(context).width >= 700 ? 332 : 292,
                child: SingleChildScrollView(child: hardware),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showDiagnostics(BuildContext context, LiveState state) {
    var uploading = false;
    var exporting = false;
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.liveSurface,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: SizedBox(
            height: 500,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    '连接诊断',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '可下载应用侧关键路径日志；SDK 内部日志仍需上传排查。'
                    '日志不包含连接 Token。',
                    style: TextStyle(color: Color(0xFF91A49F), fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: state.diagnostics.isEmpty
                        ? const Center(
                            child: Text(
                              '暂无诊断记录',
                              style: TextStyle(color: Color(0xFF91A49F)),
                            ),
                          )
                        : ListView.separated(
                            itemCount: state.diagnostics.length,
                            separatorBuilder: (context, index) => const Divider(
                              color: AppColors.liveLine,
                              height: 1,
                            ),
                            itemBuilder: (context, index) {
                              final event = state.diagnostics[index];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    SizedBox(
                                      width: 62,
                                      child: Text(
                                        '${event.elapsedMilliseconds} ms',
                                        style: const TextStyle(
                                          color: Color(0xFF70D7BF),
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        event.stage,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    if (event.errorCode case final code?)
                                      Text(
                                        'code $code',
                                        style: const TextStyle(
                                          color: Color(0xFFFFB4A9),
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            disabledForegroundColor: AppColors.liveMuted,
                            backgroundColor: Colors.transparent,
                            side: const BorderSide(color: AppColors.liveLine),
                          ),
                          onPressed: uploading || exporting
                              ? null
                              : () async {
                                  setModalState(() => exporting = true);
                                  try {
                                    final result = await _controller
                                        .exportAppLogs();
                                    if (!context.mounted) {
                                      return;
                                    }
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          result.saved
                                              ? '本地日志已保存'
                                              : '已取消保存本地日志',
                                        ),
                                      ),
                                    );
                                  } on Object {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('本地日志下载失败，请稍后重试'),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (context.mounted) {
                                      setModalState(() => exporting = false);
                                    }
                                  }
                                },
                          icon: exporting
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.download_outlined),
                          label: Text(exporting ? '正在保存...' : '下载本地日志'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.liveBackground,
                          ),
                          onPressed: uploading || exporting
                              ? null
                              : () async {
                                  setModalState(() => uploading = true);
                                  try {
                                    final result = await _controller
                                        .uploadLogs();
                                    if (!context.mounted) {
                                      return;
                                    }
                                    final logId = result.logId;
                                    if (result.code == 0 &&
                                        logId != null &&
                                        logId.isNotEmpty) {
                                      unawaited(
                                        showDialog<void>(
                                          context: context,
                                          builder: (context) => AlertDialog(
                                            title: const Text('日志上传成功'),
                                            content: SelectableText(
                                              '日志 ID：$logId\n'
                                              '请将此编号提供给技术支持。',
                                            ),
                                            actionsAlignment:
                                                MainAxisAlignment.center,
                                            actions: <Widget>[
                                              SizedBox(
                                                width: 112,
                                                height: 44,
                                                child: FilledButton(
                                                  onPressed: () =>
                                                      Navigator.pop(context),
                                                  child: const Text('确定'),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    } else {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '日志上传失败，错误码 ${result.code}',
                                          ),
                                        ),
                                      );
                                    }
                                  } on Object {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text('日志上传失败，请稍后重试'),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (context.mounted) {
                                      setModalState(() => uploading = false);
                                    }
                                  }
                                },
                          icon: uploading
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cloud_upload_outlined),
                          label: Text(uploading ? '正在上传...' : '上传 SDK 日志'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionBadge extends StatelessWidget {
  const _ConnectionBadge({required this.state});

  final LiveState state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state.phase) {
      LivePhase.connected => const Color(0xff078547),
      LivePhase.failed => const Color(0xffb33434),
      LivePhase.paused => const Color(0xff975800),
      _ => const Color(0xff59685e),
    };
    final label = switch (state.phase) {
      LivePhase.connected => '已连接',
      LivePhase.failed => '连接异常',
      LivePhase.paused => '已暂停',
      LivePhase.reconnecting => '重连中',
      _ => '连接中',
    };
    return Container(
      margin: const EdgeInsets.only(right: 2),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoSurface extends StatelessWidget {
  const _VideoSurface({
    required this.cover,
    required this.videoAspectRatio,
    required this.state,
    required this.device,
    required this.hasVideoView,
    required this.videoView,
  });

  final LiveState state;
  final DeviceSummary? device;
  final bool cover;
  final double? videoAspectRatio;
  final bool hasVideoView;
  final Widget videoView;

  @override
  Widget build(BuildContext context) {
    final profile = state.streamProfile;
    final configuredAspectRatio =
        (cover ? videoAspectRatio : null) ??
        profile?.aspectRatio ??
        device?.aspectRatio;
    final sourceAspectRatio =
        configuredAspectRatio != null &&
            configuredAspectRatio.isFinite &&
            configuredAspectRatio > 0
        ? configuredAspectRatio
        : 16 / 9;
    Widget transformedVideo = videoView;
    final cameraRotation = profile?.cameraRotation ?? device?.cameraRotation;
    final quarterTurns = switch (cameraRotation) {
      90 => 1,
      180 => 2,
      270 => 3,
      _ => 0,
    };
    final horizontalMirror =
        profile?.horizontalMirror ?? device?.horizontalMirror ?? false;
    final verticalMirror =
        profile?.verticalMirror ?? device?.verticalMirror ?? false;
    if (horizontalMirror || verticalMirror) {
      transformedVideo = Transform.flip(
        flipX: horizontalMirror,
        flipY: verticalMirror,
        child: transformedVideo,
      );
    }
    if (quarterTurns != 0) {
      transformedVideo = RotatedBox(
        quarterTurns: quarterTurns,
        child: transformedVideo,
      );
    }
    final displayAspectRatio = quarterTurns.isOdd
        ? 1 / sourceAspectRatio
        : sourceAspectRatio;
    transformedVideo = FittedBox(
      fit: cover
          ? BoxFit.cover
          : switch (profile?.objectFit ?? device?.objectFit) {
              'fill' => BoxFit.fill,
              'cover' => BoxFit.cover,
              _ => BoxFit.contain,
            },
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: displayAspectRatio * 1000,
        height: 1000,
        child: transformedVideo,
      ),
    );

    return AspectRatio(
      key: const Key('live-video-stage'),
      aspectRatio: 3 / 4,
      child: ClipRRect(
        borderRadius: cover ? BorderRadius.zero : BorderRadius.circular(12),
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Color(0xff101815)),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (hasVideoView) transformedVideo,
              if (!state.videoRendering)
                ColoredBox(
                  color: const Color(0xB30A1211),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (state.isBusy)
                            const SizedBox.square(
                              dimension: 30,
                              child: CircularProgressIndicator(
                                color: Color(0xFF70D7BF),
                                strokeWidth: 2.5,
                              ),
                            )
                          else
                            const Icon(
                              Icons.videocam_outlined,
                              color: Color(0xFF91A49F),
                              size: 36,
                            ),
                          const SizedBox(height: 14),
                          Text(
                            state.statusLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (cover && state.inCall)
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _InCallBanner(),
                ),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xB307100F),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: state.videoRendering
                              ? const Color(0xFF4DD6B4)
                              : const Color(0xFF91A49F),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        state.videoRendering ? 'LIVE' : 'WAITING',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveControlPanel extends StatelessWidget {
  const _LiveControlPanel({required this.state, required this.controller});

  final LiveState state;
  final LiveController controller;

  @override
  Widget build(BuildContext context) {
    final talkEnabled = state.isConnected;
    final talkLabel = state.talking
        ? '说话中'
        : controller.talkHeld
        ? '准备中'
        : '按住说话';
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (state.errorMessage case final message?)
                _MessageRow(
                  icon: Icons.error_outline_rounded,
                  color: const Color(0xffb33434),
                  message: message,
                  actionLabel: state.canRetry ? '重试' : null,
                  onAction: state.canRetry ? controller.retry : null,
                )
              else if (state.noticeMessage case final message?)
                _MessageRow(
                  icon: Icons.info_outline_rounded,
                  color: const Color(0xff975800),
                  message: message,
                  actionLabel:
                      state.microphoneIssue ==
                          LiveMicrophoneIssue.permanentlyDenied
                      ? '去设置'
                      : null,
                  onAction:
                      state.microphoneIssue ==
                          LiveMicrophoneIssue.permanentlyDenied
                      ? controller.openMicrophoneSettings
                      : null,
                )
              else if (state.phase == LivePhase.paused)
                _MessageRow(
                  icon: Icons.pause_circle_outline_rounded,
                  color: const Color(0xff975800),
                  message: 'App 进入后台时已安全断开实时连接',
                  actionLabel: '重新连接',
                  onAction: controller.retry,
                ),
              if (state.errorMessage != null ||
                  state.noticeMessage != null ||
                  state.phase == LivePhase.paused)
                const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          state.statusLabel,
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          state.audioPlaying
                              ? (state.muted ? '远端声音已静音' : '远端声音播放中')
                              : '等待远端声音',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _SoundButton(
                    muted: state.muted,
                    onPressed: state.isConnected
                        ? controller.toggleMuted
                        : null,
                    icon: state.muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    enabled: talkEnabled,
                    label: talkLabel,
                    child: _TalkGesture(
                      controller: controller,
                      enabled: talkEnabled,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 96,
                        height: 56,
                        decoration: BoxDecoration(
                          color: !talkEnabled
                              ? const Color(0xffe9efeb)
                              : state.talking
                              ? const Color(0xffb33434)
                              : const Color(0xff078547),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Icon(
                              state.talking
                                  ? Icons.graphic_eq_rounded
                                  : Icons.mic_none_rounded,
                              color: talkEnabled
                                  ? Colors.white
                                  : const Color(0xFF71817D),
                              size: 20,
                            ),
                            const SizedBox(height: 1),
                            Text(
                              talkLabel,
                              style: TextStyle(
                                color: talkEnabled
                                    ? Colors.white
                                    : const Color(0xFF71817D),
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TalkGesture extends StatefulWidget {
  const _TalkGesture({
    required this.controller,
    required this.enabled,
    required this.child,
  });
  final LiveController controller;
  final bool enabled;
  final Widget child;
  @override
  State<_TalkGesture> createState() => _TalkGestureState();
}

class _TalkGestureState extends State<_TalkGesture> {
  int? _pointer;
  @override
  void didUpdateWidget(_TalkGesture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _pointer = null;
    }
  }

  void _release(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    unawaited(widget.controller.endTalkback());
  }

  @override
  Widget build(BuildContext context) => Listener(
    key: const Key('live-talkback-control'),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) {
      if (!widget.enabled || _pointer != null) return;
      _pointer = event.pointer;
      unawaited(widget.controller.beginTalkback());
    },
    onPointerMove: (event) {
      final size = context.size;
      if (size != null &&
          !(Offset.zero & size)
              .inflate(kTouchSlop)
              .contains(event.localPosition)) {
        _release(event);
      }
    },
    onPointerUp: _release,
    onPointerCancel: _release,
    child: widget.child,
  );
}

class _SoundButton extends StatelessWidget {
  const _SoundButton({
    required this.muted,
    required this.onPressed,
    required this.icon,
  });

  final bool muted;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: muted ? '恢复声音' : '静音',
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: const Color(0xffe9efeb),
          foregroundColor: AppColors.ink,
          minimumSize: const Size(84, 56),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: onPressed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20),
            Text(muted ? '开启声音' : '关闭声音', style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    required this.icon,
    required this.color,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 12, height: 1.35),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: color,
                minimumSize: const Size(44, 36),
              ),
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class _InCallBanner extends StatelessWidget {
  const _InCallBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      color: const Color(0xFF4A3515),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(Icons.call_outlined, color: Color(0xFFFFC768), size: 17),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              '设备正在其他通话中，预览可能失败或被中断',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFFFD99B), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
