import 'package:flutter/services.dart';

typedef AgentSkillQuery = ({String prefix, int start, int end});

final _nonWhitespace = RegExp(r'\S');
final _whitespace = RegExp(r'\s');

AgentSkillQuery? readLeadingSkillQuery(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid ||
      !selection.isCollapsed ||
      !value.composing.isCollapsed) {
    return null;
  }
  final text = value.text;
  final start = text.indexOf(_nonWhitespace);
  final caret = selection.baseOffset;
  if (start < 0 || caret <= start || !text.startsWith(r'$', start)) {
    return null;
  }
  final separator = text.indexOf(_whitespace, start + 1);
  final end = separator < 0 ? text.length : separator;
  if (caret > end) return null;
  return (prefix: text.substring(start, caret), start: start, end: end);
}

TextEditingValue replaceLeadingSkill(
  TextEditingValue value,
  AgentSkillQuery query,
  String name,
) {
  final suffix = query.end == value.text.length ? ' ' : '';
  return TextEditingValue(
    text: value.text.replaceRange(query.start, query.end, '$name$suffix'),
    selection: TextSelection.collapsed(offset: query.start + name.length + 1),
  );
}
