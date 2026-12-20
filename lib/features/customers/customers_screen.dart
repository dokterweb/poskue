import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'customer_repository.dart';
import 'customer_label_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final CustomerRepository _repository = CustomerRepository();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _customers = [];

  bool _isLoading = true;
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() => _isLoading = true);

    try {
      final customers = await _repository.getCustomers(
        keyword: _keyword,
      );

      if (!mounted) return;

      setState(() {
        _customers = customers;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);
      _showMessage('Gagal memuat customer: $e', isError: true);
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

    Future<void> _showCustomerForm({
    Map<String, dynamic>? customer,
    }) async {
    final result = await showDialog<bool>(
        context: context,
        builder: (_) => _CustomerFormDialog(
        customer: customer,
        repository: _repository,
        ),
    );

    if (result == true && mounted) {
        await _loadCustomers();

        _showMessage(
        customer != null
            ? 'Data customer berhasil diperbarui.'
            : 'Customer berhasil ditambahkan.',
        );
    }
    }

  Future<void> _confirmDelete(
    Map<String, dynamic> customer,
  ) async {
    final name = customer['nama_customer'].toString();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Customer'),
        content: Text(
          'Apakah Anda yakin ingin menghapus customer "$name"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _repository.deleteCustomer(
        (customer['id'] as num).toInt(),
      );

      if (!mounted) return;

      await _loadCustomers();
      _showMessage('Customer berhasil dihapus.');
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        e.toString().replaceFirst('Exception: ', ''),
        isError: true,
      );
    }
  }

  Widget _buildCustomerCard(Map<String, dynamic> customer) {
    final name = customer['nama_customer'].toString();
    final phone = customer['phone']?.toString() ?? '';
    final address = customer['address']?.toString() ?? '';

    final totalTransaksi =
        (customer['total_transaksi'] as num?)?.toInt() ?? 0;

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFDCE4FF),
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: const TextStyle(
                  color: Color(0xFF3347A9),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      phone,
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      address,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Text(
                    '$totalTransaksi transaksi',
                    style: TextStyle(
                      color: totalTransaksi > 0
                          ? Colors.blue.shade700
                          : Colors.grey,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
                onSelected: (value) {
                    if (value == 'print') {
                    _openCustomerLabel(customer);
                    } else if (value == 'edit') {
                    _showCustomerForm(customer: customer);
                    } else if (value == 'delete') {
                    _confirmDelete(customer);
                    }
                },
                itemBuilder: (context) => [
                    const PopupMenuItem(
                    value: 'print',
                    child: ListTile(
                        leading: Icon(Icons.local_print_shop_outlined),
                        title: Text('Cetak Label'),
                        contentPadding: EdgeInsets.zero,
                    ),
                    ),
                    const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit'),
                        contentPadding: EdgeInsets.zero,
                    ),
                    ),
                    if (totalTransaksi == 0)
                    const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                        leading: Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                        ),
                        title: Text('Hapus'),
                        contentPadding: EdgeInsets.zero,
                        ),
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
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        title: const Text('Data Customer'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCustomerForm(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Tambah Customer'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: (value) {
                _keyword = value;
                _loadCustomers();
              },
              decoration: InputDecoration(
                hintText: 'Cari nama atau nomor HP...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          _keyword = '';
                          _loadCustomers();
                        },
                        icon: const Icon(Icons.close),
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _customers.isEmpty
                    ? const Center(
                        child: Text('Customer belum tersedia.'),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadCustomers,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(
                            16, 0, 16, 90,
                          ),
                          itemCount: _customers.length,
                          itemBuilder: (context, index) {
                            return _buildCustomerCard(
                              _customers[index],
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  void _openCustomerLabel(Map<String, dynamic> customer) {
    Navigator.push(
        context,
        MaterialPageRoute(
        builder: (_) => CustomerLabelScreen(
            customer: customer,
        ),
        ),
    );
    }
}

class _CustomerFormDialog extends StatefulWidget {
  final Map<String, dynamic>? customer;
  final CustomerRepository repository;

  const _CustomerFormDialog({
    this.customer,
    required this.repository,
  });

  @override
  State<_CustomerFormDialog> createState() =>
      _CustomerFormDialogState();
}


class _CustomerFormDialogState extends State<_CustomerFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;

  String? _errorMessage;
  bool _isSaving = false;
  bool _isPickingContact = false;

  bool get _isEdit => widget.customer != null;

  @override
  void initState() {
    super.initState();

    _nameController = TextEditingController(
      text: widget.customer?['nama_customer']?.toString() ?? '',
    );

    _phoneController = TextEditingController(
      text: widget.customer?['phone']?.toString() ?? '',
    );

    _addressController = TextEditingController(
      text: widget.customer?['address']?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  // Pilih kontak dari HP
  Future<void> _pickContact() async {
    if (_isPickingContact || _isSaving) return;

    setState(() {
      _isPickingContact = true;
      _errorMessage = null;
    });

    try {
      final permission = await FlutterContacts.permissions.request(
        PermissionType.read,
      );

      if (!mounted) return;

      if (permission != PermissionStatus.granted) {
        setState(() {
          _errorMessage = 'Izin membaca kontak belum diberikan.';
        });
        return;
      }

      final contact = await FlutterContacts.native.showPicker(
        properties: {
          ContactProperty.name,
          ContactProperty.phone,
        },
      );

      if (!mounted || contact == null) return;

      if (contact.phones.isEmpty) {
        setState(() {
          _errorMessage = 'Kontak ini belum memiliki nomor HP.';
        });
        return;
      }

      final name = contact.displayName?.trim() ?? '';
      final phone = contact.phones.first.number.trim();

      if (name.isEmpty || phone.isEmpty) {
        setState(() {
          _errorMessage = 'Nama atau nomor HP tidak tersedia.';
        });
        return;
      }

      setState(() {
        _nameController.text = name;
        _phoneController.text = phone;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Gagal mengambil kontak: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isPickingContact = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;

    if (_nameController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Nama customer wajib diisi.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final rawId = widget.customer?['id'];

      await widget.repository.saveCustomer(
        id: rawId is num ? rawId.toInt() : null,
        nama: _nameController.text,
        phone: _phoneController.text,
        address: _addressController.text,
      );

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isSaving = false;
        _errorMessage =
            e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _isEdit ? 'Edit Customer' : 'Tambah Customer',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Tombol pilih kontak HP
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isPickingContact || _isSaving
                      ? null
                      : _pickContact,
                  icon: _isPickingContact
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.contacts_outlined),
                  label: Text(
                    _isPickingContact
                        ? 'Membuka kontak...'
                        : 'Pilih dari Kontak HP',
                  ),
                ),
              ),

              const SizedBox(height: 16),

              TextField(
                controller: _nameController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama Customer',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _phoneController,
                enabled: !_isSaving,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor HP',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _addressController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Alamat',
                  hintText: 'Isi alamat customer',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(
                      color: Colors.red,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving || _isPickingContact
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _isSaving || _isPickingContact
              ? null
              : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Text('Simpan'),
        ),
      ],
    );
  }
}
