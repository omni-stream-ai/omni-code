import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../widgets/new_session_flow.dart';

class MobileAdbScreen extends StatefulWidget {
  const MobileAdbScreen({super.key, required this.client});
  final BridgeClient client;

  @override
  State<MobileAdbScreen> createState() => _MobileAdbScreenState();
}

class _MobileAdbScreenState extends State<MobileAdbScreen> {
  final port = TextEditingController();
  final code = TextEditingController();
  Uri? approvedHttpOrigin;
  Socket? device;
  WebSocket? bridge;
  int generation = 0;
  bool active = false, pairing = false, ready = false, capturing = false;
  bool shared = false, updatingShare = false;
  String? deviceAddress;
  String status = '';
  Uint8List? screenshot;

  void stop(String message) {
    generation++;
    device?.destroy();
    device = null;
    unawaited(bridge?.close());
    bridge = null;
    clearDeviceAddress();
    active = ready = capturing = false;
    status = message;
    if (mounted) setState(() {});
  }

  void clearDeviceAddress() {
    if (deviceAddress != null &&
        widget.client.mobileAdbAddress.value == deviceAddress) {
      widget.client.setMobileAdbAddress(null);
    }
    deviceAddress = null;
    shared = updatingShare = false;
  }

  Future<void> start() async {
    final labels = context.l10n;
    final number = int.tryParse(port.text.trim());
    final secret = code.text.trim();
    if (number == null ||
        number < 1 ||
        number > 65535 ||
        (pairing && !RegExp(r'^\d{6}$').hasMatch(secret))) {
      setState(() => status = labels.mobileAdbInvalid);
      return;
    }
    final attempt = ++generation;
    final revision = widget.client.connectionRevision;
    setState(() {
      active = true;
      screenshot = null;
      status = labels.mobileAdbOpening;
    });
    try {
      final origin = widget.client.mobileAdbHttpOrigin;
      if (origin != null && origin != approvedHttpOrigin) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(labels.mobileAdbHttpTitle),
            content: Text(labels.mobileAdbHttpNotice(origin.toString())),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: Text(labels.cancel)),
              TextButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(labels.mobileAdbHttpAllow)),
            ],
          ),
        );
        if (!mounted || attempt != generation) return;
        if (approved != true) {
          stop(labels.mobileAdbStopped);
          return;
        }
        approvedHttpOrigin = origin;
      }
      final ws = await widget.client
          .openMobileAdb(approvedHttpOrigin: approvedHttpOrigin);
      if (generation != attempt) {
        await ws.close();
        return;
      }
      bridge = ws;
      ws.pingInterval = const Duration(seconds: 20);
      final tcp = await Socket.connect(InternetAddress.loopbackIPv4, number,
          timeout: const Duration(seconds: 8));
      if (generation != attempt) {
        tcp.destroy();
        return;
      }
      device = tcp;
      ws.add(pairing ? 'pair $secret' : 'connect');
      code.clear();
      final imageBytes = BytesBuilder(copy: false);
      tcp.listen((bytes) {
        if (generation != attempt) return;
        for (var offset = 0; offset < bytes.length; offset += 32768) {
          final end = (offset + 32768).clamp(0, bytes.length);
          ws.add(Uint8List.sublistView(bytes, offset, end));
        }
      }, onDone: () {
        if (generation == attempt) ws.add('eof');
      }, onError: (Object e) {
        if (generation == attempt) stop('$e');
      });
      await for (final frame in ws) {
        if (generation != attempt) return;
        if (frame is List<int>) {
          tcp.add(frame);
          await tcp.flush();
        } else if (frame == 'shared' || frame == 'unshared') {
          setState(() {
            shared = frame == 'shared';
            updatingShare = false;
          });
        } else if (frame == 'paired') {
          pairing = false;
          port.clear();
          stop(labels.mobileAdbPaired);
          return;
        } else if (frame is String && frame.startsWith('connected ')) {
          if (widget.client.connectionRevision != revision) {
            stop(labels.mobileAdbClosed);
            return;
          }
          final address = frame.substring(10);
          if (!RegExp(r'^127\.0\.0\.1:[0-9]{1,5}$').hasMatch(address)) {
            throw const FormatException('Invalid ADB transport address');
          }
          setState(() {
            deviceAddress = address;
            widget.client.setMobileAdbAddress(address);
            ready = true;
            status = labels.mobileAdbConnected(frame.substring(10));
          });
        } else if (frame is String && frame.startsWith('screenshot ')) {
          imageBytes.add(base64Decode(frame.substring(11)));
          if (imageBytes.length > 64 * 1024 * 1024) {
            throw const FormatException('Screenshot exceeds size limit');
          }
        } else if (frame == 'screenshot-end') {
          final image = imageBytes.takeBytes();
          setState(() {
            screenshot = image;
            capturing = false;
          });
        } else if (frame is String && frame.startsWith('error ')) {
          stop(frame.substring(6));
          return;
        }
      }
      if (generation == attempt) stop(labels.mobileAdbClosed);
    } on WebSocketException catch (e) {
      if (generation != attempt) return;
      if (e.httpStatusCode == 401 || e.httpStatusCode == 403) {
        stop(labels.mobileAdbAuthDenied);
      } else {
        stop(labels.mobileAdbFailed('$e'));
      }
    } catch (e) {
      if (generation == attempt) stop(labels.mobileAdbFailed('$e'));
    }
  }

  Future<void> setShared(bool value) async {
    final attempt = generation;
    setState(() => updatingShare = true);
    try {
      if (value) {
        final model = (await DeviceInfoPlugin().androidInfo).model.trim();
        if (!mounted || generation != attempt) return;
        bridge!.add('share ${model.isEmpty ? "Android" : model}');
      } else {
        bridge!.add('unshare');
      }
    } catch (error) {
      if (mounted && generation == attempt)
        setState(() {
          updatingShare = false;
          status = '$error';
        });
    }
  }

  Future<void> openDeveloperSettings() async {
    try {
      await const MethodChannel('omni_code/app_update')
          .invokeMethod<void>('openDeveloperSettings');
    } on PlatformException {
      if (mounted)
        setState(() => status = context.l10n.mobileAdbSettingsFallback);
    }
  }

  @override
  void dispose() {
    clearDeviceAddress();
    generation++;
    device?.destroy();
    unawaited(bridge?.close());
    code.dispose();
    port.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.l10n.mobileAdbTitle)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(context.l10n.mobileAdbInstructions),
          OutlinedButton.icon(
            onPressed: active ? null : openDeveloperSettings,
            icon: const Icon(Icons.settings_outlined),
            label: Text(context.l10n.mobileAdbOpenSettings),
          ),
          SwitchListTile(
              title: Text(context.l10n.mobileAdbPairNew),
              value: pairing,
              onChanged: active
                  ? null
                  : (value) => setState(() {
                        pairing = value;
                        port.clear();
                        code.clear();
                      })),
          Text(pairing
              ? context.l10n.mobileAdbPairSteps
              : context.l10n.mobileAdbConnectSteps),
          TextField(
              controller: port,
              enabled: !active,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: pairing
                      ? context.l10n.mobileAdbPairPort
                      : context.l10n.mobileAdbConnectPort)),
          if (pairing)
            TextField(
                controller: code,
                enabled: !active,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration:
                    InputDecoration(labelText: context.l10n.mobileAdbCode)),
          FilledButton(
              onPressed:
                  active ? () => stop(context.l10n.mobileAdbStopped) : start,
              child: Text(active
                  ? context.l10n.mobileAdbStop
                  : pairing
                      ? context.l10n.mobileAdbPair
                      : context.l10n.mobileAdbStart)),
          if (status.isNotEmpty) SelectableText(status),
          if (ready)
            SwitchListTile(
                title: Text(context.l10n.mobileAdbShare),
                value: shared,
                onChanged: updatingShare ? null : setShared),
          if (ready)
            FilledButton.icon(
              icon: const Icon(Icons.chat_outlined),
              label: Text(context.l10n.mobileAdbChat),
              onPressed: () => startNewSessionFlow(context,
                  client: widget.client, initialDraft: (sessionId) {
                if (deviceAddress == null ||
                    widget.client.mobileAdbAddress.value != deviceAddress)
                  return null;
                widget.client.toggleAdbPrompt(sessionId, true);
                return context.l10n.mobileAdbChatTask;
              }),
            ),
          if (ready)
            OutlinedButton(
                onPressed: capturing
                    ? null
                    : () {
                        setState(() => capturing = true);
                        bridge?.add('screenshot');
                      },
                child: Text(context.l10n.mobileAdbCapture)),
          if (screenshot != null) Image.memory(screenshot!),
        ]),
      );
}
