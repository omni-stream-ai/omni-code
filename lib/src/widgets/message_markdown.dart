import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../../l10n/generated/app_localizations.dart';
import '../message_file_citation.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'link_context_menu.dart';
import 'session_markdown_table.dart';

final _windowsDrivePath = RegExp(r'^[A-Za-z]:[\\/]');

/// Shared message rendering; unchanged messages retain their selection subtree.
class MessageMarkdown extends StatefulWidget {
  const MessageMarkdown(
      {super.key,
      required this.data,
      required this.theme,
      required this.textColor,
      required this.onTapLink,
      this.onSecondaryTapLink,
      this.showImages = true,
      this.streaming = false,
      this.adaptiveTables = false});

  final String data;
  final ThemeData theme;
  final Color textColor;
  final ValueChanged<String?> onTapLink;
  final LinkSecondaryTapCallback? onSecondaryTapLink;
  final bool showImages, streaming, adaptiveTables;

  @override
  State<MessageMarkdown> createState() => _MessageMarkdownState();
}

class _MessageMarkdownState extends State<MessageMarkdown> {
  late Widget _content;
  String? _visualizationLabel;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final label =
        AppLocalizations.of(context)?.openVisualization ?? 'Open visualization';
    if (_visualizationLabel != label) {
      _visualizationLabel = label;
      _content = _buildContent();
    }
  }

  @override
  void didUpdateWidget(covariant MessageMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data ||
        oldWidget.theme != widget.theme ||
        oldWidget.textColor != widget.textColor ||
        oldWidget.showImages != widget.showImages ||
        oldWidget.streaming != widget.streaming ||
        oldWidget.adaptiveTables != widget.adaptiveTables ||
        (oldWidget.onSecondaryTapLink == null) !=
            (widget.onSecondaryTapLink == null)) {
      _content = _buildContent();
    }
  }

  Widget _buildContent() {
    final textColor = widget.textColor;
    final styleSheet = messageMarkdownStyleSheet(widget.theme, textColor);
    final markdown = MarkdownBody(
      data: widget.data,
      fitContent: true,
      selectable: false,
      shrinkWrap: true,
      softLineBreak: true,
      styleSheet: styleSheet,
      syntaxHighlighter: MessageCodeSyntaxHighlighter(widget.theme),
      inlineSyntaxes: [
        CodexFileCitationSyntax(streaming: widget.streaming),
        _VisualizationReferenceSyntax(_visualizationLabel!),
      ],
      sizedImageBuilder:
          widget.showImages ? null : (_) => const SizedBox.shrink(),
      blockSyntaxes: [
        // Keep setext headings ahead of rules when they end a paragraph.
        const md.SetextHeaderSyntax(),
        const _MessageRuleSyntax(),
        if (widget.adaptiveTables) const SessionTableSyntax(),
      ],
      builders: {
        'message-rule': _MessageRuleBuilder(styleSheet),
        if (widget.adaptiveTables)
          'session-table': SessionTableBuilder(
            (href) => widget.onTapLink(href),
            onSecondaryTapLink: widget.onSecondaryTapLink == null
                ? null
                : (href, position) =>
                    widget.onSecondaryTapLink?.call(href, position),
          ),
      },
      onTapLink: (text, href, title) => widget.onTapLink(href),
    );
    return SelectionArea(
      child: widget.onSecondaryTapLink == null
          ? markdown
          : _LinkMenuMarkdownBody(
              markdown,
              (href, position) =>
                  widget.onSecondaryTapLink?.call(href, position),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => _content;
}

// Keep links as selectable text spans, with both mouse buttons using the
// same Markdown link target. MarkdownBody's default delegate only exposes
// primary taps.
class _LinkMenuMarkdownBody extends MarkdownBody {
  _LinkMenuMarkdownBody(MarkdownBody body, this.onSecondaryTapLink)
      : super(
          data: body.data,
          styleSheet: body.styleSheet,
          blockSyntaxes: body.blockSyntaxes,
          inlineSyntaxes: body.inlineSyntaxes,
          sizedImageBuilder: body.sizedImageBuilder,
          syntaxHighlighter: body.syntaxHighlighter,
          onTapLink: body.onTapLink,
          softLineBreak: body.softLineBreak,
          builders: body.builders,
        );

  final LinkSecondaryTapCallback onSecondaryTapLink;

  @override
  State<MarkdownWidget> createState() => _LinkMenuMarkdownBodyState();
}

class _LinkMenuMarkdownBodyState extends State<_LinkMenuMarkdownBody>
    implements MarkdownBuilderDelegate {
  final _links = <TapGestureRecognizer>[];
  late List<Widget> _children;

  void _clearLinks() {
    for (final link in _links) {
      link.dispose();
    }
    _links.clear();
  }

  void _parse() {
    _clearLinks();
    final document = md.Document(
      blockSyntaxes: widget.blockSyntaxes,
      inlineSyntaxes: widget.inlineSyntaxes,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    );
    _children = MarkdownBuilder(
      delegate: this,
      selectable: false,
      styleSheet: widget.styleSheet!.copyWith(
        textScaler: MediaQuery.textScalerOf(context),
      ),
      imageDirectory: null,
      sizedImageBuilder: widget.sizedImageBuilder,
      checkboxBuilder: null,
      bulletBuilder: null,
      builders: widget.builders,
      paddingBuilders: widget.paddingBuilders,
      fitContent: widget.fitContent,
      listItemCrossAxisAlignment: widget.listItemCrossAxisAlignment,
      softLineBreak: widget.softLineBreak,
    ).build(document.parseLines(const LineSplitter().convert(widget.data)));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parse();
  }

  @override
  void didUpdateWidget(covariant _LinkMenuMarkdownBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    _parse();
  }

  @override
  void dispose() {
    _clearLinks();
    super.dispose();
  }

  @override
  GestureRecognizer createLink(String text, String? href, String title) {
    final link = TapGestureRecognizer()
      ..onTap = () => widget.onTapLink?.call(text, href, title);
    if (href != null) {
      link.onSecondaryTapUp =
          (details) => widget.onSecondaryTapLink(href, details.globalPosition);
    }
    _links.add(link);
    return link;
  }

  @override
  TextSpan formatText(MarkdownStyleSheet styleSheet, String code) {
    final text =
        code.endsWith('\n') ? code.substring(0, code.length - 1) : code;
    return widget.syntaxHighlighter!.format(text);
  }

  @override
  Widget build(BuildContext context) => widget.build(context, _children);
}

/// Codex's visualization widget is represented in the transcript as a
/// private-use marker followed by JSON. Reuse the normal HTML preview link.
class _VisualizationReferenceSyntax extends md.InlineSyntax {
  _VisualizationReferenceSyntax(this.label)
      : super(
          r'\uE200(?:visualize\uE202([^\uE200\uE201\r\n]*)(\uE201|(?=\uE200|$))|([a-z]*)$)',
          startCharacter: 0xE200,
        );

  final String label;
  static final _htmlExtension = RegExp(r'\.html?$', caseSensitive: false);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    if (match[3] case final partialName?) {
      if (!'visualize'.startsWith(partialName)) {
        parser.addNode(md.Text(match[0]!));
      }
      return true;
    }
    // A streamed message may end midway through the reference.
    if (match[2] != '\uE201') return true;

    try {
      final payload = jsonDecode(match[1]!);
      if (payload is! Map || payload['path'] is! String) return true;
      final path = payload['path'] as String;
      final windows = _windowsDrivePath.hasMatch(path);
      if ((!path.startsWith('/') && !windows) ||
          !_htmlExtension.hasMatch(path)) {
        return true;
      }
      final link = md.Element.text('a', label);
      link.attributes['href'] = Uri.file(path, windows: windows).toString();
      parser.addNode(link);
    } on FormatException {
      // Leave the surrounding Markdown readable even if the reference is malformed.
    } on ArgumentError {
      // The path cannot be represented as a file URI.
    }
    return true;
  }
}

// A sized rule remains visible after scrolling. Parsing it as a Markdown block
// also preserves fenced code, headings and link definitions across sections.
class _MessageRuleSyntax extends md.HorizontalRuleSyntax {
  const _MessageRuleSyntax();

  @override
  md.Node parse(md.BlockParser parser) {
    super.parse(parser);
    return md.Element.empty('message-rule');
  }
}

class _MessageRuleBuilder extends MarkdownElementBuilder {
  _MessageRuleBuilder(this.styleSheet);

  final MarkdownStyleSheet styleSheet;

  @override
  bool isBlockElement() => true;

  @override
  Widget visitElementAfterWithContext(BuildContext context, md.Element element,
          TextStyle? preferredStyle, TextStyle? parentStyle) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.compact / 2),
        child: DecoratedBox(
          key: const ValueKey('markdown-horizontal-rule'),
          decoration: styleSheet.horizontalRuleDecoration!,
          child: const SizedBox(width: double.infinity, height: 1),
        ),
      );
}

