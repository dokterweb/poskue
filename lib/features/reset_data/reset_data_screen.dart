import 'package:flutter/material.dart';

import 'reset_data_repository.dart';

class ResetDataScreen extends StatefulWidget {
  const ResetDataScreen({super.key});

  @override
  State<ResetDataScreen> createState() => _ResetDataScreenState();
}

class _ResetDataScreenState extends State<ResetDataScreen> {
  final ResetDataRepository _repository = ResetDataRepository();

  bool _isLoading = false;

  Future<void> _showResetConfirmation() async {
    final firstConfirmation = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Konfirmasi Reset Data'),
          content: const Text(
            'Seluruh data transaksi dan master akan dihapus. '
            'Aplikasi akan membuat backup otomatis terlebih dahulu.\n\n'
            'Apakah Anda yakin ingin melanjutkan?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Lanjutkan'),
            ),
          ],
        );
      },
    );

    if (firstConfirmation != true || !mounted) return;

    await _showFinalConfirmation();
  }

  Future<void> _showFinalConfirmation() async {
    final controller = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isValid = controller.text == 'RESET';

            return AlertDialog(
              title: const Text('Konfirmasi Terakhir'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tindakan ini akan menghapus seluruh data '
                    'operasional dan tidak dapat dibatalkan '
                    'melalui aplikasi.',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Ketik RESET untuk mengonfirmasi:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      hintText: 'RESET',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      setDialogState(() {});
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: isValid
                      ? () => Navigator.pop(dialogContext, true)
                      : null,
                  child: const Text('Hapus Semua Data'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();

    if (confirmed != true || !mounted) return;

    await _executeReset();
  }

  Future<void> _executeReset() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      // Backup otomatis dan reset data.
      final backupFile = await _repository.resetAllData();

      if (!mounted) return;

      // Tampilkan informasi keberhasilan.
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
            title: const Text('Reset Berhasil'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Seluruh data operasional berhasil dihapus. '
                  'Profil toko tetap dipertahankan.',
                ),
                const SizedBox(height: 16),
                const Text(
                  'Backup otomatis:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                SelectableText(backupFile.uri.pathSegments.last),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Selesai'),
              ),
            ],
          );
        },
      );

      if (!mounted) return;

      // Ubah state sebelum halaman ditutup.
      setState(() => _isLoading = false);

      // Kembali ke halaman penjualan.
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(Icons.error_outline, color: Colors.red, size: 48),
            title: const Text('Reset Gagal'),
            content: Text(e.toString()),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      );

      if (!mounted) return;

      setState(() => _isLoading = false);
    }
  }

  Widget _buildDataItem({
    required IconData icon,
    required String title,
    required String description,
    required bool willDelete,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: willDelete ? Colors.red : Colors.green),
      title: Text(title),
      subtitle: Text(description),
      trailing: Icon(
        willDelete ? Icons.delete_outline : Icons.lock_outline,
        color: willDelete ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset Data')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber, color: Colors.red),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Perhatian! Reset akan menghapus seluruh '
                    'data operasional aplikasi. Pastikan Anda '
                    'benar-benar ingin melanjutkan.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          const Text(
            'Data yang akan dihapus',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          _buildDataItem(
            icon: Icons.receipt_long,
            title: 'Transaksi penjualan',
            description: 'Penjualan, detail, dan pembayaran.',
            willDelete: true,
          ),
          _buildDataItem(
            icon: Icons.inventory,
            title: 'Data produk dan kategori',
            description: 'Termasuk foto produk.',
            willDelete: true,
          ),
          _buildDataItem(
            icon: Icons.people,
            title: 'Data pelanggan',
            description: 'Seluruh data pelanggan.',
            willDelete: true,
          ),
          _buildDataItem(
            icon: Icons.factory,
            title: 'Data produksi',
            description: 'Seluruh catatan produksi.',
            willDelete: true,
          ),
          _buildDataItem(
            icon: Icons.history,
            title: 'Riwayat pergerakan stok',
            description: 'Seluruh stock movements.',
            willDelete: true,
          ),
          _buildDataItem(
            icon: Icons.image,
            title: 'Bukti pembayaran',
            description: 'Seluruh foto bukti pembayaran.',
            willDelete: true,
          ),

          const Divider(height: 32),

          const Text(
            'Data yang dipertahankan',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          _buildDataItem(
            icon: Icons.store,
            title: 'Profil toko',
            description: 'Nama dan informasi profil toko.',
            willDelete: false,
          ),
          _buildDataItem(
            icon: Icons.backup,
            title: 'File backup ZIP',
            description: 'Seluruh file backup yang sudah dibuat.',
            willDelete: false,
          ),
          _buildDataItem(
            icon: Icons.history,
            title: 'Riwayat backup dan restore',
            description: 'Catatan aktivitas backup dan restore.',
            willDelete: false,
          ),

          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isLoading ? null : _showResetConfirmation,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.delete_forever),
              label: Text(
                _isLoading ? 'Memproses Reset...' : 'Reset Semua Data',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
