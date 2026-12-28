import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../platform/app_target.dart';
import '../../../platform/web_launch_params.dart';
import '../../../platform/web_shell.dart';
import '../../../state/providers.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'join_account_page.dart';
import 'sign_in_errors.dart';
import 'sign_in_page.dart';

/// Opens an invite or reset link, or one from another device. Returns true
/// once signed in.
Future<bool> showAccountLinkPage(
  BuildContext context,
  AccountLink link,
) async =>
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => link.kind == AccountLinkKind.device
            ? JoinAccountPage(link: link)
            : AccountLinkPage(link: link),
      ),
    ) ??
    false;

/// Copies a link and says so.
Future<void> copyAccountLink(BuildContext context, AccountLink link) async {
  await Clipboard.setData(ClipboardData(text: link.toUrl()));
  if (context.mounted) showMessage(context, context.l10n.linkCopied);
}

/// What an invite link opens (choose a username and a password, and you're
/// in), and a reset link (choose a new password).
class AccountLinkPage extends ConsumerStatefulWidget {
  const AccountLinkPage({super.key, required this.link});

  final AccountLink link;

  @override
  ConsumerState<AccountLinkPage> createState() => _AccountLinkPageState();
}

class _AccountLinkPageState extends ConsumerState<AccountLinkPage> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _deviceName = TextEditingController();

  /// What the link is for, once the server has said.
  AccountLinkInfo? _info;

  /// Why it couldn't say; [_retry] if asking again may help.
  String? _loadError;
  bool _retry = false;

  bool _busy = false;
  String? _error;
  bool _signOutDevices = false;

  /// The account an invite made here; signing in to it may still fail.
  bool _created = false;

  /// Whose password was reset here.
  String? _resetDone;

  String get _host => Uri.parse(widget.link.server).host;

  SyncApi get _api => SyncApi(
    baseUrl: widget.link.server,
    client: ref.read(syncHttpClientProvider),
  );

  @override
  void initState() {
    super.initState();
    loadDeviceName(ref).then((name) {
      if (mounted && _deviceName.text.isEmpty) _deviceName.text = name;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    for (final c in [_username, _password, _deviceName]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final l10n = context.l10n;
    setState(() => _loadError = null);
    try {
      final origin = appTarget.isWeb ? pageOrigin() : null;
      if (origin != null &&
          checkServerForWeb(
                SyncApi.normalizeServerUrl(widget.link.server),
                pageOrigin: origin,
              ) !=
              null) {
        setState(() => _loadError = l10n.signInErrorNeedsHttps);
        return;
      }
      final info = await _api.linkInfo(widget.link.token);
      if (mounted) setState(() => _info = info);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = signInErrorText(l10n, e);
        _retry = !(e is SyncHttpException && e.code == 'link_invalid');
      });
    }
  }

  /// Runs [action] with the spinner, and explains what it throws.
  Future<void> _run(Future<void> Function() action) async {
    if (!_form.currentState!.validate()) return;
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (e) {
      if (mounted) setState(() => _error = signInErrorText(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _acceptInvite() => _run(() async {
    final username = _username.text.trim();
    if (!_created) {
      await _api.acceptInvite(
        linkToken: widget.link.token,
        username: username,
        password: _password.text,
      );
      if (mounted) setState(() => _created = true);
    }
    final signedIn = await ref
        .read(syncControllerProvider.notifier)
        .signIn(
          serverUrl: widget.link.server,
          username: username,
          password: _password.text,
          deviceName: _deviceName.text.trim(),
          onOtherAccountData: () => askAboutLocalData(context),
        );
    if (signedIn && mounted) Navigator.of(context).pop(true);
  });

  Future<void> _reset() => _run(() async {
    final username = await _api.resetPassword(
      linkToken: widget.link.token,
      password: _password.text,
      signOutDevices: _signOutDevices,
    );
    if (mounted) setState(() => _resetDone = username);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sync = ref.watch(syncControllerProvider);
    return AccountFormPage(
      title: widget.link.isInvite ? l10n.inviteTitle : l10n.resetTitle,
      formKey: _form,
      children: switch (_info) {
        _ when _loadError != null => _failed(context, _loadError!),
        _ when _resetDone != null => _resetDoneView(context, sync),
        _ when _info == null || !sync.loaded => const [
          SizedBox(height: Spacing.xl),
          Center(child: CircularProgressIndicator()),
        ],
        (invite: false, :final username, expiresAt: _) => _resetForm(
          context,
          username ?? '',
        ),
        _ when sync.connected && !_created => _alreadySignedIn(context, sync),
        _ => _inviteForm(context),
      },
    );
  }

  List<Widget> _failed(BuildContext context, String error) => [
    Text(error, style: Theme.of(context).textTheme.bodyLarge),
    const SizedBox(height: Spacing.lg),
    if (_retry)
      FilledButton(onPressed: _load, child: Text(context.l10n.tryAgain))
    else
      FilledButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(context.l10n.close),
      ),
  ];

  List<Widget> _alreadySignedIn(BuildContext context, SyncState sync) {
    final l10n = context.l10n;
    return [
      Text(
        l10n.inviteSignedIn(
          sync.username ?? '',
          Uri.parse(sync.serverUrl!).host,
        ),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      const SizedBox(height: Spacing.lg),
      OutlinedButton.icon(
        icon: const Icon(Icons.logout),
        label: Text(l10n.syncSignOut),
        // The tasks stay: signing in with the invite asks about them.
        onPressed: () => ref.read(syncControllerProvider.notifier).signOut(),
      ),
      const SizedBox(height: Spacing.sm),
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(l10n.cancel),
      ),
    ];
  }

  List<Widget> _inviteForm(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    String? required(String? value) =>
        (value ?? '').trim().isEmpty ? l10n.fieldRequired : null;
    return [
      Text(l10n.inviteIntro(_host), style: theme.textTheme.bodyLarge),
      const SizedBox(height: Spacing.lg),
      TextFormField(
        controller: _username,
        enabled: !_created,
        decoration: InputDecoration(
          labelText: l10n.signInUsername,
          prefixIcon: const Icon(Icons.person_outline),
        ),
        autocorrect: false,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.newUsername],
        validator: required,
      ),
      const SizedBox(height: Spacing.md),
      PasswordFormField(
        controller: _password,
        label: l10n.signInPassword,
        isNew: true,
      ),
      const SizedBox(height: Spacing.md),
      TextFormField(
        controller: _deviceName,
        decoration: InputDecoration(
          labelText: l10n.signInDeviceName,
          prefixIcon: const Icon(Icons.devices_outlined),
        ),
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _acceptInvite(),
        validator: required,
      ),
      FormErrorText(
        _created && _error != null
            ? '${l10n.inviteCreated} $_error'
            : _created && !_busy
            ? l10n.inviteCreated
            : _error,
      ),
      FormSubmitButton(
        busy: _busy,
        label: _created ? l10n.signInButton : l10n.inviteCreate,
        onPressed: _acceptInvite,
      ),
      // An iPhone has no app to copy it for; its Safari tab has its own
      // "Copy my invite" (AddToHomeScreenPage).
      if (appTarget.isWeb &&
          !ref.read(webShellProvider).isIosBrowserTab &&
          !_created) ...[
        const SizedBox(height: Spacing.xl),
        const Divider(),
        const SizedBox(height: Spacing.sm),
        Text(l10n.inviteForAppHelp, style: theme.textTheme.bodySmall),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(l10n.inviteForApp),
            onPressed: () => copyAccountLink(context, widget.link),
          ),
        ),
      ],
    ];
  }

  List<Widget> _resetForm(BuildContext context, String username) {
    final l10n = context.l10n;
    return [
      Text(
        l10n.resetIntro(username, _host),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      const SizedBox(height: Spacing.lg),
      PasswordFormField(
        controller: _password,
        label: l10n.newPassword,
        isNew: true,
        textInputAction: TextInputAction.done,
        onSubmitted: _reset,
      ),
      const SizedBox(height: Spacing.sm),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _signOutDevices,
        title: Text(l10n.resetSignOut),
        onChanged: (value) => setState(() => _signOutDevices = value ?? false),
      ),
      FormErrorText(_error),
      FormSubmitButton(busy: _busy, label: l10n.resetButton, onPressed: _reset),
    ];
  }

  List<Widget> _resetDoneView(BuildContext context, SyncState sync) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final signedIn = sync.connected && sync.phase != SyncPhase.signedOut;
    return [
      Icon(
        Icons.check_circle_outline,
        size: 48,
        color: theme.colorScheme.primary,
      ),
      const SizedBox(height: Spacing.md),
      Text(
        l10n.resetDone,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: Spacing.lg),
      if (signedIn)
        FilledButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.close),
        )
      else
        FilledButton(
          onPressed: () => Navigator.of(context).pushReplacement<bool, bool>(
            MaterialPageRoute(
              builder: (_) =>
                  SignInPage(server: widget.link.server, username: _resetDone),
            ),
          ),
          child: Text(l10n.signInButton),
        ),
    ];
  }
}

