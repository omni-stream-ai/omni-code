import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

Uint8List encodeSaucRequest(Map<String, dynamic> request, {int? sequence}) =>
    _encodeFrame(
      type: 0x1,
      serialization: 0x1,
      payload: utf8.encode(jsonEncode(request)),
      sequence: sequence,
    );

Uint8List encodeSaucAudio(List<int> bytes,
        {bool isLast = false, int? sequence}) =>
    _encodeFrame(
      type: 0x2,
      serialization: 0x0,
      payload: bytes,
      isLast: isLast,
      sequence: sequence,
    );

Uint8List _encodeFrame({
  required int type,
  required int serialization,
  required List<int> payload,
  bool isLast = false,
  int? sequence,
}) {
  final compressed = gzip.encode(payload);
  final flags = (isLast ? 0x2 : 0) | (sequence != null ? 0x1 : 0);
  final header = ByteData(sequence == null ? 8 : 12)
    ..setUint8(0, 0x11)
    ..setUint8(1, (type << 4) | flags)
    ..setUint8(2, (serialization << 4) | 0x1);
  if (sequence != null) header.setInt32(4, isLast ? -sequence : sequence);
  header.setUint32(header.lengthInBytes - 4, compressed.length);
  return (BytesBuilder(copy: false)
        ..add(header.buffer.asUint8List())
        ..add(compressed))
      .takeBytes();
}

({Map<String, dynamic> payload, bool isLast})? decodeSaucResponse(
    Object? message) {
  if (message is! List<int> || message.length < 4) return null;
  final bytes = message is Uint8List ? message : Uint8List.fromList(message);
  final headerSize = (bytes[0] & 0xf) * 4;
  final type = bytes[1] >> 4;
  if (headerSize < 4 || (type != 0x9 && type != 0xf)) return null;

  final flags = bytes[1] & 0xf;
  final data = ByteData.sublistView(bytes);
  var offset = headerSize;
  if (flags & 0x1 != 0) offset += 4; // Sequence number.
  if (flags & 0x4 != 0) offset += 4; // Event ID.
  if (bytes.length < offset + (type == 0xf ? 8 : 4)) return null;
  final errorCode = type == 0xf ? data.getUint32(offset) : null;
  if (errorCode != null) offset += 4;
  final payloadSize = data.getUint32(offset);
  offset += 4;
  if (bytes.length < offset + payloadSize) return null;
  if (payloadSize == 0 && errorCode == null) {
    return (payload: const {}, isLast: flags & 0x2 != 0);
  }
  final payload = Uint8List.sublistView(bytes, offset, offset + payloadSize);
  final body = bytes[2] & 0xf == 0x1 ? gzip.decode(payload) : payload;
  final text = utf8.decode(body);
  if (errorCode != null) {
    throw FormatException('Volcengine ASR error $errorCode: $text');
  }
  if (bytes[2] >> 4 != 0x1) return null;
  final decoded = jsonDecode(text);
  if (decoded is! Map<String, dynamic>) return null;
  return (payload: decoded, isLast: flags & 0x2 != 0);
}
