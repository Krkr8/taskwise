import 'package:flutter/material.dart';

import '../tasks/labels.dart';
import '../theme/tokens.dart';

/// Asks for the account password, to confirm something that matters. Null
/// when cancelled.
Future<String?> askPassword(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? text,
  String? fieldLabel,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PasswordDialog(
    title: title,
    confirmLabel: confirmLabel,
    text: text,
    fieldLabel: fieldLabel,
  ),
);

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.confirmLabel,
    this.text,
    this.fieldLabel,
  });

  final String title;
  final String confirmLabel;
  final String? text;
  final String? fieldLabel;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isNotEmpty) {
      Navigator.of(context).pop(_controller.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.text case final text?) ...[
              Text(text),
              const SizedBox(height: Spacing.md),
            ],
            TextField(
              controller: _controller,
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(
                labelText: widget.fieldLabel ?? l10n.signInPassword,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
