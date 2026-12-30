import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class DeviceService {
  static const _deviceUuidKey = 'pos_kue_device_uuid';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final DeviceInfoPlugin _deviceInfo = DeviceInfoPlugin();

  Future<String> getDeviceUuid() async {
    String? uuid = await _storage.read(key: _deviceUuidKey);

    if (uuid != null && uuid.isNotEmpty) {
      return uuid;
    }

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));

    uuid = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

    await _storage.write(key: _deviceUuidKey, value: uuid);

    return uuid;
  }

  Future<String> getDeviceName() async {
    final info = await _deviceInfo.androidInfo;

    return '${info.manufacturer} ${info.model}'.trim();
  }
}
