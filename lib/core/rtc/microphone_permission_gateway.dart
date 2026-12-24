import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

enum MicrophonePermissionResult { granted, denied, permanentlyDenied }

abstract interface class MicrophonePermissionGateway {
  Future<MicrophonePermissionResult> request();

  Future<bool> openSettings();
}

class PermissionHandlerMicrophoneGateway
    implements MicrophonePermissionGateway {
  const PermissionHandlerMicrophoneGateway();

  @override
  Future<MicrophonePermissionResult> request() async {
    final current = await Permission.microphone.status;
    if (current.isGranted) {
      return MicrophonePermissionResult.granted;
    }
    if (current.isPermanentlyDenied || current.isRestricted) {
      return MicrophonePermissionResult.permanentlyDenied;
    }

    final requested = await Permission.microphone.request();
    if (requested.isGranted) {
      return MicrophonePermissionResult.granted;
    }
    if (requested.isPermanentlyDenied || requested.isRestricted) {
      return MicrophonePermissionResult.permanentlyDenied;
    }
    return MicrophonePermissionResult.denied;
  }

  @override
  Future<bool> openSettings() => openAppSettings();
}

final microphonePermissionGatewayProvider =
    Provider<MicrophonePermissionGateway>((ref) {
      return const PermissionHandlerMicrophoneGateway();
    });
