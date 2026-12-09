import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../update/update_controller.dart';
import '../common/top_bar.dart';
import '../tasks/labels.dart';
import 'update_dialog.dart';

/// Shows a banner at the top when a new Taskwise is out ("Taskwise 1.2.0 is
/// available · Later · See what's new"), in every design. Wraps the
/// design's shell (see app.dart).
class UpdateListener extends ConsumerStatefulWidget {
  const UpdateListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateListener> createState() => _UpdateListenerState();
}

class _UpdateListenerState extends ConsumerState<UpdateListener> {
  /// The dialog shows progress itself; the banner stays away meanwhile, and
  /// comes back if it's closed without "Later".
  bool _dialogOpen = false;

  Future<void> _open() async {
    setState(() => _dialogOpen = true);
    await showUpdateDialog(context);
    if (mounted) setState(() => _dialogOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final update = ref.watch(updateControllerProvider);
    final release = update.release;
    final show =
        release != null && !update.dismissed && !update.busy && !_dialogOpen;
    return TopBar(
      color: topBannerColor(context),
      bar: show
          ? MaterialBanner(
              leading: const Icon(Icons.system_update_alt),
              content: Text(l10n.updateAvailable(release.version.toString())),
              actions: [
                TextButton(
                  onPressed: () =>
                      ref.read(updateControllerProvider.notifier).dismiss(),
                  child: Text(l10n.updateLater),
                ),
                TextButton(onPressed: _open, child: Text(l10n.updateSee)),
              ],
            )
          : null,
      child: widget.child,
    );
  }
}
