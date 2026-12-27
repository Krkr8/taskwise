import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../state/providers.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/dialogs.dart';
import '../common/messages.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'sign_in_errors.dart';

/// Settings → Sync → Connected assistants: the connections of Claude and of
/// a local AI bot with this account, and how to add one. Connecting itself
/// starts in the assistant (docs/claude-connector.md).
class AssistantsPage extends ConsumerStatefulWidget {
  const AssistantsPage({super.key});

  @override
  ConsumerState<AssistantsPage> createState() => _AssistantsPageState();
}

class _AssistantsPageState extends ConsumerState<AssistantsPage> {
  Assistants? _assistants;
  String? _error;

  /// A connection is being ended: the buttons wait.
  bool _busy = false;

  SyncApi get _api => ref.read(syncControllerProvider.notifier).signedInApi;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  String _explain(AppLocalizations l10n, Object error) => switch (error) {
    SyncNetworkException() => l10n.deviceActionFailed,
    _ => signInErrorText(l10n, error),
  };

  Future<void> _load() async {
    final l10n = context.l10n;
    if (_error != null) setState(() => _error = null);
    try {
      final assistants = await _api.assistants();
      if (mounted) setState(() => _assistants = assistants);
    } on Object catch (e) {
      if (!mounted) return;
      // Keep showing what's there; only say what happened.
      if (_assistants == null) {
        setState(() => _error = _explain(l10n, e));
      } else {
        showMessage(context, _explain(l10n, e));
      }
    }
  }

  static String _name(AppLocalizations l10n, Assistant assistant) =>
      assistant.localAi ? l10n.assistantLocalAi : 'Claude';

  Future<void> _disconnect(Assistant assistant) async {
    final l10n = context.l10n;
    final yes = await showConfirmDialog(
      context,
      text: l10n.assistantDisconnectText(_name(l10n, assistant)),
      confirmLabel: l10n.assistantDisconnect,
    );
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    try {
      await _api.disconnectAssistant(assistant.id);
    } on Object catch (e) {
      if (mounted) showMessage(context, _explain(l10n, e));
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) showMessage(context, context.l10n.assistantsAddressCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final assistants = _assistants;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.assistantsTitle)),
      body: SafeArea(
        child: switch (assistants) {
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
                  _Paragraph(l10n.assistantsHint, quiet: true),
                  if (assistants.connected.isEmpty)
                    _Paragraph(l10n.assistantsNone),
                  for (final assistant in assistants.connected)
                    _tile(assistant),
                  if (assistants.connected.any(
                    (a) =>
                        a.canReadLists == false || a.canReadSemesters == false,
                  ))
                    _Paragraph(l10n.assistantsAddLists, quiet: true),
                  const Divider(height: Spacing.xl),
                  ..._howToConnect(assistants.url),
                ],
              ),
            ),
          ),
        },
      ),
    );
  }

  Widget _tile(Assistant assistant) {
    final l10n = context.l10n;
    final now = ref.read(clockProvider)();
    return ListTile(
      leading: Icon(
        assistant.localAi ? Icons.computer : Icons.auto_awesome_outlined,
      ),
      title: Text(_name(l10n, assistant)),
      subtitle: Text(
        [
          ?switch ((assistant.canReadLists, assistant.canReadSemesters)) {
            (null, _) => null,
            (true, true) => l10n.assistantEverything,
            (true, _) => l10n.assistantTasksAndLists,
            (_, true) => l10n.assistantTasksAndSemesters,
            _ => l10n.assistantTasksOnly,
          },
          assistant.canWrite ? l10n.assistantMayChange : l10n.assistantMayRead,
          switch (assistant.lastUsedAt) {
            final at? => l10n.assistantLastUsed(l10n.timeAgo(at, now)),
            null => l10n.assistantNeverUsed,
          },
        ].join(' · '),
      ),
      trailing: TextButton(
        onPressed: _busy ? null : () => _disconnect(assistant),
        child: Text(l10n.assistantDisconnect),
      ),
    );
  }

  List<Widget> _howToConnect(String url) {
    final l10n = context.l10n;
    if (ref.watch(syncControllerProvider).encrypted) {
      return [_Paragraph(l10n.assistantsEncrypted)];
    }
    return [
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.xs,
        ),
        child: Text(
          l10n.assistantsConnect,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      _Paragraph(l10n.assistantsConnectHow),
      ListTile(
        // An address reads left to right in Arabic too.
        title: Align(
          alignment: AlignmentDirectional.centerStart,
          child: SelectableText(url, textDirection: TextDirection.ltr),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.copy),
          tooltip: l10n.assistantsCopyAddress,
          onPressed: () => _copy(url),
        ),
      ),
    ];
  }
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text, {this.quiet = false});

  final String text;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.sm,
      ),
      child: Text(
        text,
        style: quiet
            ? theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )
            : theme.textTheme.bodyMedium,
      ),
    );
  }
}
