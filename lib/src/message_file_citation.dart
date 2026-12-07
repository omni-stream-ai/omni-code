import 'package:markdown/markdown.dart' as md;

class CodexFileCitationSyntax extends md.InlineSyntax {
  CodexFileCitationSyntax({this.streaming = false})
      : super(_pattern, startCharacter: 0x3A);

  final bool streaming;
  static final _windowsPath = RegExp(r'^[A-Za-z]:[\\/]');
  static const _scheme = 'codex-file-citation';
  static const _opening = ':$_scheme{';
  static const _attribute = r'[\w-]+[ \t]*=[ \t]*"[^"\r\n]*"';
  static const _pattern = r':codex-file-citation\{[ \t]*(?:'
      '$_attribute[ \t]+)*'
      r'path[ \t]*=[ \t]*"([^"\r\n]+)"'
      '(?:[ \t]+$_attribute)*'
      r'[ \t]*\}';
  static final _incompleteAttributes =
      RegExp(r'^(?:[^"}\r\n]|"[^"\r\n]*")*(?:"[^"\r\n]*)?$');
  static final _citations = RegExp(_pattern);

  static String plainText(String text) => text.replaceAllMapped(
      _citations, (match) => _fileName(match[1]!) ?? match[0]!);

  static String? pathFromLink(String? href) {
    final uri = href == null ? null : Uri.tryParse(href);
    if (uri == null || uri.scheme != _scheme) return null;
    try {
      final path = uri.queryParameters['path'];
      return path != null && _fileName(path) != null ? path : null;
    } on FormatException {
      return null;
    }
  }

  static String? _fileName(String path) {
    final windows = _windowsPath.hasMatch(path) || path.startsWith(r'\\');
    if (!path.startsWith('/') && !windows) return null;
    try {
      final name = Uri.file(path, windows: windows).pathSegments.lastOrNull;
      return name == null || name.isEmpty ? null : name;
    } on ArgumentError {
      return null;
    }
  }

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    if (super.tryMatch(parser, startMatchPos)) return true;
    final start = startMatchPos ?? parser.pos;
    if (!streaming || !parser.source.startsWith(':codex-', start)) return false;
    final tail = parser.source.substring(start);
    if (!_opening.startsWith(tail) &&
        !(tail.startsWith(_opening) &&
            _incompleteAttributes.hasMatch(tail.substring(_opening.length)))) {
      return false;
    }
    parser.writeText();
    parser.consume(tail.length);
    return true;
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final path = match[1]!;
    final name = _fileName(path);
    if (name == null) {
      parser.addNode(md.Text(match[0]!));
    } else {
      final link = md.Element.text('a', name);
      // Keep the path in the agent host's format across client platforms.
      link.attributes['href'] =
          Uri(scheme: _scheme, queryParameters: {'path': path}).toString();
      parser.addNode(link);
    }
    return true;
  }
}
