import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'sign_in_errors.dart';

/// Someone without an account asks the person who runs a server for an
/// invite: the server emails their name and address, and the answer is an
/// ordinary invite link.
class RequestInvitePage extends ConsumerStatefulWidget {
  const RequestInvitePage({super.key, this.server});

  /// What the address starts with, if known.
  final String? server;

  @override
  ConsumerState<RequestInvitePage> createState() => _RequestInvitePageState();
}

class _RequestInvitePageState extends ConsumerState<RequestInvitePage> {
  /// One plain address, like the server's check.
  static final _emailPattern = RegExp(
    r'^[^\s@<>()[\]\\,;:"]+@[^\s@<>()[\]\\,;:"]+\.[^\s@<>()[\]\\,;:"]+$',
  );

  final _form = GlobalKey<FormState>();
  late final _server = TextEditingController(text: widget.server);
  final _name = TextEditingController();
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_server, _name, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = context.l10n;
    try {
      await SyncApi(
        baseUrl: _server.text,
        client: ref.read(syncHttpClientProvider),
      ).requestInvite(name: _name.text.trim(), email: _email.text.trim());
      if (mounted) setState(() => _sent = true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = _errorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _errorText(AppLocalizations l10n, Object error) =>
      switch (error) {
        // Servers from before M27 want a sign-in for an address they don't
        // know.
        SyncHttpException(code: 'invite_requests_off' || 'unauthorized') =>
          l10n.inviteRequestOff,
        SyncHttpException(code: 'rate_limited') => l10n.inviteRequestTooMany,
        SyncHttpException(code: 'email_failed') => l10n.inviteRequestFailed,
        _ => signInErrorText(l10n, error),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (_sent) {
      return AccountFormPage(
        title: l10n.inviteRequestTitle,
        children: [
          Text(l10n.inviteRequestSent, style: theme.textTheme.titleMedium),
          const SizedBox(height: Spacing.sm),
          Text(l10n.inviteRequestSentText(_email.text.trim())),
          FormSubmitButton(
            busy: false,
            label: l10n.close,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }
    return AccountFormPage(
      title: l10n.inviteRequestTitle,
      formKey: _form,
      children: [
        Text(l10n.inviteRequestIntro, style: theme.textTheme.bodyMedium),
        const SizedBox(height: Spacing.lg),
        ServerFormField(controller: _server),
        const SizedBox(height: Spacing.md),
        TextFormField(
          controller: _name,
          decoration: InputDecoration(
            labelText: l10n.inviteRequestName,
            prefixIcon: const Icon(Icons.person_outline),
            counterText: '',
          ),
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          validator: (value) =>
              (value ?? '').trim().isEmpty ? l10n.fieldRequired : null,
        ),
        const SizedBox(height: Spacing.md),
        TextFormField(
          controller: _email,
          decoration: InputDecoration(
            labelText: l10n.inviteRequestEmail,
            prefixIcon: const Icon(Icons.mail_outline),
          ),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          onFieldSubmitted: (_) => _submit(),
          validator: (value) => switch ((value ?? '').trim()) {
            '' => l10n.fieldRequired,
            final email when !_emailPattern.hasMatch(email) =>
              l10n.inviteRequestEmailError,
            _ => null,
          },
        ),
        const SizedBox(height: Spacing.md),
        Text(l10n.inviteRequestPrivacy, style: theme.textTheme.bodySmall),
        FormErrorText(_error),
        FormSubmitButton(
          busy: _busy,
          label: l10n.inviteRequestSend,
          onPressed: _submit,
        ),
      ],
    );
  }
}
