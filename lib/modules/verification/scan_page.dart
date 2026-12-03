import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme.dart';
import '../../core/widgets/components.dart';
import 'models/verification.dart';

/// Pindai QR tiket. Menutup diri dengan kode 5 karakter; QR lain diabaikan.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue?.trim().toUpperCase() ?? '';
      if (!codePattern.hasMatch(code)) continue;
      _done = true; // kamera bisa mengirim QR yang sama berkali-kali
      Navigator.pop(context, code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pindai QR')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              onDetect: _onDetect,
              errorBuilder: (context, error) => StateView(
                icon: Icons.no_photography_outlined,
                title: 'Kamera tidak bisa dipakai',
                message: error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Izinkan akses kamera di setelan aplikasi, atau ketik kodenya.'
                    : 'Ketik 5 karakter kode di tiket pembeli.',
                action: 'Ketik kode',
                onAction: () => Navigator.pop(context),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(AppSpace.lg),
            child: Text('Arahkan kamera ke QR di tiket pembeli.', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
