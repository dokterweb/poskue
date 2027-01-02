import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/database/app_database.dart';

import '../../core/utils/currency_helper.dart';
import '../../core/services/image_service.dart';
import 'sales_history_repository.dart';
import '../payments/payment_repository.dart';

import 'package:printing/printing.dart';

import '../receipts/receipt_service.dart';
import '../receipts/receipt_preview_screen.dart';
import 'invoice_screen.dart';
import '../sales/sales_edit_screen.dart';

import 'package:flutter_esc_pos_bluetooth_universal/flutter_esc_pos_bluetooth_universal.dart';

class SalesDetailScreen extends StatefulWidget {
  final int saleId;

  const SalesDetailScreen({super.key, required this.saleId});

  @override
  State<SalesDetailScreen> createState() => _SalesDetailScreenState();
}

class _SalesDetailScreenState extends State<SalesDetailScreen> {
  final SalesHistoryRepository _repository = SalesHistoryRepository();
  final PaymentRepository _paymentRepository = PaymentRepository();

  late final PrinterBluetoothManager _printerManager = PrinterBluetoothManager(
    license: License.commercial,
    paperSize: ThermalPosPrinterPageSize.size58mm,
  );

  BluetoothPrinter? _selectedPrinter;

  @override
  void dispose() {
    _printerManager.dispose();
    super.dispose();
  }

  bool _isSavingPayment = false;
  bool _isManagingPayment = false;
  bool _isGeneratingReceipt = false;

  Map<String, dynamic>? _data;
  bool _isLoading = true;

