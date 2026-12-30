import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Error ketika server secara eksplisit menolak permintaan lisensi.
class LicenseApiException implements Exception {
  final String message;
  final int statusCode;

  LicenseApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

/// Error ketika terjadi gangguan komunikasi dengan server.
class LicenseNetworkException implements Exception {
  final String message;

  LicenseNetworkException(this.message);

  @override
  String toString() => message;
}

class LicenseApiService {
  static const String _baseUrl =
      'https://license.dokterdigital.my.id/api/pos-kue/license';

  final http.Client _client;

  LicenseApiService({http.Client? client})
      : _client = client ?? http.Client();

  /// Aktivasi lisensi pertama kali.
  Future<Map<String, dynamic>> activate({
    required String email,
    required String licenseKey,
    required String deviceUuid,
    required String deviceName,
    required String appVersion,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$_baseUrl/activate'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'email': email,
              'license_key': licenseKey,
              'device_uuid': deviceUuid,
              'device_name': deviceName,
              'app_version': appVersion,
            }),
          )
          .timeout(const Duration(seconds: 20));

      return _handleResponse(response);
    } on LicenseApiException {
      rethrow;
    } on SocketException {
      throw LicenseNetworkException(
        'Tidak dapat terhubung ke internet.',
      );
    } on TimeoutException {
      throw LicenseNetworkException(
        'Koneksi ke server terlalu lama.',
      );
    } on http.ClientException {
      throw LicenseNetworkException(
        'Tidak dapat menghubungi server lisensi.',
      );
    }
  }

  /// Validasi lisensi yang sudah diaktifkan.
  Future<Map<String, dynamic>> validate({
    required int licenseId,
    required String deviceUuid,
    required String deviceToken,
    required String appVersion,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$_baseUrl/validate'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'license_id': licenseId,
              'device_uuid': deviceUuid,
              'device_token': deviceToken,
              'app_version': appVersion,
            }),
          )
          .timeout(const Duration(seconds: 20));

      return _handleResponse(response);
    } on LicenseApiException {
      rethrow;
    } on SocketException {
      throw LicenseNetworkException(
        'Tidak dapat terhubung ke internet.',
      );
    } on TimeoutException {
      throw LicenseNetworkException(
        'Koneksi ke server terlalu lama.',
      );
    } on http.ClientException {
      throw LicenseNetworkException(
        'Tidak dapat menghubungi server lisensi.',
      );
    }
  }

  /// Memproses dan memeriksa respons dari Laravel.
  Map<String, dynamic> _handleResponse(http.Response response) {
    final dynamic decoded;

    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw LicenseApiException(
        'Respons server tidak dapat dibaca.',
        response.statusCode,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw LicenseApiException(
        'Format respons server tidak valid.',
        response.statusCode,
      );
    }

    // HTTP selain 2xx berarti server menolak atau gagal memproses request.
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LicenseApiException(
        decoded['message']?.toString() ??
            'Permintaan lisensi gagal.',
        response.statusCode,
      );
    }

    if (decoded['success'] != true) {
      throw LicenseApiException(
        decoded['message']?.toString() ??
            'Lisensi tidak berhasil diproses.',
        response.statusCode,
      );
    }

    return decoded;
  }

  /// Menutup HTTP client.
  void dispose() {
    _client.close();
  }
}
