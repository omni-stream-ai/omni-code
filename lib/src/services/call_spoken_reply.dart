/// Keeps code and technical references in the visible reply.
String callSpokenReply(String text, {required String fallback}) {
  final prose = text
      .replaceAll(RegExp(r':codex-file-citation\{[^}]*\}'), '')
      .replaceAll(RegExp(r'```[\s\S]*?(?:```|$)|~~~[\s\S]*?(?:~~~|$)'), '')
      .replaceAll(RegExp(r'`[^`]*`'), '')
      .replaceAllMapped(RegExp(r'!?\[([^\]]+)\]\([^)]+\)'), (m) => m[1]!)
      .replaceAll(
          RegExp(r'(?:https?://|file://|(?:[A-Za-z]:)?[/\\])[^\s，。；！？]+'), '')
      .replaceAll(RegExp(r'\b[\w.-]+(?:[/\\][\w.-]+)+'), '')
      .replaceAll(RegExp(r'\b[\w.-]+\.[A-Za-z][\w]{0,9}\b'), '');
  final paragraphs = prose.split(RegExp(r'\n\s*\n'));
  final clean = paragraphs.map((paragraph) {
    final lines =
        paragraph.split('\n').map((line) => line.trim()).where((line) {
      return line.isNotEmpty &&
          !line.startsWith('|') &&
          !RegExp(r'^(?:[-+]{2,}|[>$]|[\w.]+\s*[={])').hasMatch(line);
    }).map((line) => line.replaceFirst(RegExp(r'^(?:#+|[-*]|\d+\.)\s+'), ''));
    return lines
        .join(' ')
        .replaceAll(RegExp(r'[*_~]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }).firstWhere(
    (paragraph) => RegExp(r'[\p{L}]{2}', unicode: true).hasMatch(paragraph),
    orElse: () => '',
  );
  if (clean.isEmpty) return fallback;
  final sentences = RegExp(r'.+?(?:[。！？!?；;]|\.(?=\s|$)|$)').allMatches(clean);
  final spoken = StringBuffer();
  for (final sentence in sentences.take(2)) {
    final part = sentence.group(0)!.trim();
    if (spoken.length + part.length > 220) break;
    if (spoken.isNotEmpty) spoken.write(' ');
    spoken.write(part);
  }
  return spoken.isEmpty ? fallback : spoken.toString();
}
