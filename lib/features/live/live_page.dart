import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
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
    if (_controller.talkHeld) await _controller.endTalkback();
    if (!mounted) return;
    final view = _controller.controlView;
    final epoch = _controller.generation;
    if (view == null || view['can_edit'] != true) return;
    final result = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(
        builder: (_) => ControlEditor(
          view: view,
          device: widget.deviceId,
          deviceName: widget.device?.displayName,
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
    _controller.freezeFrame = freeze;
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
        _controller.inactive();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        clearFrame();
        unawaited(_controller.pause());
      case AppLifecycleState.resumed:
        unawaited(_controller.resume());
    }
  }

  @override
  void dispose() {
    _controller.freezeFrame = null;
    clearFrame();
    if (full) mode(false);
    notice?.cancel();
    hide?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.leavePage());
    super.dispose();
  }

  final boundary = GlobalKey();
  ui.Image? frame;
  bool full = false, hud = true, confirmed = false, confirming = false;
  Timer? hide, notice;
  ({String message, bool busy})? toast;
  void freeze() {
    if (!mounted) return;
    final render = boundary.currentContext?.findRenderObject();
    if (render is RenderRepaintBoundary && render.hasSize) {
      try {
        final next = render.toImageSync(pixelRatio: 1);
        clearFrame();
        frame = next;
      } on Object catch (error) {
        debugPrint('Video frame unavailable: ${error.runtimeType}');
      }
    }
  }

  void clearFrame() {
    frame?.dispose();
    frame = null;
  }

  void reveal() {
    hide?.cancel();
    hud = true;
    if (full) {
      hide = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => hud = false);
      });
    }
  }

  void mode(bool enabled) {
    full = enabled;
    reveal();
    unawaited(
      SystemChrome.setPreferredOrientations(
        enabled
            ? [
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : [],
      ),
    );
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
  }

  void showToast(String message, {bool busy = false}) {
    notice?.cancel();
    setState(() => toast = (message: message, busy: busy));
    notice = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => toast = null);
    });
  }

  Future<void> talk() async {
    if (confirming) return;
    if (full) reveal();
    if (_controller.talkHeld) {
      await _controller.endTalkback();
      return;
    }
    final epoch = _controller.generation;
    if (!confirmed) {
      confirming = true;
      final ok = await showAppConfirmDialog(
        context,
        title: '开启对讲',
        message: '开启后会持续向设备传送麦克风声音，再次点击或点击画面中的停止按钮即可关闭。',
      );
      confirming = false;
      if (!mounted || epoch != _controller.generation) return;
      if (!ok) {
        showToast('已取消开启对讲');
        return;
      }
      confirmed = true;
    }
    await _controller.beginTalkback();
    if (mounted && full) setState(reveal);
  }

  @override
  Widget build(BuildContext context) {
    final provider = liveControllerProvider(widget.deviceId);
    final state = ref.watch(provider);
    ref.listen(provider, (old, next) {
      if (next.phase == LivePhase.reconnecting ||
          next.phase == LivePhase.failed) {
        notice?.cancel();
        toast = null;
      }
      if (next.videoRendering ||
          next.phase == LivePhase.failed ||
          next.phase == LivePhase.paused) {
        clearFrame();
      }
      if (full && (!next.isConnected || next.locked)) mode(false);
      if (next.inCall && old?.inCall != true) {
        showToast('设备正在其他通话中', busy: true);
      }
      if (next.noticeMessage != null &&
          next.noticeMessage != old?.noticeMessage) {
        showToast(next.noticeMessage!);
      }
    });
    final name = widget.device?.displayName ?? widget.deviceId;
    final connected = state.isConnected;
    final retrying =
        (state.autoRetryCount > 0 || frame != null) &&
        !state.videoRendering &&
        state.phase != LivePhase.failed &&
        state.phase != LivePhase.paused;
    final label = retrying
        ? '重连中'
        : connected
        ? '已连接'
        : state.phase == LivePhase.failed
        ? (state.autoRetryCount >= 3 ? '已断开' : '连接失败')
        : state.isBusy
        ? '连接中'
        : '已断开';
    final title = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: full ? Colors.white : AppColors.ink,
            ),
          ),
          Row(
            children: [
              if (state.isBusy || retrying)
                const SizedBox.square(
                  dimension: 10,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.warning,
                  ),
                )
              else
                Icon(
                  Icons.circle,
                  size: 9,
                  color: connected
                      ? AppColors.brandInk
                      : label == '连接失败'
                      ? AppColors.danger
                      : AppColors.subtle,
                ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: full ? Colors.white : AppColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final hasKeys = _controller.hardware.isNotEmpty;
    final held = _controller.talkHeld;
    final enabled = connected && !state.inCall && !state.locked;
    Widget action(
      IconData icon,
      String text,
      VoidCallback? tap, {
      Key? key,
      bool active = false,
    }) => Expanded(
      child: Material(
        key: key,
        color: active ? AppColors.primarySoft : AppColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: active ? AppColors.brandBorder : AppColors.line,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: InkWell(
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 21,
                  color: active
                      ? AppColors.brandInk
                      : tap == null
                      ? AppColors.subtle
                      : AppColors.ink,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: state.locked && key != null
                          ? AppColors.danger
                          : active
                          ? AppColors.brandInk
                          : tap == null
                          ? AppColors.subtle
                          : AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final bar = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        spacing: 8,
        children: [
          action(
            state.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
            state.muted ? '开启声音' : '关闭声音',
            connected ? _controller.toggleMuted : null,
            active: connected && !state.muted,
          ),
          action(
            held ? Icons.mic : Icons.mic_off_outlined,
            state.locked
                ? '对讲已锁'
                : held
                ? '关闭对讲'
                : '开启对讲',
            enabled ? talk : null,
            key: const Key('live-talkback-control'),
            active: held,
          ),
          if (full)
            action(
              Icons.fullscreen_exit,
              '退出全屏',
              () => setState(() => mode(false)),
            )
          else
            action(
              Icons.grid_view,
              _controller.collapsed ? '显示按键' : '隐藏按键',
              connected && hasKeys
                  ? () => setState(
                      () => _controller.collapsed = !_controller.collapsed,
                    )
                  : null,
              active: hasKeys && !_controller.collapsed,
            ),
        ],
      ),
    );
    final panel = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: HardwarePanel(
          key: ObjectKey(_controller.hardware),
          edit: _controller.controlView?['can_edit'] == true ? _edit : null,
          active: _controller.activeControls,
          interruption: _controller.interruption,
          keys: _controller.hardware,
          collapsed: _controller.collapsed,
          onCollapsedChanged: (v) => setState(() => _controller.collapsed = v),
          enabled: enabled && !held,
          send: _controller.sendControl,
        ),
      ),
    );
    final profile = state.streamProfile;
    final device = widget.device;
    final videoAspectRatio = _controller.videoAspectRatio;
    final videoView = _controller.buildVideoView();
    final cover = profile?.objectFit == 'cover';
    final configuredAspectRatio =
        videoAspectRatio ?? profile?.aspectRatio ?? device?.aspectRatio;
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

    final msg = _controller.feedback ?? toast?.message;
    final busyNotice = _controller.feedback == null && toast?.busy == true;
    const badgeHeight = 44.0;
    final showHud = !full || hud;
    Widget fade(Widget child) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: showHud ? child : const SizedBox.shrink(),
    );
    final stage = GestureDetector(
      onTap: full
          ? () => setState(() {
              if (hud) {
                hud = false;
              } else {
                reveal();
              }
            })
          : null,
      child: ColoredBox(
        key: const Key('live-video-stage'),
        color: AppColors.stage,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(key: boundary, child: transformedVideo),
            if (retrying && frame != null)
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: RawImage(image: frame, fit: BoxFit.cover),
              ),
            if (!state.videoRendering)
              ColoredBox(
                color: Colors.black38,
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (state.isBusy || retrying)
                          const SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          ),
                        Text(
                          retrying
                              ? '正在重连'
                              : state.errorMessage ?? state.statusLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white),
                        ),
                        if (state.blocked)
                          TextButton(
                            onPressed: () => Navigator.maybePop(context),
                            child: const Text('返回设备列表'),
                          )
                        else if (!state.locked && (state.canRetry || retrying))
                          TextButton(
                            onPressed: _controller.retry,
                            child: const Text('重新连接'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 6,
              left: 8,
              right: 8,
              child: fade(
                Row(
                  children: [
                    if (full)
                      Expanded(
                        child: ColoredBox(color: Colors.black45, child: title),
                      )
                    else
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Material(
                            color: Colors.black54,
                            shape: const StadiumBorder(),
                            child: SizedBox(
                              height: badgeHeight,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      state.videoRendering ? '实时' : '等待',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (state.talking)
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.2,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            backgroundColor: AppColors.brandInk,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(44, badgeHeight),
                            fixedSize: const Size.fromHeight(badgeHeight),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: talk,
                          child: const Text('对讲中 · 停止'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (!full)
              Positioned(
                right: 6,
                bottom: 4,
                child: IconButton.filled(
                  tooltip: '全屏',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: connected && state.videoRendering
                      ? () => setState(() => mode(true))
                      : null,
                  icon: const Icon(Icons.fullscreen),
                ),
              ),
            if (full)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: fade(ColoredBox(color: Colors.black45, child: bar)),
              ),
            if (msg != null)
              Positioned(
                bottom: full && hud ? 84 : 6,
                left: 8,
                right: full ? 8 : 58,
                child: Center(
                  child: Material(
                    color: busyNotice ? AppColors.surface : Colors.black87,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap:
                          state.microphoneIssue ==
                              LiveMicrophoneIssue.permanentlyDenied
                          ? _controller.openMicrophoneSettings
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          msg,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: busyNotice ? AppColors.ink : Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: !full,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && full) setState(() => mode(false));
      },
      child: Scaffold(
        backgroundColor: full ? AppColors.stage : AppColors.background,
        appBar: full
            ? null
            : AppBar(
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.ink,
                titleSpacing: 0,
                title: title,
                centerTitle: false,
                actions: [
                  PopupMenuButton<int>(
                    tooltip: '更多',
                    color: AppColors.surface,
                    onSelected: (_) => _showDiagnostics(context, state),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 1, child: Text('连接诊断')),
                    ],
                  ),
                ],
              ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (state.locked)
                ColoredBox(
                  color: AppColors.danger,
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          ' 麦克风释放异常，对讲已锁',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.maybePop(context),
                        child: const Text(
                          '退出',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    if (full) return stage;
                    final side = c.maxWidth >= 640 && c.maxWidth > c.maxHeight;
                    final controls =
                        connected &&
                        (hasKeys ||
                            _controller.controlView?['can_edit'] == true);
                    final width = c.maxWidth - (side && controls ? 310 : 0);
                    final height = (width / displayAspectRatio).clamp(
                      140.0,
                      math.max(140.0, c.maxHeight - 90),
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                SizedBox(
                                  height: height.toDouble(),
                                  width: double.infinity,
                                  child: stage,
                                ),
                                bar,
                                if (!side && controls) panel,
                              ],
                            ),
                          ),
                        ),
                        if (side && controls)
                          SizedBox(
                            width: 310,
                            child: SingleChildScrollView(child: panel),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDiagnostics(BuildContext context, LiveState state) {
    var uploading = false;
    var exporting = false;
    return showModalBottomSheet<void>(
      isScrollControlled: true,
      useSafeArea: true,
      context: context,
      backgroundColor: AppColors.surface,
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
                      color: AppColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '可下载应用侧关键路径日志；SDK 内部日志仍需上传排查。'
                    '日志不包含连接 Token。',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: state.diagnostics.isEmpty
                        ? const Center(
                            child: Text(
                              '暂无诊断记录',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          )
                        : ListView.separated(
                            itemCount: state.diagnostics.length,
                            separatorBuilder: (context, index) =>
                                const Divider(color: AppColors.line, height: 1),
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
                                          color: AppColors.brandInk,
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        event.stage,
                                        style: const TextStyle(
                                          color: AppColors.ink,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    if (event.errorCode case final code?)
                                      Text(
                                        'code $code',
                                        style: const TextStyle(
                                          color: AppColors.danger,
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
                            foregroundColor: AppColors.ink,
                            disabledForegroundColor: AppColors.muted,
                            backgroundColor: Colors.transparent,
                            side: const BorderSide(color: AppColors.line),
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
                            backgroundColor: AppColors.primarySoft,
                            foregroundColor: AppColors.ink,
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
