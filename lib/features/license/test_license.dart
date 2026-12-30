import 'services/license_verification_service.dart';

Future<void> testLicenseVerification({
  required String payload,
  required String signature,
}) async {
  try {
    final service = LicenseVerificationService();

    final license = await service.verifyAndDecode(
      payload: payload,
      signature: signature,
    );

    print('VERIFIKASI LISENSI BERHASIL!');
    print('License ID: ${license['license_id']}');
    print('Product: ${license['product_code']}');
    print('Device UUID: ${license['device_uuid']}');
    print('Status: ${license['status']}');
    print('Offline Valid Until: ${license['offline_valid_until']}');
  } catch (e) {
    print('VERIFIKASI LISENSI GAGAL: $e');
  }
}
