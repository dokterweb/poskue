import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/database/app_database.dart';
import '../../core/utils/currency_helper.dart';

class ReceiptService {
  static Future<Uint8List> generateReceipt(Map<String, dynamic> data) async {
    final sale = data['sale'] as Map<String, dynamic>;

    final details = data['details'] as List<Map<String, dynamic>>;

    final payments = data['payments'] as List<Map<String, dynamic>>;

    final totalBayar = data['total_bayar'] as int;
    final sisaTagihan = data['sisa_tagihan'] as int;

    final pdf = pw.Document();

    // ==========================================
    // PROFIL TOKO
    // ==========================================

    final db = await AppDatabase.instance.database;

    final profileResult = await db.query(
      'profile',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );

    final storeName = profileResult.isNotEmpty
        ? (profileResult.first['nama_toko']?.toString().trim() ?? '')
        : '';

    final namaToko = storeName.isEmpty ? 'POS KUE' : storeName;

    // ==========================================
    // DATA PENJUALAN
    // ==========================================

    final invoice = sale['invoice'] as String;

    final customerName = sale['nama_customer'] as String;

    final customerPhone = sale['phone'] as String? ?? '';

    final customerAddress = sale['address'] as String? ?? '';

    final date = _formatDate(sale['date']);

    final isPreOrder = sale['jenis'] == 'pre_order';

    final jenis = isPreOrder ? 'PRE ORDER' : 'REGULAR';

    final status = _statusLabel(sale['payment_status'] as String);

    final totalPrice = sale['total_price'] as int;
    final discount = sale['discount'] as int;
    final finalPrice = sale['final_price'] as int;

    // ==========================================
    // FORMAT KERTAS THERMAL 80 MM
    // ==========================================

    final pageFormat = PdfPageFormat(
      80 * PdfPageFormat.mm,
      300 * PdfPageFormat.mm,
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.symmetric(
          horizontal: 8 * PdfPageFormat.mm,
          vertical: 5 * PdfPageFormat.mm,
        ),
        build: (context) => [
          // ======================================
          // HEADER TOKO
          // ======================================

          pw.Center(
            child: pw.Text(
              namaToko,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
          ),

          pw.SizedBox(height: 3),

          pw.Center(
            child: pw.Text(
              'STRUK PENJUALAN',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),

          pw.SizedBox(height: 12),

          _separator(),

          _row('Invoice', invoice),
          _row('Tanggal', date),
          _row('Jenis', jenis),

          _separator(),

          // ======================================
          // INFORMASI PELANGGAN
          // ======================================
          pw.Text(
            'PELANGGAN',
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),

          pw.SizedBox(height: 4),

          pw.Text(customerName, style: const pw.TextStyle(fontSize: 9)),

          if (customerPhone.isNotEmpty)
            pw.Text(customerPhone, style: const pw.TextStyle(fontSize: 8)),

          if (customerAddress.isNotEmpty)
            pw.Text(customerAddress, style: const pw.TextStyle(fontSize: 8)),

          pw.SizedBox(height: 8),

          _separator(),

          // ======================================
          // DETAIL PRODUK
          // ======================================
          pw.Text(
            'DETAIL PRODUK',
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),

          pw.SizedBox(height: 6),

          ...details.expand((item) {
            final name = item['nama_produk'] as String;

            final qty = item['qty'] as int;
            final price = item['price'] as int;
            final total = item['total'] as int;

            final itemDiscount = item['discount'] as int;

            return [
              pw.Text(
                name,
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),

              pw.SizedBox(height: 3),

              _row(
                '$qty x ${CurrencyHelper.format(price)}',
                CurrencyHelper.format(total),
              ),

              if (itemDiscount > 0)
                _row('Diskon produk', CurrencyHelper.format(itemDiscount)),

              pw.SizedBox(height: 7),
            ];
          }),

          _separator(),

          // ======================================
          // RINGKASAN PENJUALAN
          // ======================================
          _row('Total penjualan', CurrencyHelper.format(totalPrice)),

          _row('Diskon transaksi', CurrencyHelper.format(discount)),

          pw.SizedBox(height: 4),

          _separator(),

          _row('TOTAL TAGIHAN', CurrencyHelper.format(finalPrice), bold: true),

          pw.SizedBox(height: 8),

          // ======================================
          // PEMBAYARAN KHUSUS PRE ORDER
          // ======================================
          if (isPreOrder) ...[
            pw.Text(
              'RIWAYAT PEMBAYARAN',
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),

            pw.SizedBox(height: 5),

            if (payments.isEmpty)
              pw.Text(
                'Belum ada pembayaran.',
                style: const pw.TextStyle(fontSize: 8),
              ),

            ...payments.map((payment) {
              final amount = payment['jumlah_bayar'] as int;

              final method = _methodLabel(payment['metode_bayar'] as String);

              final paymentDate = _formatDate(payment['tanggal_bayar']);

              final keterangan = payment['keterangan']?.toString() ?? '';

              return pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 5),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _row(method, CurrencyHelper.format(amount)),

                    pw.Text(
                      paymentDate,
                      style: const pw.TextStyle(fontSize: 7),
                    ),

                    if (keterangan.isNotEmpty)
                      pw.Text(
                        keterangan,
                        style: const pw.TextStyle(fontSize: 7),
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

            pw.SizedBox(height: 6),
          ],

          // ======================================
          // STATUS PEMBAYARAN
          // ======================================
          pw.Center(
            child: pw.Text(
              'STATUS: $status',
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            ),
          ),

          // ======================================
          // CATATAN TRANSAKSI
          // ======================================
          if (sale['note'] != null && (sale['note'] as String).isNotEmpty) ...[
            pw.SizedBox(height: 8),

            _separator(),

            pw.Text(
              'Catatan:',
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
            ),

            pw.Text(
              sale['note'] as String,
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],

          // ======================================
          // FOOTER
          // ======================================
          pw.SizedBox(height: 18),

          _separator(),

          pw.Center(
            child: pw.Text(
              'Terima kasih atas pesanan Anda!',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
          ),

          pw.SizedBox(height: 4),

          pw.Center(
            child: pw.Text(
              'Semoga hari Anda menyenangkan.',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 8),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // ============================================
  // GARIS PEMISAH
  // ============================================

  static pw.Widget _separator() {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Divider(borderStyle: pw.BorderStyle.dashed, thickness: 0.5),
    );
  }

  // ============================================
  // BARIS INFORMASI
  // ============================================

  static pw.Widget _row(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),

          pw.SizedBox(width: 5),

          pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // FORMAT TANGGAL
  // ============================================

  static String _formatDate(dynamic value) {
    if (value == null || value.toString().isEmpty) {
      return '-';
    }

    final date = DateTime.tryParse(value.toString());

    if (date == null) {
      return '-';
    }

    return DateFormat('dd-MM-yyyy').format(date);
  }

  // ============================================
  // STATUS PEMBAYARAN
  // ============================================

  static String _statusLabel(String value) {
    switch (value) {
      case 'lunas':
        return 'LUNAS';

      case 'dp':
        return 'DP / BELUM LUNAS';

      default:
        return 'BELUM BAYAR';
    }
  }

  // ============================================
  // METODE PEMBAYARAN
  // ============================================

  static String _methodLabel(String value) {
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
}
