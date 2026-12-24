import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_id_scanner_page.dart';

typedef DeviceIdScannerLauncher =
    Future<String?> Function(BuildContext context);

class BindDevicePage extends ConsumerStatefulWidget {
  const BindDevicePage({super.key, this.scannerLauncher, this.scannedId});
  final String? scannedId;

  final DeviceIdScannerLauncher? scannerLauncher;

  @override
  ConsumerState<BindDevicePage> createState() => _BindDevicePageState();
}

class _BindDevicePageState extends ConsumerState<BindDevicePage> {
  final _codeController = TextEditingController();
  final _deviceIdController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.scannedId case final id?) {
      _deviceIdController.text = id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(bindDeviceControllerProvider.notifier)
              .selectMode(DeviceBindMode.deviceId);
        }
      });
    }
    _codeController.addListener(_rebuild);
    _deviceIdController.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  Future<void> _scanDeviceId() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final launcher = widget.scannerLauncher ?? DeviceIdScannerPage.open;
    final scannedValue = await launcher(context);
    if (!mounted) {
      return;
    }

    final deviceId = normalizeScannedDeviceId(scannedValue);
    if (deviceId == null) {
      return;
    }
    _deviceIdController.value = TextEditingValue(
      text: deviceId,
      selection: TextSelection.collapsed(offset: deviceId.length),
    );
  }

  @override
  void dispose() {
    _codeController
      ..removeListener(_rebuild)
      ..dispose();
    _deviceIdController
      ..removeListener(_rebuild)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bindDeviceControllerProvider);
    final controller = ref.read(bindDeviceControllerProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('添加设备'),
        leading: IconButton(
          tooltip: '返回设备列表',
          onPressed: () => context.pop(state.succeeded),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _BindModeSelector(
                    selectedMode: state.mode,
                    enabled: !state.isSubmitting,
                    onSelected: controller.selectMode,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  if (state.hasOutcome)
                    _BindResultCard(
                      state: state,
                      onRetry: () {
                        if (state.mode == DeviceBindMode.code) {
                          _codeController.clear();
                        } else {
                          _deviceIdController.clear();
                        }
                        controller.retry();
                      },
                      onBack: () => context.pop(state.succeeded),
                    )
                  else if (state.mode == DeviceBindMode.code)
                    _CodeBindPanel(
                      controller: _codeController,
                      isSubmitting: state.isSubmitting,
                      onSubmit: () =>
                          controller.bindWithCode(_codeController.text),
                    )
                  else
                    _IdBindPanel(
                      controller: _deviceIdController,
                      isSubmitting: state.isSubmitting,
                      onScan: _scanDeviceId,
                      onSubmit: () =>
                          controller.bindById(_deviceIdController.text),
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

class _BindModeSelector extends StatelessWidget {
  const _BindModeSelector({
    required this.selectedMode,
    required this.enabled,
    required this.onSelected,
  });

  final DeviceBindMode selectedMode;
  final bool enabled;
  final ValueChanged<DeviceBindMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: BorderRadius.circular(AppRadii.control + 2),
        border: Border.all(color: AppColors.lineStrong),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _BindModeTab(
              label: '使用绑定码',
              icon: Icons.pin_outlined,
              selected: selectedMode == DeviceBindMode.code,
              enabled: enabled,
              onTap: () => onSelected(DeviceBindMode.code),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _BindModeTab(
              label: '设备 ID 绑定',
              icon: Icons.badge_outlined,
              selected: selectedMode == DeviceBindMode.deviceId,
              enabled: enabled,
              onTap: () => onSelected(DeviceBindMode.deviceId),
            ),
          ),
        ],
      ),
    );
  }
}

