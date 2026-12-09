import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../logging/app_log.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../common/password_dialog.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'encryption_page.dart';
import 'sync_section.dart';

/// Whether syncing waits for the person: for the encryption key, or for a
/// word about encryption having been turned off.
bool isWaitingForKey(SyncState sync) =>
    sync.phase == SyncPhase.locked || sync.phase == SyncPhase.encryptionOff;

Future<void> showUnlockPage(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const UnlockPage()));

/// What this device needs from the person before it syncs again (see
/// [isWaitingForKey]). Closes by itself when it has that.
class UnlockPage extends ConsumerStatefulWidget {
  const UnlockPage({super.key});

  @override
  ConsumerState<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends ConsumerState<UnlockPage> {
  final _form = GlobalKey<FormState>();
  final _key = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  SyncController get _controller => ref.read(syncControllerProvider.notifier);

  Future<void> _run(Future<void> Function() work) async {
    final l10n = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on SyncApiException catch (e) {
      if (mounted) setState(() => _error = encryptionErrorText(l10n, e));
    } on Object catch (e, stack) {
      // Never the error itself: it could hold what was typed.
      appLog.error('encryption', e.runtimeType, stack);
      if (mounted) setState(() => _error = l10n.actionFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _close(String message) {
    if (!mounted) return;
    showMessage(context, message);
    Navigator.of(context).pop();
  }

  Future<void> _unlock() async {
    if (!_form.currentState!.validate()) return;
    final l10n = context.l10n;
    await _run(() async {
      // Lets the spinner show: in a browser the next step blocks the page.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      switch (await _controller.unlock(_key.text)) {
        case UnlockResult.ok:
          _close(l10n.unlockDone);
        case UnlockResult.wrong:
          if (mounted) setState(() => _error = l10n.unlockWrong);
        case UnlockResult.off:
          break; // This page now says so.
      }
    });
  }

  Future<void> _forgot() async {
    final l10n = context.l10n;
    final startOver = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.unlockForgot),
        content: SingleChildScrollView(child: Text(l10n.unlockForgotText)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.startOver),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.close),
          ),
        ],
      ),
    );
    if (!(startOver ?? false) || !mounted) return;
    final password = await askPassword(
      context,
      title: l10n.startOverTitle,
      text: l10n.startOverText,
      fieldLabel: l10n.encryptionPassword,
      confirmLabel: l10n.startOver,
    );
    if (password == null || !mounted) return;
    await _run(() async {
      await _controller.startOver(password);
      _close(l10n.encryptionTurnedOff);
    });
  }

  Future<void> _acceptOff() async {
    final l10n = context.l10n;
    await _run(() async {
      await _controller.acceptEncryptionOff();
      _close(l10n.encryptionTurnedOff);
    });
  }

  Future<void> _signOut() async {
    if (await confirmSignOut(context, ref) && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // Another device or tab may settle it while this page is open.
    ref.listen(syncControllerProvider.select((s) => s.phase), (_, phase) {
      if (_busy || phase != SyncPhase.idle) return;
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    });
    final off = ref.watch(
      syncControllerProvider.select((s) => s.phase == SyncPhase.encryptionOff),
    );
    if (off) {
      return AccountFormPage(
        title: l10n.encryptionOffTitle,
        children: [
          Text(l10n.encryptionOffText, style: theme.textTheme.bodyLarge),
          FormErrorText(_error),
          FormSubmitButton(
            busy: _busy,
            label: l10n.encryptionOffAccept,
            onPressed: _acceptOff,
          ),
          const SizedBox(height: Spacing.sm),
          OutlinedButton(
            onPressed: _busy ? null : _signOut,
            child: Text(l10n.syncSignOut),
          ),
        ],
      );
    }
    return AccountFormPage(
      title: l10n.unlockTitle,
      formKey: _form,
      children: [
        Text(l10n.unlockText, style: theme.textTheme.bodyLarge),
        const SizedBox(height: Spacing.lg),
        PasswordFormField(
          controller: _key,
          label: l10n.unlockField,
          encryptionKey: true,
          textInputAction: TextInputAction.done,
          onSubmitted: _busy ? null : _unlock,
        ),
        FormErrorText(_error),
        FormSubmitButton(
          busy: _busy,
          label: l10n.unlockButton,
          onPressed: _unlock,
        ),
        const SizedBox(height: Spacing.sm),
        TextButton(
          onPressed: _busy ? null : _forgot,
          child: Text(l10n.unlockForgot),
        ),
      ],
    );
  }
}

/// A bar above the design's shell while this device waits for the encryption
/// key, in every design. Wraps the shell (see app.dart), like
/// `StorageWarningBar`: the tree keeps its shape, so the shell keeps its
/// state.
class UnlockBar extends ConsumerWidget {
  const UnlockBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final waiting = isWaitingForKey(sync);
    return Column(
      children: [
        if (waiting) _Bar(sync) else const SizedBox.shrink(),
        Expanded(
          // The bar already keeps clear of the status bar.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: waiting,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.sync);

  final SyncState sync;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final locked = sync.phase == SyncPhase.locked;
    return Material(
      color: scheme.primaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.sm,
          ),
          child: Row(
            children: [
              Icon(Icons.lock_outline, color: scheme.onPrimaryContainer),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Text(
                  locked ? l10n.syncStatusLocked : l10n.syncStatusEncryptionOff,
                  style: TextStyle(color: scheme.onPrimaryContainer),
                ),
              ),
              const SizedBox(width: Spacing.md),
              FilledButton(
                onPressed: () => showUnlockPage(context),
                child: Text(
                  locked ? l10n.unlockButton : l10n.encryptionOffShow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
