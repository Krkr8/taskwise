import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../platform/app_target.dart';
import '../../../platform/web_launch_params.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'account_link_page.dart';
import 'sign_in_errors.dart';

/// Opens the sign-in screen. Returns true once signed in.
Future<bool> showSignInPage(BuildContext context) async =>
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const SignInPage())) ??
    false;

enum _Mode {
  signIn,

  /// The server's first account (needs its setup secret, SPEC.md section 3.4).
  createAccount,

  /// The server's owner forgot the password: a new one, with the setup secret.
  ownerReset,
}

/// Server address, username and password, and this device's name; or a link
/// from the person who runs the server.
class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key, this.server, this.username});

  /// What the form starts with, if known.
  final String? server;
  final String? username;

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _form = GlobalKey<FormState>();
  late final _server = TextEditingController(
    text:
        widget.server ??
        ref.read(syncControllerProvider).serverUrl ??
        (appTarget.isWeb ? launchServerParam() : null) ??
        '',
  );
  late final _username = TextEditingController(
    text: widget.username ?? ref.read(syncControllerProvider).username ?? '',
  );
  final _password = TextEditingController();
  final _secret = TextEditingController();
  final _deviceName = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    loadDeviceName(ref).then((name) {
      if (mounted && _deviceName.text.isEmpty) _deviceName.text = name;
    });
  }

  @override
  void dispose() {
    for (final c in [_server, _username, _password, _secret, _deviceName]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setMode(_Mode mode) => setState(() {
    _mode = mode;
    _error = null;
  });

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = context.l10n;
    try {
      var username = _username.text.trim();
      if (_mode == _Mode.ownerReset) {
        username =
            await SyncApi(
              baseUrl: _server.text,
              client: ref.read(syncHttpClientProvider),
            ).ownerReset(
              setupSecret: _secret.text.trim(),
              password: _password.text,
            );
      }
      if (!mounted) return;
      final signedIn = await ref
          .read(syncControllerProvider.notifier)
          .signIn(
            serverUrl: _server.text,
            username: username,
            password: _password.text,
            deviceName: _deviceName.text.trim(),
            onOtherAccountData: () => askAboutLocalData(context),
            setupSecret: _mode == _Mode.createAccount
                ? _secret.text.trim()
                : null,
          );
      if (signedIn && mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = signInErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLink() async {
    final link = await askForAccountLink(context);
    if (link == null || !mounted) return;
    final signedIn = await showAccountLinkPage(context, link);
    if (signedIn && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _forgotPassword() async {
    final l10n = context.l10n;
    final owner = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.forgotPassword),
        content: SingleChildScrollView(child: Text(l10n.forgotPasswordText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.forgotPasswordOwner),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
    if ((owner ?? false) && mounted) _setMode(_Mode.ownerReset);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String? required(String? value) =>
        (value ?? '').trim().isEmpty ? l10n.fieldRequired : null;

    return AccountFormPage(
      title: l10n.signInTitle,
      formKey: _form,
      children: [
        if (_mode == _Mode.signIn) ...[
          Text(l10n.accountLinkHint, style: theme.textTheme.bodyMedium),
          const SizedBox(height: Spacing.sm),
          OutlinedButton.icon(
            icon: const Icon(Icons.link),
            label: Text(l10n.accountLinkHave),
            onPressed: _busy ? null : _openLink,
          ),
          const SizedBox(height: Spacing.lg),
        ],
        TextFormField(
          controller: _server,
          decoration: InputDecoration(
            labelText: l10n.signInServer,
            hintText: l10n.signInServerHint,
            prefixIcon: const Icon(Icons.dns_outlined),
          ),
          keyboardType: TextInputType.url,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          validator: (value) {
            if (required(value) case final error?) return error;
            try {
              final server = SyncApi.normalizeServerUrl(value!);
              final origin = appTarget.isWeb ? pageOrigin() : null;
              if (origin != null &&
                  checkServerForWeb(server, pageOrigin: origin) != null) {
                return l10n.signInErrorNeedsHttps;
              }
              return null;
            } on FormatException {
              return l10n.signInErrorBadAddress;
            }
          },
        ),
        const SizedBox(height: Spacing.md),
        if (_mode != _Mode.signIn) ...[
          Text(
            _mode == _Mode.ownerReset
                ? l10n.ownerResetHelp
                : l10n.signInCreateAccountHelp,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: Spacing.sm),
          TextFormField(
            controller: _secret,
            decoration: InputDecoration(
              labelText: l10n.signInSetupSecret,
              prefixIcon: const Icon(Icons.key_outlined),
            ),
            obscureText: true,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            validator: required,
          ),
          const SizedBox(height: Spacing.md),
        ],
        if (_mode != _Mode.ownerReset) ...[
          TextFormField(
            controller: _username,
            decoration: InputDecoration(
              labelText: l10n.signInUsername,
              prefixIcon: const Icon(Icons.person_outline),
            ),
            autocorrect: false,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            validator: required,
          ),
          const SizedBox(height: Spacing.md),
        ],
        PasswordFormField(
          controller: _password,
          label: _mode == _Mode.ownerReset
              ? l10n.newPassword
              : l10n.signInPassword,
          isNew: _mode != _Mode.signIn,
        ),
        const SizedBox(height: Spacing.md),
        TextFormField(
          controller: _deviceName,
          decoration: InputDecoration(
            labelText: l10n.signInDeviceName,
            prefixIcon: const Icon(Icons.devices_outlined),
          ),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          validator: required,
        ),
        FormErrorText(_error),
        FormSubmitButton(
          busy: _busy,
          label: switch (_mode) {
            _Mode.signIn => l10n.signInButton,
            _Mode.createAccount => l10n.signInCreateButton,
            _Mode.ownerReset => l10n.ownerResetButton,
          },
          onPressed: _submit,
        ),
        const SizedBox(height: Spacing.sm),
        if (_mode == _Mode.signIn) ...[
          TextButton(
            onPressed: _busy ? null : _forgotPassword,
            child: Text(l10n.forgotPassword),
          ),
          TextButton(
            onPressed: _busy ? null : () => _setMode(_Mode.createAccount),
            child: Text(l10n.signInCreateAccount),
          ),
        ] else
          TextButton(
            onPressed: _busy ? null : () => _setMode(_Mode.signIn),
            child: Text(l10n.signInHaveAccount),
          ),
      ],
    );
  }
}

/// Asks what to do with another account's tasks that are still on this
/// device (see [LocalDataChoice]).
Future<LocalDataChoice> askAboutLocalData(BuildContext context) async {
  if (!context.mounted) return LocalDataChoice.cancel;
  final l10n = context.l10n;
  return await showDialog<LocalDataChoice>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.otherAccountTitle),
          content: SingleChildScrollView(child: Text(l10n.otherAccountText)),
          actionsOverflowAlignment: OverflowBarAlignment.center,
          actionsOverflowButtonSpacing: Spacing.xs,
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(LocalDataChoice.cancel),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(LocalDataChoice.merge),
              child: Text(l10n.otherAccountMerge),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(LocalDataChoice.remove),
              child: Text(l10n.otherAccountRemove),
            ),
          ],
        ),
      ) ??
      LocalDataChoice.cancel;
}
