import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/utils/currency_helper.dart';

class ReceiptPreviewScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final Future<void> Function()? onPrint;

  const ReceiptPreviewScreen({super.key, required this.data, this.onPrint});

  @override
  State<ReceiptPreviewScreen> createState() => _ReceiptPreviewScreenState();
}

class _ReceiptPreviewScreenState extends State<ReceiptPreviewScreen> {
  String _storeName = 'POS KUE';
  bool _isLoadingProfile = true;
  bool _isPrinting = false;

  Future<void> _handlePrint() async {
    if (_isPrinting || widget.onPrint == null) return;

    setState(() => _isPrinting = true);

    try {
      await widget.onPrint!();
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadStoreProfile();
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
        final name = result.first['nama_toko']?.toString().trim() ?? '';

        setState(() {
          _storeName = name.isEmpty ? 'POS KUE' : name;
          _isLoadingProfile = false;
        });
      } else {
        setState(() => _isLoadingProfile = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingProfile = false);
    }
  }

  Future<void> _shareWhatsApp() async {
    final sale = widget.data['sale'] as Map<String, dynamic>;
    final details = widget.data['details'] as List<Map<String, dynamic>>;
    final payments = widget.data['payments'] as List<Map<String, dynamic>>;

    final totalBayar = widget.data['total_bayar'] as int;
    final sisaTagihan = widget.data['sisa_tagihan'] as int;

    final isPreOrder = sale['jenis'] == 'pre_order';

    final buffer = StringBuffer();

    buffer.writeln('🍪 *$_storeName*');
    buffer.writeln('*STRUK PENJUALAN*');
    buffer.writeln('--------------------------------');
    buffer.writeln('Invoice: ${sale['invoice']}');
    buffer.writeln('Tanggal: ${_formatDate(sale['date'])}');
    buffer.writeln('Jenis: ${isPreOrder ? 'PRE ORDER' : 'REGULAR'}');
    buffer.writeln();
    buffer.writeln('*PELANGGAN*');
    buffer.writeln(sale['nama_customer'] ?? '-');

    final phone = sale['phone']?.toString() ?? '';
    if (phone.isNotEmpty) {
      buffer.writeln('No. HP: $phone');
    }

    buffer.writeln();
    buffer.writeln('*DETAIL PRODUK*');

    for (final item in details) {
      final name = item['nama_produk'].toString();
      final qty = item['qty'] as int;
      final price = item['price'] as int;
      final total = item['total'] as int;
      final discount = item['discount'] as int;

      buffer.writeln();
      buffer.writeln('*$name*');
      buffer.writeln(
        '$qty x ${CurrencyHelper.format(price)} = '
        '${CurrencyHelper.format(total)}',
      );

      if (discount > 0) {
        buffer.writeln('Diskon: ${CurrencyHelper.format(discount)}');
      }
    }

    buffer.writeln();
    buffer.writeln('--------------------------------');
    buffer.writeln(
      '*TOTAL TAGIHAN: ${CurrencyHelper.format(sale['final_price'] as int)}*',
    );

    if (isPreOrder) {
      buffer.writeln();
      buffer.writeln('*RIWAYAT PEMBAYARAN*');

      if (payments.isEmpty) {
        buffer.writeln('Belum ada pembayaran.');
      }

      for (final payment in payments) {
        buffer.writeln(
          '${_methodLabel(payment['metode_bayar'].toString())}: '
          '${CurrencyHelper.format(payment['jumlah_bayar'] as int)}',
        );
        buffer.writeln(_formatDate(payment['tanggal_bayar']));
      }

      buffer.writeln();
      buffer.writeln('TOTAL DIBAYAR: ${CurrencyHelper.format(totalBayar)}');
      buffer.writeln('SISA TAGIHAN: ${CurrencyHelper.format(sisaTagihan)}');
    }

    buffer.writeln();
    buffer.writeln(
      '*STATUS: ${_statusLabel(sale['payment_status'] as String)}*',
    );

    final note = sale['note']?.toString() ?? '';
    if (note.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('Catatan: $note');
    }

    buffer.writeln();
    buffer.writeln('Terima kasih telah berbelanja 🙏');

    await SharePlus.instance.share(ShareParams(text: buffer.toString()));
  }

  String _formatDate(dynamic value) {
    if (value == null) return '-';

    final date = DateTime.tryParse(value.toString());

    if (date == null) return '-';

    return DateFormat('dd-MM-yyyy').format(date);
  }

  String _methodLabel(String value) {
    switch (value) {
      case 'tunai':
        return 'Tunai';
      case 'transfer':
        return 'Transfer';
      case 'qris':
        return 'QRIS';
      default:
        return 'Lainnya';
    }
  }

