import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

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
      final result = await _repository.getAll(
        keyword: _searchController.text,
      );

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

  Future<void> _showProductDialog({
    Map<String, Object?>? product,
  }) async {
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
      text: product?['hpp']?.toString() ?? '0',
    );

    final priceController = TextEditingController(
      text: product?['price']?.toString() ?? '0',
    );

    final stockController = TextEditingController(text: '0');

    int? selectedCategory =
        product?['category_id'] as int?;

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                isEdit ? 'Edit Produk' : 'Tambah Produk',
              ),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: nameController,
                          textCapitalization:
                              TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Nama Produk',
                            prefixIcon: Icon(Icons.inventory_2_outlined),
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.trim().isEmpty) {
                              return 'Nama produk wajib diisi';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: barcodeController,
                          decoration: const InputDecoration(
                            labelText: 'Barcode (Opsional)',
                            prefixIcon: Icon(Icons.qr_code_scanner),
                          ),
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
                            FilteringTextInputFormatter.digitsOnly,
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
                            FilteringTextInputFormatter.digitsOnly,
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
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Stok Awal (pcs)',
                              prefixIcon: Icon(Icons.warehouse_outlined),
                              helperText:
                                  'Isi 0 jika belum memiliki stok.',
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
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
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

    // Beri waktu animasi dialog selesai sebelum dispose controller.
    Future.delayed(const Duration(milliseconds: 300), () {
    nameController.dispose();
    barcodeController.dispose();
    hppController.dispose();
    priceController.dispose();
    stockController.dispose();
    });

    if (result != true || !mounted) {
    return;
    }

    try {
      if (isEdit) {
        await _repository.update(
          id: product['id'] as int,
          namaProduk: nameController.text,
          barcode: barcodeController.text,
          categoryId: selectedCategory,
          hpp: int.parse(hppController.text),
          price: int.parse(priceController.text),
        );
      } else {
        await _repository.create(
          namaProduk: nameController.text,
          barcode: barcodeController.text,
          categoryId: selectedCategory,
          hpp: int.parse(hppController.text),
          price: int.parse(priceController.text),
          stock: int.parse(stockController.text),
        );
      }

      if (!mounted) return;

      await _loadProducts();

      _message(
        isEdit
            ? 'Produk berhasil diperbarui'
            : 'Produk berhasil ditambahkan',
      );
    } on DatabaseException catch (e) {
      if (!mounted) return;

      if (e.isUniqueConstraintError()) {
        _message(
          'Barcode sudah digunakan produk lain.',
          error: true,
        );
      } else {
        _message('Gagal menyimpan produk: $e', error: true);
      }
    } catch (e) {
      if (!mounted) return;
      _message('Terjadi kesalahan: $e', error: true);
    } finally {
    // Controller sudah dijadwalkan untuk dispose
    // setelah animasi dialog selesai.
    }
  }

  String? _validateNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Wajib diisi';
    }

    if (int.tryParse(value) == null) {
      return 'Masukkan angka yang valid';
    }

    return null;
  }

  Future<void> _deactivateProduct(
    Map<String, Object?> product,
  ) async {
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
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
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
                hintText: 'Cari nama produk atau barcode...',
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
                          padding: const EdgeInsets.fromLTRB(
                            16, 0, 16, 90,
                          ),
                          itemCount: _products.length,
                          itemBuilder: (context, index) {
                            final product = _products[index];

                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE9EDFF),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: const Icon(
                                            Icons.inventory_2_outlined,
                                            color: Color(0xFF3347A9),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                product['nama_produk']
                                                    .toString(),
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
                                              _showProductDialog(
                                                product: product,
                                              );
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
        Text(
          title,
          style: const TextStyle(
            color: Colors.grey,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
