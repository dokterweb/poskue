import 'package:flutter/material.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/currency_helper.dart';

import 'models/cart_item.dart';
import 'sales_repository.dart';
import '../sales_history/sales_history_repository.dart';

class SalesEditScreen extends StatefulWidget {
  final int saleId;

  const SalesEditScreen({
    super.key,
    required this.saleId,
  });

  @override
  State<SalesEditScreen> createState() => _SalesEditScreenState();
}

class _SalesEditScreenState extends State<SalesEditScreen> {
  final SalesRepository _salesRepository = SalesRepository();
  final SalesHistoryRepository _historyRepository =
      SalesHistoryRepository();

  final TextEditingController _searchController =
      TextEditingController();
  final List<CartItem> _cart = [];

  List<Map<String, dynamic>> _products = [];

  // Jumlah stok yang tersedia sebelum memperhitungkan
  // reservasi transaksi yang sedang diedit.
  final Map<int, int> _stockByProductId = {};

  // Jumlah produk yang sudah direservasi oleh transaksi lama.
  final Map<int, int> _reservedQty = {};

  int _totalBayar = 0;

  bool _isLoading = true;
  bool _isSaving = false;

  String _invoice = '';
  String _keyword = '';

  int get _totalPrice =>
      _cart.fold(0, (sum, item) => sum + item.total);

  int get _totalHpp =>
      _cart.fold(0, (sum, item) => sum + item.totalHpp);

