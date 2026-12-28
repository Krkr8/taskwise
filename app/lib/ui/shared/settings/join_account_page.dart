import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../platform/app_target.dart';
import '../../../platform/web_launch_params.dart';
import '../../../platform/web_shell.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'account_link_page.dart';
import 'add_device_page.dart';
import 'sign_in_errors.dart';
import 'sign_in_page.dart';

/// What a link from another device opens here: asks that device to let this
/// one in, waits for its answer, and signs in. The other side is
/// AddDevicePage.
class JoinAccountPage extends ConsumerStatefulWidget {
  const JoinAccountPage({super.key, required this.link});

  final AccountLink link;

  @override
  ConsumerState<JoinAccountPage> createState() => _JoinAccountPageState();
}

class _JoinAccountPageState extends ConsumerState<JoinAccountPage> {
  late final SyncController _sync = ref.read(syncControllerProvider.notifier);
  final _form = GlobalKey<FormState>();
  final _deviceName = TextEditingController();

  /// Set while the other device decides.
  JoinRequest? _request;
  Timer? _poll;
  bool _busy = false;
  bool _signedIn = false;

  /// The link can't be used (any more).
  bool _over = false;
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
    _poll?.cancel();
    _deviceName.dispose();
    if (_request case final request? when !_signedIn && !_over) {
      unawaited(request.withdraw());
    }
    super.dispose();
  }

  Future<void> _ask() async {
    if (_busy || !_form.currentState!.validate()) return;
    final l10n = context.l10n;
    final origin = appTarget.isWeb ? pageOrigin() : null;
    if (origin != null &&
        checkServerForWeb(Uri.parse(widget.link.server), pageOrigin: origin) !=
            null) {
      setState(() => _error = l10n.signInErrorNeedsHttps);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final request = await _sync.askToJoin(
        widget.link,
        deviceName: _deviceName.text.trim(),
      );
      if (!mounted) {
        unawaited(request.withdraw());
        return;
      }
      setState(() => _request = request);
      _schedule();
    } on Object catch (e) {
      if (mounted) _failed(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _failed(Object e) => setState(() {
    if (e is SyncHttpException && e.code == 'link_invalid') {
      _over = true;
    } else {
      _error = e is SyncHttpException && e.code == 'conflict'
          ? context.l10n.joinSameDevice
          : signInErrorText(context.l10n, e);
    }
  });

  void _schedule() {
    _poll?.cancel();
    _poll = Timer(deviceLinkPollInterval, _look);
  }

  /// Has the other device answered?
  Future<void> _look() async {
    final request = _request;
    if (request == null) return;
    try {
      final signedIn = await _sync.finishJoin(
        request,
        onOtherAccountData: () async =>
            mounted ? await askAboutLocalData(context) : LocalDataChoice.cancel,
      );
      if (signedIn != null) {
        _signedIn = true; // Or chose not to, which ended it as well.
        if (mounted) Navigator.of(context).pop(signedIn);
        return;
      }
    } on SyncNetworkException {
      // Offline for a moment: look again.
    } on Object catch (e) {
      if (!mounted) return;
      _failed(e);
      if (_over) return;
    }
    if (mounted) _schedule();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sync = ref.watch(syncControllerProvider);
    return AccountFormPage(
      title: l10n.joinTitle,
      formKey: _form,
      children: switch (_request) {
        _ when _over => [
          Text(l10n.joinOver, style: Theme.of(context).textTheme.bodyLarge),
          FormSubmitButton(
            busy: false,
            label: l10n.close,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
        final request? => _waiting(context, request),
        _ when !sync.loaded => const [
          SizedBox(height: Spacing.xl),
          Center(child: CircularProgressIndicator()),
        ],
        // One that was signed out by the server may come back this way.
        _ when sync.connected && sync.phase != SyncPhase.signedOut =>
          _alreadySignedIn(context, sync),
        _ => _start(context),
      },
    );
  }

  List<Widget> _start(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      Text(
        l10n.joinIntro(
          widget.link.username ?? '',
          Uri.parse(widget.link.server).host,
        ),
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: Spacing.lg),
      TextFormField(
        controller: _deviceName,
        decoration: InputDecoration(
          labelText: l10n.signInDeviceName,
          prefixIcon: const Icon(Icons.devices_outlined),
          counterText: '',
        ),
        maxLength: 100,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _ask(),
        validator: (value) =>
            (value ?? '').trim().isEmpty ? l10n.fieldRequired : null,
      ),
      FormErrorText(_error),
      FormSubmitButton(
        busy: _busy,
        label: l10n.accountLinkOpen,
        onPressed: _ask,
      ),
      // An iPhone has no app to copy it for (see AddToHomeScreenPage).
      if (appTarget.isWeb && !ref.read(webShellProvider).isIosBrowserTab) ...[
        const SizedBox(height: Spacing.xl),
        const Divider(),
        const SizedBox(height: Spacing.sm),
        Text(l10n.joinForAppHelp, style: theme.textTheme.bodySmall),
        const SizedBox(height: Spacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: Text(l10n.joinForApp),
            onPressed: () => copyAccountLink(context, widget.link),
          ),
        ),
      ],
    ];
  }

  List<Widget> _waiting(BuildContext context, JoinRequest request) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      Text(l10n.joinWaiting, style: theme.textTheme.titleLarge),
      const SizedBox(height: Spacing.sm),
      Text(l10n.joinWaitingText, style: theme.textTheme.bodyLarge),
      DeviceLinkNumber(request.code),
      const Center(child: CircularProgressIndicator()),
      FormErrorText(_error),
      const SizedBox(height: Spacing.lg),
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(l10n.cancel),
      ),
    ];
  }

  List<Widget> _alreadySignedIn(BuildContext context, SyncState sync) {
    final l10n = context.l10n;
    return [
      Text(
        l10n.joinSignedIn(sync.username ?? '', Uri.parse(sync.serverUrl!).host),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      const SizedBox(height: Spacing.lg),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(l10n.close),
      ),
      const SizedBox(height: Spacing.sm),
      OutlinedButton.icon(
        icon: const Icon(Icons.logout),
        label: Text(l10n.syncSignOut),
        // The tasks stay: joining asks about them.
        onPressed: () => _sync.signOut(),
      ),
    ];
  }
}