  void _openReceiptPreview() {
    if (_data == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ReceiptPreviewScreen(data: _data!, onPrint: _printReceipt),
      ),
    );
  }

  void _openInvoice() {
    if (_data == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InvoiceScreen(data: _data!),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() => _isLoading = true);

    try {
      final result = await _repository.getSaleDetail(widget.saleId);

      if (!mounted) return;

      setState(() {
        _data = result;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memuat detail penjualan: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _addPayment(int remainingAmount) async {
    if (remainingAmount <= 0 || _isSavingPayment) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AddPaymentDialog(),
    );

    if (result == null || !mounted) return;

    setState(() => _isSavingPayment = true);

    final proofPath = result['proof_path'] as String?;
    var paymentSaved = false;

    try {
      await _paymentRepository.addPayment(
        saleId: widget.saleId,
        amount: result['amount'] as int,
        method: result['method'] as String,
        note: result['note'] as String?,
        proofPath: proofPath,
        paymentDate: result['payment_date'] as DateTime?,
      );

      paymentSaved = true;

      if (!mounted) return;

      await _loadDetail();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pembayaran berhasil disimpan.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      final message = e.toString().replaceFirst('Exception: ', '');

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.error_outline, color: Colors.red, size: 42),
          title: const Text('Pembayaran Gagal'),
          content: Text(message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      if (!paymentSaved && proofPath != null) {
        await ImageService.deleteImage(proofPath);
      }

      if (mounted) {
        setState(() => _isSavingPayment = false);
      }
    }
  }

  Future<void> _editPayment(Map<String, dynamic> payment) async {
    if (_isManagingPayment) return;

    final oldProofPath = payment['bukti_pembayaran']?.toString();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _EditPaymentDialog(payment: payment),
    );

    if (result == null || !mounted) return;

    setState(() => _isManagingPayment = true);

    final newProofPath = result['proof_path'] as String?;
    var updateSucceeded = false;

    try {
      await _paymentRepository.updatePayment(
        paymentId: payment['id'] as int,
        saleId: widget.saleId,
        amount: result['amount'] as int,
        method: result['method'] as String,
        note: result['note'] as String?,
        proofPath: newProofPath,
        paymentDate: result['payment_date'] as DateTime,
      );

      updateSucceeded = true;

      if (oldProofPath != null &&
          oldProofPath.isNotEmpty &&
          oldProofPath != newProofPath) {
        await ImageService.deleteImage(oldProofPath);
      }

      if (!mounted) return;
      await _loadDetail();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Riwayat pembayaran berhasil diperbarui.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } finally {
      if (!updateSucceeded &&
          newProofPath != null &&
          newProofPath != oldProofPath) {
        await ImageService.deleteImage(newProofPath);
      }

      if (mounted) {
        setState(() => _isManagingPayment = false);
      }
    }
  }

  Future<void> _deletePayment(Map<String, dynamic> payment) async {
    if (_isManagingPayment) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline, color: Colors.red, size: 40),
        title: const Text('Hapus Pembayaran?'),
        content: Text(
          'Pembayaran sebesar '
          '${CurrencyHelper.format(payment['jumlah_bayar'] as int)} '
          'akan dihapus. Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isManagingPayment = true);

    final proofPath = payment['bukti_pembayaran']?.toString();

    try {
      await _paymentRepository.deletePayment(
        paymentId: payment['id'] as int,
        saleId: widget.saleId,
      );

      if (proofPath != null && proofPath.isNotEmpty) {
        await ImageService.deleteImage(proofPath);
      }

      if (!mounted) return;
      await _loadDetail();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Riwayat pembayaran berhasil dihapus.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) {
        setState(() => _isManagingPayment = false);
      }
    }
  }

  Future<void> _showPaymentProof(String imagePath) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.file(
                File(imagePath),
                fit: BoxFit.contain,
                errorBuilder: (_, error, stackTrace) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Gambar bukti pembayaran tidak ditemukan.'),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.pop(dialogContext),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _printReceipt() async {
    if (_data == null || _isGeneratingReceipt) return;

    setState(() => _isGeneratingReceipt = true);

    try {
      if (_selectedPrinter == null) {
        final selected = await _choosePrinter();
        if (!selected || !mounted) return;
      }

      final bytes = await _buildThermalTicket();

      final result = await _printerManager.printTicket(bytes);

      if (!mounted) return;

      if (!result.isSuccess) {
        await _showPrinterError(
          '${result.msg}\n${_printerManager.lastError ?? ''}',
        );
      }
    } catch (e) {
      if (!mounted) return;
      await _showPrinterError(e.toString());
    } finally {
      if (mounted) {
        setState(() => _isGeneratingReceipt = false);
      }
    }
  }

  Future<List<int>> _buildThermalTicket() async {
    final sale = _data!['sale'] as Map<String, dynamic>;
    final details = _data!['details'] as List<Map<String, dynamic>>;
    final payments = _data!['payments'] as List<Map<String, dynamic>>;

    final totalBayar = _data!['total_bayar'] as int;
    final sisaTagihan = _data!['sisa_tagihan'] as int;
    final isPreOrder = sale['jenis'] == 'pre_order';

    // Ambil nama toko dari profil, sama seperti Preview Struk.
    final db = await AppDatabase.instance.database;
    final profileRows = await db.query(
      'profile',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );

    final storeName = profileRows.isNotEmpty
        ? (profileRows.first['nama_toko']?.toString().trim() ?? '')
        : '';
    final displayStoreName = storeName.isEmpty ? 'POS KUE' : storeName;

    // Font dan ukuran kertas printer thermal 58 mm.
    final printerProfile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, printerProfile);

    final List<int> bytes = [];

    // Helper baris dua kolom.
    void row(String label, String value, {bool bold = false}) {
      bytes.addAll(
        generator.row([
          PosColumn(
            text: label,
            width: 7,
            styles: PosStyles(bold: bold),
          ),
          PosColumn(
            text: value,
            width: 5,
            styles: PosStyles(align: PosAlign.right, bold: bold),
          ),
        ]),
      );
    }

    // HEADER TOKO
    bytes.addAll(
      generator.text(
        displayStoreName,
        styles: const PosStyles(align: PosAlign.center, bold: true),
      ),
    );

    bytes.addAll(
      generator.text(
        'STRUK PENJUALAN',
        styles: const PosStyles(align: PosAlign.center),
      ),
    );

    bytes.addAll(generator.hr());

    // INFORMASI TRANSAKSI
    bytes.addAll(generator.text('Invoice: ${sale['invoice']}'));
    bytes.addAll(
      generator.text('Tanggal: ${_formatDate(sale['date'].toString())}'),
    );
    bytes.addAll(
      generator.text('Jenis: ${isPreOrder ? 'PRE ORDER' : 'REGULAR'}'),
    );

    bytes.addAll(generator.hr());

    // PELANGGAN
    bytes.addAll(
      generator.text('PELANGGAN', styles: const PosStyles(bold: true)),
    );

    bytes.addAll(generator.text(sale['nama_customer']?.toString() ?? '-'));

    final phone = sale['phone']?.toString() ?? '';
    final address = sale['address']?.toString() ?? '';

    if (phone.isNotEmpty) {
      bytes.addAll(generator.text(phone));
    }

    if (address.isNotEmpty) {
      bytes.addAll(generator.text(address));
    }

    bytes.addAll(generator.hr());

    // DETAIL PRODUK
    bytes.addAll(
      generator.text('DETAIL PRODUK', styles: const PosStyles(bold: true)),
    );

    for (final item in details) {
      final itemName = item['nama_produk']?.toString() ?? '-';
      final qty = item['qty'] as int;
      final price = item['price'] as int;
      final total = item['total'] as int;
      final itemDiscount = item['discount'] as int;

      bytes.addAll(
        generator.text(itemName, styles: const PosStyles(bold: true)),
      );

      row(
        '$qty x ${CurrencyHelper.format(price)}',
        CurrencyHelper.format(total),
      );

      if (itemDiscount > 0) {
        row('Diskon produk', CurrencyHelper.format(itemDiscount));
      }
    }

    bytes.addAll(generator.hr());

    bytes.addAll(
      generator.text('TOTAL TAGIHAN', styles: const PosStyles(bold: true)),
    );

    bytes.addAll(
      generator.text(
        CurrencyHelper.format(sale['final_price'] as int),
        styles: const PosStyles(
          bold: true,
          height: PosTextSize.size2,
          width: PosTextSize.size2,
        ),
      ),
    );

    // KHUSUS PRE ORDER: riwayat pembayaran dan sisa tagihan.
    if (isPreOrder) {
      bytes.addAll(generator.hr());

      bytes.addAll(
        generator.text(
          'RIWAYAT PEMBAYARAN',
          styles: const PosStyles(bold: true),
        ),
      );

      if (payments.isEmpty) {
        bytes.addAll(generator.text('Belum ada pembayaran.'));
      }

      for (final payment in payments) {
        row(
          _formatPaymentMethod(payment['metode_bayar'].toString()),
          CurrencyHelper.format(payment['jumlah_bayar'] as int),
        );

        bytes.addAll(
          generator.text(_formatDate(payment['tanggal_bayar'].toString())),
        );

        final note = payment['keterangan']?.toString() ?? '';
        if (note.isNotEmpty) {
          bytes.addAll(generator.text(note));
        }
      }

      bytes.addAll(generator.hr());

      row('TOTAL DIBAYAR', CurrencyHelper.format(totalBayar), bold: true);

      row('SISA TAGIHAN', CurrencyHelper.format(sisaTagihan), bold: true);
    }

    bytes.addAll(generator.feed(1));

    bytes.addAll(
      generator.text(
        'STATUS: ${_statusLabel(sale['payment_status'].toString()).toUpperCase()}',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      ),
    );

    final note = sale['note']?.toString() ?? '';
    if (note.isNotEmpty) {
      bytes.addAll(generator.hr());
      bytes.addAll(generator.text('Catatan:'));
      bytes.addAll(generator.text(note));
    }

    bytes.addAll(generator.feed(2));

    bytes.addAll(
      generator.text(
        'Terima kasih atas pesanan Anda!',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      ),
    );

    bytes.addAll(generator.feed(1));
    bytes.addAll(generator.cut());

    return bytes;
  }

  Future<void> _editPreOrder() async {
    if (_data == null) return;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SalesEditScreen(saleId: widget.saleId)),
    );

    if (result == true && mounted) {
      await _loadDetail();
    }
  }

  Future<void> _shareReceipt() async {
    if (_data == null || _isGeneratingReceipt) return;

    setState(() => _isGeneratingReceipt = true);

    try {
      final sale = _data!['sale'] as Map<String, dynamic>;

      final bytes = await ReceiptService.generateReceipt(_data!);

      await Printing.sharePdf(
        bytes: bytes,
        filename: 'Struk-${sale['invoice']}.pdf',
      );
    } catch (e) {
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Gagal Membagikan Struk'),
          content: Text(e.toString()),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isGeneratingReceipt = false);
      }
    }
  }

  Future<bool> _choosePrinter() async {
    try {
      await _printerManager.requestPermissions();

      final printers = await _printerManager.pairedPrinters();

      if (!mounted) return false;

      if (printers.isEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Printer Tidak Ditemukan'),
            content: const Text(
              'Tidak ditemukan printer Bluetooth yang sudah dipasangkan. '
              'Silakan pasangkan printer melalui pengaturan Bluetooth HP.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('OK'),
              ),
            ],
          ),
        );

        return false;
      }

      final printer = await showDialog<BluetoothPrinter>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pilih Printer Thermal'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final item in printers)
                  ListTile(
                    leading: const Icon(Icons.print),
                    title: Text(item.displayName),
                    subtitle: Text(item.type.name.toUpperCase()),
                    onTap: () => Navigator.pop(context, item),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
          ],
        ),
      );

      if (printer == null) return false;

      await _printerManager.selectPrinter(printer);

      if (!mounted) return false;

      setState(() {
        _selectedPrinter = printer;
      });

      return true;
    } catch (e) {
      if (!mounted) return false;

      await _showPrinterError(e.toString());
      return false;
    }
  }

  Future<void> _showPrinterError(String message) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Printer Error'),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  String _formatDate(String value) {
    try {
      final date = DateTime.parse(value);
      return DateFormat('dd-MM-yyyy').format(date);
    } catch (_) {
      return value;
    }
  }

  String _formatPaymentMethod(String value) {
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
        title: const Text('Detail Penjualan'),
        actions: [
          IconButton(onPressed: _loadDetail, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _data == null
          ? const Center(child: Text('Transaksi tidak ditemukan.'))
          : _buildContent(),
    );
  }

  Widget _buildContent() {
    final sale = _data!['sale'] as Map<String, dynamic>;
    final details = _data!['details'] as List<Map<String, dynamic>>;
    final payments = _data!['payments'] as List<Map<String, dynamic>>;

    final totalBayar = _data!['total_bayar'] as int;
    final sisaTagihan = _data!['sisa_tagihan'] as int;

    final status = sale['payment_status'] as String;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sale['invoice'] as String,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(_formatDate(sale['date'] as String)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        sale['jenis'] == 'pre_order' ? 'Pre Order' : 'Regular',
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _statusColor(status).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _statusLabel(status),
                        style: TextStyle(
                          color: _statusColor(status),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _openReceiptPreview,
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Preview Struk'),
          ),
        ),

        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _openInvoice,
            icon: const Icon(Icons.description_outlined),
            label: const Text('Invoice'),
          ),
        ),

        if (sale['jenis'] == 'pre_order') ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _editPreOrder,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Pesanan Pre Order'),
            ),
          ),
        ],

        const SizedBox(height: 12),

        _sectionCard(
          title: 'Informasi Pelanggan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _infoRow(Icons.person_outline, sale['nama_customer'] as String),
              _infoRow(
                Icons.phone_outlined,
                (sale['phone'] as String).isEmpty
                    ? '-'
                    : sale['phone'] as String,
              ),
              _infoRow(
                Icons.location_on_outlined,
                (sale['address'] as String).isEmpty
                    ? '-'
                    : sale['address'] as String,
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        _sectionCard(
          title: 'Produk yang Dibeli',
          child: Column(
            children: [
              for (final item in details) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['nama_produk'] as String,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item['qty']} pcs × '
                              '${CurrencyHelper.format(item['price'] as int)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                          Text(
                            CurrencyHelper.format(item['total'] as int),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      if ((item['discount'] as int) > 0)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'Diskon: ${CurrencyHelper.format(item['discount'] as int)}',
                            style: const TextStyle(
                              color: Colors.orange,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (item != details.last) const Divider(height: 1),
              ],
            ],
          ),
        ),

        const SizedBox(height: 12),

        _sectionCard(
          title: 'Ringkasan Pembayaran',
          child: Column(
            children: [
              _moneyRow('Total HPP', sale['total_hpp'] as int),
              _moneyRow('Total penjualan', sale['total_price'] as int),
              _moneyRow('Diskon transaksi', sale['discount'] as int),
              const Divider(),
              _moneyRow(
                'Total tagihan',
                sale['final_price'] as int,
                bold: true,
              ),
              _moneyRow('Total dibayar', totalBayar, color: Colors.green),
              _moneyRow(
                'Sisa tagihan',
                sisaTagihan,
                bold: true,
                color: sisaTagihan > 0 ? Colors.red : Colors.green,
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        if (sisaTagihan > 0) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isSavingPayment
                  ? null
                  : () => _addPayment(sisaTagihan),
              icon: _isSavingPayment
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_card),
              label: Text(
                _isSavingPayment
                    ? 'Menyimpan pembayaran...'
                    : 'Tambah Pembayaran / Cicilan',
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),

        _sectionCard(
          title: 'Riwayat Pembayaran',
          child: payments.isEmpty
              ? const Text('Belum ada pembayaran.')
              : Column(
                  children: [
                    for (final payment in payments)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _paymentLeading(payment),
                        onTap:
                            payment['bukti_pembayaran'] == null ||
                                (payment['bukti_pembayaran'] as String).isEmpty
                            ? null
                            : () => _showPaymentProof(
                                payment['bukti_pembayaran'] as String,
                              ),
                        title: Text(
                          CurrencyHelper.format(payment['jumlah_bayar'] as int),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${_formatDate(payment['tanggal_bayar'] as String)}\n'
                          '${_formatPaymentMethod(payment['metode_bayar'] as String)}'
                          '${payment['keterangan'] == null ? '' : ' • ${payment['keterangan']}'}',
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          enabled: !_isManagingPayment,
                          tooltip: 'Kelola pembayaran',
                          onSelected: (value) {
                            if (value == 'edit') {
                              _editPayment(payment);
                            } else if (value == 'delete') {
                              _deletePayment(payment);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined),
                                  SizedBox(width: 10),
                                  Text('Edit'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline, color: Colors.red),
                                  SizedBox(width: 10),
                                  Text('Hapus'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),

        if (sale['note'] != null && (sale['note'] as String).isNotEmpty) ...[
          const SizedBox(height: 12),
          _sectionCard(
            title: 'Catatan Transaksi',
            child: Text(sale['note'] as String),
          ),
        ],
      ],
    );
  }

  Widget _paymentLeading(Map<String, dynamic> payment) {
    final proofPath = payment['bukti_pembayaran']?.toString();

    if (proofPath == null || proofPath.isEmpty) {
      return const CircleAvatar(child: Icon(Icons.payments_outlined));
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        File(proofPath),
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, error, stackTrace) => const SizedBox(
          width: 52,
          height: 52,
          child: CircleAvatar(child: Icon(Icons.broken_image_outlined)),
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.grey),
          const SizedBox(width: 10),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _moneyRow(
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
              style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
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

class _AddPaymentDialog extends StatefulWidget {
  const _AddPaymentDialog();

  @override
  State<_AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends State<_AddPaymentDialog> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String _method = 'tunai';
  DateTime _paymentDate = DateTime.now();
  String? _proofPath;
  bool _isPickingProof = false;
  bool _submitted = false;

  Future<void> _pickProof() async {
    if (_isPickingProof) return;

    setState(() => _isPickingProof = true);

    try {
      final newPath = await ImageService.pickAndSavePaymentProof();

      if (!mounted || newPath == null) return;

      final oldPath = _proofPath;
      setState(() => _proofPath = newPath);

      if (oldPath != null) {
        await ImageService.deleteImage(oldPath);
      }
    } catch (e) {
      if (!mounted) return;
      _showPopup(
        'Gagal Memilih Foto',
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() => _isPickingProof = false);
      }
    }
  }

  Future<void> _removeProof() async {
    final oldPath = _proofPath;
    setState(() => _proofPath = null);
    if (oldPath != null) {
      await ImageService.deleteImage(oldPath);
    }
  }

  Future<void> _selectPaymentDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Pilih Tanggal Pembayaran',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );

    if (selectedDate != null && mounted) {
      setState(() {
        _paymentDate = DateTime(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day,
          DateTime.now().hour,
          DateTime.now().minute,
          DateTime.now().second,
        );
      });
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();

    if (!_submitted && _proofPath != null) {
      ImageService.deleteImage(_proofPath);
    }

    super.dispose();
  }

  void _submit() {
    final rawAmount = _amountController.text.replaceAll('.', '').trim();
    final amount = int.tryParse(rawAmount);

    if (amount == null || amount < 1000) {
      _showPopup(
        'Pembayaran Tidak Valid',
        'Masukkan jumlah pembayaran minimal Rp1.000.',
      );
      return;
    }

    _submitted = true;

    Navigator.pop(context, {
      'amount': amount,
      'method': _method,
      'note': _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
      'proof_path': _proofPath,
      'payment_date': _paymentDate,
    });
  }

  Future<void> _showPopup(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.orange,
          size: 42,
        ),
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Pembayaran'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Jumlah Pembayaran (Rp)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              decoration: const InputDecoration(
                hintText: 'Contoh: 100.000',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Metode Pembayaran',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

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
                if (value != null) {
                  setState(() => _method = value);
                }
              },
            ),

            const SizedBox(height: 16),

            const Text(
              'Tanggal Pembayaran',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 8),

            InkWell(
              onTap: _selectPaymentDate,
              borderRadius: BorderRadius.circular(8),
              child: InputDecorator(
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.calendar_month),
                  suffixIcon: Icon(Icons.arrow_drop_down),
                ),
                child: Text(DateFormat('dd-MM-yyyy').format(_paymentDate)),
              ),
            ),

            const SizedBox(height: 16),
            const Text(
              'Bukti Pembayaran (Opsional)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (_proofPath == null)
              OutlinedButton.icon(
                onPressed: _isPickingProof ? null : _pickProof,
                icon: _isPickingProof
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_library_outlined),
                label: Text(
                  _isPickingProof ? 'Memilih foto...' : 'Pilih Foto Bukti',
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(_proofPath!),
                      width: 140,
                      height: 110,
                      fit: BoxFit.cover,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _removeProof,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Hapus Foto'),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            const Text(
              'Keterangan',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Contoh: Pembayaran cicilan kedua',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tanggal pembayaran menggunakan tanggal dan waktu saat ini.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _isPickingProof ? null : _submit,
          child: const Text('Simpan Pembayaran'),
        ),
      ],
    );
  }
}

class _EditPaymentDialog extends StatefulWidget {
  final Map<String, dynamic> payment;

  const _EditPaymentDialog({required this.payment});

  @override
  State<_EditPaymentDialog> createState() => _EditPaymentDialogState();
}

class _EditPaymentDialogState extends State<_EditPaymentDialog> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  late String _method;
  late DateTime _paymentDate;
  late String? _proofPath;
  late final String? _originalProofPath;

  String? _newProofPath;
  bool _isPickingProof = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();

    final payment = widget.payment;
    final amount = payment['jumlah_bayar'] as int;
    _amountController = TextEditingController(
      text: amount.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (match) => '.',
      ),
    );
    _noteController = TextEditingController(
      text: payment['keterangan']?.toString() ?? '',
    );

    _method = payment['metode_bayar']?.toString() ?? 'tunai';
    _paymentDate =
        DateTime.tryParse(payment['tanggal_bayar']?.toString() ?? '') ??
        DateTime.now();

    _originalProofPath = payment['bukti_pembayaran']?.toString();
    _proofPath = (_originalProofPath?.isNotEmpty ?? false)
        ? _originalProofPath
        : null;
  }

  Future<void> _pickProof() async {
    if (_isPickingProof) return;

    setState(() => _isPickingProof = true);

    try {
      final newPath = await ImageService.pickAndSavePaymentProof();

      if (!mounted || newPath == null) return;

      final previousNewPath = _newProofPath;
      setState(() {
        _newProofPath = newPath;
        _proofPath = newPath;
      });

      if (previousNewPath != null) {
        await ImageService.deleteImage(previousNewPath);
      }
    } catch (e) {
      if (!mounted) return;
      _showPopup(
        'Gagal Memilih Foto',
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() => _isPickingProof = false);
      }
    }
  }

  Future<void> _removeProof() async {
    final currentNewPath = _newProofPath;

    setState(() {
      _proofPath = null;
      _newProofPath = null;
    });

    if (currentNewPath != null) {
      await ImageService.deleteImage(currentNewPath);
    }
  }

  Future<void> _selectPaymentDate() async {
    final today = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _paymentDate.isAfter(today) ? today : _paymentDate,
      firstDate: DateTime(2020),
      lastDate: today,
      helpText: 'Pilih Tanggal Pembayaran',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );

    if (selectedDate != null && mounted) {
      setState(() {
        _paymentDate = DateTime(
          selectedDate.year,
          selectedDate.month,
          selectedDate.day,
          _paymentDate.hour,
          _paymentDate.minute,
          _paymentDate.second,
        );
      });
    }
  }

  void _submit() {
    final rawAmount = _amountController.text.replaceAll('.', '').trim();
    final amount = int.tryParse(rawAmount);

    if (amount == null || amount < 1000) {
      _showPopup(
        'Pembayaran Tidak Valid',
        'Masukkan jumlah pembayaran minimal Rp1.000.',
      );
      return;
    }

    _submitted = true;

    Navigator.pop(context, {
      'amount': amount,
      'method': _method,
      'note': _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
      'proof_path': _proofPath,
      'payment_date': _paymentDate,
    });
  }

  Future<void> _showPopup(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.orange,
          size: 42,
        ),
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();

    if (!_submitted && _newProofPath != null) {
      ImageService.deleteImage(_newProofPath);
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Pembayaran'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Jumlah Pembayaran (Rp)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsSeparatorInputFormatter()],
              decoration: const InputDecoration(
                hintText: 'Contoh: 100.000',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Metode Pembayaran',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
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
            const Text(
              'Tanggal Pembayaran',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: _selectPaymentDate,
              borderRadius: BorderRadius.circular(8),
              child: InputDecorator(
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.calendar_month),
                  suffixIcon: Icon(Icons.arrow_drop_down),
                ),
                child: Text(DateFormat('dd-MM-yyyy').format(_paymentDate)),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Bukti Pembayaran (Opsional)',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (_proofPath == null)
              OutlinedButton.icon(
                onPressed: _isPickingProof ? null : _pickProof,
                icon: _isPickingProof
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_library_outlined),
                label: Text(
                  _isPickingProof ? 'Memilih foto...' : 'Pilih Foto Bukti',
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(_proofPath!),
                      width: 140,
                      height: 110,
                      fit: BoxFit.cover,
                      errorBuilder: (_, error, stackTrace) => const SizedBox(
                        width: 140,
                        height: 110,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _removeProof,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Hapus Foto'),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            const Text(
              'Keterangan',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Keterangan pembayaran',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _isPickingProof ? null : _submit,
          child: const Text('Simpan Perubahan'),
        ),
      ],
    );
  }
}

/// Memformat angka dengan pemisah ribuan titik saat pengguna mengetik.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final digitsBeforeCursor = newValue.text
        .substring(0, cursor)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;

    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    var newCursor = 0;
    var countedDigits = 0;

    while (newCursor < formatted.length && countedDigits < digitsBeforeCursor) {
      if (formatted[newCursor] != '.') {
        countedDigits++;
      }
      newCursor++;
    }

    if (newCursor < formatted.length && formatted[newCursor] == '.') {
      newCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }
}
