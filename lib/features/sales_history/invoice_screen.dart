import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';

import '../../core/utils/currency_helper.dart';

class InvoiceScreen extends StatelessWidget {
  final Map<String, dynamic> data;

  const InvoiceScreen({super.key, required this.data});

  String _formatDate(dynamic value) {
    try {
      return DateFormat('dd-MM-yyyy').format(DateTime.parse(value.toString()));
    } catch (_) {
      return value?.toString() ?? '-';
    }
  }

  int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _buildInvoiceText(
    Map<String, dynamic> sale,
    List<Map<String, dynamic>> details,
    List<Map<String, dynamic>> payments,
    int totalBayar,
    int sisaTagihan,
  ) {
    final isPreOrder = sale['jenis'] == 'pre_order';
    final savedInvoice = sale['invoice_text']?.toString().trim() ?? '';

    // Pre Order menggunakan snapshot invoice saat transaksi dibuat,
    // termasuk snapshot rekening pembayaran.
    if (isPreOrder && savedInvoice.isNotEmpty) return savedInvoice;

    final buffer = StringBuffer();
    buffer.writeln('INVOICE PENJUALAN');
    buffer.writeln('No. Invoice: ${sale['invoice'] ?? '-'}');
    buffer.writeln('Tanggal: ${_formatDate(sale['date'])}');
    buffer.writeln('Jenis: ${isPreOrder ? 'PRE ORDER' : 'REGULAR'}');
    buffer.writeln();
    buffer.writeln('PELANGGAN');
    buffer.writeln(sale['nama_customer'] ?? '-');
    if ((sale['phone']?.toString() ?? '').isNotEmpty) {
      buffer.writeln('No. HP: ${sale['phone']}');
    }
    if ((sale['address']?.toString() ?? '').isNotEmpty) {
      buffer.writeln('Alamat: ${sale['address']}');
    }
    buffer.writeln();
    buffer.writeln('DETAIL PRODUK');

    for (final item in details) {
      final qty = _asInt(item['qty']);
      final price = _asInt(item['price']);
      final total = _asInt(item['total']);
      buffer.writeln(item['nama_produk'] ?? '-');
      buffer.writeln('$qty x ${CurrencyHelper.format(price)} = ${CurrencyHelper.format(total)}');
      final discount = _asInt(item['discount']);
      if (discount > 0) {
        buffer.writeln('Diskon: ${CurrencyHelper.format(discount)}');
      }
    }

    buffer.writeln();
    buffer.writeln('Total penjualan: ${CurrencyHelper.format(_asInt(sale['total_price']))}');
    final discount = _asInt(sale['discount']);
    if (discount > 0) {
      buffer.writeln('Diskon transaksi: ${CurrencyHelper.format(discount)}');
    }
    buffer.writeln('TOTAL TAGIHAN: ${CurrencyHelper.format(_asInt(sale['final_price']))}');

    if (isPreOrder) {
      buffer.writeln();
      buffer.writeln('RIWAYAT PEMBAYARAN');
      if (payments.isEmpty) buffer.writeln('Belum ada pembayaran.');
      for (final payment in payments) {
        buffer.writeln(
          '${_formatDate(payment['tanggal_bayar'])} - '
          '${CurrencyHelper.format(_asInt(payment['jumlah_bayar']))}',
        );
      }
      buffer.writeln('TOTAL DIBAYAR: ${CurrencyHelper.format(totalBayar)}');
      buffer.writeln('SISA TAGIHAN: ${CurrencyHelper.format(sisaTagihan)}');
    }

    buffer.writeln();
    buffer.writeln('STATUS: ${sale['payment_status'] ?? 'belum_bayar'}');
    buffer.writeln();
    buffer.writeln('Terima kasih atas pesanan Anda.');
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final sale = data['sale'] as Map<String, dynamic>;
    final details = (data['details'] as List).cast<Map<String, dynamic>>();
    final payments = (data['payments'] as List).cast<Map<String, dynamic>>();
    final totalBayar = _asInt(data['total_bayar']);
    final sisaTagihan = _asInt(data['sisa_tagihan']);
    final invoiceText = _buildInvoiceText(
      sale,
      details,
      payments,
      totalBayar,
      sisaTagihan,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Invoice')),
      backgroundColor: const Color(0xFFF4F5F9),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'INVOICE',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 18),
                SelectableText(
                  invoiceText,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.55,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () async {
                await SharePlus.instance.share(
                  ShareParams(
                    text: invoiceText,
                    subject: 'Invoice ${sale['invoice'] ?? ''}',
                  ),
                );
              },
              icon: const Icon(Icons.chat),
              label: const Text('Share WhatsApp'),
            ),
          ),
        ],
      ),
    );
  }
}
