import 'package:flutter/material.dart';

import '../tasks/labels.dart';
import '../theme/tokens.dart';

/// The shortest password the server takes.
const minPasswordLength = 10;

/// The page around an account form (sign in, invite, new password...): a
/// title and one narrow, scrolling column.
class AccountFormPage extends StatelessWidget {
  const AccountFormPage({
    super.key,
    required this.title,
    required this.children,
    this.formKey,
  });

  final String title;
  final List<Widget> children;
  final GlobalKey<FormState>? formKey;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: formKey,
            child: ListView(
              padding: const EdgeInsets.all(Spacing.lg),
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A password, hidden until the eye is tapped. With [isNew] it has to be
/// long enough.
class PasswordFormField extends StatefulWidget {
  const PasswordFormField({
    super.key,
    required this.controller,
    required this.label,
    this.isNew = false,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final bool isNew;
  final TextInputAction textInputAction;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordFormField> createState() => _PasswordFormFieldState();
}

class _PasswordFormFieldState extends State<PasswordFormField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextFormField(
      controller: widget.controller,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.isNew ? l10n.passwordTooShort : null,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: _show ? l10n.passwordHide : l10n.passwordShow,
          icon: Icon(
            _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
          onPressed: () => setState(() => _show = !_show),
        ),
      ),
      obscureText: !_show,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.textInputAction,
      autofillHints: [
        widget.isNew ? AutofillHints.newPassword : AutofillHints.password,
      ],
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      validator: (value) {
        if ((value ?? '').isEmpty) return l10n.fieldRequired;
        if (widget.isNew && value!.length < minPasswordLength) {
          return l10n.passwordTooShort;
        }
        return null;
      },
    );
  }
}

/// What went wrong, above the button; nothing when [error] is null.
class FormErrorText extends StatelessWidget {
  const FormErrorText(this.error, {super.key});

  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return switch (error) {
      null => const SizedBox.shrink(),
      final error => Padding(
        padding: const EdgeInsets.only(top: Spacing.md),
        child: Text(
          error,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
      ),
    };
  }
}

/// The form's button; a spinner while [busy].
class FormSubmitButton extends StatelessWidget {
  const FormSubmitButton({
    super.key,
    required this.busy,
    required this.label,
    required this.onPressed,
  });

  final bool busy;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Spacing.lg),
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    ),
  );
}
