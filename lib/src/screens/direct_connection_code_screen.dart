import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import '../widgets/app_page_header.dart';
import '../l10n/app_locale.dart';
import '../services/local_bridge_setup.dart';
import '../widgets/workspace_page_navigation.dart';

class DirectConnectionCodeScreen extends StatefulWidget {
  const DirectConnectionCodeScreen({super.key, required this.access});
  final LocalDeviceAccess access;

  @override
  State<DirectConnectionCodeScreen> createState() =>
      _DirectConnectionCodeState();
}

class _DirectConnectionCodeState extends State<DirectConnectionCodeScreen>
    with WidgetsBindingObserver {
  late Future<List<String>?> _addresses;
  String? _selected;
  int? _port = 8787;
  final _portController = TextEditingController(text: '8787');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _addresses = _readAddresses();
  }

  Future<List<String>?> _readAddresses() async {
    try {
      return await widget.access.localNetworkAddresses();
    } catch (_) {
      return null;
    }
  }

  void _refresh() {
    final addresses = _readAddresses();
    setState(() {
      _addresses = addresses;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _portController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    return WorkspacePageNavigation(
        child: Scaffold(
            appBar: appPageHeader(context, title: Text(labels.directConnectHere), showDrawer: true, actions: [
              IconButton(
                  tooltip: labels.refresh,
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh))
            ]),
            body: SafeArea(
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 880),
                        child: FutureBuilder<List<String>?>(
                            future: _addresses,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState !=
                                  ConnectionState.done) {
                                return const Center(
                                    child: CircularProgressIndicator());
                              }
                              final hosts = snapshot.data ?? const <String>[];
                              final host = hosts.contains(_selected)
                                  ? _selected
                                  : hosts.firstOrNull;
                              final port = _port;
                              final address = host != null &&
                                      port != null &&
                                      port > 0 &&
                                      port <= 65535
                                  ? Uri(scheme: 'http', host: host, port: port)
                                      .origin
                                  : null;
                              return ListView(
                                  padding: const EdgeInsets.all(24),
                                  children: [
                                    if (host == null) ...[
                                      Text(snapshot.data == null
                                          ? labels.directCodeNetworkError
                                          : labels.directCodeNoNetwork),
                                      TextButton(
                                          onPressed: _refresh,
                                          child: Text(labels.retry))
                                    ] else ...[
                                      Text(labels.directCodeGuide),
                                      const SizedBox(height: 20),
                                      if (address != null) ...[
                                        LayoutBuilder(
                                            builder: (context, bounds) {
                                          final wide = bounds.maxWidth >= 640;
                                          final code = ExcludeSemantics(
                                              child: CustomPaint(
                                                  size: Size.square(
                                                      wide ? 264 : 224),
                                                  painter:
                                                      _AddressQr(address)));
                                          final target = SelectableText(address,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium);
                                          return wide
                                              ? Row(children: [
                                                  code,
                                                  const SizedBox(width: 32),
                                                  Expanded(child: target)
                                                ])
                                              : Column(children: [
                                                  code,
                                                  const SizedBox(height: 12),
                                                  target
                                                ]);
                                        }),
                                        const Divider(height: 32),
                                      ],
                                      DropdownButtonFormField<String>(
                                          initialValue: host,
                                          decoration: InputDecoration(
                                              labelText:
                                                  labels.directCodeNetwork),
                                          items: [
                                            for (final candidate in hosts)
                                              DropdownMenuItem(
                                                  value: candidate,
                                                  child: Text(candidate))
                                          ],
                                          onChanged: (value) => setState(
                                              () => _selected = value)),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                          controller: _portController,
                                          decoration: InputDecoration(
                                              labelText: labels.directCodePort,
                                              errorText: address == null
                                                  ? labels.directCodePortError
                                                  : null),
                                          keyboardType: TextInputType.number,
                                          inputFormatters: [
                                            FilteringTextInputFormatter
                                                .digitsOnly,
                                            LengthLimitingTextInputFormatter(5)
                                          ],
                                          onChanged: (value) => setState(() =>
                                              _port = int.tryParse(value))),
                                    ],
                                  ]);
                            }))))));
  }
}

class _AddressQr extends CustomPainter {
  _AddressQr(this.address)
      : matrix = QrImage(QrCode.fromData(
            data: address, errorCorrectLevel: QrErrorCorrectLevel.M));
  final String address;
  final QrImage matrix;

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()
      ..isAntiAlias = false
      ..color = Colors.white;
    canvas.drawRect(Offset.zero & size, brush);
    final module =
        (size.shortestSide / (matrix.moduleCount + 8)).floorToDouble();
    final offset = (size.shortestSide - module * matrix.moduleCount) / 2;
    brush.color = Colors.black;
    for (var row = 0; row < matrix.moduleCount; row++) {
      for (var column = 0; column < matrix.moduleCount; column++) {
        if (matrix.isDark(row, column)) {
          canvas.drawRect(
              Rect.fromLTWH(offset + column * module, offset + row * module,
                  module, module),
              brush);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_AddressQr oldDelegate) => address != oldDelegate.address;
}
