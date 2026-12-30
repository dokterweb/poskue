import 'package:flutter/material.dart';

import '../services/device_service.dart';
import '../services/license_api_service.dart';
import '../services/license_storage_service.dart';
import '../services/license_verification_service.dart';

class LicenseActivationScreen extends StatefulWidget {
  const LicenseActivationScreen({super.key});

  @override
  State<LicenseActivationScreen> createState() =>
      _LicenseActivationScreenState();
}

class _LicenseActivationScreenState
    extends State<LicenseActivationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _licenseKeyController = TextEditingController();

  final _deviceService = DeviceService();
  final _apiService = LicenseApiService();
  final _storageService = LicenseStorageService();
  final _verificationService = LicenseVerificationService();

  bool _isLoading = false;
  bool _obscureKey = true;
  String? _errorMessage;

  Future<void> _activate() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final deviceUuid = await _deviceService.getDeviceUuid();
      final deviceName = await _deviceService.getDeviceName();

      final response = await _apiService.activate(
        email: _emailController.text.trim(),
        licenseKey: _licenseKeyController.text.trim(),
        deviceUuid: deviceUuid,
        deviceName: deviceName,
        appVersion: '1.0.0',
      );

      final deviceToken = response['device_token'];
      final signedLicense = response['signed_license'];

      if (deviceToken is! String ||
          signedLicense is! Map<String, dynamic>) {
        throw Exception('Respons aktivasi dari server tidak lengkap.');
      }

      final payload = signedLicense['payload'];
      final signature = signedLicense['signature'];

      if (payload is! String || signature is! String) {
        throw Exception('Data signature lisensi tidak valid.');
      }

      final decoded = await _verificationService.verifyAndDecode(
        payload: payload,
        signature: signature,
      );

      if (decoded['status'] != 'active' ||
          decoded['product_code'] != 'POS_KUE' ||
          decoded['device_uuid'] != deviceUuid ||
          decoded['license_id'] is! int) {
        throw Exception('Lisensi tidak sesuai dengan perangkat ini.');
      }

      final licenseId = decoded['license_id'] as int;

      await _storageService.saveLicense(
        licenseId: licenseId,
        deviceToken: deviceToken,
        signedLicense: signedLicense,
      );

      if (!mounted) return;

      Navigator.of(context).pushReplacementNamed('/license-success');
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _licenseKeyController.dispose();
    _apiService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 64,
                        color: Color(0xFF3157D5),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Aktivasi POS Kue',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Masukkan email dan kode lisensi '
                        'yang telah diberikan saat pembelian.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 28),

                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Pembelian',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Email wajib diisi.';
                          }

                          if (!RegExp(
                            r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                          ).hasMatch(value.trim())) {
                            return 'Format email tidak valid.';
                          }

                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      TextFormField(
                        controller: _licenseKeyController,
                        obscureText: _obscureKey,
                        decoration: InputDecoration(
                          labelText: 'Kode Lisensi',
                          prefixIcon: const Icon(Icons.key_outlined),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                _obscureKey = !_obscureKey;
                              });
                            },
                            icon: Icon(
                              _obscureKey
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                          border: const OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Kode lisensi wajib diisi.';
                          }
                          return null;
                        },
                      ),

                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 13,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],

                      const SizedBox(height: 24),

                      SizedBox(
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _activate,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Aktivasi Lisensi'),
                        ),
                      ),

                      const SizedBox(height: 20),

                      const Text(
                        'Aktivasi membutuhkan koneksi internet. '
                        'Setelah berhasil, aplikasi dapat digunakan '
                        'secara offline sesuai masa validasi lisensi.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