MarkdownStyleSheet messageMarkdownStyleSheet(ThemeData theme, Color textColor) {
  final brightness = theme.brightness;
  final codeStyle = theme.textTheme.bodyMedium?.copyWith(
    fontSize: 13,
    height: 1.55,
    color: textColor,
    letterSpacing: 0.1,
  );
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: theme.textTheme.bodyLarge?.copyWith(height: 1.45, color: textColor),
    a: theme.textTheme.bodyLarge?.copyWith(
      height: 1.45,
      color: textColor,
      decoration: TextDecoration.underline,
      decorationColor: textColor,
    ),
    code: codeStyle?.copyWith(
      backgroundColor: AppColors.tintSurfaceFor(
        brightness,
        textColor,
        base: Colors.transparent,
        darkAlpha: 0.18,
        lightAlpha: 0.10,
      ),
    ),
    strong: theme.textTheme.bodyLarge?.copyWith(
      color: textColor,
      fontWeight: FontWeight.w700,
    ),
    em: theme.textTheme.bodyLarge?.copyWith(
      color: textColor,
      fontStyle: FontStyle.italic,
    ),
    listBullet: theme.textTheme.bodyLarge?.copyWith(color: textColor),
    blockquote: theme.textTheme.bodyLarge?.copyWith(
      color: textColor.withValues(alpha: 0.9),
    ),
    blockquoteDecoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: textColor.withValues(alpha: 0.28),
          width: 3,
        ),
      ),
    ),
    blockquotePadding: const EdgeInsets.only(left: AppSpacing.compact),
    blockSpacing: AppSpacing.compact,
    pPadding: const EdgeInsets.symmetric(vertical: 1),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(
        top: BorderSide(
          width: 0.6,
          color: textColor.withValues(alpha: 0.22),
        ),
      ),
    ),
    codeblockPadding: const EdgeInsets.fromLTRB(
      AppSpacing.tileX,
      AppSpacing.tileY,
      AppSpacing.tileX,
      AppSpacing.tileX,
    ),
    codeblockDecoration: BoxDecoration(
      color: AppColors.tintSurfaceFor(
        brightness,
        textColor,
        base: Colors.transparent,
        darkAlpha: 0.14,
        lightAlpha: 0.08,
      ),
      borderRadius: BorderRadius.circular(AppSpacing.radiusPanel),
      border: Border.all(color: textColor.withValues(alpha: 0.22)),
    ),
  );
}