  String _statusLabel(String value) {
    switch (value) {
      case 'lunas':
        return 'LUNAS';
      case 'dp':
        return 'DP / BELUM LUNAS';
      default:
        return 'BELUM BAYAR';
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.data['sale'] as Map<String, dynamic>;

    final details = widget.data['details'] as List<Map<String, dynamic>>;

    final payments = widget.data['payments'] as List<Map<String, dynamic>>;

    final totalBayar = widget.data['total_bayar'] as int;
    final sisaTagihan = widget.data['sisa_tagihan'] as int;

    final isPreOrder = sale['jenis'] == 'pre_order';

    final totalPrice = sale['total_price'] as int;
    final discount = sale['discount'] as int;
    final finalPrice = sale['final_price'] as int;

    return Scaffold(
      backgroundColor: const Color(0xFFE9E9EE),
      appBar: AppBar(
        title: const Text('Preview Struk'),
        actions: [
          IconButton(
            tooltip: 'Muat ulang nama toko',
            onPressed: _loadStoreProfile,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      body: _isLoadingProfile
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 320,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 22,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: DefaultTextStyle(
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // HEADER TOKO
                            Text(
                              _storeName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            const SizedBox(height: 4),

                            const Text(
                              'STRUK PENJUALAN',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11),
                            ),

                            const SizedBox(height: 16),

                            _separator(),

                            _row('Invoice', sale['invoice'].toString()),
                            _row('Tanggal', _formatDate(sale['date'])),
                            _row('Jenis', isPreOrder ? 'PRE ORDER' : 'REGULAR'),

                            _separator(),

                            const Text(
                              'PELANGGAN',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),

                            const SizedBox(height: 5),

                            Text(sale['nama_customer']?.toString() ?? '-'),

                            if ((sale['phone']?.toString() ?? '').isNotEmpty)
                              Text(sale['phone'].toString()),

                            if ((sale['address']?.toString() ?? '').isNotEmpty)
                              Text(sale['address'].toString()),

                            const SizedBox(height: 12),

                            _separator(),

                            const Text(
                              'DETAIL PRODUK',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),

                            const SizedBox(height: 8),

                            ...details.map((item) {
                              final name = item['nama_produk'].toString();
                              final qty = item['qty'] as int;
                              final price = item['price'] as int;
                              final total = item['total'] as int;
                              final itemDiscount = item['discount'] as int;

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    _row(
                                      '$qty x ${CurrencyHelper.format(price)}',
                                      CurrencyHelper.format(total),
                                    ),
                                    if (itemDiscount > 0)
                                      _row(
                                        'Diskon produk',
                                        CurrencyHelper.format(itemDiscount),
                                      ),
                                  ],
                                ),
                              );
                            }),

                            _separator(),

                            _row(
                              'TOTAL TAGIHAN',
                              CurrencyHelper.format(finalPrice),
                              bold: true,
                            ),

                            // KHUSUS PRE ORDER
                            if (isPreOrder) ...[
                              const SizedBox(height: 12),
                              _separator(),

                              const Text(
                                'RIWAYAT PEMBAYARAN',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),

                              const SizedBox(height: 8),

                              if (payments.isEmpty)
                                const Text('Belum ada pembayaran.'),

                              ...payments.map((payment) {
                                final amount = payment['jumlah_bayar'] as int;
                                final method = _methodLabel(
                                  payment['metode_bayar'] as String,
                                );
                                final date = _formatDate(
                                  payment['tanggal_bayar'],
                                );
                                final note =
                                    payment['keterangan']?.toString() ?? '';

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _row(
                                        method,
                                        CurrencyHelper.format(amount),
                                      ),
                                      Text(
                                        date,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                      if (note.isNotEmpty)
                                        Text(
                                          note,
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                    ],
                                  ),
                                );
                              }),

                              _separator(),

                              _row(
                                'TOTAL DIBAYAR',
                                CurrencyHelper.format(totalBayar),
                                bold: true,
                              ),

                              _row(
                                'SISA TAGIHAN',
                                CurrencyHelper.format(sisaTagihan),
                                bold: true,
                              ),
                            ],

                            const SizedBox(height: 10),

                            Text(
                              'STATUS: ${_statusLabel(sale['payment_status'] as String)}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            if ((sale['note']?.toString() ?? '')
                                .isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _separator(),
                              const Text(
                                'Catatan:',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              Text(sale['note'].toString()),
                            ],

                            const SizedBox(height: 20),
                            _separator(),

                            const Text(
                              'Terima kasih',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),

                            const SizedBox(height: 5),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // TOMBOL PRINT
                  SizedBox(
                    width: 320,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _isPrinting || widget.onPrint == null
                          ? null
                          : _handlePrint,
                      icon: _isPrinting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.print),
                      label: Text(
                        _isPrinting ? 'Sedang mencetak...' : 'Print Struk',
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // TOMBOL WHATSAPP
                  SizedBox(
                    width: 320,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _shareWhatsApp,
                      icon: const Icon(Icons.chat),
                      label: const Text('Kirim ke WhatsApp'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366),
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _separator() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = (constraints.maxWidth / 6).floor();

          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              count,
              (_) => Container(width: 3, height: 1, color: Colors.black54),
            ),
          );
        },
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
            ),
          ),
        ],
      ),
    );
  }
}
