import 'package:fast_scanner/fast_scanner.dart';
import 'package:flutter/material.dart';
import 'package:guardian_transfer/guardian_transfer.dart';

Future<String?> scanGuardian(final BuildContext context) {
  return Navigator.of(context)
      .push(MaterialPageRoute<String>(builder: (final _) => const _Scanner()));
}

class _Scanner extends StatefulWidget {
  const _Scanner();
  @override
  State<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<_Scanner> {
  final controller = MobileScannerController();
  bool finished = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(final BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(guardianStrings(context).scanQrCode)),
        body: MobileScanner(
          controller: controller,
          onDetect: (final capture) {
            if (finished || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
            final value = capture.barcodes.firstOrNull?.rawValue;
            if (value == null) return;
            finished = true;
            Navigator.pop(context, value.length <= 2200 ? value : '');
          },
        ),
      );
}
