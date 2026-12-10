import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tasks/labels.dart';

/// Asks for one line of text (a name) or, with [number], a whole number
/// from 1 to [max]. Null when cancelled.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  required String label,
  required Key fieldKey,
  String initial = '',
  bool number = false,
  int max = 2000,
}) => showDialog<String>(
  context: context,
  builder: (_) => _TextPrompt(
    title: title,
    label: label,
    fieldKey: fieldKey,
    initial: initial,
    number: number,
    max: max,
  ),
);

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.label,
    required this.fieldKey,
    required this.initial,
    required this.number,
    required this.max,
  });

  final String title;
  final String label;
  final Key fieldKey;
  final String initial;
  final bool number;
  final int max;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _valid {
    final text = _text.text.trim();
    if (!widget.number) return text.isNotEmpty;
    final n = int.tryParse(text);
    return n != null && n > 0 && n <= widget.max;
  }

  void _save() {
    if (_valid) Navigator.of(context).pop(_text.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: widget.fieldKey,
        controller: _text,
        autofocus: true,
        keyboardType: widget.number ? TextInputType.number : null,
        inputFormatters: widget.number
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        textCapitalization: widget.number
            ? TextCapitalization.none
            : TextCapitalization.sentences,
        decoration: InputDecoration(labelText: widget.label),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _valid ? _save : null, child: Text(l10n.save)),
      ],
    );
  }
}
