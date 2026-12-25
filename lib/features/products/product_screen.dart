import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/services/image_service.dart';
import '../../core/utils/currency_helper.dart';
import 'product_repository.dart';

class ProductScreen extends StatefulWidget {
  const ProductScreen({super.key});

  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  final ProductRepository _repository = ProductRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, Object?>> _products = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    try {
      final result = await _repository.getAll(keyword: _searchController.text);

      if (!mounted) return;

      setState(() {
        _products = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);
      _message('Gagal memuat produk: $e', error: true);
    }
  }

  void _message(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red : Colors.green,
      ),
    );
  }

  Future<void> _deleteImageSafely(String? imagePath) async {
    if (imagePath == null || imagePath.isEmpty) return;

    try {
      await ImageService.deleteImage(imagePath);
    } catch (_) {
      // Kegagalan menghapus file tidak boleh membatalkan
      // penyimpanan data produk yang sudah berhasil.
    }
  }

  Future<void> _showProductDialog({Map<String, Object?>? product}) async {
    final isEdit = product != null;

    final categories = await _repository.getCategories();

    if (!mounted) return;

    final nameController = TextEditingController(
      text: product?['nama_produk']?.toString() ?? '',
    );

    final barcodeController = TextEditingController(
      text: product?['barcode']?.toString() ?? '',
    );

    final hppController = TextEditingController(
      text: _formatThousands(product?['hpp']?.toString() ?? '0'),
    );

    final priceController = TextEditingController(
      text: _formatThousands(product?['price']?.toString() ?? '0'),
    );

    final stockController = TextEditingController(text: '0');

    int? selectedCategory = product?['category_id'] as int?;

    // Foto yang sudah tersimpan di database.
    final oldImagePath = product?['gambar_produk']?.toString();

    // Foto yang akan disimpan jika pengguna menekan Simpan.
    String? selectedImagePath = oldImagePath;

    // File foto baru yang dibuat selama dialog dibuka.
    // File ini dibersihkan jika dialog dibatalkan atau DB gagal menyimpan.
    String? newImagePath;

    bool isPickingImage = false;

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(isEdit ? 'Edit Produk' : 'Tambah Produk'),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Foto produk.
                        Column(
                          children: [
                            Container(
                              width: 150,
                              height: 130,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child:
                                  selectedImagePath != null &&
                                      selectedImagePath!.isNotEmpty
                                  ? Image.file(
                                      File(selectedImagePath!),
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) {
                                            return const Icon(
                                              Icons.broken_image_outlined,
                                              size: 45,
                                              color: Colors.grey,
                                            );
                                          },
                                    )
                                  : const Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.image_outlined,
                                          size: 40,
                                          color: Colors.grey,
                                        ),
                                        SizedBox(height: 6),
                                        Text(
                                          'Belum ada foto',
                                          style: TextStyle(
                                            color: Colors.grey,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: isPickingImage
                                      ? null
                                      : () async {
                                          setDialogState(() {
                                            isPickingImage = true;
                                          });

                                          try {
                                            final imagePath =
                                                await ImageService.pickAndSaveProductImage();

                                            if (imagePath != null) {
                                              // Hapus foto sementara sebelumnya,
                                              // tetapi jangan hapus foto lama DB.
                                              if (newImagePath != null &&
                                                  newImagePath !=
                                                      oldImagePath) {
                                                await _deleteImageSafely(
                                                  newImagePath,
                                                );
                                              }

                                              newImagePath = imagePath;
                                              selectedImagePath = imagePath;
                                            }
                                          } catch (e) {
                                            if (dialogContext.mounted) {
                                              ScaffoldMessenger.of(
                                                dialogContext,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Gagal memilih foto: $e',
                                                  ),
                                                ),
                                              );
                                            }
                                          } finally {
                                            if (dialogContext.mounted) {
                                              setDialogState(() {
                                                isPickingImage = false;
                                              });
                                            }
                                          }
                                        },
                                  icon: isPickingImage
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.photo_library_outlined,
                                        ),
                                  label: const Text('Pilih Foto'),
                                ),
                                if (selectedImagePath != null) ...[
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Hapus foto',
                                    onPressed: isPickingImage
                                        ? null
                                        : () {
                                            setDialogState(() {
                                              selectedImagePath = null;
                                            });
                                          },
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.red,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const Text(
                              'Foto otomatis dikompres sebelum disimpan.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        TextFormField(
                          controller: nameController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Nama Produk',
                            prefixIcon: Icon(Icons.inventory_2_outlined),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Nama produk wajib diisi';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),

                        DropdownButtonFormField<int?>(
                          initialValue: selectedCategory,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Kategori',
                            prefixIcon: Icon(Icons.category_outlined),
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Tanpa Kategori'),
                            ),
                            ...categories.map((category) {
                              return DropdownMenuItem<int?>(
                                value: category['id'] as int,
                                child: Text(
                                  category['nama_kategori'].toString(),
                                ),
                              );
                            }),
                          ],
                          onChanged: (value) {
                            setDialogState(() {
                              selectedCategory = value;
                            });
                          },
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: hppController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            _ThousandsSeparatorInputFormatter(),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'HPP (Rp)',
                            prefixIcon: Icon(Icons.calculate_outlined),
                          ),
                          validator: _validateNumber,
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: priceController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            _ThousandsSeparatorInputFormatter(),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Harga Jual (Rp)',
                            prefixIcon: Icon(Icons.sell_outlined),
                          ),
                          validator: _validateNumber,
                        ),

                        if (!isEdit) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: stockController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              _ThousandsSeparatorInputFormatter(),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Stok Awal (pcs)',
                              prefixIcon: Icon(Icons.warehouse_outlined),
                              helperText: 'Isi 0 jika belum memiliki stok.',
                            ),
                            validator: _validateNumber,
                          ),
                        ],

                        if (isEdit) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Stok saat ini: ${product['stock']} pcs\n'
                              'Perubahan stok dilakukan melalui menu Inventory.',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isPickingImage
                      ? null
                      : () => Navigator.pop(dialogContext, false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: isPickingImage
                      ? null
                      : () {
                          if (formKey.currentState!.validate()) {
                            Navigator.pop(dialogContext, true);
                          }
                        },
                  child: Text(isEdit ? 'Simpan' : 'Tambah'),
                ),
              ],
            );
          },
        );
      },
    );

    // Controller tetap dipertahankan selama proses penyimpanan selesai.
    if (result != true || !mounted) {
      await _deleteImageSafely(newImagePath);
      nameController.dispose();
      barcodeController.dispose();
      hppController.dispose();
      priceController.dispose();
      stockController.dispose();
      return;
    }

    try {
      if (isEdit) {
        await _repository.update(
          id: product['id'] as int,
          namaProduk: nameController.text,
          barcode: barcodeController.text,
          categoryId: selectedCategory,
          hpp: _parseFormattedNumber(hppController.text),
          price: _parseFormattedNumber(priceController.text),
          gambarProduk: selectedImagePath,
        );
      } else {
        await _repository.create(
          namaProduk: nameController.text,
          barcode: barcodeController.text,
          categoryId: selectedCategory,
          hpp: _parseFormattedNumber(hppController.text),
          price: _parseFormattedNumber(priceController.text),
          stock: _parseFormattedNumber(stockController.text),
          gambarProduk: selectedImagePath,
        );
      }

      // DB sudah berhasil menyimpan path baru. Sekarang aman membersihkan
      // foto lama atau foto baru yang sempat dipilih lalu dihapus dari form.
      if (oldImagePath != null &&
          oldImagePath.isNotEmpty &&
          oldImagePath != selectedImagePath) {
        await _deleteImageSafely(oldImagePath);
      }

      if (newImagePath != null && newImagePath != selectedImagePath) {
        await _deleteImageSafely(newImagePath);
      }

      if (!mounted) return;

      await _loadProducts();

      _message(
        isEdit ? 'Produk berhasil diperbarui' : 'Produk berhasil ditambahkan',
      );
    } on DatabaseException catch (e) {
      await _deleteImageSafely(newImagePath);

      if (!mounted) return;

      if (e.isUniqueConstraintError()) {
        _message('Barcode sudah digunakan produk lain.', error: true);
      } else {
        _message('Gagal menyimpan produk: $e', error: true);
      }
    } catch (e) {
      await _deleteImageSafely(newImagePath);

      if (!mounted) return;
      _message('Terjadi kesalahan: $e', error: true);
    } finally {
      nameController.dispose();
      barcodeController.dispose();
      hppController.dispose();
      priceController.dispose();
      stockController.dispose();
    }
  }

  String _formatThousands(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '0';

    final number = int.tryParse(digits);
    if (number == null) return '0';

    return number.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );
  }

  int _parseFormattedNumber(String value) {
    return int.parse(value.replaceAll('.', '').replaceAll(',', '').trim());
  }

  String? _validateNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Wajib diisi';
    }

    // Hilangkan pemisah ribuan sebelum validasi.
    // Contoh: "35.000" divalidasi sebagai "35000".
    final normalizedValue = value.replaceAll('.', '').replaceAll(',', '').trim();

    if (int.tryParse(normalizedValue) == null) {
      return 'Masukkan angka yang valid';
    }

    return null;
  }

  Future<void> _deactivateProduct(Map<String, Object?> product) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nonaktifkan Produk'),
        content: Text(
          'Nonaktifkan ${product['nama_produk']}?\n'
          'Produk tidak akan tampil dalam daftar aktif.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Nonaktifkan'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _repository.deactivate(product['id'] as int);

      if (!mounted) return;

      await _loadProducts();
      _message('Produk berhasil dinonaktifkan');
    } catch (e) {
      if (!mounted) return;
      _message('Gagal menonaktifkan produk: $e', error: true);
    }
  }

  Widget _productThumbnail(Map<String, Object?> product) {
    final imagePath = product['gambar_produk']?.toString();

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 60,
        height: 60,
        color: const Color(0xFFE9EDFF),
        child: imagePath != null && imagePath.isNotEmpty
            ? Image.file(
                File(imagePath),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.inventory_2_outlined,
                    color: Color(0xFF3347A9),
                  );
                },
              )
            : const Icon(Icons.inventory_2_outlined, color: Color(0xFF3347A9)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Produk',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => _loadProducts(),
              decoration: InputDecoration(
                hintText: 'Cari nama produk',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _searchController.clear();
                    _loadProducts();
                  },
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _products.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 60,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 12),
                        Text('Belum ada produk'),
                        Text(
                          'Silakan tambahkan produk baru.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadProducts,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                      itemCount: _products.length,
                      itemBuilder: (context, index) {
                        final product = _products[index];

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    _productThumbnail(product),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            product['nama_produk'].toString(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                          Text(
                                            product['nama_kategori']
                                                    ?.toString() ??
                                                'Tanpa Kategori',
                                            style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      onSelected: (value) {
                                        if (value == 'edit') {
                                          _showProductDialog(product: product);
                                        } else if (value == 'deactivate') {
                                          _deactivateProduct(product);
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit'),
                                        ),
                                        PopupMenuItem(
                                          value: 'deactivate',
                                          child: Text('Nonaktifkan'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const Divider(height: 24),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _infoItem(
                                        'HPP',
                                        CurrencyHelper.format(
                                          product['hpp'] as int,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: _infoItem(
                                        'Harga Jual',
                                        CurrencyHelper.format(
                                          product['price'] as int,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: _infoItem(
                                        'Stok',
                                        '${product['stock']} pcs',
                                      ),
                                    ),
                                  ],
                                ),
                                if (product['barcode'] != null &&
                                    product['barcode']
                                        .toString()
                                        .isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Barcode: ${product['barcode']}',
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showProductDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Produk'),
      ),
    );
  }

  Widget _infoItem(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(color: Colors.grey, fontSize: 11)),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
      ],
    );
  }
}

/// Menampilkan pemisah ribuan saat pengguna mengetik angka.
/// Nilai tetap dapat dikonversi kembali menjadi integer sebelum disimpan.
class _ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    // Pertahankan posisi kursor berdasarkan jumlah digit di sebelah kiri kursor.
    final oldCursor = newValue.selection.baseOffset.clamp(
      0,
      newValue.text.length,
    );
    final digitsBeforeCursor = newValue.text
        .substring(0, oldCursor)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;

    var newCursor = 0;
    var countedDigits = 0;

    while (newCursor < formatted.length &&
        countedDigits < digitsBeforeCursor) {
      if (RegExp(r'[0-9]').hasMatch(formatted[newCursor])) {
        countedDigits++;
      }
      newCursor++;
    }

    // Jika ada pemisah tepat setelah digit, tempatkan kursor setelah pemisah.
    if (newCursor < formatted.length && formatted[newCursor] == '.') {
      newCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }
}
