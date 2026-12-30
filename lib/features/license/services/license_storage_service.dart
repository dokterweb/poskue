import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class LicenseStorageService {
  static const _licenseIdKey = 'pos_kue_license_id';
  static const _deviceTokenKey = 'pos_kue_device_token';
  static const _payloadKey = 'pos_kue_signed_payload';
  static const _signatureKey = 'pos_kue_signature';
  static const _lastSeenTimeKey = 'pos_kue_last_seen_time';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Future<void> saveLicense({
    required int licenseId,
    required String deviceToken,
    required Map<String, dynamic> signedLicense,
  }) async {
    await _storage.write(
      key: _licenseIdKey,
      value: licenseId.toString(),
    );

    await _storage.write(
      key: _deviceTokenKey,
      value: deviceToken,
    );

    await updateSignedLicense(signedLicense);

    await _storage.write(
      key: _lastSeenTimeKey,
      value: DateTime.now().toUtc().toIso8601String(),
    );
  }

  Future<void> updateSignedLicense(
    Map<String, dynamic> signedLicense,
  ) async {
    await _storage.write(
      key: _payloadKey,
      value: signedLicense['payload'] as String,
    );

    await _storage.write(
      key: _signatureKey,
      value: signedLicense['signature'] as String,
    );
  }

  Future<Map<String, dynamic>?> getLicense() async {
    final licenseId = await _storage.read(key: _licenseIdKey);
    final deviceToken = await _storage.read(key: _deviceTokenKey);
    final payload = await _storage.read(key: _payloadKey);
    final signature = await _storage.read(key: _signatureKey);

    if (licenseId == null ||
        deviceToken == null ||
        payload == null ||
        signature == null) {
      return null;
    }

    final parsedLicenseId = int.tryParse(licenseId);

    if (parsedLicenseId == null) {
      return null;
    }

    return {
      'license_id': parsedLicenseId,
      'device_token': deviceToken,
      'signed_license': {
        'payload': payload,
        'signature': signature,
      },
    };
  }

  Future<DateTime?> getLastSeenTime() async {
    final value = await _storage.read(key: _lastSeenTimeKey);

    if (value == null) return null;

    return DateTime.tryParse(value)?.toUtc();
  }

  Future<void> saveLastSeenTime(DateTime time) async {
    await _storage.write(
      key: _lastSeenTimeKey,
      value: time.toUtc().toIso8601String(),
    );
  }

  Future<void> clearLicense() async {
    await _storage.delete(key: _licenseIdKey);
    await _storage.delete(key: _deviceTokenKey);
    await _storage.delete(key: _payloadKey);
    await _storage.delete(key: _signatureKey);
    await _storage.delete(key: _lastSeenTimeKey);
  }
}
