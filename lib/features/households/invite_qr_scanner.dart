import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Injectable port for scanning a household invitation QR code.
abstract interface class InviteQrScanner {
  Future<String?> scanInviteCode(BuildContext context);
}

/// Default [InviteQrScanner] backed by `package:mobile_scanner`.
class MobileScannerInviteQrScanner implements InviteQrScanner {
  const MobileScannerInviteQrScanner();

  @override
  Future<String?> scanInviteCode(BuildContext context) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const _InviteQrScannerPage(),
      ),
    );
  }
}

/// Provides the active [InviteQrScanner] implementation.
final inviteQrScannerProvider = Provider<InviteQrScanner>(
  (ref) => const MobileScannerInviteQrScanner(),
);

class _InviteQrScannerPage extends StatefulWidget {
  const _InviteQrScannerPage();

  @override
  State<_InviteQrScannerPage> createState() => _InviteQrScannerPageState();
}

class _InviteQrScannerPageState extends State<_InviteQrScannerPage> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (value != null && value.isNotEmpty) {
        _handled = true;
        Navigator.of(context).pop(value);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escanear código QR'),
      ),
      body: MobileScanner(
        onDetect: _onDetect,
      ),
    );
  }
}
