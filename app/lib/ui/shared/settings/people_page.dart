import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/providers.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/dialogs.dart';
import '../common/messages.dart';
import '../common/password_dialog.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_link_page.dart';
import 'sign_in_errors.dart';

/// Settings → Sync → People: the server's owner invites people, makes
/// password reset links, and pauses or removes accounts. Nobody's tasks are
/// shown here; the server doesn't send them.
class PeoplePage extends ConsumerStatefulWidget {
  const PeoplePage({super.key});

  @override
  ConsumerState<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends ConsumerState<PeoplePage> {
  People? _people;
  String? _error;

  /// Something is being sent: the buttons wait.
  bool _busy = false;

  SyncApi get _api => ref.read(syncControllerProvider.notifier).signedInApi;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String _explain(AppLocalizations l10n, Object error) => switch (error) {
    SyncNetworkException() => l10n.deviceActionFailed,
    SyncHttpException(code: 'wrong_password') => l10n.deviceWrongPassword,
    _ => signInErrorText(l10n, error),
  };

  Future<void> _load() async {
    final l10n = context.l10n;
    if (_error != null) setState(() => _error = null);
    try {
      final people = await _api.people();
      if (mounted) setState(() => _people = people);
    } on Object catch (e) {
      if (!mounted) return;
      // Keep showing what's there; only say what happened.
      if (_people == null) {
        setState(() => _error = _explain(l10n, e));
      } else {
        showMessage(context, _explain(l10n, e));
      }
    }
  }

  /// Runs [action], explains what it throws, and shows the new list. Returns
  /// null if it failed.
  Future<T?> _run<T extends Object>(Future<T> Function() action) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    T? result;
    try {
      result = await action();
    } on Object catch (e) {
      if (mounted) showMessage(context, _explain(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (result != null && mounted) await _load();
    return result;
  }

  Future<void> _invite() async {
    final l10n = context.l10n;
    final label = await showDialog<String>(
      context: context,
      builder: (_) => const _InviteDialog(),
    );
    if (label == null || !mounted) return;
    final link = await _run(() => _api.createInvite(label));
    if (link == null || !mounted) return;
    await _showLink(
      AccountLink.invite(
        ref.read(syncControllerProvider).serverUrl!,
        link.token,
      ),
      title: l10n.peopleInviteReady,
      text: l10n.peopleInviteReadyText(_date(l10n, link.expiresAt)),
    );
  }

  Future<void> _cancelInvite(Invite invite) async {
    final l10n = context.l10n;
    final yes = await showConfirmDialog(
      context,
      text: l10n.peopleInviteCancelText,
      confirmLabel: l10n.peopleInviteCancelConfirm,
    );
    if (yes && mounted) {
      await _run(() async {
        await _api.cancelInvite(invite.id);
        return true;
      });
    }
  }

  Future<void> _resetLink(Person person) async {
    final l10n = context.l10n;
    final password = await askPassword(
      context,
      title: l10n.peopleReset,
      text: l10n.peopleResetText(person.username),
      fieldLabel: l10n.peopleYourPassword,
      confirmLabel: l10n.peopleMakeLink,
    );
    if (password == null || !mounted) return;
    final link = await _run(() => _api.createResetLink(person.id, password));
    if (link == null || !mounted) return;
    await _showLink(
      AccountLink.reset(
        ref.read(syncControllerProvider).serverUrl!,
        link.token,
      ),
      title: l10n.peopleResetReady,
      text: l10n.peopleResetReadyText(person.username),
    );
  }

  Future<void> _showLink(
    AccountLink link, {
    required String title,
    required String text,
  }) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text),
            const SizedBox(height: Spacing.md),
            // A link reads left to right in Arabic too.
            SelectableText(
              link.toUrl(),
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.close),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.copy),
          label: Text(context.l10n.copyLink),
          onPressed: () => copyAccountLink(context, link),
        ),
      ],
    ),
  );

  Future<void> _setPaused(Person person, bool paused) async {
    final l10n = context.l10n;
    if (paused) {
      final yes = await showConfirmDialog(
        context,
        text: l10n.peoplePauseText(person.username),
        confirmLabel: l10n.peoplePauseConfirm(person.username),
      );
      if (!yes || !mounted) return;
    }
    await _run(() async {
      await _api.setPersonPaused(person.id, paused);
      return true;
    });
  }

  Future<void> _remove(Person person) async {
    final l10n = context.l10n;
    final password = await askPassword(
      context,
      title: l10n.peopleRemoveTitle(person.username),
      text: l10n.peopleRemoveText,
      fieldLabel: l10n.peopleYourPassword,
      confirmLabel: l10n.deviceRemove,
    );
    if (password == null || !mounted) return;
    await _run(() async {
      await _api.removePerson(person.id, password);
      return true;
    });
  }

  Future<void> _restore(Person person) => _run(() async {
    await _api.restorePerson(person.id);
    return true;
  });

  static String _date(AppLocalizations l10n, DateTime at) =>
      DateFormat.MMMEd(l10n.localeName).format(at.toLocal());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final people = _people;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.peopleTitle)),
      body: SafeArea(
        child: switch (people) {
          _ when _error != null => Center(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: Spacing.lg),
                  FilledButton.tonal(
                    onPressed: _load,
                    child: Text(l10n.tryAgain),
                  ),
                ],
              ),
            ),
          ),
          null => const Center(child: CircularProgressIndicator()),
          _ => LayoutBuilder(
            builder: (context, box) => RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: centeredPadding(
                  box.maxWidth,
                  const EdgeInsets.symmetric(vertical: Spacing.sm),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.sm,
                    ),
                    child: Text(
                      l10n.peopleHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.sm,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.person_add_alt),
                        label: Text(l10n.peopleInvite),
                        onPressed: _busy ? null : _invite,
                      ),
                    ),
                  ),
                  for (final person in people.people) _personTile(person),
                  for (final invite in people.invites) _inviteTile(invite),
                ],
              ),
            ),
          ),
        },
      ),
    );
  }

  Widget _personTile(Person person) {
    final l10n = context.l10n;
    final now = ref.read(clockProvider)();
    final seen = person.lastSeenAt;
    final details = [
      if (person.owner) l10n.peopleYou,
      if (person.deleteAt case final at?)
        l10n.peopleDeletedOn(_date(l10n, at))
      else ...[
        if (person.paused) l10n.peoplePaused,
        l10n.peopleDevices(person.devices),
        if (!person.owner)
          seen == null
              ? l10n.peopleNeverSeen
              : l10n.deviceLastSeen(l10n.timeAgo(seen, now)),
      ],
    ];
    return ListTile(
      leading: Icon(
        person.deleteAt != null
            ? Icons.person_off_outlined
            : person.paused
            ? Icons.pause_circle_outline
            : Icons.person_outline,
      ),
      title: Text(person.username),
      subtitle: Text(details.join(' · ')),
      trailing: person.owner
          ? null
          : person.deleteAt != null
          ? TextButton(
              onPressed: _busy ? null : () => _restore(person),
              child: Text(l10n.undo),
            )
          : PopupMenuButton<void Function()>(
              enabled: !_busy,
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => _resetLink(person),
                  child: Text(l10n.peopleReset),
                ),
                PopupMenuItem(
                  value: () => _setPaused(person, !person.paused),
                  child: Text(
                    person.paused ? l10n.peopleResume : l10n.peoplePause,
                  ),
                ),
                PopupMenuItem(
                  value: () => _remove(person),
                  child: Text(l10n.deviceRemove),
                ),
              ],
            ),
    );
  }

  Widget _inviteTile(Invite invite) {
    final l10n = context.l10n;
    return ListTile(
      leading: const Icon(Icons.mail_outline),
      title: Text(
        invite.label.isEmpty
            ? l10n.peopleInviteOpen
            : l10n.peopleInviteFor(invite.label),
      ),
      subtitle: Text(l10n.peopleInviteExpires(_date(l10n, invite.expiresAt))),
      trailing: TextButton(
        onPressed: _busy ? null : () => _cancelInvite(invite),
        child: Text(l10n.peopleInviteCancel),
      ),
    );
  }
}

/// Whom the invite is for (may stay empty); null when cancelled.
class _InviteDialog extends StatefulWidget {
  const _InviteDialog();

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _label = TextEditingController();

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_label.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.peopleInvite),
      content: TextField(
        controller: _label,
        autofocus: true,
        maxLength: 100,
        decoration: InputDecoration(
          labelText: l10n.peopleInviteLabel,
          helperText: l10n.peopleInviteLabelHelp,
          helperMaxLines: 3,
          counterText: '',
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.peopleMakeLink)),
      ],
    );
  }
}
