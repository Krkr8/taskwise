import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/qr_code.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'account_form.dart';
import 'account_link_page.dart';
import 'sign_in_errors.dart';
import 'sync_section.dart';

/// How often the two devices ask the server about each other.
const deviceLinkPollInterval = Duration(seconds: 2);

/// Settings → Devices → "Add a device", on a device that is signed in: shows
/// a link for the new one, then asks whether to let it in (docs/sync-api.md,
/// "Adding a device"). The new device's side is JoinAccountPage.
class AddDevicePage extends ConsumerStatefulWidget {
  const AddDevicePage({super.key});

  @override
  ConsumerState<AddDevicePage> createState() => _AddDevicePageState();
}

class _AddDevicePageState extends ConsumerState<AddDevicePage> {
  late final SyncController _sync = ref.read(syncControllerProvider.notifier);

  /// The link on show; null while it's being made.
  NewDeviceLink? _link;
  AccountLink? _url;

  /// Who asks to be let in.
  AskingDevice? _asking;

  /// The name of the device that was let in.
  String? _added;

  /// The link was refused here, or is too old.
  bool _over = false;
  String? _error;
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _make());
  }

  @override
  void dispose() {
    _poll?.cancel();
    // Nobody can answer the new device any more.
    if (_added == null) _cancelLink();
    super.dispose();
  }

  void _cancelLink() {
    final link = _link;
    if (link != null && !_over) unawaited(_sync.cancelDeviceLink(link.id));
  }

  Future<void> _make() async {
    final l10n = context.l10n;
    setState(() {
      _link = _url = _asking = _error = null;
      _over = false;
    });
    try {
      final sync = ref.read(syncControllerProvider);
      final link = await _sync.createDeviceLink();
      if (!mounted) {
        unawaited(_sync.cancelDeviceLink(link.id));
        return;
      }
      setState(() {
        _link = link;
        _url = AccountLink.device(
          sync.serverUrl!,
          link.token,
          username: sync.username ?? '',
        );
      });
      _schedule();
    } on Object catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e is SyncHttpException && e.code == 'not_found'
            ? l10n.addDeviceServerOld
            : signInErrorText(l10n, e),
      );
    }
  }

  void _schedule() {
    _poll?.cancel();
    _poll = Timer(deviceLinkPollInterval, _look);
  }

  /// Has someone opened the link?
  Future<void> _look() async {
    final link = _link;
    if (link == null) return;
    try {
      final status = await _sync.deviceLinkStatus(link.id);
      if (!mounted || _link != link || _busy || _added != null) return;
      if (status.approved) {
        // The yes arrived, only its answer got lost.
        setState(() => _added = status.asking?.name ?? '');
        return;
      }
      if (status.asking != _asking) setState(() => _asking = status.asking);
    } on SyncHttpException catch (e) {
      if (!mounted || _link != link) return;
      if (e.code == 'link_invalid') {
        setState(() => _over = true);
        return;
      }
    } on SyncApiException {
      // Offline for a moment: look again.
    }
    if (mounted) _schedule();
  }

  Future<void> _answer(bool yes) async {
    final l10n = context.l10n;
    final link = _link!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (yes) {
        final device = await _sync.approveDeviceLink(link.id);
        if (mounted) setState(() => _added = device.name);
      } else {
        await _sync.cancelDeviceLink(link.id);
        if (mounted) setState(() => _over = true);
      }
    } on Object catch (e) {
      if (!mounted) return;
      if (e is SyncHttpException && e.code == 'link_invalid') {
        setState(() => _over = true);
      } else {
        setState(() => _error = signInErrorText(l10n, e));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_added == null && !_over) _schedule();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AccountFormPage(
      title: l10n.addDevice,
      children: switch ((_added, _asking, _url)) {
        (final name?, _, _) => _done(context, name),
        _ when _over => _ended(context),
        (_, final device?, _) => _question(context, device),
        (_, _, final url?) => _show(context, url),
        _ when _error != null => [
          Text(_error!, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: Spacing.lg),
          FilledButton(onPressed: _make, child: Text(l10n.tryAgain)),
        ],
        _ => const [
          SizedBox(height: Spacing.xl),
          Center(child: CircularProgressIndicator()),
        ],
      },
    );
  }

  List<Widget> _show(BuildContext context, AccountLink url) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      Text(l10n.addDeviceIntro, style: theme.textTheme.bodyLarge),
      const SizedBox(height: Spacing.lg),
      Center(child: QrCodeView(url.toUrl(), label: l10n.addDeviceQr)),
      const SizedBox(height: Spacing.lg),
      OutlinedButton.icon(
        icon: const Icon(Icons.copy),
        label: Text(l10n.copyLink),
        onPressed: () => copyAccountLink(context, url),
      ),
      const SizedBox(height: Spacing.sm),
      Text(l10n.addDeviceForApp, style: theme.textTheme.bodySmall),
      const SizedBox(height: Spacing.md),
      Text(l10n.addDeviceHint, style: theme.textTheme.bodySmall),
    ];
  }

  List<Widget> _question(BuildContext context, AskingDevice device) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      Text(l10n.addDeviceAsk, style: theme.textTheme.titleLarge),
      const SizedBox(height: Spacing.sm),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(deviceTypeIcon(device.type)),
        title: Text(device.name),
      ),
      Text(l10n.addDeviceNumber, style: theme.textTheme.bodyLarge),
      DeviceLinkNumber(device.code),
      Text(l10n.addDeviceNumberHelp, style: theme.textTheme.bodyMedium),
      FormErrorText(_error),
      FormSubmitButton(
        busy: _busy,
        label: l10n.addDeviceYes,
        onPressed: () => _answer(true),
      ),
      const SizedBox(height: Spacing.sm),
      OutlinedButton(
        onPressed: _busy ? null : () => _answer(false),
        child: Text(l10n.addDeviceNo),
      ),
    ];
  }

  List<Widget> _done(BuildContext context, String name) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
      Icon(
        Icons.check_circle_outline,
        size: 48,
        color: theme.colorScheme.primary,
      ),
      const SizedBox(height: Spacing.md),
      Text(
        l10n.addDeviceDone(name),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge,
      ),
      if (ref.watch(syncControllerProvider).encrypted) ...[
        const SizedBox(height: Spacing.sm),
        Text(l10n.addDeviceDoneKey, textAlign: TextAlign.center),
      ],
      FormSubmitButton(
        busy: false,
        label: l10n.close,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ];
  }

  List<Widget> _ended(BuildContext context) {
    final l10n = context.l10n;
    return [
      Text(l10n.addDeviceOver, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: Spacing.lg),
      FilledButton(onPressed: _make, child: Text(l10n.addDeviceAgain)),
      const SizedBox(height: Spacing.sm),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(l10n.close),
      ),
    ];
  }
}

/// The number both devices show, so that nobody lets in the wrong one.
class DeviceLinkNumber extends StatelessWidget {
  const DeviceLinkNumber(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Spacing.md),
    child: Text(
      code,
      textAlign: TextAlign.center,
      // Read out digit by digit.
      semanticsLabel: code.split('').join(' '),
      style: Theme.of(context).textTheme.displaySmall?.copyWith(
        letterSpacing: 8,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}
