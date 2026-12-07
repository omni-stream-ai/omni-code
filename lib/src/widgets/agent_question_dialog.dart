import 'package:flutter/material.dart';

import '../l10n/app_locale.dart';

class AgentQuestionDialog extends StatefulWidget {
  const AgentQuestionDialog({super.key, required this.payload});

  final Map<String, dynamic> payload;

  @override
  State<AgentQuestionDialog> createState() => _AgentQuestionDialogState();
}

class _AgentQuestionDialogState extends State<AgentQuestionDialog> {
  late final _questions = _objects(widget.payload['questions'])
      .where((question) =>
          question['id'] is String && question['question'] is String)
      .toList(growable: false);
  final _selected = <String, Set<String>>{};
  final _custom = <String>{};
  final _written = <String, String>{};

  @override
  void initState() {
    super.initState();
    for (final question in _questions) {
      if (_options(question).isEmpty) _custom.add(question['id'] as String);
    }
  }

  Iterable<Map<String, dynamic>> _objects(Object? value) =>
      value is List ? value.whereType<Map<String, dynamic>>() : const [];

  List<Map<String, dynamic>> _options(Map<String, dynamic> question) =>
      _objects(question['options'])
          .where((option) => option['label'] is String)
          .toList(growable: false);

  List<String> _answers(Map<String, dynamic> question) {
    final id = question['id'] as String;
    final text = _written[id]?.trim();
    return [
      ...?_selected[id],
      if (_custom.contains(id) && text != null && text.isNotEmpty) text,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final ready = _questions.isNotEmpty &&
        _questions.every((question) {
          final id = question['id'] as String;
          return _answers(question).isNotEmpty &&
              (!_custom.contains(id) ||
                  (_written[id]?.trim().isNotEmpty ?? false));
        });
    return AlertDialog(
      title: Text(chinese ? 'Agent 需要你的回复' : 'Agent needs your input'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final question in _questions)
              _buildQuestion(context, question, chinese)
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: ready
              ? () => Navigator.pop(context, <String, List<String>>{
                    for (final question in _questions)
                      question['id'] as String: _answers(question),
                  })
              : null,
          child: Text(context.l10n.send),
        ),
      ],
    );
  }

  Widget _buildQuestion(
      BuildContext context, Map<String, dynamic> question, bool chinese) {
    final id = question['id'] as String;
    final options = _options(question);
    final multiple = question['multiple'] == true;
    final customAllowed = question['isOther'] == true;
    final selected = _selected[id] ?? const <String>{};
    final header = question['header'];
    final prompt = question['question'] as String;
    final answerLabel = chinese ? '填写答案' : 'Type an answer';

    void select(String? value, bool checked) {
      setState(() {
        if (!multiple) {
          _selected.remove(id);
          _custom.remove(id);
        }
        if (value == null) {
          checked ? _custom.add(id) : _custom.remove(id);
        } else {
          final values = _selected.putIfAbsent(id, () => <String>{});
          checked ? values.add(value) : values.remove(value);
        }
      });
    }

    final labels = [
      for (final option in options) option['label'] as String,
      if (customAllowed && options.isNotEmpty) answerLabel,
    ];
    final choices = [
      for (var index = 0; index < labels.length; index++)
        if (multiple)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(labels[index]),
            subtitle: _description(options, index),
            value: index == options.length
                ? _custom.contains(id)
                : selected.contains(labels[index]),
            onChanged: (active) => select(
                index == options.length ? null : labels[index], active == true),
          )
        else
          RadioListTile<int>(
            contentPadding: EdgeInsets.zero,
            title: Text(labels[index]),
            subtitle: _description(options, index),
            value: index,
          ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header is String && header.isNotEmpty && header != prompt)
            Text(header, style: Theme.of(context).textTheme.labelLarge),
          Text(prompt),
          if (multiple)
            ...choices
          else if (choices.isNotEmpty)
            RadioGroup<int>(
              groupValue: _custom.contains(id)
                  ? options.length
                  : labels.indexWhere(selected.contains),
              onChanged: (index) {
                if (index != null) {
                  select(index == options.length ? null : labels[index], true);
                }
              },
              child: Column(children: choices),
            ),
          if (_custom.contains(id))
            TextFormField(
              key: ValueKey(id),
              initialValue: _written[id],
              obscureText: question['isSecret'] == true,
              decoration: InputDecoration(labelText: answerLabel),
              onChanged: (value) => setState(() => _written[id] = value),
            ),
        ],
      ),
    );
  }

  Widget? _description(List<Map<String, dynamic>> options, int index) {
    final description =
        index < options.length ? options[index]['description'] : null;
    return description is String && description.isNotEmpty
        ? Text(description)
        : null;
  }
}
