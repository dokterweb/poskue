import 'package:flutter/material.dart';

import 'profile_repository.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final ProfileRepository _repository = ProfileRepository();

  final _formKey = GlobalKey<FormState>();

  final _namaTokoController = TextEditingController();
  final _alamatController = TextEditingController();
  final _noHpController = TextEditingController();
  final _emailController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _namaTokoController.dispose();
    _alamatController.dispose();
    _noHpController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await _repository.getProfile();

      if (!mounted) return;

      _namaTokoController.text =
          profile['nama_toko']?.toString() ?? '';

      _alamatController.text =
          profile['alamat']?.toString() ?? '';

      _noHpController.text =
          profile['no_hp']?.toString() ?? '';

      _emailController.text =
          profile['email']?.toString() ?? '';
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Gagal memuat profil: ${e.toString()}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      await _repository.updateProfile(
        namaToko: _namaTokoController.text,
        alamat: _alamatController.text,
        noHp: _noHpController.text,
        email: _emailController.text,
      );

      if (!mounted) return;

      _showMessage('Profil toko berhasil disimpan.');

    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Gagal menyimpan profil: ${e.toString()}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    String? hint,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          border: const OutlineInputBorder(),
          alignLabelWithHint: maxLines > 1,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil Toko'),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.store_outlined,
                                  size: 28,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Informasi Toko',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Informasi ini akan digunakan '
                              'pada struk penjualan.',
                              style: TextStyle(
                                color: Colors.grey,
                              ),
                            ),
                            const SizedBox(height: 20),

                            _buildTextField(
                              label: 'Nama Toko',
                              controller: _namaTokoController,
                              icon: Icons.store,
                              hint: 'Contoh: Toko Kue Berkah',
                              validator: (value) {
                                if (value == null ||
                                    value.trim().isEmpty) {
                                  return 'Nama toko wajib diisi.';
                                }

                                return null;
                              },
                            ),

                            _buildTextField(
                              label: 'Alamat',
                              controller: _alamatController,
                              icon: Icons.location_on_outlined,
                              hint: 'Alamat lengkap toko',
                              maxLines: 3,
                            ),

                            _buildTextField(
                              label: 'Nomor HP',
                              controller: _noHpController,
                              icon: Icons.phone_outlined,
                              hint: 'Contoh: 081234567890',
                              keyboardType: TextInputType.phone,
                            ),

                            _buildTextField(
                              label: 'Email',
                              controller: _emailController,
                              icon: Icons.email_outlined,
                              hint: 'Contoh: toko@email.com',
                              keyboardType: TextInputType.emailAddress,
                              validator: (value) {
                                if (value == null ||
                                    value.trim().isEmpty) {
                                  return null;
                                }

                                if (!value.contains('@')) {
                                  return 'Format email tidak valid.';
                                }

                                return null;
                              },
                            ),

                            const SizedBox(height: 8),

                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed:
                                    _isSaving ? null : _saveProfile,
                                icon: _isSaving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child:
                                            CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.save_outlined),
                                label: Text(
                                  _isSaving
                                      ? 'Menyimpan...'
                                      : 'Simpan Profil',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
