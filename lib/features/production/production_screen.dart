import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'production_repository.dart';

class ProductionScreen extends StatefulWidget {
  const ProductionScreen({super.key});

  @override
  State<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends State<ProductionScreen> {
  final ProductionRepository _repository = ProductionRepository();

  List<Map<String, Object?>> _history = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final result = await _repository.getHistory();

      if (!mounted) return;

      setState(() {
        _history = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Gagal memuat produksi: $e', error: true);
    }
  }

  void _message(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red : Colors.green,
      ),
    );
  }

  String _formatDate(String value) {
    final date = DateTime.parse(value);

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Future<void> _showProductionDialog({
    Map<String, Object?>? production,
  }) async {
    final isEdit = production != null;
    final products = await _repository.getProducts();

    if (!mounted) return;

    if (products.isEmpty && !isEdit) {
      _message('Tambahkan produk terlebih dahulu.', error: true);
      return;
    }

    final qtyController = TextEditingController(
      text: isEdit ? production['qty'].toString() : '',
    );

    final noteController = TextEditingController(
      text: production?['catatan']?.toString() ?? '',
    );

    final initialDate = isEdit
        ? DateTime.parse(production['tanggal'].toString())
        : DateTime.now();

    DateTime selectedDate = initialDate;
    int? selectedProductId = isEdit
        ? production['product_id'] as int
        : products.first['id'] as int;

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                isEdit ? 'Edit Produksi' : 'Catat Produksi',
              ),
              content: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isEdit)
                          InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Produk',
                              prefixIcon: Icon(Icons.inventory_2_outlined),
                            ),
                            child: Text(
                              production['nama_produk'].toString(),
                            ),
                          )
                        else
                          DropdownButtonFormField<int>(
                            initialValue: selectedProductId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Produk',
                              prefixIcon: Icon(Icons.inventory_2_outlined),
                            ),
                            items: products.map((product) {
                              return DropdownMenuItem<int>(
                                value: product['id'] as int,
                                child: Text(
                                  product['nama_produk'].toString(),
                                ),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setDialogState(() {
                                selectedProductId = value;
                              });
                            },
                          ),

                        const SizedBox(height: 12),

                        TextFormField(
                          controller: qtyController,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Jumlah Produksi (pcs)',
                            prefixIcon: Icon(Icons.numbers),
                          ),
                          validator: (value) {
                            final qty = int.tryParse(value ?? '');

                            if (qty == null || qty <= 0) {
                              return 'Masukkan jumlah lebih dari 0';
                            }

                            return null;
                          },
                        ),

                        const SizedBox(height: 12),

                        InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: dialogContext,
                              initialDate: selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );

                            if (picked != null) {
                              setDialogState(() {
                                selectedDate = picked;
                              });
                            }
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal Produksi',
                              prefixIcon: Icon(Icons.calendar_today),
                            ),
                            child: Text(
                              _formatDate(selectedDate.toIso8601String()),
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        TextFormField(
                          controller: noteController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Catatan (Opsional)',
                            prefixIcon: Icon(Icons.notes),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Batal'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    if (formKey.currentState!.validate() &&
                        selectedProductId != null) {
                      Navigator.pop(dialogContext, true);
                    }
                  },
                  icon: const Icon(Icons.save),
                  label: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );

    // Ambil nilai sebelum controller dilepaskan.
    final qty = int.tryParse(qtyController.text);
    final note = noteController.text.trim();

    // Tunggu animasi dialog selesai.
    Future.delayed(const Duration(milliseconds: 300), () {
      qtyController.dispose();
      noteController.dispose();
    });

    if (result != true || !mounted) return;

    final productId = selectedProductId;

    if (qty == null || productId == null) return;

    try {
      if (isEdit) {
        await _repository.updateProduction(
          productionId: production['production_id'] as int,
          qty: qty,
          productionDate: selectedDate,
          catatan: note.isEmpty ? null : note,
        );
      } else {
        await _repository.createProduction(
          productId: productId,
          qty: qty,
          productionDate: selectedDate,
          catatan: note.isEmpty ? null : note,
        );
      }

      if (!mounted) return;

      await _loadHistory();

      _message(
        isEdit
            ? 'Produksi berhasil diperbarui'
            : 'Produksi berhasil dicatat',
      );
    } catch (e) {
      if (!mounted) return;
      _message('Gagal menyimpan produksi: $e', error: true);
    }
  }

  Future<void> _deleteProduction(
    Map<String, Object?> production,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Produksi'),
        content: Text(
          'Hapus produksi ${production['nomor_produksi']}?\n\n'
          'Stok akan dikurangi kembali sebanyak '
          '${production['qty']} pcs.',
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
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await _repository.deleteProduction(
        production['production_id'] as int,
      );

      if (!mounted) return;

      await _loadHistory();
      _message('Produksi berhasil dihapus');
    } catch (e) {
      if (!mounted) return;
      _message('Gagal menghapus produksi: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Produksi',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _history.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.factory_outlined,
                        size: 60,
                        color: Colors.grey,
                      ),
                      SizedBox(height: 12),
                      Text('Belum ada riwayat produksi'),
                      Text(
                        'Catat produksi pertama kamu.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadHistory,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _history.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = _history[index];

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const CircleAvatar(
                                    backgroundColor: Color(0xFFE5F5E9),
                                    child: Icon(
                                      Icons.factory_outlined,
                                      color: Colors.green,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['nama_produk'].toString(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          item['nomor_produksi'].toString(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '+${item['qty']} pcs',
                                    style: const TextStyle(
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today,
                                    size: 15,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      _formatDate(
                                        item['tanggal'].toString(),
                                      ),
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _showProductionDialog(
                                          production: item,
                                        );
                                      } else if (value == 'delete') {
                                        _deleteProduction(item);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'edit',
                                        child: Row(
                                          children: [
                                            Icon(Icons.edit_outlined),
                                            SizedBox(width: 8),
                                            Text('Edit'),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.delete_outline,
                                              color: Colors.red,
                                            ),
                                            SizedBox(width: 8),
                                            Text('Hapus'),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              if (item['catatan'] != null &&
                                  item['catatan'].toString().isNotEmpty)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    item['catatan'].toString(),
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showProductionDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Catat Produksi'),
      ),
    );
  }
}