class MessageCodeSyntaxHighlighter extends SyntaxHighlighter {
  MessageCodeSyntaxHighlighter(this.theme);

  final ThemeData theme;

  static final RegExp _tokenPattern = RegExp(
    r'''(?<comment>//.*$|#.*$)|(?<string>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')|(?<keyword>\b(?:abstract|async|await|break|case|catch|class|const|continue|def|default|else|enum|export|extends|false|final|finally|for|from|function|if|import|in|interface|let|new|null|override|print|return|static|super|switch|this|throw|true|try|var|void|while|with|yield)\b)|(?<number>\b\d+(?:\.\d+)?\b)''',
    multiLine: true,
  );

  @override
  TextSpan format(String source) {
    final brightness = theme.brightness;
    final baseStyle = theme.textTheme.bodyMedium?.copyWith(
      color: AppColors.textFor(brightness),
      fontSize: (theme.textTheme.bodyLarge?.fontSize ?? 14) * 0.93,
      height: 1.55,
      letterSpacing: 0.1,
    );
    final commentStyle = baseStyle?.copyWith(
      color: AppColors.mutedSoftFor(brightness),
      fontStyle: FontStyle.italic,
    );
    final stringStyle = baseStyle?.copyWith(
      color: brightness == Brightness.dark
          ? const Color(0xFFFFC47A)
          : const Color(0xFF9A5200),
    );
    final keywordStyle = baseStyle?.copyWith(
      color: brightness == Brightness.dark
          ? const Color(0xFF8ED0FF)
          : const Color(0xFF005CC5),
      fontWeight: FontWeight.w700,
    );
    final numberStyle = baseStyle?.copyWith(
      color: brightness == Brightness.dark
          ? const Color(0xFFB7F287)
          : const Color(0xFF2F7D32),
    );

    final spans = <TextSpan>[];
    var currentIndex = 0;
    for (final match in _tokenPattern.allMatches(source)) {
      if (match.start > currentIndex) {
        spans.add(
          TextSpan(
            text: source.substring(currentIndex, match.start),
            style: baseStyle,
          ),
        );
      }

      final token = match.group(0)!;
      TextStyle? style = baseStyle;
      if (match.namedGroup('comment') != null) {
        style = commentStyle;
      } else if (match.namedGroup('string') != null) {
        style = stringStyle;
      } else if (match.namedGroup('keyword') != null) {
        style = keywordStyle;
      } else if (match.namedGroup('number') != null) {
        style = numberStyle;
      }

      spans.add(TextSpan(text: token, style: style));
      currentIndex = match.end;
    }

    if (currentIndex < source.length) {
      spans.add(
        TextSpan(text: source.substring(currentIndex), style: baseStyle),
      );
    }

    return TextSpan(style: baseStyle, children: spans);
  }
}
