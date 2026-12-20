import 'package:flutter/material.dart';

import 'financial_report_repository.dart';

class FinancialReportScreen extends StatefulWidget {
  const FinancialReportScreen({super.key});

  @override
  State<FinancialReportScreen> createState() =>
      _FinancialReportScreenState();
}

class _FinancialReportScreenState
    extends State<FinancialReportScreen> {
  final FinancialReportRepository _repository =
      FinancialReportRepository();

  DateTime _startDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );

  DateTime _endDate = DateTime.now();

  Future<Map<String, dynamic>>? _reportFuture;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  void _loadReport() {
    setState(() {
      _reportFuture = _repository.getReport(
        startDate: _startDate,
        endDate: _endDate,
      );
    });
  }

  String _formatRupiah(dynamic value) {
    final number = (value as num?)?.toInt() ?? 0;
    final formatted = number.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return 'Rp $formatted';
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.year}';
  }

  Future<void> _selectDate({required bool isStart}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: isStart ? 'Tanggal Mulai' : 'Tanggal Akhir',
    );

    if (selected == null || !mounted) return;

    setState(() {
      if (isStart) {
        _startDate = selected;

        if (_startDate.isAfter(_endDate)) {
          _endDate = selected;
        }
      } else {
        _endDate = selected;

        if (_endDate.isBefore(_startDate)) {
          _startDate = selected;
        }
      }
    });

    _loadReport();
  }

  Widget _buildSummaryCard({
    required String title,
    required dynamic value,
    required IconData icon,
    Color? color,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (color ?? Colors.blue).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: color ?? Colors.blue,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    value is num
                        ? _formatRupiah(value)
                        : value.toString(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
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

  Widget _buildPaymentMethods(Map<String, dynamic> report) {
    final methods = Map<String, dynamic>.from(
      report['pembayaran_per_metode'] ?? {},
    );

    if (methods.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Belum ada pembayaran pada periode ini.'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pembayaran Berdasarkan Metode',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            const Divider(height: 24),
            ...methods.entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.key.toString().toUpperCase(),
                      ),
                    ),
                    Text(
                      _formatRupiah(entry.value),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Keuangan'),
        actions: [
          IconButton(
            onPressed: _loadReport,
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
          ),
        ],
      ),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Filter Periode',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              _selectDate(isStart: true),
                          child: Column(
                            children: [
                              const Text('Dari'),
                              const SizedBox(height: 4),
                              Text(_formatDate(_startDate)),
                            ],
                          ),
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(Icons.arrow_forward),
                      ),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              _selectDate(isStart: false),
                          child: Column(
                            children: [
                              const Text('Sampai'),
                              const SizedBox(height: 4),
                              Text(_formatDate(_endDate)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: _reportFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.red,
                            size: 40,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Gagal memuat laporan:\n${snapshot.error}',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _loadReport,
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(
                    child: Text('Data laporan tidak tersedia.'),
                  );
                }

                final report = snapshot.data!;

                return ListView(
                  padding: const EdgeInsets.only(
                    left: 12,
                    right: 12,
                    bottom: 24,
                  ),
                  children: [
                    _buildSummaryCard(
                      title: 'Jumlah Transaksi',
                      value: report['jumlah_transaksi'] ?? 0,
                      icon: Icons.receipt_long,
                    ),
                    _buildSummaryCard(
                      title: 'Total Penjualan',
                      value: report['total_penjualan'] ?? 0,
                      icon: Icons.point_of_sale,
                      color: Colors.blue,
                    ),
                    _buildSummaryCard(
                      title: 'Pembayaran Masuk',
                      value: report['total_pembayaran'] ?? 0,
                      icon: Icons.payments_outlined,
                      color: Colors.green,
                    ),
                    _buildSummaryCard(
                      title: 'Total HPP',
                      value: report['total_hpp'] ?? 0,
                      icon: Icons.inventory_2_outlined,
                      color: Colors.orange,
                    ),
                    _buildSummaryCard(
                      title: 'Laba Kotor',
                      value: report['laba_kotor'] ?? 0,
                      icon: Icons.trending_up,
                      color: Colors.teal,
                    ),
                    _buildSummaryCard(
                      title: 'Total Piutang',
                      value: report['total_piutang'] ?? 0,
                      icon: Icons.account_balance_wallet_outlined,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                    _buildPaymentMethods(report),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
