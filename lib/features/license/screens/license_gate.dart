import 'package:flutter/material.dart';

import '../../sales/sales_screen.dart';
import '../services/device_service.dart';
import '../services/license_api_service.dart';
import '../services/license_storage_service.dart';
import '../services/license_verification_service.dart';
import 'license_activation_screen.dart';

enum _GateStatus {
  checking,
  valid,
  activationRequired,
  blocked,
}

class LicenseGate extends StatefulWidget {
  const LicenseGate({super.key});

  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate>
    with WidgetsBindingObserver {
  final _storage = LicenseStorageService();
  final _device = DeviceService();
  final _api = LicenseApiService();
  final _verification = LicenseVerificationService();

  _GateStatus _status = _GateStatus.checking;

  String _message = 'Memeriksa lisensi aplikasi...';

  bool _isChecking = false;
  bool _hasCompletedCheck = false;

  DateTime? _lastCheckTime;

  // Mencegah validasi berulang ketika aplikasi hanya sebentar
  // berpindah antara background dan foreground.
  static const Duration _minimumCheckInterval =
      Duration(seconds: 30);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _checkLicense();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleAppResumed();
    }
  }

  Future<void> _handleAppResumed() async {
    if (_isChecking) return;

    final now = DateTime.now();

    // Pemeriksaan pertama sudah dilakukan ketika aplikasi dibuka.
    // Hindari pemeriksaan ganda ketika aplikasi baru saja dimulai.
    if (!_hasCompletedCheck) return;

    // Hindari request berulang akibat perpindahan aplikasi singkat.
    if (_lastCheckTime != null &&
        now.difference(_lastCheckTime!) < _minimumCheckInterval) {
      return;
    }

    await _checkLicense();
  }


  Future<void> _checkLicense() async {
    if (!mounted || _isChecking) return;

    _isChecking = true;

    // Pemeriksaan pertama menampilkan halaman checking.
    // Pemeriksaan ulang tidak mengganti SalesScreen.
    if (!_hasCompletedCheck) {
      setState(() {
        _status = _GateStatus.checking;
        _message = 'Memeriksa lisensi aplikasi...';
      });
    }

    try {
      final stored = await _storage.getLicense();

      if (stored == null) {
        _showActivation();
        return;
      }

      final licenseId = stored['license_id'] as int;
      final deviceToken = stored['device_token'] as String;

      final signedLicense =
          stored['signed_license'] as Map<String, dynamic>;

      final payload = signedLicense['payload'] as String;
      final signature = signedLicense['signature'] as String;

      // 1. Verifikasi signature lokal.
      final decoded = await _verification.verifyAndDecode(
        payload: payload,
        signature: signature,
      );

      // 2. Periksa identitas perangkat.
      final deviceUuid = await _device.getDeviceUuid();

      _validateLocalPayload(
        decoded: decoded,
        licenseId: licenseId,
        deviceUuid: deviceUuid,
      );

      // 3. Periksa perubahan waktu perangkat.
      final now = DateTime.now().toUtc();

      final lastSeen = await _storage.getLastSeenTime();

      if (lastSeen != null && now.isBefore(lastSeen)) {
        _block(
          'Jam perangkat terdeteksi mundur. '
          'Periksa pengaturan tanggal dan waktu HP.',
        );
        return;
      }

      // 4. Periksa masa berlaku lisensi.
      _validateExpiry(decoded, now);

      // 5. Coba validasi online.
      try {
        final response = await _api.validate(
          licenseId: licenseId,
          deviceUuid: deviceUuid,
          deviceToken: deviceToken,
          appVersion: '1.0.0',
        );

        final refreshedLicense = response['signed_license'];

        if (refreshedLicense is! Map<String, dynamic>) {
          throw Exception(
            'Respons validasi lisensi tidak lengkap.',
          );
        }

        final refreshedPayload = refreshedLicense['payload'];
        final refreshedSignature = refreshedLicense['signature'];

        if (refreshedPayload is! String ||
            refreshedSignature is! String) {
          throw Exception(
            'Data signature lisensi tidak valid.',
          );
        }

        // Signature baru harus diverifikasi sebelum disimpan.
        final refreshedDecoded =
            await _verification.verifyAndDecode(
          payload: refreshedPayload,
          signature: refreshedSignature,
        );

        _validateLocalPayload(
          decoded: refreshedDecoded,
          licenseId: licenseId,
          deviceUuid: deviceUuid,
        );

        _validateExpiry(refreshedDecoded, now);

        final refreshedOfflineUntil =
            refreshedDecoded['offline_valid_until'];

        if (refreshedOfflineUntil is! String ||
            DateTime.tryParse(refreshedOfflineUntil) == null) {
          throw Exception(
            'Batas penggunaan offline dari server tidak valid.',
          );
        }

        // Simpan signature terbaru setelah semua pemeriksaan berhasil.
        await _storage.updateSignedLicense(refreshedLicense);
        await _storage.saveLastSeenTime(now);

        _allowAccess();
        return;
      } on LicenseApiException catch (e) {
        // HTTP 4xx: server secara eksplisit menolak lisensi.
        if (e.statusCode >= 400 && e.statusCode < 500) {
          _block(e.message);
          return;
        }

        // HTTP 5xx: coba mode offline.
      } on LicenseNetworkException {
        // Internet tidak tersedia atau koneksi terputus.
        // Lanjutkan pemeriksaan offline.
      }

      // 6. Mode offline.
      _validateOffline(decoded, now);

      await _storage.saveLastSeenTime(now);

      _allowAccess();
    } catch (e) {
      _block(
        'Pemeriksaan lisensi gagal: '
        '${e.toString().replaceFirst('Exception: ', '')}',
      );
    } finally {
      _isChecking = false;
      _hasCompletedCheck = true;
      _lastCheckTime = DateTime.now();

      if (mounted) {
        setState(() {});
      }
    }
  }


  void _validateLocalPayload({
    required Map<String, dynamic> decoded,
    required int licenseId,
    required String deviceUuid,
  }) {
    if (decoded['license_id'] != licenseId) {
      throw Exception('ID lisensi tidak sesuai.');
    }

    if (decoded['product_code'] != 'POS_KUE') {
      throw Exception('Lisensi bukan untuk produk POS Kue.');
    }

    if (decoded['device_uuid'] != deviceUuid) {
      throw Exception(
        'Lisensi terdaftar pada perangkat lain.',
      );
    }

    if (decoded['status'] != 'active') {
      throw Exception('Status lisensi tidak aktif.');
    }
  }

  void _validateExpiry(
    Map<String, dynamic> decoded,
    DateTime now,
  ) {
    final expiresAtValue = decoded['expires_at'];

    // null berarti lisensi permanen.
    if (expiresAtValue == null) return;

    if (expiresAtValue is! String) {
      throw Exception(
        'Informasi masa berlaku lisensi tidak valid.',
      );
    }

    final expiresAt = DateTime.tryParse(expiresAtValue);

    if (expiresAt == null ||
        !now.isBefore(expiresAt.toUtc())) {
      throw Exception('Lisensi sudah kedaluwarsa.');
    }
  }

  void _validateOffline(
    Map<String, dynamic> decoded,
    DateTime now,
  ) {
    final offlineUntilValue =
        decoded['offline_valid_until'];

    if (offlineUntilValue is! String) {
      throw Exception(
        'Batas penggunaan offline tidak ditemukan.',
      );
    }

    final offlineUntil =
        DateTime.tryParse(offlineUntilValue);

    if (offlineUntil == null ||
        !now.isBefore(offlineUntil.toUtc())) {
      throw Exception(
        'Masa penggunaan offline telah berakhir. '
        'Hubungkan perangkat ke internet untuk validasi.',
      );
    }
  }

  void _allowAccess() {
    if (!mounted) return;

    setState(() {
      _status = _GateStatus.valid;
      _message = '';
    });
  }

  void _showActivation() {
    if (!mounted) return;

    setState(() {
      _status = _GateStatus.activationRequired;
    });
  }

  void _block(String message) {
    if (!mounted) return;

    setState(() {
      _status = _GateStatus.blocked;
      _message = message;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _api.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (_status) {
      case _GateStatus.checking:
        return Scaffold(
          backgroundColor: const Color(0xFFF5F6FA),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 20),
                Text(_message),
              ],
            ),
          ),
        );

      case _GateStatus.valid:
        return const SalesScreen();

      case _GateStatus.activationRequired:
        return const LicenseActivationScreen();

      case _GateStatus.blocked:
        return Scaffold(
          backgroundColor: const Color(0xFFF5F6FA),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 400,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      size: 72,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Lisensi Tidak Dapat Digunakan',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _message,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isChecking
                            ? null
                            : _checkLicense,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Coba Lagi'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _showActivation,
                      child: const Text('Aktivasi Lisensi'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    }
  }
}
