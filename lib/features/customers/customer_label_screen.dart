import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_esc_pos_bluetooth_universal/flutter_esc_pos_bluetooth_universal.dart';
import 'package:image/image.dart' as img;

class CustomerLabelScreen extends StatefulWidget {
  final Map<String, dynamic> customer;

  const CustomerLabelScreen({
    super.key,
    required this.customer,
  });

  @override
  State<CustomerLabelScreen> createState() =>
      _CustomerLabelScreenState();
}

class _CustomerLabelScreenState extends State<CustomerLabelScreen> {
  static const int _labelWidth = 760;
  static const int _labelHeight = 384;

  late final PrinterBluetoothManager _printerManager;

  BluetoothPrinter? _selectedPrinter;
  bool _isPrinting = false;

  String get _name =>
      widget.customer['nama_customer']?.toString() ?? '';

  String get _phone =>
      widget.customer['phone']?.toString() ?? '';

  String get _address =>
      widget.customer['address']?.toString() ?? '';

  @override
  void initState() {
    super.initState();

    _printerManager = PrinterBluetoothManager(
      license: License.commercial,
      paperSize: ThermalPosPrinterPageSize.size58mm,
    );
  }

  @override
  void dispose() {
    _printerManager.dispose();
    super.dispose();
  }

  // Membuat gambar label dengan desain landscape.
  // Seluruh komposisi kemudian diputar 90 derajat.
    Future<Uint8List> _buildLabelImage() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    _paintCustomerLabel(
        canvas,
        const Size(760, 384),
        name: _name,
        phone: _phone,
        address: _address,
    );

    final picture = recorder.endRecording();

    final raster = await picture.toImage(760, 384);

    final byteData = await raster.toByteData(
        format: ui.ImageByteFormat.png,
    );

    raster.dispose();
    picture.dispose();

    if (byteData == null) {
        throw Exception('Gagal membuat gambar label.');
    }

    // Putar seluruh komposisi 90 derajat.
    final original = img.decodePng(
        byteData.buffer.asUint8List(),
    );

    if (original == null) {
        throw Exception('Gagal membaca gambar label.');
    }

    final rotated = img.copyRotate(
        original,
        angle: 90,
    );

    return Uint8List.fromList(
        img.encodePng(rotated),
    );
    }


  Future<bool> _choosePrinter() async {
    try {
      await _printerManager.requestPermissions();

      final printers = await _printerManager.pairedPrinters();

      if (!mounted) return false;

      if (printers.isEmpty) {
        _showMessage(
          'Printer Bluetooth belum dipasangkan dengan HP.',
          isError: true,
        );
        return false;
      }

      final printer = await showDialog<BluetoothPrinter>(
        context: context,
        builder: (dialogContext) => AlertDialog(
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
                    onTap: () {
                      Navigator.pop(dialogContext, item);
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
          ],
        ),
      );

      if (printer == null) return false;

      await _printerManager.selectPrinter(printer);

      _selectedPrinter = printer;

      return true;
    } catch (e) {
      if (mounted) {
        _showMessage('Gagal memilih printer: $e', isError: true);
      }
      return false;
    }
  }

  Future<void> _printLabel() async {
    if (_isPrinting) return;

    setState(() => _isPrinting = true);

    try {
      if (_selectedPrinter == null) {
        final selected = await _choosePrinter();

        if (!selected || !mounted) return;
      }

      final pngBytes = await _buildLabelImage();

      final decoded = img.decodePng(pngBytes);

      if (decoded == null) {
        throw Exception('Gambar label tidak valid.');
      }

      final profile = await CapabilityProfile.load();
      final generator = Generator(
        PaperSize.mm58,
        profile,
      );

      final bytes = <int>[];

      bytes.addAll(
        generator.imageRaster(
          decoded,
          align: PosAlign.center,
        ),
      );

      bytes.addAll(generator.feed(2));
      bytes.addAll(generator.cut());

      final result = await _printerManager.printTicket(bytes);

      if (!mounted) return;

      if (!result.isSuccess) {
        _showMessage(
          'Gagal mencetak: ${result.msg}\n'
          '${_printerManager.lastError ?? ''}',
          isError: true,
        );
      } else {
        _showMessage('Label customer berhasil dicetak.');
      }
    } catch (e) {
      if (mounted) {
        _showMessage('Gagal mencetak label: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        title: const Text('Label Customer'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Preview Label',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Preview mengikuti orientasi cetak thermal 58 mm.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 20),

          Center(
            child: Container(
              width: 250,
              height: 500,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.contain,
                child: RotatedBox(
                  quarterTurns: 1,
                  child: CustomPaint(
                    size: const Size(760, 384),
                    painter: _CustomerLabelPainter(
                      name: _name,
                      phone: _phone,
                      address: _address,
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 24),

          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _isPrinting ? null : _printLabel,
              icon: _isPrinting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.print),
              label: Text(
                _isPrinting
                    ? 'Sedang mencetak...'
                    : 'Print Label Customer',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerLabelPainter extends CustomPainter {
  final String name;
  final String phone;
  final String address;

  const _CustomerLabelPainter({
    required this.name,
    required this.phone,
    required this.address,
  });

    @override
    void paint(Canvas canvas, Size size) {
        _paintCustomerLabel(
            canvas,
            size,
            name: name,
            phone: phone,
            address: address,
        );
    }

  @override
  bool shouldRepaint(
    covariant _CustomerLabelPainter oldDelegate,
  ) {
    return name != oldDelegate.name ||
        phone != oldDelegate.phone ||
        address != oldDelegate.address;
  }
}


void _paintCustomerLabel(
  Canvas canvas,
  Size size, {
  required String name,
  required String phone,
  required String address,
}) {
   canvas.drawColor(
    Colors.white,
    BlendMode.src,
  );
  // Bingkai label
  final borderPaint = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;

  canvas.drawRect(
    Rect.fromLTWH(
      12,
      12,
      size.width - 24,
      size.height - 24,
    ),
    borderPaint,
  );

  final lines = [
    'Nama : $name',
    'No. Hp : $phone',
    'Alamat : $address',
  ];

  const horizontalPadding = 45.0;
  const verticalPadding = 35.0;
  const textGap = 4.0;

  final maxTextWidth = size.width - (horizontalPadding * 2);
  final availableHeight = size.height - (verticalPadding * 2);

  // Ukuran awal 36 px pada kanvas raster.
  // Jika isi terlalu panjang, ukuran disesuaikan otomatis.
  double fontSize = 36;
  List<TextPainter> painters = [];

  while (fontSize >= 20) {
    painters = lines.map((line) {
      final painter = TextPainter(
        text: TextSpan(
          text: line,
          style: TextStyle(
            color: Colors.black,
            fontSize: fontSize,
            fontWeight: FontWeight.normal,
            fontFamily: 'Roboto',
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.left,
        maxLines: 4,
        ellipsis: '…',
      );

      painter.layout(maxWidth: maxTextWidth);
      return painter;
    }).toList();

    final totalHeight = painters.fold<double>(
          0,
          (total, painter) => total + painter.height,
        ) +
        (textGap * (painters.length - 1));

    if (totalHeight <= availableHeight) {
      break;
    }

    fontSize -= 2;
  }

  final totalHeight = painters.fold<double>(
        0,
        (total, painter) => total + painter.height,
      ) +
      (textGap * (painters.length - 1));

  // Posisikan seluruh teks di tengah area kotak.
  double currentY = (size.height - totalHeight) / 2;

  for (final painter in painters) {
    painter.paint(
      canvas,
      Offset(horizontalPadding, currentY),
    );

    currentY += painter.height + textGap;
  }
}