/// Asks for a pasted link; null when cancelled.
Future<AccountLink?> askForAccountLink(BuildContext context) =>
    showDialog<AccountLink>(
      context: context,
      builder: (_) => const _PasteLinkDialog(),
    );

class _PasteLinkDialog extends StatefulWidget {
  const _PasteLinkDialog();

  @override
  State<_PasteLinkDialog> createState() => _PasteLinkDialogState();
}

class _PasteLinkDialogState extends State<_PasteLinkDialog> {
  final _text = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final link = AccountLink.tryParse(_text.text);
    if (link == null) {
      setState(() => _wrong = true);
    } else {
      Navigator.of(context).pop(link);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.accountLinkPasteTitle),
      content: TextField(
        controller: _text,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.url,
        minLines: 1,
        maxLines: 4,
        decoration: InputDecoration(
          labelText: l10n.accountLinkPasteLabel,
          errorText: _wrong ? l10n.accountLinkPasteError : null,
          errorMaxLines: 4,
        ),
        onChanged: (_) {
          if (_wrong) setState(() => _wrong = false);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.accountLinkOpen)),
      ],
    );
  }
}

/// The link the web app was opened with, until it's shown once.
final launchAccountLinkProvider =
    NotifierProvider<LaunchAccountLink, AccountLink?>(LaunchAccountLink.new);

class LaunchAccountLink extends Notifier<AccountLink?> {
  @override
  AccountLink? build() => appTarget.isWeb ? launchAccountLink() : null;

  AccountLink? take() {
    final link = state;
    if (link != null) state = null;
    return link;
  }
}

/// Shows the account link the web app was opened with. Wraps the
/// design's shell (see app.dart); does nothing outside the browser.
class AccountLinkListener extends ConsumerStatefulWidget {
  const AccountLinkListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AccountLinkListener> createState() =>
      _AccountLinkListenerState();
}

class _AccountLinkListenerState extends ConsumerState<AccountLinkListener> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final link = ref.read(launchAccountLinkProvider.notifier).take();
      if (link != null) showAccountLinkPage(context, link);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// This device's name as the database has it, to fill in a form.
Future<String> loadDeviceName(WidgetRef ref) async {
  final db = ref.read(databaseProvider);
  final id = ref.read(deviceIdProvider);
  final device = await (db.select(
    db.devices,
  )..where((d) => d.id.equals(id))).getSingleOrNull();
  return device?.name ?? '';
}
