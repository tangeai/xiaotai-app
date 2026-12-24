import 'package:thingconnect/features/devices/device_models.dart';

DeviceSummary deviceFixture({
  String deviceId = 'TIRZ00000001',
  String deviceName = '客厅学习机',
  bool online = true,
}) {
  return DeviceSummary.fromJson(<String, Object?>{
    'device_id': deviceId,
    'device_name': deviceName,
    'status': 1,
    'mac': 'AA:BB:CC:DD:EE:FF',
    'bind_time': '2026-06-18T12:00:00',
    'online': online,
    'profiles': {
      'stream': {'up_video_mt': 'h264'},
    },
    'up_video_mt': 'h264',
    'down_video_mt': 'mjpeg',
    'down_audio_mt': 'amr',
    'audio_rate': 8000,
    'camera_rotation': 90,
    'aspect_ratio': 1.7777777778,
    'hor_mirror': true,
    'vert_mirror': false,
    'object_fit': 'contain',
    'has_camera': true,
    'has_screen': true,
    'voip_room_type': 'video',
  });
}
