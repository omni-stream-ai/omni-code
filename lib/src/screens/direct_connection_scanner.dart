import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../l10n/app_locale.dart';

typedef DirectScanResult = ({String? address});

String? directAddressFromCode(String? raw) {
  if (raw == null || raw.length > 2048) return null;
  final text = raw.trim();
  if (RegExp(r'[\s\\%@?#]').hasMatch(text)) return null;
  try {
    final uri = Uri.parse(text);
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return uri.origin;
  } on FormatException {
    return null;
  }
}

Set<String> directScanCandidates(Iterable<String?> codes) =>
    codes.map(directAddressFromCode).whereType<String>().toSet();

class DirectConnectionScanner extends StatefulWidget {
  const DirectConnectionScanner({super.key});

  @override
  State<DirectConnectionScanner> createState() =>
      _DirectConnectionScannerState();
}

class _DirectConnectionScannerState extends State<DirectConnectionScanner> {
  bool _returned = false;
  int? _candidateCount;

  void _detected(BarcodeCapture capture) {
    if (!mounted || _returned || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final candidates = directScanCandidates(capture.barcodes
        .where((barcode) => barcode.format == BarcodeFormat.qrCode)
        .map((barcode) => barcode.rawValue));
    if (candidates.length == 1) {
      _returned = true;
      Navigator.pop<DirectScanResult>(context, (address: candidates.single));
      return;
    }
    if (_candidateCount != candidates.length) {
      setState(() => _candidateCount = candidates.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    return Scaffold(
        appBar: AppBar(title: Text(labels.directScanTitle)),
        body: SafeArea(
            child: Column(children: [
          Expanded(
              child: MobileScanner(
                  onDetect: _detected,
                  errorBuilder: (_, error) => Center(
                      child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(error.errorCode ==
                                  MobileScannerErrorCode.permissionDenied
                              ? labels.directScanDenied
                              : labels.directScanUnavailable))))),
          Padding(
              padding: const EdgeInsets.all(12),
              child: Text(switch (_candidateCount) {
                null => labels.directScanGuide,
                0 => labels.directScanInvalid,
                _ => labels.directScanAmbiguous,
              })),
          TextButton(
              onPressed: () {
                if (_returned) return;
                _returned = true;
                Navigator.pop<DirectScanResult>(context, (address: null));
              },
              child: Text(labels.directScanManual)),
        ])));
  }
}
