import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/utils/currency_helper.dart';
import 'sales_history_repository.dart';
import 'sales_detail_screen.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({super.key});

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  final SalesHistoryRepository _repository = SalesHistoryRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _sales = [];

  bool _isLoading = true;
  String _keyword = '';
  String _jenis = 'semua';

  @override
  void initState() {
    super.initState();
    _loadSales();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSales() async {
    setState(() => _isLoading = true);

    try {
      final result = await _repository.getSales(
        keyword: _keyword,
        jenis: _jenis,
      );

      if (!mounted) return;

      setState(() {
        _sales = result;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);
      _showMessage('Gagal memuat riwayat: $e', isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  String _formatDate(String date) {
    final parsedDate = DateTime.parse(date);

    final day = parsedDate.day.toString().padLeft(2, '0');
    final month = parsedDate.month.toString().padLeft(2, '0');
    final year = parsedDate.year.toString();

    return '$day-$month-$year';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'lunas':
        return Colors.green;
      case 'dp':
        return Colors.orange;
      default:
        return Colors.red;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'lunas':
        return 'Lunas';
      case 'dp':
        return 'DP';
      default:
        return 'Belum Bayar';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Penjualan'),
        actions: [
          IconButton(
            onPressed: _loadSales,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                _keyword = value;
                _loadSales();
              },
              decoration: InputDecoration(
                hintText: 'Cari invoice atau pelanggan...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: () {
                    _searchController.clear();
                    _keyword = '';
                    _loadSales();
                  },
                  icon: const Icon(Icons.close),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String>(
              initialValue: _jenis,
              decoration: const InputDecoration(
                labelText: 'Filter jenis penjualan',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'semua',
                  child: Text('Semua Penjualan'),
                ),
                DropdownMenuItem(
                  value: 'regular',
                  child: Text('Regular'),
                ),
                DropdownMenuItem(
                  value: 'pre_order',
                  child: Text('Pre Order'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  _jenis = value;
                  _loadSales();
                }
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _sales.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 52,
                              color: Colors.grey,
                            ),
                            SizedBox(height: 12),
                            Text('Belum ada transaksi penjualan.'),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadSales,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _sales.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final sale = _sales[index];
                            final status =
                                sale['payment_status'] as String;
                            final totalBayar =
                                sale['total_bayar'] as int;
                            final finalPrice =
                                sale['final_price'] as int;

                            return Card(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SalesDetailScreen(
                                        saleId: sale['id'] as int,
                                      ),
                                    ),
                                  );

                                  if (mounted) {
                                    _loadSales();
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              sale['invoice'] as String,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets
                                                .symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _statusColor(status)
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              _statusLabel(status),
                                              style: TextStyle(
                                                color: _statusColor(status),
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        sale['nama_customer'] as String,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _formatDate(
                                          sale['date'] as String,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                        ),
                                      ),
                                      const Divider(height: 20),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              sale['jenis'] == 'pre_order'
                                                  ? 'Pre Order'
                                                  : 'Regular',
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            CurrencyHelper.format(finalPrice),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          const Expanded(
                                            child: Text(
                                              'Sudah dibayar',
                                              style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            CurrencyHelper.format(totalBayar),
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          const Expanded(
                                            child: Text(
                                              'Sisa tagihan',
                                              style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            CurrencyHelper.format(
                                              finalPrice - totalBayar,
                                            ),
                                            style: TextStyle(
                                              color: finalPrice - totalBayar > 0
                                                  ? Colors.red
                                                  : Colors.green,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      const Align(
                                        alignment: Alignment.centerRight,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'Lihat detail',
                                              style: TextStyle(
                                                color: Colors.blue,
                                                fontSize: 12,
                                              ),
                                            ),
                                            SizedBox(width: 4),
                                            Icon(
                                              Icons.chevron_right,
                                              size: 18,
                                              color: Colors.blue,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
