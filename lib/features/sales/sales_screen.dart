import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/currency_helper.dart';
import '../categories/category_screen.dart';
import '../products/product_screen.dart';
import '../production/production_screen.dart';
import '../inventory/inventory_screen.dart';
import '../sales_history/sales_history_screen.dart';
import '../sales_history/sales_detail_screen.dart';

import 'models/cart_item.dart';
import 'sales_repository.dart';
import '../profile/profile_screen.dart';
import '../customers/customers_screen.dart';
import '../reports/financial_report_screen.dart';
import '../backup/backup_screen.dart';
import '../reset_data/reset_data_screen.dart';

import '../bank_accounts/bank_account_screen.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final SalesRepository _repository = SalesRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _products = [];
  final List<CartItem> _cart = [];

  List<Map<String, dynamic>> _categories = [];
  int? _selectedCategoryId;
  String _storeName = 'POS Kue';

  List<Map<String, dynamic>> get _filteredProducts {
    if (_selectedCategoryId == null) return _products;

    return _products.where((product) {
      return product['category_id'] == _selectedCategoryId;
    }).toList();
  }

  bool _isLoading = true;
  bool _isSaving = false;

  String _keyword = '';

  int get _totalPrice => _cart.fold(0, (sum, item) => sum + item.total);

  int get _totalQty => _cart.fold(0, (sum, item) => sum + item.qty);

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await Future.wait([
      _loadProducts(),
      _loadCategories(),
      _loadStoreProfile(),
    ]);
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _repository.getCategories();

      if (!mounted) return;

      setState(() {
        _categories = categories;
      });
    } catch (e) {
      if (mounted) {
        _showMessage('Gagal memuat kategori: $e', isError: true);
      }
    }
  }

  Future<void> _loadStoreProfile() async {
    try {
      final db = await AppDatabase.instance.database;

      final result = await db.query(
        'profile',
        where: 'id = ?',
        whereArgs: [1],
        limit: 1,
      );

      if (!mounted) return;

      if (result.isNotEmpty) {
        setState(() {
          _storeName = result.first['nama_toko']?.toString() ?? 'POS Kue';
        });
      }
    } catch (_) {
      // Nama default tetap digunakan jika profil belum tersedia.
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    setState(() => _isLoading = true);

    try {
      final products = await _repository.getProducts(keyword: _keyword);

      if (!mounted) return;

      setState(() {
        _products = products;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);
      _showMessage('Gagal memuat produk: $e', isError: true);
    }
  }

  void _addToCart(Map<String, dynamic> product) {
    final productId = product['id'] as int;
    final stock = product['stock'] as int;

    final existingIndex = _cart.indexWhere(
      (item) => item.productId == productId,
    );

    if (existingIndex >= 0) {
      if (_cart[existingIndex].qty >= stock) {
        _showMessage('Stok tidak mencukupi.', isError: true);
        return;
      }

      setState(() {
        _cart[existingIndex].qty++;
      });
    } else {
      setState(() {
        _cart.add(
          CartItem(
            productId: productId,
            namaProduk: product['nama_produk'] as String,
            barcode: product['barcode'] as String?,
            hpp: product['hpp'] as int,
            price: product['price'] as int,
          ),
        );
      });
    }
  }

  void _changeQty(CartItem item, int change) {
    final index = _cart.indexOf(item);

    if (index < 0) return;

    final newQty = item.qty + change;

    if (newQty <= 0) {
      setState(() => _cart.removeAt(index));
      return;
    }

    final product = _products.firstWhere(
      (p) => p['id'] == item.productId,
      orElse: () => {'stock': 0},
    );

    final stock = product['stock'] as int;

    if (newQty > stock) {
      _showMessage('Stok tersedia hanya $stock pcs.', isError: true);
      return;
    }

    setState(() {
      item.qty = newQty;
    });
  }

  void _removeFromCart(CartItem item) {
    setState(() => _cart.remove(item));
  }

  Future<void> _openCheckout() async {
    if (_cart.isEmpty || _isSaving) return;

    final cartSnapshot = List<CartItem>.from(_cart);
    final totalPriceSnapshot = _totalPrice;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CheckoutDialog(totalPrice: totalPriceSnapshot),
    );

    if (result == null || !mounted) return;

    setState(() => _isSaving = true);

    try {
      final saleId = await _repository.createSale(
        items: cartSnapshot,
        jenis: result['jenis'] as String,
        customerName: result['customer_name'] as String?,
        customerPhone: result['customer_phone'] as String?,
        customerAddress: result['customer_address'] as String?,
        invoiceDiscount: (result['discount'] as num?)?.toInt() ?? 0,
        initialPayment: (result['payment'] as num?)?.toInt() ?? 0,
        dpPercentage: (result['dp_percentage'] as num?)?.toDouble() ?? 0,
        paymentMethod: result['method'] as String? ?? 'tunai',
        note: result['note'] as String?,
        saleDate: result['sale_date'] as DateTime,
        initialPaymentProofPath: result['payment_proof'] as String?,
      );

      String? invoiceText;
      if (result['jenis'] == 'pre_order') {
        invoiceText = await _repository.getPreOrderInvoice(saleId);
      }

      if (!mounted) return;

      setState(() {
        _cart.clear();
        _isSaving = false;
      });

      await _loadProducts();
      if (!mounted) return;

      if (invoiceText != null && invoiceText.isNotEmpty) {
        await _showPreOrderInvoice(invoiceText);
      }

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SalesDetailScreen(saleId: saleId)),
      );

      if (!mounted) return;
      await _loadProducts();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage('Gagal menyimpan penjualan: $e', isError: true);
    }
  }

  Future<void> _showPreOrderInvoice(String invoiceText) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invoice Pre Order'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: SelectableText(invoiceText),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await SharePlus.instance.share(
                ShareParams(
                  text: invoiceText,
                  subject: 'Invoice Pre Order',
                ),
              );
            },
            icon: const Icon(Icons.chat),
            label: const Text('Share WhatsApp'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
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
            Text(
              _storeName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const Text('Point of Sale', style: TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: _handleMenu,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'products',
                child: ListTile(
                  leading: Icon(Icons.inventory_2_outlined),
                  title: Text('Kelola Produk'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'categories',
                child: ListTile(
                  leading: Icon(Icons.category_outlined),
                  title: Text('Kategori'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'production',
                child: ListTile(
                  leading: Icon(Icons.factory_outlined),
                  title: Text('Produksi'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'inventory',
                child: ListTile(
                  leading: Icon(Icons.warehouse_outlined),
                  title: Text('Inventori'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'history',
                child: ListTile(
                  leading: Icon(Icons.receipt_long_outlined),
                  title: Text('Riwayat Transaksi'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'customers',
                child: ListTile(
                  leading: Icon(Icons.people_outline),
                  title: Text('Data Customer'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'financial_report',
                child: ListTile(
                  leading: Icon(Icons.assessment_outlined),
                  title: Text('Laporan Keuangan'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  leading: Icon(Icons.store_outlined),
                  title: Text('Profil Toko'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'bank_accounts',
                child: ListTile(
                  leading: Icon(Icons.account_balance_outlined),
                  title: Text('Rekening Bank'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'backup',
                child: ListTile(
                  leading: Icon(Icons.backup_outlined),
                  title: Text('Backup & Restore'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              /* PopupMenuItem(
                value: 'reset_data',
                child: ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: Colors.red,
                  ),
                  title: Text(
                    'Reset Data',
                    style: TextStyle(color: Colors.red),
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ), */
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                _keyword = value;
                _loadProducts();
              },
              decoration: InputDecoration(
                hintText: 'Cari nama produk',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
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
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _categoryChip(
                  label: 'Semua',
                  selected: _selectedCategoryId == null,
                  onTap: () {
                    setState(() => _selectedCategoryId = null);
                  },
                ),
                ..._categories.map((category) {
                  final id = category['id'] as int;
                  return _categoryChip(
                    label: category['nama_kategori'].toString(),
                    selected: _selectedCategoryId == id,
                    onTap: () {
                      setState(() => _selectedCategoryId = id);
                    },
                  );
                }),
              ],
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredProducts.isEmpty
                ? const Center(child: Text('Produk tidak ditemukan.'))
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final screenWidth = constraints.maxWidth;

                      // Jumlah kolom menyesuaikan lebar layar.
                      final crossAxisCount = screenWidth >= 1000
                          ? 4
                          : screenWidth >= 600
                          ? 3
                          : 2;

                      // Card dibuat lebih proporsional pada tablet.
                      final childAspectRatio = screenWidth >= 600 ? 0.70 : 0.60;

                      return GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: childAspectRatio,
                        ),
                        itemCount: _filteredProducts.length,
                        itemBuilder: (context, index) {
                          final product = _filteredProducts[index];

                          final cartIndex = _cart.indexWhere(
                            (item) => item.productId == product['id'],
                          );

                          return _buildProductCard(
                            product,
                            cartIndex < 0 ? null : _cart[cartIndex],
                          );
                        },
                      );
                    },
                  ),
          ),

          _buildCartPanel(),
        ],
      ),
    );
  }

  Widget _buildCartPanel() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(color: Theme.of(context).dividerColor),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Keranjang',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                Text('$_totalQty pcs'),
                const SizedBox(width: 12),
                Text('${_cart.length} produk'),
              ],
            ),
            if (_cart.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _cart.length,
                  itemBuilder: (context, index) {
                    final item = _cart[index];

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.namaProduk,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  CurrencyHelper.format(item.total),
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _changeQty(item, -1),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text('${item.qty}'),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _changeQty(item, 1),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _removeFromCart(item),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            const Divider(),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Total penjualan',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  CurrencyHelper.format(_totalPrice),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _cart.isEmpty || _isSaving ? null : _openCheckout,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shopping_cart_checkout),
                label: Text(_isSaving ? 'Menyimpan...' : 'Checkout'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: const Color(0xFFDCE4FF),
        labelStyle: TextStyle(
          color: selected ? const Color(0xFF3347A9) : Colors.black87,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        ),
        side: BorderSide(
          color: selected ? const Color(0xFF3347A9) : Colors.grey.shade300,
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product, CartItem? cartItem) {
    final price = (product['price'] as num).toInt();
    final stock = (product['stock'] as num).toInt();
    final imagePath = product['gambar_produk']?.toString();

    return Card(
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () => _addToCart(product),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // FOTO PRODUK
            AspectRatio(
              aspectRatio: 4 / 3,
              child: SizedBox(
                width: double.infinity,
                child: imagePath != null && imagePath.isNotEmpty
                    ? Image.file(
                        File(imagePath),
                        fit: BoxFit.cover,
                        width: double.infinity,
                        errorBuilder: (context, error, stackTrace) {
                          return _productImagePlaceholder();
                        },
                      )
                    : _productImagePlaceholder(),
              ),
            ),

            // INFORMASI PRODUK
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    product['nama_produk'].toString(),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    CurrencyHelper.format(price),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF3347A9),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    'Stok: $stock pcs',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: stock <= 5 ? Colors.red : Colors.grey,
                      fontSize: 11,
                    ),
                  ),

                  const SizedBox(height: 7),

                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: FilledButton.tonalIcon(
                      onPressed: () => _addToCart(product),
                      icon: Icon(
                        cartItem == null ? Icons.add : Icons.check,
                        size: 17,
                      ),
                      label: Text(
                        cartItem == null ? 'Tambah' : '${cartItem.qty} pcs',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Placeholder jika produk belum memiliki foto
  // atau file foto tidak ditemukan.
  Widget _productImagePlaceholder() {
    return Container(
      width: double.infinity,
      color: const Color(0xFFE9ECF5),
      child: const Icon(
        Icons.image_outlined,
        size: 48,
        color: Color(0xFF7183AA),
      ),
    );
  }

  void _handleMenu(String value) {
    switch (value) {
      case 'products':
        _openMenuScreen(const ProductScreen());
        break;

      case 'categories':
        _openMenuScreen(const CategoryScreen());
        break;

      case 'production':
        _openMenuScreen(const ProductionScreen());
        break;

      case 'inventory':
        _openMenuScreen(const InventoryScreen());
        break;

      case 'history':
        _openMenuScreen(const SalesHistoryScreen());
        break;

      case 'customers':
        _openMenuScreen(const CustomersScreen());
        break;

      case 'financial_report':
        _openMenuScreen(const FinancialReportScreen());
        break;

      case 'profile':
        _openMenuScreen(const ProfileScreen());
        break;

      case 'bank_accounts':
        _openMenuScreen(const BankAccountScreen());
        break;
        
      case 'backup':
        _openMenuScreen(const BackupScreen());
        break;

      /*  case 'reset_data':
        _openMenuScreen(const ResetDataScreen());
        break; */
    }
  }

  Future<void> _openMenuScreen(Widget screen) async {
    // Tunggu sampai proses penutupan PopupMenu selesai.
    await WidgetsBinding.instance.endOfFrame;

    if (!mounted) return;

    // Buka halaman setelah popup benar-benar selesai dilepas.
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

    if (!mounted) return;

    // Muat ulang data setelah kembali dari halaman.
    await _loadInitialData();
  }
}

class _CheckoutDialog extends StatefulWidget {
  final int totalPrice;

  const _CheckoutDialog({required this.totalPrice});

  @override
  State<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<_CheckoutDialog> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _discountController = TextEditingController(text: '0');
  final _paymentController = TextEditingController(text: '0');
  final _noteController = TextEditingController();
  final _dpPercentageController = TextEditingController(text: '50');

  XFile? _paymentProof;
  final ImagePicker _imagePicker = ImagePicker();

  String _jenis = 'regular';
  String _method = 'tunai';
  DateTime _saleDate = DateUtils.dateOnly(DateTime.now());

  bool _isPickingContact = false;

  @override
  void initState() {
    super.initState();
    // Jenis awal Regular, sehingga nominal pembayaran otomatis lunas.
    _paymentController.text = _formatNumber(widget.totalPrice.toString());
  }

  int get _discount {
    return int.tryParse(_discountController.text.replaceAll('.', '')) ?? 0;
  }

  int get _finalPrice =>
      (widget.totalPrice - _discount).clamp(0, widget.totalPrice);

  int get _payment =>
      int.tryParse(_paymentController.text.replaceAll('.', '')) ?? 0;

  double get _dpPercentage =>
      double.tryParse(_dpPercentageController.text.replaceAll(',', '.')) ?? 0;

  int get _dpAmount => (widget.totalPrice * _dpPercentage / 100).round();

  String _formatNumber(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    return digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  }

  void _formatNumberField(TextEditingController controller) {
    final formatted = _formatNumber(controller.text);
    if (controller.text == formatted) return;

    controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _discountController.dispose();
    _paymentController.dispose();
    _noteController.dispose();
    _dpPercentageController.dispose();
    super.dispose();
  }

  Future<void> _pickSaleDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _saleDate,
      firstDate: DateTime(2020),
      lastDate: DateUtils.dateOnly(DateTime.now()),
      helpText: 'Pilih Tanggal Transaksi',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );

    if (selectedDate == null || !mounted) return;

    setState(() {
      _saleDate = DateUtils.dateOnly(selectedDate);
    });
  }

  String _formatSaleDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day-$month-${date.year}';
  }

  Future<void> _pickContact() async {
    if (_isPickingContact) return;

    setState(() => _isPickingContact = true);

    try {
      // Minta izin membaca kontak HP.
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );

      if (!mounted) return;

      if (permission != PermissionStatus.granted) {
        _showError(
          'Izin membaca kontak belum diberikan. '
          'Silakan izinkan akses kontak.',
        );
        return;
      }

      // Buka pemilih kontak bawaan Android.
      final contact = await FlutterContacts.native.showPicker(
        properties: {ContactProperty.name, ContactProperty.phone},
      );

      if (!mounted || contact == null) return;

      if (contact.phones.isEmpty) {
        _showError('Kontak ini belum memiliki nomor telepon.');
        return;
      }

      final name = contact.displayName?.trim() ?? '';
      final phone = contact.phones.first.number.trim();

      if (name.isEmpty || phone.isEmpty) {
        _showError('Nama atau nomor telepon kontak tidak tersedia.');
        return;
      }

      setState(() {
        _nameController.text = name;
        _phoneController.text = phone;
      });
    } catch (e) {
      if (!mounted) return;
      _showError('Gagal mengambil kontak: $e');
    } finally {
      if (mounted) {
        setState(() => _isPickingContact = false);
      }
    }
  }

  Future<void> _pickPaymentProof() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1600,
      );

      if (!mounted || image == null) return;

      setState(() {
        _paymentProof = image;
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memilih bukti pembayaran: $e')),
      );
    }
  }

  // Salin gambar dari cache ImagePicker ke direktori permanen aplikasi.
  Future<String> _savePaymentProofPermanently(XFile image) async {
    final appDir = await getApplicationDocumentsDirectory();

    final proofDir = Directory(
      '${appDir.path}${Platform.pathSeparator}payment_proofs',
    );

    if (!await proofDir.exists()) {
      await proofDir.create(recursive: true);
    }

    final originalName = image.name;
    final dotIndex = originalName.lastIndexOf('.');
    final extension = dotIndex >= 0 ? originalName.substring(dotIndex) : '.jpg';

    final fileName =
        'payment_${DateTime.now().microsecondsSinceEpoch}$extension';

    final destination = '${proofDir.path}${Platform.pathSeparator}$fileName';

    final savedFile = await File(image.path).copy(destination);
    return savedFile.path;
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final address = _addressController.text.trim();

    // Pre Order hanya menyimpan persentase DP sebagai nilai tagihan,
    // bukan sebagai pembayaran yang sudah diterima.
    if (_jenis == 'pre_order') {
      if (name.isEmpty) {
        _showError('Nama pelanggan wajib diisi.');
        return;
      }
      if (phone.isEmpty) {
        _showError('Nomor telepon pelanggan wajib diisi.');
        return;
      }
      if (address.isEmpty) {
        _showError('Alamat pelanggan wajib diisi.');
        return;
      }
      if (_dpPercentage <= 0 || _dpPercentage > 100) {
        _showError('Persentase DP harus lebih dari 0 dan maksimal 100%.');
        return;
      }

      Navigator.pop(context, <String, dynamic>{
        'jenis': 'pre_order',
        'customer_name': name,
        'customer_phone': phone,
        'customer_address': address,
        'discount': 0,
        'payment': 0,
        'dp_percentage': _dpPercentage,
        'sale_date': _saleDate,
        'method': 'tunai',
        'payment_proof': null,
        'note': null,
      });
      return;
    }

    // Validasi dan proses Regular tetap mengikuti alur sebelumnya.
    if (name.isEmpty && phone.isNotEmpty) {
      _showError('Nama pelanggan harus diisi.');
      return;
    }
    if (name.isNotEmpty && phone.isEmpty) {
      _showError('Nomor telepon pelanggan harus diisi.');
      return;
    }
    if (_payment < 0 || _payment > _finalPrice) {
      _showError('Jumlah pembayaran tidak valid.');
      return;
    }
    if (_payment != _finalPrice) {
      _showError(
        'Penjualan Regular wajib dibayar lunas. '
        'Pembayaran harus ${CurrencyHelper.format(_finalPrice)}.',
      );
      return;
    }

    String? paymentProofPath;
    if (_paymentProof != null && _payment > 0) {
      try {
        paymentProofPath = await _savePaymentProofPermanently(_paymentProof!);
      } catch (e) {
        _showError('Gagal menyimpan file bukti pembayaran: $e');
        return;
      }
      if (!mounted) return;
    }

    Navigator.pop(context, <String, dynamic>{
      'jenis': 'regular',
      'customer_name': name.isEmpty ? null : name,
      'customer_phone': phone.isEmpty ? null : phone,
      'customer_address': address.isEmpty ? null : address,
      'discount': _discount,
      'payment': _payment,
      'dp_percentage': 0.0,
      'sale_date': _saleDate,
      'method': _method,
      'payment_proof': paymentProofPath,
      'note': _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Checkout Penjualan'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Jenis Penjualan',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _jenis,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'regular', child: Text('Regular')),
                  DropdownMenuItem(
                    value: 'pre_order',
                    child: Text('Pre Order'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _jenis = value;
                      _paymentController.text = value == 'regular'
                          ? _formatNumber(_finalPrice.toString())
                          : '0';
                    });
                  }
                },
              ),

              const SizedBox(height: 16),

              const Text(
                'Tanggal Transaksi',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _pickSaleDate,
                borderRadius: BorderRadius.circular(8),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                    suffixIcon: Icon(Icons.arrow_drop_down),
                  ),
                  child: Text(_formatSaleDate(_saleDate)),
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                'Pelanggan',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isPickingContact ? null : _pickContact,
                  icon: _isPickingContact
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.contacts_outlined),
                  label: Text(
                    _isPickingContact
                        ? 'Membuka kontak...'
                        : 'Pilih dari Kontak HP',
                  ),
                ),
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: _jenis == 'pre_order' ? 'Nama Pelanggan *' : 'Nama Pelanggan',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: _jenis == 'pre_order' ? 'Nomor Telepon *' : 'Nomor Telepon',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _addressController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: _jenis == 'pre_order' ? 'Alamat Pelanggan *' : 'Alamat Pelanggan',
                  hintText: _jenis == 'pre_order' ? 'Wajib diisi untuk Pre Order' : 'Isi alamat jika diperlukan',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  border: OutlineInputBorder(),
                ),
              ),

              if (_jenis == 'regular') ...[
                const SizedBox(height: 8),
                TextButton.icon(
                onPressed: () {
                  setState(() {
                    _nameController.clear();
                    _phoneController.clear();
                    _addressController.clear();
                  });
                },
                icon: const Icon(Icons.person_off_outlined),
                label: const Text('Gunakan Pelanggan Umum'),
                ),
              ],

              const Divider(height: 28),

              if (_jenis == 'pre_order') ...[
                const Text(
                  'Persentase DP (%)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _dpPercentageController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Contoh: 50',
                    suffixText: '%',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'DP yang diminta: ${CurrencyHelper.format(_dpAmount)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3347A9),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pembayaran belum dicatat saat Pre Order dibuat. '
                  'Pembayaran aktual dicatat melalui Riwayat Transaksi.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                _summaryRow('Total penjualan', widget.totalPrice),
                const Divider(),
                _summaryRow('Total tagihan', widget.totalPrice, isBold: true),
                _summaryRow('DP ${_dpPercentage.toStringAsFixed(_dpPercentage.truncateToDouble() == _dpPercentage ? 0 : 2)}%', _dpAmount, isBold: true),
              ] else ...[
                // Bagian pembayaran Regular dipertahankan seperti sebelumnya.
                const Text(
                  'Pembayaran Lunas (Rp)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _paymentController,
                  readOnly: true,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.black87, fontSize: 16),
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    hintText: 'Pembayaran otomatis lunas',
                    suffixIcon: const Icon(Icons.lock_outline, size: 18),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Penjualan Regular wajib dibayar lunas.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Diskon Transaksi (Rp)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _discountController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) {
                    _formatNumberField(_discountController);
                    setState(() {
                      _paymentController.text = _formatNumber(_finalPrice.toString());
                    });
                  },
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: '0',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Metode Pembayaran', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _method,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'tunai', child: Text('Tunai')),
                    DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
                    DropdownMenuItem(value: 'qris', child: Text('QRIS')),
                    DropdownMenuItem(value: 'lainnya', child: Text('Lainnya')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _method = value);
                  },
                ),
                const SizedBox(height: 16),
                const Text('Bukti Pembayaran (Opsional)', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _pickPaymentProof,
                        icon: const Icon(Icons.upload_file),
                        label: Text(_paymentProof == null ? 'Pilih Bukti Pembayaran' : 'Ganti Bukti Pembayaran'),
                      ),
                    ),
                    if (_paymentProof != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(File(_paymentProof!.path), height: 150, width: double.infinity, fit: BoxFit.contain),
                      ),
                      const SizedBox(height: 6),
                      Text(_paymentProof!.name, style: const TextStyle(fontSize: 12)),
                      TextButton.icon(
                        onPressed: () => setState(() => _paymentProof = null),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Hapus Bukti'),
                      ),
                    ],
                    const Text('Opsional. Bisa menggunakan foto dari galeri.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Catatan Transaksi', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Catatan (opsional)'),
                ),
                const SizedBox(height: 20),
                _summaryRow('Total penjualan', widget.totalPrice),
                _summaryRow('Diskon', _discount),
                const Divider(),
                _summaryRow('Total tagihan', _finalPrice, isBold: true),
                _summaryRow('Pembayaran lunas', _payment),
                _summaryRow('Sisa tagihan', _finalPrice - _payment, isBold: true),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Simpan Penjualan')),
      ],
    );
  }

  Widget _summaryRow(String label, int amount, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontWeight: isBold ? FontWeight.bold : null),
            ),
          ),
          Text(
            CurrencyHelper.format(amount),
            style: TextStyle(fontWeight: isBold ? FontWeight.bold : null),
          ),
        ],
      ),
    );
  }
}