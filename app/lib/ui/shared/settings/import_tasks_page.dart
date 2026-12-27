import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../data/task_importer.dart';
import '../../../l10n/app_localizations.dart';
import '../../../logging/app_log.dart';
import '../../../notifications/time_zones.dart';
import '../../../state/providers.dart';
import '../../../sync/sync_controller.dart';
import '../common/messages.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';

/// Phones go by the type, and call a .csv or .ics many things.
const _files = XTypeGroup(
  label: 'CSV, JSON, ICS',
  extensions: ['csv', 'json', 'ics'],
  mimeTypes: [
    'text/csv',
    'text/comma-separated-values',
    'application/json',
    'text/calendar',
    'text/plain',
    'application/octet-stream',
  ],
  uniformTypeIdentifiers: [
    'public.comma-separated-values-text',
    'public.json',
    'com.apple.ical.ics',
  ],
);

typedef PickedFile = ({String name, Uint8List bytes});

Future<List<PickedFile>> _pickFiles() async => [
  for (final file in await openFiles(acceptedTypeGroups: const [_files]))
    (name: file.name, bytes: await file.readAsBytes()),
];

/// Settings → Backup → Import from another app: tasks from Todoist, Google
/// Tasks or a calendar file. Shows what the files hold before adding it.
class ImportTasksPage extends ConsumerStatefulWidget {
  const ImportTasksPage({super.key, this.pickFiles = _pickFiles});

  /// Replaced in tests: the system's own file window.
  final Future<List<PickedFile>> Function() pickFiles;

  @override
  ConsumerState<ImportTasksPage> createState() => _ImportTasksPageState();
}

class _ImportTasksPageState extends ConsumerState<ImportTasksPage> {
  /// More rows say nothing new, and a long list is slow to build.
  static const _previewed = 30;

  List<TaskImport> _found = const [];

  /// Files that are none of these.
  List<String> _refused = const [];
  bool _withDone = false;
  bool _busy = false;

  Iterable<ImportedTask> get _all => _found.expand((file) => file.tasks);
  List<ImportedTask> get _chosen => [
    for (final task in _all)
      if (_withDone || !task.done) task,
  ];

  Future<void> _choose() async {
    await guardAction(context, 'import', () async {
      final files = await widget.pickFiles();
      if (files.isEmpty || !mounted) return;
      final found = <TaskImport>[];
      final refused = <String>[];
      for (final (:name, :bytes) in files) {
        try {
          found.add(
            readTaskFile(
              utf8.decode(bytes, allowMalformed: true),
              fileName: name,
              now: ref.read(clockProvider)(),
              fromZone: fromTimeZone,
              allDayMinutes: ref
                  .read(appSettingsProvider)
                  .allDayReminderMinutes,
            ),
          );
        } on FormatException {
          refused.add(name);
        }
      }
      appLog.info(
        'import',
        'Read ${found.length} file(s), refused ${refused.length}',
      );
      setState(() {
        _found = found;
        _refused = refused;
        // With nothing else in the file, they are what the person wants.
        _withDone = _all.isNotEmpty && _all.every((task) => task.done);
      });
    });
  }

