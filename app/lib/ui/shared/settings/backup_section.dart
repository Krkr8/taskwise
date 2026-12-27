import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/backup.dart';
import '../../../encryption/vault.dart';
import '../../../logging/app_log.dart';
import '../../../state/providers.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../common/save_text_file.dart';
import '../tasks/labels.dart';
import 'import_tasks_page.dart';

const _json = XTypeGroup(
  label: 'JSON',
  extensions: ['json'],
  mimeTypes: ['application/json'],
  uniformTypeIdentifiers: ['public.json'],
);

/// Settings → Backup: export everything to a JSON file, import one, or bring
/// tasks from another app.
/// Shared by every design.
class BackupSection extends ConsumerWidget {
  const BackupSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.upload_file_outlined),
          title: Text(l10n.backupExport),
          subtitle: Text(l10n.backupExportSubtitle),
          onTap: () => exportBackup(context, ref),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.download_outlined),
          title: Text(l10n.backupImport),
          subtitle: Text(l10n.backupImportSubtitle),
          onTap: () => importBackup(context, ref),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.move_to_inbox_outlined),
          title: Text(l10n.importTitle),
          subtitle: Text(l10n.importSubtitle),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ImportTasksPage()),
          ),
        ),
      ],
    );
  }
}

Backup _backup(WidgetRef ref, {Vault? vault}) => Backup(
  ref.read(databaseProvider),
  deviceId: ref.read(deviceIdProvider),
  vault: vault,
  clock: ref.read(clockProvider),
);

/// Writes a backup where the platform saves files (see [saveTextFile]).
Future<void> exportBackup(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  final now = ref.read(clockProvider)();
  final name =
      'taskwise-backup-${now.year}-${_two(now.month)}-${_two(now.day)}.json';
  await guardAction(context, 'backup', () async {
    final json = await _backup(ref).export();
    final message = await saveTextFile(
      l10n,
      name: name,
      text: json,
      mimeType: 'application/json',
      typeGroups: const [_json],
    );
    if (message == null) return;
    appLog.info('backup', 'Exported ${json.length} bytes');
    if (context.mounted) showMessage(context, message);
  });
}

/// Merges a backup file the user picks into this device's data.
Future<void> importBackup(BuildContext context, WidgetRef ref) async {
  final l10n = context.l10n;
  await guardAction(context, 'backup', () async {
    final file = await openFile(acceptedTypeGroups: const [_json]);
    if (file == null) return;
    String message;
    try {
      final vault = Vault.decode(
        await ref.read(tokenStoreProvider).readVault() ?? '',
      );
      final report = await _backup(
        ref,
        vault: vault,
      ).import(await file.readAsString());
      appLog.info('backup', 'Imported: $report');
      message = l10n.backupImported(
        report.added + report.updated,
        report.kept,
        report.skipped,
      );
      // Send what changed to the other devices now.
      ref.read(syncControllerProvider.notifier).syncNow().ignore();
    } on BackupException catch (e) {
      appLog.warning('backup', 'Import refused: ${e.problem.name}');
      message = switch (e.problem) {
        BackupProblem.notABackup => l10n.backupNotABackup,
        BackupProblem.tooNew => l10n.backupTooNew,
      };
    }
    if (context.mounted) showMessage(context, message);
  });
}

String _two(int n) => n.toString().padLeft(2, '0');
