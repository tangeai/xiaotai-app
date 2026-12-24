import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

final RegExp _deviceIdPattern = RegExp(r'^[A-Z0-9_-]{4,64}$');

/// Normalizes a scanned value using the same rules as manual device ID input.
///
/// Returns `null` when the barcode does not contain a plain device ID.
String? normalizeScannedDeviceId(String? value) {
  final normalized = value?.trim().toUpperCase();
  if (normalized == null || !_deviceIdPattern.hasMatch(normalized)) {
    return null;
  }
  return normalized;
}

class DeviceIdScannerPage extends StatefulWidget {
  const DeviceIdScannerPage({super.key, this.shareParser});
  final String? Function(String?)? shareParser;

  static Future<String?> open(
    BuildContext context, {
    String? Function(String?)? shareParser,
  }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => DeviceIdScannerPage(shareParser: shareParser),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<DeviceIdScannerPage> createState() => _DeviceIdScannerPageState();
}

class _DeviceIdScannerPageState extends State<DeviceIdScannerPage> {
  bool _isCompleting = false;
  bool _showInvalidCodeMessage = false;

  void _handleDetection(BarcodeCapture capture) {
    if (_isCompleting) {
      return;
    }

    for (final barcode in capture.barcodes) {
      final deviceId = (widget.shareParser ?? normalizeScannedDeviceId)(
        barcode.rawValue,
      );
      if (deviceId != null) {
        _isCompleting = true;
        Navigator.of(context).pop(deviceId);
        return;
      }
    }

    if (!_showInvalidCodeMessage && mounted) {
      setState(() => _showInvalidCodeMessage = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(widget.shareParser == null ? '扫描设备 ID' : '扫一扫'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const Border(),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          MobileScanner(
            key: const Key('device-id-scanner-camera'),
            tapToFocus: true,
            onDetect: _handleDetection,
            errorBuilder: (context, error) => _ScannerError(error: error),
          ),
          IgnorePointer(
            child: SafeArea(
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                    child: Text(
                      widget.shareParser == null
                          ? '将设备标签上的二维码或条码对准扫描框'
                          : '请扫描分享二维码或设备二维码',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        shadows: <Shadow>[
                          Shadow(color: Colors.black54, blurRadius: 8),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    key: const Key('device-id-scan-window'),
                    width: 280,
                    height: 190,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  const Spacer(),
                  AnimatedOpacity(
                    opacity: _showInvalidCodeMessage ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(24, 16, 24, 28),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        widget.shareParser == null
                            ? '未识别到有效的设备 ID，请扫描设备标签上的码'
                            : '未识别到有效的设备或分享二维码',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final message = error.errorCode == MobileScannerErrorCode.permissionDenied
        ? '未获得相机权限，请在系统设置中允许 XiaoTai.Chat 使用相机后重试。'
        : '暂时无法使用相机，请确认设备相机可用后重试。';
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.no_photography_outlined,
                color: Colors.white,
                size: 42,
              ),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