  Future<void> _add() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final sync = ref.read(syncControllerProvider.notifier);
    final importer = TaskImporter(
      ref.read(databaseProvider),
      deviceId: ref.read(deviceIdProvider),
      clock: ref.read(clockProvider),
    );
    setState(() => _busy = true);
    final results = await guardAction(context, 'import', () async {
      final settings = ref.read(appSettingsProvider);
      return [
        for (final file in _found)
          await importer.add(
            file.source,
            [
              for (final task in file.tasks)
                if (_withDone || !task.done) task,
            ],
            colors: categoryPalette,
            defaultReminder: settings.defaultReminder.minutesBefore,
          ),
      ];
    });
    if (mounted) setState(() => _busy = false);
    if (results == null) return;
    final added = results.fold(0, (sum, r) => sum + r.added);
    final kept = results.fold(0, (sum, r) => sum + r.kept);
    appLog.info('import', 'Added $added task(s), $kept were here already');
    sync.syncNow().ignore();
    if (mounted) navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text(
            [
              l10n.importAdded(added),
              if (kept > 0) l10n.importKept(kept),
            ].join(' '),
          ),
          action: added == 0
              ? null
              : SnackBarAction(
                  label: l10n.undo,
                  onPressed: () async {
                    for (final result in results) {
                      await importer.undo(result);
                    }
                    sync.syncNow().ignore();
                  },
                ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.importTitle)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => ListView(
            padding: centeredPadding(
              box.maxWidth,
              const EdgeInsets.symmetric(vertical: Spacing.sm),
            ),
            children: [
              _Line(l10n.importIntro),
              _howTo(Icons.checklist, 'Todoist', l10n.importHowTodoist),
              _howTo(Icons.task_alt, 'Google Tasks', l10n.importHowGoogle),
              _howTo(
                Icons.calendar_month_outlined,
                l10n.importCalendarFile,
                l10n.importHowCalendar,
              ),
              Padding(
                padding: const EdgeInsets.all(Spacing.lg),
                child: _found.isEmpty
                    ? FilledButton(
                        onPressed: _busy ? null : _choose,
                        child: Text(l10n.importChoose),
                      )
                    : OutlinedButton(
                        onPressed: _busy ? null : _choose,
                        child: Text(l10n.importChooseOther),
                      ),
              ),
              for (final name in _refused) _Line(l10n.importRefused(name)),
              if (_found.isNotEmpty) ..._preview(l10n),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _howTo(IconData icon, String title, String text) =>
      ExpansionTile(
        leading: Icon(icon),
        title: Text(title),
        children: [_Line(text)],
      );

  List<Widget> _preview(AppLocalizations l10n) {
    final chosen = _chosen;
    final done = _all.where((task) => task.done).length;
    final unread = _found.fold(0, (sum, file) => sum + file.unread);
    final leftOut = _found.fold(0, (sum, file) => sum + file.leftOut);
    return [
      const Divider(),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.sm,
        ),
        child: Text(
          l10n.importFound(chosen.length),
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      if (unread > 0) _Line(l10n.importUnread(unread), quiet: true),
      if (leftOut > 0) _Line(l10n.importLeftOut(leftOut), quiet: true),
      if (done > 0)
        SwitchListTile(
          title: Text(l10n.importWithDone(done)),
          value: _withDone,
          onChanged: _busy ? null : (on) => setState(() => _withDone = on),
        ),
      if (chosen.isNotEmpty)
        Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: FilledButton(
            onPressed: _busy ? null : _add,
            child: Text(l10n.importAdd(chosen.length)),
          ),
        ),
      for (final task in chosen.take(_previewed)) _row(l10n, task),
      if (chosen.length > _previewed)
        _Line(l10n.importMore(chosen.length - _previewed), quiet: true),
    ];
  }

  Widget _row(AppLocalizations l10n, ImportedTask task) {
    final date = task.dueDate;
    final rule = task.rule;
    final details = [
      if (date != null)
        l10n.whenLabel(
          date,
          task.dueTimeMinutes,
          ref.watch(todayProvider),
          ref.watch(appSettingsProvider).timeFormat,
        ),
      if (rule != null) l10n.repeatSummary(rule),
      ?task.category,
      if (task.subtasks.isNotEmpty) l10n.importSubtasks(task.subtasks.length),
    ];
    return ListTile(
      dense: true,
      leading: Icon(
        task.done ? Icons.check_circle_outline : Icons.circle_outlined,
      ),
      title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: details.isEmpty ? null : Text(details.join(' · ')),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.quiet = false});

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
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          text,
          style: quiet
              ? theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                )
              : theme.textTheme.bodyMedium,
        ),
      ),
    );
  }
}
