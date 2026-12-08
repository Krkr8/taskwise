import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'sign_in_errors.dart';

/// Settings → Sync → Change password.
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _signOutOthers = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(syncControllerProvider.notifier)
          .changePassword(
            current: _current.text,
            next: _next.text,
            signOutOthers: _signOutOthers,
          );
      if (!mounted) return;
      showMessage(context, l10n.passwordChanged);
      Navigator.of(context).pop();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is SyncHttpException && e.code == 'wrong_password'
            ? l10n.wrongCurrentPassword
            : signInErrorText(l10n, e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AccountFormPage(
      title: l10n.changePassword,
      formKey: _form,
      children: [
        PasswordFormField(controller: _current, label: l10n.currentPassword),
        const SizedBox(height: Spacing.md),
        PasswordFormField(
          controller: _next,
          label: l10n.newPassword,
          isNew: true,
          textInputAction: TextInputAction.done,
          onSubmitted: _submit,
        ),
        const SizedBox(height: Spacing.sm),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _signOutOthers,
          title: Text(l10n.passwordSignOutOthers),
          onChanged: (value) => setState(() => _signOutOthers = value ?? false),
        ),
        FormErrorText(_error),
        FormSubmitButton(
          busy: _busy,
          label: l10n.changePassword,
          onPressed: _submit,
        ),
      ],
    );
  }
}
