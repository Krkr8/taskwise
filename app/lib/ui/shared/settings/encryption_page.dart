import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../encryption/vault.dart';
import '../../../l10n/app_localizations.dart';
import '../../../logging/app_log.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../common/password_dialog.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'sign_in_errors.dart';

/// Plain words for a failed encryption request.
String encryptionErrorText(AppLocalizations l10n, Object error) =>
    switch (error) {
      SyncHttpException(code: 'wrong_password') => l10n.deviceWrongPassword,
      SyncHttpException(code: 'not_found') => l10n.encryptionServerOld,
      SyncHttpException(code: 'conflict' || 'encryption_key') =>
        l10n.encryptionAlreadyOn,
      _ => signInErrorText(l10n, error),
    };

/// Settings → Sync → Encryption (docs/encryption.md).
class EncryptionPage extends ConsumerStatefulWidget {
  const EncryptionPage({super.key});

  @override
  ConsumerState<EncryptionPage> createState() => _EncryptionPageState();
}

class _EncryptionPageState extends ConsumerState<EncryptionPage> {
  bool _busy = false;
  String? _error;

  void _open({required bool change}) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => EncryptionKeyPage(change: change)),
  );

  Future<void> _turnOff() async {
    final l10n = context.l10n;
    final password = await askPassword(
      context,
      title: l10n.encryptionTurnOff,
      text: l10n.encryptionTurnOffText,
      fieldLabel: l10n.encryptionPassword,
      confirmLabel: l10n.encryptionTurnOff,
    );
    if (password == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(syncControllerProvider.notifier)
          .turnOffEncryption(password);
      if (mounted) showMessage(context, l10n.encryptionTurnedOff);
    } on SyncApiException catch (e) {
      if (mounted) setState(() => _error = encryptionErrorText(l10n, e));
    } on Object catch (e, stack) {
      appLog.error('encryption', e, stack);
      if (mounted) setState(() => _error = l10n.actionFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final encrypted = ref.watch(
      syncControllerProvider.select((s) => s.encrypted),
    );
    return AccountFormPage(
      title: l10n.encryptionTitle,
      children: encrypted
          ? [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.lock_outline,
                  color: theme.colorScheme.primary,
                ),
                title: Text(l10n.encryptionTurnedOn),
                subtitle: Text(l10n.encryptionOnText),
              ),
              const SizedBox(height: Spacing.md),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.key_outlined),
                title: Text(l10n.encryptionChangeKey),
                subtitle: Text(l10n.encryptionChangeKeyHint),
                trailing: const Icon(Icons.chevron_right),
                enabled: !_busy,
                onTap: () => _open(change: true),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.no_encryption_outlined),
                title: Text(l10n.encryptionTurnOff),
                trailing: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
                enabled: !_busy,
                onTap: _turnOff,
              ),
              FormErrorText(_error),
            ]
          : [
              Text(l10n.encryptionIntro, style: theme.textTheme.bodyLarge),
              const SizedBox(height: Spacing.md),
              for (final (icon, text) in [
                (Icons.key_outlined, l10n.encryptionPointKey),
                (Icons.warning_amber_outlined, l10n.encryptionPointLoss),
                (Icons.devices_outlined, l10n.encryptionPointDevices),
                (Icons.visibility_outlined, l10n.encryptionPointVisible),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(icon),
                  title: Text(text, style: theme.textTheme.bodyMedium),
                ),
              FormSubmitButton(
                busy: false,
                label: l10n.encryptionTurnOn,
                onPressed: () => _open(change: false),
              ),
            ],
    );
  }
}

/// Chooses an encryption key, then shows the recovery code, then turns
/// encryption on; with [change], for an account that is encrypted already.
/// Nothing happens before the recovery code has been confirmed.
class EncryptionKeyPage extends ConsumerStatefulWidget {
  const EncryptionKeyPage({super.key, required this.change});

  final bool change;

  @override
  ConsumerState<EncryptionKeyPage> createState() => _EncryptionKeyPageState();
}

class _EncryptionKeyPageState extends ConsumerState<EncryptionKeyPage> {
  final _keyForm = GlobalKey<FormState>();
  final _codeForm = GlobalKey<FormState>();
  final _key = TextEditingController();
  final _again = TextEditingController();
  final _password = TextEditingController();
  final _codeEnd = TextEditingController();

