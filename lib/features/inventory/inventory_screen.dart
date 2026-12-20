import 'package:flutter/material.dart';

import 'inventory_repository.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final InventoryRepository _repository = InventoryRepository();

  List<Map<String, Object?>> _products = [];
  List<Map<String, Object?>> _history = [];

  Map<String, int> _summary = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final products = await _repository.getProducts();
      final history = await _repository.getHistory();
      final summary = await _repository.getSummary();

      if (!mounted) return;

      setState(() {
        _products = products;
        _history = history;
        _summary = summary;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat inventory: $e')),
      );
    }
  }

  String _movementLabel(String type) {
    switch (type) {
      case 'masuk':
        return 'Stok Masuk';
      case 'keluar':
        return 'Stok Keluar';
      case 'penyesuaian':
        return 'Penyesuaian';
      default:
        return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Inventory',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Ringkasan Persediaan',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _summaryCard(
                          'Produk Aktif',
                          '${_summary['total_produk'] ?? 0}',
                          Icons.inventory_2_outlined,
                          Colors.blue,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _summaryCard(
                          'Total Stok',
                          '${_summary['total_stok'] ?? 0} pcs',
                          Icons.warehouse_outlined,
                          Colors.green,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    'Stok Produk',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_products.isEmpty)
                    const Text('Belum ada produk aktif.')
                  else
                    ..._products.map((product) {
                      final stock = product['stock'] as int;

                      return Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE9EDFF),
                            child: Icon(
                              Icons.inventory_2_outlined,
                              color: Color(0xFF3347A9),
                            ),
                          ),
                          title: Text(
                            product['nama_produk'].toString(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            'HPP: Rp ${product['hpp']}',
                          ),
                          trailing: Text(
                            '$stock pcs',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: stock > 0 ? Colors.green : Colors.red,
                            ),
                          ),
                        ),
                      );
                    }),

                  const SizedBox(height: 24),

                  const Text(
                    'Riwayat Pergerakan Stok',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_history.isEmpty)
                    const Text('Belum ada riwayat stok.')
                  else
                    ..._history.map((item) {
                      final isIncoming = item['jenis'] == 'masuk';

                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isIncoming
                                ? Colors.green.withValues(alpha: 0.1)
                                : Colors.red.withValues(alpha: 0.1),
                            child: Icon(
                              isIncoming
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: isIncoming
                                  ? Colors.green
                                  : Colors.red,
                            ),
                          ),
                          title: Text(
                            item['nama_produk'].toString(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            '${_movementLabel(item['jenis'].toString())}\n'
                            '${item['catatan'] ?? '-'}',
                          ),
                          isThreeLine: true,
                          trailing: Text(
                            '${isIncoming ? '+' : '-'}${item['qty']} pcs',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isIncoming ? Colors.green : Colors.red,
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _summaryCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              title,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
