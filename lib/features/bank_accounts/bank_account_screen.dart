import 'package:flutter/material.dart';

import 'bank_account.dart';
import 'bank_account_repository.dart';

class BankAccountScreen extends StatefulWidget {
  const BankAccountScreen({super.key});

  @override
  State<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends State<BankAccountScreen> {
  final BankAccountRepository _repository = BankAccountRepository();

  List<BankAccount> _accounts = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() => _isLoading = true);

    try {
      final accounts = await _repository.getAll();

      if (!mounted) return;

      setState(() {
        _accounts = accounts;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);
      _showMessage('Gagal memuat rekening: $e', isError: true);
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

  Future<void> _showForm({BankAccount? account}) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          BankAccountFormDialog(account: account, repository: _repository),
    );

    if (!mounted) return;

    if (saved == true) {
      await _loadAccounts();

      if (!mounted) return;

      _showMessage(
        account == null
            ? 'Rekening berhasil ditambahkan.'
            : 'Rekening berhasil diperbarui.',
      );
    }
  }

  Future<void> _toggleActive(BankAccount account) async {
    try {
      await _repository.setActive(account.id!, !account.isActive);

      await _loadAccounts();
    } catch (e) {
      _showMessage('Gagal mengubah status rekening: $e', isError: true);
    }
  }

  Future<void> _deleteAccount(BankAccount account) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Rekening'),
        content: Text(
          'Yakin ingin menghapus rekening ${account.bankName} '
          'milik ${account.accountName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _repository.delete(account.id!);
      await _loadAccounts();

      _showMessage('Rekening berhasil dihapus.');
    } catch (e) {
      _showMessage('Gagal menghapus rekening: $e', isError: true);
    }
  }

  Widget _buildAccountCard(BankAccount account) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  child: Icon(
                    Icons.account_balance,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.bankName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(account.accountName),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.more_vert),
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      builder: (sheetContext) {
                        return SafeArea(
                          child: Wrap(
                            children: [
                              ListTile(
                                leading: const Icon(Icons.edit_outlined),
                                title: const Text('Edit Rekening'),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _showForm(account: account);
                                },
                              ),
                              ListTile(
                                leading: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                title: const Text(
                                  'Hapus Rekening',
                                  style: TextStyle(color: Colors.red),
                                ),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  _deleteAccount(account);
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
            const Divider(height: 24),
            const Text(
              'Nomor Rekening',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 4),
            SelectableText(
              account.accountNumber,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  account.isActive
                      ? Icons.check_circle
                      : Icons.pause_circle_outline,
                  size: 18,
                  color: account.isActive ? Colors.green : Colors.grey,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    account.isActive ? 'Aktif' : 'Nonaktif',
                    style: TextStyle(
                      color: account.isActive ? Colors.green : Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _toggleActive(account),
                  child: Text(account.isActive ? 'Nonaktifkan' : 'Aktifkan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = _accounts.where((e) => e.isActive).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Rekening Bank')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showForm(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah Rekening'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAccounts,
              child: _accounts.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 150),
                        Icon(
                          Icons.account_balance_outlined,
                          size: 56,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Center(child: Text('Belum ada rekening bank.')),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                const Icon(Icons.account_balance_wallet),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    '${_accounts.length} rekening terdaftar',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$activeCount aktif',
                                  style: const TextStyle(
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._accounts.map(_buildAccountCard),
                      ],
                    ),
            ),
    );
  }
}

class BankAccountFormDialog extends StatefulWidget {
  final BankAccount? account;
  final BankAccountRepository repository;

  const BankAccountFormDialog({
    super.key,
    this.account,
    required this.repository,
  });

  @override
  State<BankAccountFormDialog> createState() => _BankAccountFormDialogState();
}

class _BankAccountFormDialogState extends State<BankAccountFormDialog> {
  late final TextEditingController _bankController;
  late final TextEditingController _nameController;
  late final TextEditingController _numberController;

  late bool _isActive;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();

    _bankController = TextEditingController(
      text: widget.account?.bankName ?? '',
    );
    _nameController = TextEditingController(
      text: widget.account?.accountName ?? '',
    );
    _numberController = TextEditingController(
      text: widget.account?.accountNumber ?? '',
    );

    _isActive = widget.account?.isActive ?? true;
  }

  @override
  void dispose() {
    _bankController.dispose();
    _nameController.dispose();
    _numberController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final bank = _bankController.text.trim();
    final name = _nameController.text.trim();
    final number = _numberController.text.trim();

    if (bank.isEmpty || name.isEmpty || number.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Semua kolom wajib diisi.')));
      return;
    }

    setState(() => _isSaving = true);

    try {
      final data = BankAccount(
        id: widget.account?.id,
        bankName: bank,
        accountName: name,
        accountNumber: number,
        isActive: _isActive,
      );

      if (widget.account == null) {
        await widget.repository.insert(data);
      } else {
        await widget.repository.update(data);
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _isSaving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan rekening: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.account == null ? 'Tambah Rekening' : 'Edit Rekening'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _bankController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Bank',
                prefixIcon: Icon(Icons.account_balance),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Pemilik Rekening',
                prefixIcon: Icon(Icons.person_outline),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _numberController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Nomor Rekening',
                prefixIcon: Icon(Icons.credit_card),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Rekening Aktif'),
              subtitle: const Text('Rekening aktif akan muncul pada invoice.'),
              value: _isActive,
              onChanged: _isSaving
                  ? null
                  : (value) {
                      setState(() => _isActive = value);
                    },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Simpan'),
        ),
      ],
    );
  }
}
