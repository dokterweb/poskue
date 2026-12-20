import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/currency_helper.dart';

import '../categories/category_screen.dart';
import '../products/product_screen.dart';
import '../production/production_screen.dart';
import '../inventory/inventory_screen.dart';
import '../sales/sales_screen.dart';
import '../sales_history/sales_history_screen.dart';
import '../profile/profile_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final TextEditingController _searchController =
      TextEditingController();

  late Future<Map<String, dynamic>> _dashboardFuture;

  String _keyword = '';

  @override
  void initState() {
    super.initState();
    _dashboardFuture = _loadDashboardData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _loadDashboardData() async {
    final db = await AppDatabase.instance.database;

    final profileResult = await db.query(
      'profile',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );

    final profile = profileResult.isNotEmpty
        ? profileResult.first
        : <String, dynamic>{'nama_toko': 'Toko Saya'};

    final products = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM produks WHERE is_active = 1',
      ),
    ) ?? 0;

    final categories = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM categories'),
    ) ?? 0;

    final customers = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM customers'),
    ) ?? 0;

    final stock = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COALESCE(SUM(stock), 0) FROM produks '
        'WHERE is_active = 1',
      ),
    ) ?? 0;

    final productList = await db.rawQuery('''
      SELECT
        p.id,
        p.nama_produk,
        p.barcode,
        p.hpp,
        p.price,
        p.stock,
        c.nama_kategori
      FROM produks p
      LEFT JOIN categories c ON c.id = p.category_id
      WHERE p.is_active = 1
      ORDER BY p.nama_produk ASC
    ''');

    return {
      'profile': profile,
      'products': products,
      'categories': categories,
      'customers': customers,
      'stock': stock,
      'productList': productList,
    };
  }

  Future<void> _refreshDashboard() async {
    final future = _loadDashboardData();

    setState(() {
      _dashboardFuture = future;
    });

    await future;
  }

  void _navigateTo(Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    ).then((_) {
      if (mounted) {
        _refreshDashboard();
      }
    });
  }

  void _handleMenu(String value) {
    switch (value) {
      case 'sales':
        _navigateTo(const SalesScreen());
        break;

      case 'add_product':
      case 'products':
        _navigateTo(const ProductScreen());
        break;

      case 'categories':
        _navigateTo(const CategoryScreen());
        break;

      case 'production':
        _navigateTo(const ProductionScreen());
        break;

      case 'inventory':
        _navigateTo(const InventoryScreen());
        break;

      case 'history':
        _navigateTo(const SalesHistoryScreen());
        break;

      case 'profile':
        _navigateTo(const ProfileScreen());
        break;
    }
  }

  List<Map<String, dynamic>> _filterProducts(
    List<Map<String, dynamic>> products,
  ) {
    if (_keyword.trim().isEmpty) return products;

    final keyword = _keyword.toLowerCase().trim();

    return products.where((product) {
      final name =
          (product['nama_produk'] ?? '').toString().toLowerCase();

      final barcode =
          (product['barcode'] ?? '').toString().toLowerCase();

      final category =
          (product['nama_kategori'] ?? '').toString().toLowerCase();

      return name.contains(keyword) ||
          barcode.contains(keyword) ||
          category.contains(keyword);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        titleSpacing: 20,
        title: FutureBuilder<Map<String, dynamic>>(
          future: _dashboardFuture,
          builder: (context, snapshot) {
            final profile =
                snapshot.data?['profile'] as Map<String, dynamic>?;

            final namaToko =
                profile?['nama_toko']?.toString() ?? 'POS Kue';

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  namaToko,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF20243A),
                  ),
                ),
                const Text(
                  'Kasir dan manajemen toko',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey,
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert,
              color: Color(0xFF20243A),
            ),
            tooltip: 'Menu utama',
            onSelected: _handleMenu,
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'sales',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.point_of_sale),
                  title: Text('Penjualan'),
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'add_product',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.add_box_outlined),
                  title: Text('Tambah Produk'),
                ),
              ),
              const PopupMenuItem(
                value: 'products',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.inventory_2_outlined),
                  title: Text('Kelola Produk'),
                ),
              ),
              const PopupMenuItem(
                value: 'categories',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.category_outlined),
                  title: Text('Kategori'),
                ),
              ),
              const PopupMenuItem(
                value: 'production',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.factory_outlined),
                  title: Text('Produksi'),
                ),
              ),
              const PopupMenuItem(
                value: 'inventory',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.warehouse_outlined),
                  title: Text('Inventori'),
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'history',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.receipt_long_outlined),
                  title: Text('Riwayat Penjualan'),
                ),
              ),
              const PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.store_outlined),
                  title: Text('Profil Toko'),
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _dashboardFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  'Gagal memuat dashboard:\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final data = snapshot.data!;

          final products =
              (data['productList'] as List)
                  .cast<Map<String, dynamic>>();

          final filteredProducts = _filterProducts(products);

          return RefreshIndicator(
            onRefresh: _refreshDashboard,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                _buildWelcomeCard(
                  data['profile']['nama_toko']?.toString() ??
                      'Toko Saya',
                ),

                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: _summaryCard(
                        'Produk Aktif',
                        data['products'] as int,
                        Icons.inventory_2_outlined,
                        const Color(0xFF4169D8),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _summaryCard(
                        'Kategori',
                        data['categories'] as int,
                        Icons.category_outlined,
                        const Color(0xFFE59B35),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: _summaryCard(
                        'Pelanggan',
                        data['customers'] as int,
                        Icons.people_outline,
                        const Color(0xFF239B75),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _summaryCard(
                        'Total Stok',
                        data['stock'] as int,
                        Icons.warehouse_outlined,
                        const Color(0xFF8A5BC7),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Daftar Produk',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF20243A),
                        ),
                      ),
                    ),
                    Text(
                      '${filteredProducts.length} produk',
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                TextField(
                  controller: _searchController,
                  onChanged: (value) {
                    setState(() => _keyword = value);
                  },
                  decoration: InputDecoration(
                    hintText: 'Cari nama produk atau barcode...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _keyword.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _keyword = '');
                            },
                            icon: const Icon(Icons.close),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                if (filteredProducts.isEmpty)
                  _buildEmptyProducts()
                else
                  ...filteredProducts.map(_buildProductCard),

                const SizedBox(height: 20),

                Card(
                  elevation: 0,
                  color: const Color(0xFFEAF6EF),
                  child: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          color: Colors.green,
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Database SQLite Aktif',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Data tersimpan secara lokal '
                                'di perangkat.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _navigateTo(const SalesScreen()),
        backgroundColor: const Color(0xFF3347A9),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.shopping_cart_outlined),
        label: const Text(
          'Penjualan',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildWelcomeCard(String namaToko) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF3347A9),
            Color(0xFF6379D6),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Selamat beraktivitas!',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Kelola penjualan dan stok '
                  'dengan lebih mudah.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.wifi_off,
                      size: 15,
                      color: Colors.white,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Mode Offline',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.storefront_outlined,
            color: Colors.white70,
            size: 65,
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(
    String title,
    int value,
    IconData icon,
    Color color,
  ) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 25),
            const SizedBox(height: 10),
            Text(
              value.toString(),
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: Color(0xFF20243A),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final name = product['nama_produk']?.toString() ?? '-';
    final category = product['nama_kategori']?.toString() ?? 'Tanpa kategori';
    final price = (product['price'] as num?)?.toInt() ?? 0;
    final stock = (product['stock'] as num?)?.toInt() ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(17),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: const Color(0xFFE9ECF5),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.image_outlined,
                size: 40,
                color: Color(0xFF6379A8),
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF20243A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    category,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    CurrencyHelper.format(price),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF3347A9),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Stok: $stock pcs',
                    style: TextStyle(
                      fontSize: 12,
                      color: stock <= 5
                          ? Colors.red
                          : Colors.grey.shade700,
                      fontWeight: stock <= 5
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),

            PopupMenuButton<String>(
              tooltip: 'Aksi produk',
              onSelected: (value) {
                if (value == 'edit') {
                  _navigateTo(const ProductScreen());
                } else if (value == 'sell') {
                  _navigateTo(const SalesScreen());
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'sell',
                  child: Text('Buka Penjualan'),
                ),
                PopupMenuItem(
                  value: 'edit',
                  child: Text('Kelola Produk'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyProducts() {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 48,
            color: Colors.grey,
          ),
          const SizedBox(height: 12),
          Text(
            _keyword.isEmpty
                ? 'Belum ada produk.'
                : 'Produk tidak ditemukan.',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Tambahkan produk melalui menu di kanan atas.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}