  int get _remaining => _totalPrice - _totalBayar;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    try {
      final detail = await _historyRepository.getSaleDetail(
        widget.saleId,
      );

      if (detail == null) {
        throw Exception('Transaksi tidak ditemukan.');
      }

      final sale =
          detail['sale'] as Map<String, dynamic>;

      if (sale['jenis'] != 'pre_order') {
        throw Exception('Hanya Pre Order yang dapat diedit.');
      }

      final details =
          detail['details'] as List<Map<String, dynamic>>;

      final db = await AppDatabase.instance.database;

      final products = await db.query(
        'produks',
        columns: ['id', 'stock', 'is_active'],
      );

      final Map<int, Map<String, dynamic>> productMap = {
        for (final product in products)
          (product['id'] as num).toInt(): product,
      };

      final List<CartItem> initialCart = [];

      final Map<int, int> reserved = {};

      for (final item in details) {
        final productId =
            (item['product_id'] as num).toInt();

        final qty = (item['qty'] as num).toInt();

        if (qty <= 0) {
          throw Exception('Detail jumlah produk tidak valid.');
        }

        reserved[productId] =
            (reserved[productId] ?? 0) + qty;

        initialCart.add(
          CartItem(
            productId: productId,
            namaProduk: item['nama_produk'].toString(),
            hpp: (item['total_hpp'] as num).toInt() ~/ qty,
            price: (item['price'] as num).toInt(),
            qty: qty,
            discount: (item['discount'] as num).toInt(),
          ),
        );
      }

      if (!mounted) return;

      setState(() {
        _invoice = sale['invoice'].toString();

        _totalBayar =
            (detail['total_bayar'] as num).toInt();

        _cart.addAll(initialCart);

        _reservedQty.addAll(reserved);

        for (final entry in productMap.entries) {
          _stockByProductId[entry.key] =
              (entry.value['stock'] as num).toInt();
        }

        _isLoading = false;
      });

      await _loadProducts();
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Future<void> _loadProducts() async {
    try {
      final products = await _salesRepository.getProducts(
        keyword: _keyword,
      );

      if (!mounted) return;

      setState(() {
        _products = products;

        for (final product in products) {
          final id = (product['id'] as num).toInt();

          _stockByProductId[id] =
              (product['stock'] as num).toInt();
        }
      });
    } catch (e) {
      if (!mounted) return;
      _showMessage('Gagal memuat produk: $e', isError: true);
    }
  }

  int _availableStock(int productId) {
    final stock = _stockByProductId[productId] ?? 0;
    final reserved = _reservedQty[productId] ?? 0;

    return stock + reserved;
  }

  void _addProduct(Map<String, dynamic> product) {
    final productId = (product['id'] as num).toInt();

    final existingIndex = _cart.indexWhere(
      (item) => item.productId == productId,
    );

    if (existingIndex >= 0) {
      _changeQty(_cart[existingIndex], 1);
      return;
    }

    if (_availableStock(productId) < 1) {
      _showMessage('Stok tidak mencukupi.', isError: true);
      return;
    }

    setState(() {
      _cart.add(
        CartItem(
          productId: productId,
          namaProduk: product['nama_produk'].toString(),
          barcode: product['barcode']?.toString(),
          hpp: (product['hpp'] as num).toInt(),
          price: (product['price'] as num).toInt(),
        ),
      );
    });
  }

  void _changeQty(CartItem item, int change) {
    final index = _cart.indexOf(item);

    if (index < 0) return;

    final newQty = item.qty + change;

    if (newQty <= 0) {
      _removeProduct(item);
      return;
    }

    if (newQty > _availableStock(item.productId)) {
      _showMessage(
        'Stok tersedia hanya '
        '${_availableStock(item.productId)} pcs.',
        isError: true,
      );
      return;
    }

    setState(() {
      item.qty = newQty;

    });
  }

  void _removeProduct(CartItem item) {
    setState(() {
      _cart.remove(item);
    });
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;

    if (_cart.isEmpty) {
      _showMessage(
        'Pesanan tidak boleh kosong.',
        isError: true,
      );
      return;
    }

    if (_totalPrice < _totalBayar) {
      _showMessage(
        'Total tagihan baru lebih kecil daripada '
        'pembayaran yang sudah diterima.',
        isError: true,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.edit_note,
          size: 42,
          color: Colors.orange,
        ),
        title: const Text('Simpan Perubahan?'),
        content: Text(
          'Pesanan $_invoice akan diperbarui.\n\n'
          'Total tagihan baru: '
          '${CurrencyHelper.format(_totalPrice)}\n'
          'Total dibayar: '
          '${CurrencyHelper.format(_totalBayar)}\n'
          'Sisa tagihan: '
          '${CurrencyHelper.format(_remaining)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Simpan Perubahan'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);

    try {
      await _salesRepository.updatePreOrder(
        saleId: widget.saleId,
        items: _cart.map((item) => item.copy()).toList(),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesanan berhasil diperbarui.'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  Widget _sectionTitle(String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _buildCartItem(CartItem item) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.namaProduk,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Hapus produk',
                  onPressed: () => _removeProduct(item),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            Text(
              '${item.qty} pcs × '
              '${CurrencyHelper.format(item.price)}',
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _changeQty(item, -1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  '${item.qty}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _changeQty(item, 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                const Spacer(),
                Text(
                  CurrencyHelper.format(item.total),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),

          ],
        ),
      ),
    );
  }

  Widget _buildProductItem(Map<String, dynamic> product) {
    final id = (product['id'] as num).toInt();

    final cartItem = _cart.where(
      (item) => item.productId == id,
    );

    final alreadyAdded = cartItem.isNotEmpty;

    final stock = _availableStock(id);

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        title: Text(
          product['nama_produk'].toString(),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${CurrencyHelper.format((product['price'] as num).toInt())}'
          ' • Stok tersedia: $stock pcs',
        ),
        trailing: FilledButton.tonalIcon(
          onPressed: stock <= 0 ? null : () => _addProduct(product),
          icon: Icon(
            alreadyAdded ? Icons.add : Icons.add_shopping_cart,
            size: 18,
          ),
          label: Text(alreadyAdded ? 'Tambah lagi' : 'Tambah'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Edit Pesanan'),
            Text(
              'Invoice $_invoice',
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // KERANJANG
                      _sectionTitle(
                        'Produk Pesanan',
                        trailing: Text('${_cart.length} produk'),
                      ),

                      if (_cart.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('Belum ada produk dalam pesanan.'),
                        ),

                      for (final item in _cart)
                        _buildCartItem(item),

                      const Divider(height: 28),

                      // PENCARIAN PRODUK
                      _sectionTitle('Tambah Produk'),

                      TextField(
                        controller: _searchController,
                        onChanged: (value) {
                          _keyword = value;
                          _loadProducts();
                        },
                        decoration: InputDecoration(
                          hintText: 'Cari nama produk atau barcode...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _keyword.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    _keyword = '';
                                    _loadProducts();
                                  },
                                  icon: const Icon(Icons.close),
                                ),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      if (_products.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Produk tidak ditemukan.'),
                        ),

                      for (final product in _products)
                        _buildProductItem(product),

                      const Divider(height: 28),

                      // RINGKASAN
                      _sectionTitle('Ringkasan Pesanan'),

                      _summaryRow('Total HPP', _totalHpp),
                      _summaryRow('Total penjualan', _totalPrice),

                      const Divider(),

                      _summaryRow(
                        'Total tagihan',
                        _totalPrice,
                        bold: true,
                      ),

                      _summaryRow(
                        'Total pembayaran sebelumnya',
                        _totalBayar,
                        color: Colors.green,
                      ),

                      _summaryRow(
                        'Sisa tagihan',
                        _remaining,
                        bold: true,
                        color: _remaining < 0
                            ? Colors.red
                            : Colors.green,
                      ),

                      if (_remaining < 0)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Total tagihan tidak boleh lebih kecil '
                            'dari pembayaran yang sudah diterima.',
                            style: TextStyle(
                              color: Colors.red,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
      bottomNavigationBar: _isLoading
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _isSaving ||
                            _cart.isEmpty ||
                            _remaining < 0
                        ? null
                        : _saveChanges,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(
                      _isSaving
                          ? 'Menyimpan perubahan...'
                          : 'Simpan Perubahan Pesanan',
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _summaryRow(
    String label,
    int amount, {
    bool bold = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : null,
              ),
            ),
          ),
          Text(
            CurrencyHelper.format(amount),
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : null,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
