import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'backup_repository.dart';
import 'backup_history_screen.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final BackupRepository _repository = BackupRepository();

  bool _isLoading = false;
  bool _isRestoring = false;

  File? _backupFile;
  File? _selectedRestoreFile;

  Map<String, dynamic>? _restoreManifest;

  String? _errorMessage;

  Future<void> _createBackup() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _backupFile = null;
    });

    try {
      final file = await _repository.createBackup();

      if (!mounted) return;

      setState(() {
        _backupFile = file;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Backup berhasil dibuat.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = e.toString();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup gagal: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _shareBackup() async {
    final file = _backupFile;

    if (file == null) return;

    try {
      await _repository.shareBackup(file);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membagikan file: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Memilih dan memvalidasi file backup.
  Future<void> _selectBackupFile() async {
    if (_isLoading) return;

    try {
      final file = await _repository.selectBackupFile();

      if (!mounted || file == null) return;

      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _selectedRestoreFile = null;
        _restoreManifest = null;
      });

      final manifest = await _repository.validateBackup(file);

      if (!mounted) return;

      setState(() {
        _selectedRestoreFile = file;
        _restoreManifest = manifest;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('File backup valid dan siap dipulihkan.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _selectedRestoreFile = null;
        _restoreManifest = null;
        _errorMessage = 'Validasi backup gagal: $e';
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup tidak valid: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Menampilkan konfirmasi sebelum Restore.
  Future<void> _confirmRestore() async {
    final file = _selectedRestoreFile;

    if (file == null || _restoreManifest == null || _isLoading) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Konfirmasi Restore'),
          content: const Text(
            'Restore akan mengganti seluruh data POS Kue saat ini '
            'dengan data dari file backup yang dipilih.\n\n'
            'Pastikan kamu sudah memiliki backup data terbaru '
            'sebelum melanjutkan.\n\n'
            'Apakah kamu yakin ingin melanjutkan?',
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
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Ya, Restore'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    await _restoreBackup(file);
  }

  // Menjalankan proses Restore.
  Future<void> _restoreBackup(File file) async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _isRestoring = true;
      _errorMessage = null;
    });

    try {
      await _repository.restoreBackup(file);

      if (!mounted) return;

      setState(() {
        _selectedRestoreFile = null;
        _restoreManifest = null;
      });

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
            title: const Text('Restore Berhasil'),
            content: const Text(
              'Data POS Kue berhasil dipulihkan.\n\n'
              'Silakan kembali ke halaman utama dan '
              'muat ulang tampilan untuk melihat data terbaru.',
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: const Text('Mengerti'),
              ),
            ],
          );
        },
      );

      if (!mounted) return;

      // Kembali ke halaman sebelumnya agar pengguna
      // tidak melanjutkan dengan tampilan data lama.
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Restore gagal: $e';
      });

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(Icons.error_outline, color: Colors.red, size: 48),
            title: const Text('Restore Gagal'),
            content: Text(
              '$e\n\n'
              'Periksa kembali file backup dan kondisi data aplikasi.',
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRestoring = false;
        });
      }
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }

    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    }

    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _formatDate(DateTime date) {
    return DateFormat('dd-MM-yyyy HH:mm').format(date);
  }

  String _formatBackupDate(dynamic value) {
    if (value == null) return '-';

    try {
      final date = DateTime.parse(value.toString()).toLocal();
      return _formatDate(date);
    } catch (_) {
      return value.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    final manifest = _restoreManifest;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup & Restore'),
        actions: [
          IconButton(
            tooltip: 'Riwayat Backup & Restore',
            icon: const Icon(Icons.history),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const BackupHistoryScreen()),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // BACKUP DATA
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.backup_outlined, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Backup Data',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Cadangkan seluruh data POS Kue ke dalam '
                    'satu file ZIP agar dapat disimpan atau '
                    'dipindahkan ke perangkat lain.',
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isLoading ? null : _createBackup,
                      icon: _isLoading && !_isRestoring
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.backup),
                      label: Text(
                        _isLoading && !_isRestoring
                            ? 'Sedang Membuat Backup...'
                            : 'Buat Backup Sekarang',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // HASIL BACKUP
          if (_backupFile != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.check_circle, color: Colors.green),
                        SizedBox(width: 8),
                        Text(
                          'Backup Berhasil',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<int>(
                      future: _backupFile!.length(),
                      builder: (context, snapshot) {
                        final size = snapshot.data;

                        return Text(
                          'Ukuran file: '
                          '${size == null ? "Menghitung..." : _formatFileSize(size)}',
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text('Tanggal: ${_formatDate(DateTime.now())}'),
                    const SizedBox(height: 6),
                    Text(
                      'File: ${_backupFile!.uri.pathSegments.last}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isLoading ? null : _shareBackup,
                        icon: const Icon(Icons.share),
                        label: const Text('Simpan / Bagikan Backup'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
          ],

          const SizedBox(height: 16),

          // RESTORE DATA
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.restore, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Restore Data',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Pulihkan data POS Kue dari file backup '
                    'yang sebelumnya telah dibuat.',
                  ),
                  const SizedBox(height: 16),

                  // PILIH FILE
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isLoading ? null : _selectBackupFile,
                      icon: _isLoading && !_isRestoring
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.folder_open),
                      label: Text(
                        _isLoading && !_isRestoring
                            ? 'Memvalidasi Backup...'
                            : 'Pilih File Backup',
                      ),
                    ),
                  ),

                  // INFORMASI FILE BACKUP YANG DIPILIH
                  if (manifest != null && _selectedRestoreFile != null) ...[
                    const SizedBox(height: 16),
                    const Divider(),
                    const Row(
                      children: [
                        Icon(Icons.verified, color: Colors.green),
                        SizedBox(width: 8),
                        Text(
                          'Backup Valid',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'File: ${_selectedRestoreFile!.uri.pathSegments.last}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Text('Aplikasi: ${manifest['application'] ?? '-'}'),
                    const SizedBox(height: 6),
                    Text(
                      'Versi database: ${manifest['database_version'] ?? '-'}',
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tanggal backup: '
                      '${_formatBackupDate(manifest['created_at'])}',
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Modul: ${(manifest['modules'] as List?)?.join(', ') ?? '-'}',
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        onPressed: _isLoading ? null : _confirmRestore,
                        icon: _isRestoring
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.restore),
                        label: Text(
                          _isRestoring
                              ? 'Sedang Memulihkan Data...'
                              : 'Mulai Restore Data',
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 8),
                  const Text(
                    'Pilih file ZIP backup yang valid. '
                    'Pastikan data saat ini sudah dicadangkan '
                    'sebelum menjalankan Restore.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