class _BindModeTab extends StatelessWidget {
  const _BindModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foregroundColor = selected ? AppColors.ink : AppColors.muted;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppRadii.control - 2),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: selected ? AppColors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.control - 2),
              boxShadow: selected ? AppShadows.selected : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: 18, color: foregroundColor),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foregroundColor,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CodeBindPanel extends StatelessWidget {
  const _CodeBindPanel({
    required this.controller,
    required this.isSubmitting,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool isSubmitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final canSubmit = controller.text.length == 6 && !isSubmitting;
    return _BindTaskPanel(
      icon: Icons.pin_outlined,
      title: '绑定设备',
      description: '设备联网后，输入屏幕显示或语音播报的绑定码。',
      steps: const <String>[
        '给已安装小钛固件的设备通电。',
        'Wi-Fi 设备先配网，4G 设备插入可用的 SIM 卡，等待联网。',
      ],
      codeMode: true,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const ExcludeSemantics(child: Text('设备绑定码（6 位数字）')),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, box) => Stack(
              alignment: Alignment.center,
              children: [
                Semantics(
                  label: '设备绑定码（6 位数字）',
                  child: SizedBox(
                    height: 52,
                    child: TextField(
                      controller: controller,
                      enabled: !isSubmitting,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const <String>[AutofillHints.oneTimeCode],
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      onSubmitted: (_) {
                        if (canSubmit) {
                          onSubmit();
                        }
                      },
                      key: const Key('bind-code'),
                      showCursor: false,
                      style: TextStyle(
                        color: Colors.transparent,
                        fontSize: 18,
                        letterSpacing: box.maxWidth / 6 - 11,
                        fontFamily: 'monospace',
                      ),
                      decoration: null,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: controller,
                      builder: (context, value, _) => Row(
                        children: [
                          for (var i = 0; i < 6; i++)
                            Expanded(
                              child: Container(
                                key: ValueKey('bind-digit-$i'),
                                alignment: Alignment.center,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                height: 50,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceMuted,
                                  borderRadius: BorderRadius.circular(7),
                                  border: Border.all(
                                    color:
                                        !isSubmitting &&
                                            i ==
                                                (value.selection.isValid
                                                        ? value
                                                              .selection
                                                              .extentOffset
                                                        : value.text.length)
                                                    .clamp(0, 5)
                                        ? AppColors.primary
                                        : AppColors.line,
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    i < value.text.length ? value.text[i] : '',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          Text(
            '绑定码默认 3 分钟内有效，过期后请获取新码。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: canSubmit ? onSubmit : null,
            child: Text(isSubmitting ? '绑定中…' : '绑定设备'),
          ),
        ],
      ),
    );
  }
}

class _IdBindPanel extends StatelessWidget {
  const _IdBindPanel({
    required this.controller,
    required this.isSubmitting,
    required this.onScan,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool isSubmitting;
  final VoidCallback onScan;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final normalized = controller.text.trim();
    final canSubmit =
        RegExp(r'^[A-Z0-9_-]{4,64}$').hasMatch(normalized) && !isSubmitting;
    return _BindTaskPanel(
      icon: Icons.badge_outlined,
      title: '输入设备 ID',
      description: '适用于已由探鸽平台预配置、且当前在线的设备。',
      steps: const <String>[
        '确认设备已正常上电并联网',
        '在设备标签或管理后台找到设备 ID',
        '确认设备未被其他账号绑定',
      ],
      footnote: '设备 ID 通常为 12 位，并且需要在当前账号的设备配额内。',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: controller,
            enabled: !isSubmitting,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9_-]')),
              LengthLimitingTextInputFormatter(64),
              TextInputFormatter.withFunction((oldValue, newValue) {
                return newValue.copyWith(text: newValue.text.toUpperCase());
              }),
            ],
            onSubmitted: (_) {
              if (canSubmit) {
                onSubmit();
              }
            },
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 16,
              letterSpacing: 1.2,
            ),
            decoration: InputDecoration(
              labelText: '设备 ID',
              hintText: 'TIRXXXXXXXXX',
              hintStyle: const TextStyle(color: AppColors.subtle, fontSize: 14),
              suffixIcon: IconButton(
                key: const Key('scan-device-id-button'),
                tooltip: '扫描设备 ID',
                onPressed: isSubmitting ? null : onScan,
                icon: const _ScanLineIcon(color: AppColors.subtle),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: canSubmit ? onSubmit : null,
            child: Text(isSubmitting ? '正在绑定...' : '添加设备'),
          ),
        ],
      ),
    );
  }
}

class _ScanLineIcon extends StatelessWidget {
  const _ScanLineIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(22),
      painter: _ScanLineIconPainter(color),
    );
  }
}

class _ScanLineIconPainter extends CustomPainter {
  const _ScanLineIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const edge = 2.5;
    const arm = 7.0;
    final right = size.width - edge;
    final bottom = size.height - edge;

    canvas
      ..drawPath(
        Path()
          ..moveTo(edge, arm)
          ..lineTo(edge, edge)
          ..lineTo(arm, edge),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(size.width - arm, edge)
          ..lineTo(right, edge)
          ..lineTo(right, arm),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(right, size.height - arm)
          ..lineTo(right, bottom)
          ..lineTo(size.width - arm, bottom),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(arm, bottom)
          ..lineTo(edge, bottom)
          ..lineTo(edge, size.height - arm),
        paint,
      )
      ..drawLine(
        Offset(edge + 2, size.height / 2),
        Offset(right - 2, size.height / 2),
        paint,
      );
  }

  @override
  bool shouldRepaint(covariant _ScanLineIconPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _BindTaskPanel extends StatelessWidget {
  const _BindTaskPanel({
    required this.icon,
    required this.title,
    required this.description,
    required this.steps,
    this.footnote,
    this.codeMode = false,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final List<String> steps;
  final String? footnote;
  final bool codeMode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
                child: Icon(icon, color: AppColors.inkSoft, size: 21),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          child,

          const SizedBox(height: AppSpacing.lg),
          const Divider(),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: AppSpacing.xs),
              initiallyExpanded: !codeMode,
              title: Text(
                codeMode ? '如何获取绑定码？' : '绑定前请确认',
                style: TextStyle(
                  color: AppColors.inkSoft,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              children: <Widget>[
                for (var index = 0; index < steps.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          width: 20,
                          height: 20,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceMuted,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            steps[index],
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (footnote case final note?)
                  AppInlineNotice(
                    message: note,
                    tone: AppStatusTone.neutral,
                    icon: Icons.schedule_rounded,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BindResultCard extends StatelessWidget {
  const _BindResultCard({
    required this.state,
    required this.onRetry,
    required this.onBack,
  });

  final BindDeviceState state;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  bool get _canRetry {
    if (state.succeeded) {
      return false;
    }
    if (state.mode == DeviceBindMode.deviceId) {
      return true;
    }
    return state.errorCode == null ||
        <int>{4001, 4002, 5001, 6002}.contains(state.errorCode);
  }

  @override
  Widget build(BuildContext context) {
    final succeeded = state.succeeded;
    final color = succeeded ? AppColors.success : AppColors.danger;
    return AppSurface(
      padding: const EdgeInsets.fromLTRB(28, 36, 28, 28),
      child: Column(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              succeeded
                  ? Icons.check_circle_outline_rounded
                  : Icons.error_outline_rounded,
              color: color,
              size: 34,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            succeeded ? '绑定成功' : '绑定失败',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            succeeded
                ? '设备 ${state.result!.deviceId} 已成功绑定，返回列表查看详情。'
                : state.errorMessage!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xl),
          if (_canRetry) ...<Widget>[
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onRetry,
                child: Text(
                  state.mode == DeviceBindMode.code ? '重新输入绑定码' : '重新输入设备 ID',
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onBack,
              child: const Text('返回设备列表'),
            ),
          ),
        ],
      ),
    );
  }
}
