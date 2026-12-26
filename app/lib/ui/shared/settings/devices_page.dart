import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../state/providers.dart';
import '../../../sync/sync_api.dart';
import '../../../sync/sync_controller.dart';
import '../common/dialogs.dart';
import '../common/password_dialog.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'add_device_page.dart';
import 'sync_section.dart';

/// Settings → Devices: every device signed in to the account (SPEC.md
/// section 3.4).
///
/// The main device (the first to sign in) manages the others: it can
/// rename and remove them and pass the role on. Any device can rename
/// itself, and can take the main role with the account password if the main
/// device is lost.
class DevicesPage extends ConsumerWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final devices = ref.watch(devicesProvider).value ?? const <Device>[];
    final thisId = ref.watch(deviceIdProvider);
    final now = ref.read(clockProvider)();
    final iAmMain = devices.any((d) => d.id == thisId && d.isMain);
    final controller = ref.read(syncControllerProvider.notifier);

    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } on SyncHttpException catch (e) {
        if (context.mounted) {
          _snack(
            context,
            e.code == 'wrong_password'
                ? l10n.deviceWrongPassword
                : l10n.signInErrorOther(e.message),
          );
        }
      } on SyncApiException {
        if (context.mounted) _snack(context, l10n.deviceActionFailed);
      }
    }

    String subtitle(Device device) => [
      if (device.isMain) l10n.deviceMain,
      if (device.id == thisId)
        l10n.deviceThis
      else if (device.lastSeenAt case final seen?)
        l10n.deviceLastSeen(l10n.timeAgo(seen, now)),
    ].join(' · ');

    return Scaffold(
      appBar: AppBar(title: Text(l10n.devicesTitle)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => ListView(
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
                  l10n.devicesMainHint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final device in devices)
                ListTile(
                  leading: Icon(deviceTypeIcon(device.type)),
                  title: Text(device.name),
                  subtitle: Text(subtitle(device)),
                  trailing: device.id == thisId || iAmMain
                      ? PopupMenuButton<String>(
                          onSelected: (choice) async {
                            switch (choice) {
                              case 'rename':
                                final name = await showTextInputDialog(
                                  context,
                                  title: l10n.deviceRename,
                                  label: l10n.deviceName,
                                  initialValue: device.name,
                                );
                                if (name != null) {
                                  await run(
                                    () => controller.renameDevice(
                                      device.id,
                                      name,
                                    ),
                                  );
                                }
                              case 'main':
                                if (await showConfirmDialog(
                                  context,
                                  text: l10n.deviceMakeMainConfirm(device.name),
                                  confirmLabel: l10n.deviceMakeMain,
                                )) {
                                  await run(
                                    () => controller.makeMain(device.id),
                                  );
                                }
                              case 'remove':
                                if (await showConfirmDialog(
                                  context,
                                  text: l10n.deviceRemoveConfirm(device.name),
                                  confirmLabel: l10n.deviceRemove,
                                )) {
                                  await run(
                                    () => controller.removeDevice(device.id),
                                  );
                                }
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text(l10n.deviceRename),
                            ),
                            if (iAmMain && device.id != thisId) ...[
                              PopupMenuItem(
                                value: 'main',
                                child: Text(l10n.deviceMakeMain),
                              ),
                              PopupMenuItem(
                                value: 'remove',
                                child: Text(l10n.deviceRemove),
                              ),
                            ],
                          ],
                        )
                      : null,
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.lg,
                  vertical: Spacing.sm,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.add),
                    label: Text(l10n.addDevice),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AddDevicePage(),
                      ),
                    ),
                  ),
                ),
              ),
              if (!iAmMain && devices.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(Spacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.deviceClaimMainHelp,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: Spacing.sm),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.admin_panel_settings_outlined),
                        label: Text(l10n.deviceClaimMain),
                        onPressed: () async {
                          final password = await askPassword(
                            context,
                            title: l10n.deviceClaimMain,
                            confirmLabel: l10n.deviceClaimMain,
                          );
                          if (password != null) {
                            await run(() => controller.claimMain(password));
                          }
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static void _snack(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}