  /// Set once a key was chosen. [vault] is null when the key is changed.
  ({String key, Vault? vault, WrappedKeys wrapped, String recoveryCode})? _made;
  bool _showCode = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_key, _again, _password, _codeEnd]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on SyncApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = encryptionErrorText(l10n, e);
        // Where the password is.
        if (e is SyncHttpException && e.code == 'wrong_password') {
          _showCode = false;
        }
      });
    } on Object catch (e, stack) {
      // Never the error itself: it could hold what was typed.
      appLog.error('encryption', e.runtimeType, stack);
      if (mounted) setState(() => _error = l10n.actionFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _makeCode() async {
    if (!_keyForm.currentState!.validate()) return;
    await _run(() async {
      final key = _key.text;
      // After a wrong password the same code stays valid.
      if (_made?.key != key) {
        // Lets the spinner show: in a browser the next step blocks the page.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (!mounted) return;
        if (widget.change) {
          final made = await ref
              .read(syncControllerProvider.notifier)
              .newEncryptionKey(key);
          _made = (
            key: key,
            vault: null,
            wrapped: made.wrapped,
            recoveryCode: made.recoveryCode,
          );
        } else {
          final made = await createVault(key);
          _made = (
            key: key,
            vault: made.vault,
            wrapped: made.wrapped,
            recoveryCode: made.recoveryCode,
          );
        }
        _codeEnd.clear();
      }
      if (mounted) setState(() => _showCode = true);
    });
  }

  Future<void> _finish() async {
    if (!_codeForm.currentState!.validate()) return;
    final l10n = context.l10n;
    final controller = ref.read(syncControllerProvider.notifier);
    final (key: _, :vault, :wrapped, recoveryCode: _) = _made!;
    await _run(() async {
      if (vault == null) {
        await controller.changeEncryptionKey(
          wrapped: wrapped,
          password: _password.text,
        );
      } else {
        await controller.turnOnEncryption(
          vault: vault,
          wrapped: wrapped,
          password: _password.text,
        );
      }
      if (!mounted) return;
      showMessage(
        context,
        vault == null ? l10n.encryptionKeyChanged : l10n.encryptionTurnedOn,
      );
      Navigator.of(context).pop();
    });
  }

  Future<void> _copy() async {
    final l10n = context.l10n;
    await Clipboard.setData(ClipboardData(text: _made!.recoveryCode));
    if (mounted) showMessage(context, l10n.recoveryCopied);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Back from the code goes to the key, and nothing is cut short.
    canPop: !_showCode && !_busy,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && !_busy) setState(() => _showCode = false);
    },
    child: _showCode ? _codeStep(context) : _keyStep(context),
  );

  Widget _keyStep(BuildContext context) {
    final l10n = context.l10n;
    return AccountFormPage(
      key: const ValueKey('key'),
      title: widget.change ? l10n.encryptionChangeKey : l10n.encryptionTurnOn,
      formKey: _keyForm,
      children: [
        if (widget.change) ...[
          Text(l10n.encryptionChangeKeyText),
          const SizedBox(height: Spacing.lg),
        ],
        PasswordFormField(
          controller: _key,
          label: l10n.encryptionKey,
          isNew: true,
          encryptionKey: true,
          validator: (value) =>
              value == _password.text ? l10n.encryptionKeyIsPassword : null,
        ),
        const SizedBox(height: Spacing.md),
        PasswordFormField(
          controller: _again,
          label: l10n.encryptionKeyAgain,
          encryptionKey: true,
          validator: (value) => value.trim() == _key.text.trim()
              ? null
              : l10n.encryptionKeyMismatch,
        ),
        const SizedBox(height: Spacing.md),
        PasswordFormField(
          controller: _password,
          label: l10n.encryptionPassword,
          textInputAction: TextInputAction.done,
          onSubmitted: _busy ? null : _makeCode,
        ),
        FormErrorText(_error),
        FormSubmitButton(
          busy: _busy,
          label: l10n.encryptionContinue,
          onPressed: _makeCode,
        ),
      ],
    );
  }

  Widget _codeStep(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final code = _made!.recoveryCode;
    return AccountFormPage(
      key: const ValueKey('code'),
      title: l10n.recoveryTitle,
      formKey: _codeForm,
      children: [
        Text(l10n.recoveryText, style: theme.textTheme.bodyLarge),
        const SizedBox(height: Spacing.lg),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          // It reads left to right in Arabic too.
          child: SelectableText(
            code,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 1.5,
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(l10n.recoveryCopy),
            onPressed: _copy,
          ),
        ),
        const SizedBox(height: Spacing.lg),
        TextFormField(
          controller: _codeEnd,
          textDirection: TextDirection.ltr,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: l10n.recoveryConfirm,
            errorMaxLines: 3,
          ),
          validator: (value) =>
              isEndOfCode(value ?? '', code) ? null : l10n.recoveryConfirmWrong,
          onFieldSubmitted: _busy ? null : (_) => _finish(),
        ),
        FormErrorText(_error),
        FormSubmitButton(
          busy: _busy,
          label: widget.change
              ? l10n.encryptionChangeKey
              : l10n.encryptionTurnOn,
          onPressed: _finish,
        ),
      ],
    );
  }
}
