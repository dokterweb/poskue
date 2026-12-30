import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class LicenseVerificationService {
  // Public key dari Laravel License Server.
  // Bukan private key.
  static const String _publicKeyBase64 =
      'SHGEecsT6WdzyQA/WFD8y/aRIfSkgTf7xUix5SZG1FI=';

  final Ed25519 _algorithm = Ed25519();

  /// Mengubah Base64URL menjadi bytes.
  Uint8List _decodeBase64Url(String value) {
    var normalized = value.replaceAll('-', '+').replaceAll('_', '/');

    normalized += '=' * ((4 - normalized.length % 4) % 4);

    final decoded = base64Decode(normalized);

    return Uint8List.fromList(decoded);
  }

  /// Memverifikasi signature dan membaca payload lisensi.
  Future<Map<String, dynamic>> verifyAndDecode({
    required String payload,
    required String signature,
  }) async {
    final publicKeyBytes = base64Decode(_publicKeyBase64);
    final signatureBytes = _decodeBase64Url(signature);

    if (publicKeyBytes.length != 32) {
      throw const FormatException('Public key tidak valid.');
    }

    if (signatureBytes.length != 64) {
      throw const FormatException('Signature tidak valid.');
    }

    final publicKey = SimplePublicKey(
      publicKeyBytes,
      type: KeyPairType.ed25519,
    );

    // Verifikasi menggunakan teks payload asli dari Laravel.
    // Jangan decode payload sebelum proses verifikasi.
    final isValid = await _algorithm.verify(
      utf8.encode(payload),
      signature: Signature(
        signatureBytes,
        publicKey: publicKey,
      ),
    );

    if (!isValid) {
      throw const FormatException(
        'Signature lisensi tidak valid.',
      );
    }

    // Payload baru dibaca setelah signature dinyatakan valid.
    final decodedPayload = _decodeBase64Url(payload);

    final result = jsonDecode(utf8.decode(decodedPayload));

    if (result is! Map<String, dynamic>) {
      throw const FormatException('Format payload lisensi tidak valid.');
    }

    return result;
  }
}
