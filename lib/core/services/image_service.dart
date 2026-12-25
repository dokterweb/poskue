import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ImageService {
  static final ImagePicker _picker = ImagePicker();

  /// Memilih foto, mengompresnya, lalu menyimpan ke folder permanen aplikasi.
  static Future<String?> pickAndSaveProductImage() async {
    final XFile? pickedImage = await _picker.pickImage(
      source: ImageSource.gallery,
    );

    if (pickedImage == null) return null;

    final appDirectory = await getApplicationDocumentsDirectory();

    final imageDirectory = Directory(p.join(appDirectory.path, 'products'));

    if (!await imageDirectory.exists()) {
      await imageDirectory.create(recursive: true);
    }

    final fileName = 'produk_${DateTime.now().microsecondsSinceEpoch}.jpg';

    final targetPath = p.join(imageDirectory.path, fileName);

    final compressedImage = await FlutterImageCompress.compressAndGetFile(
      pickedImage.path,
      targetPath,
      minWidth: 800,
      minHeight: 800,
      quality: 75,
      format: CompressFormat.jpeg,
      keepExif: false,
    );

    if (compressedImage == null) {
      throw Exception('Gagal mengompres gambar produk.');
    }

    return compressedImage.path;
  }

  /// Menghapus file gambar jika memang ada.
  static Future<void> deleteImage(String? imagePath) async {
    if (imagePath == null || imagePath.isEmpty) return;

    final file = File(imagePath);

    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Memilih dan menyimpan bukti pembayaran.
  static Future<String?> pickAndSavePaymentProof() async {
    final XFile? pickedImage = await _picker.pickImage(
      source: ImageSource.gallery,
    );

    if (pickedImage == null) return null;

    final appDirectory = await getApplicationDocumentsDirectory();

    final imageDirectory = Directory(
      p.join(appDirectory.path, 'payment_proofs'),
    );

    if (!await imageDirectory.exists()) {
      await imageDirectory.create(recursive: true);
    }

    final fileName =
        'bukti_${DateTime.now().microsecondsSinceEpoch}.jpg';

    final targetPath = p.join(imageDirectory.path, fileName);

    final compressedImage =
        await FlutterImageCompress.compressAndGetFile(
      pickedImage.path,
      targetPath,
      minWidth: 1200,
      minHeight: 1200,
      quality: 80,
      format: CompressFormat.jpeg,
      keepExif: false,
    );

    if (compressedImage == null) {
      throw Exception('Gagal mengompres bukti pembayaran.');
    }

    return compressedImage.path;
  }
}
