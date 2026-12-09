import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../data/app_settings.dart';

import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import 'lesson_labels.dart';
import 'semester_editor.dart';

/// What the subject editor returns.
typedef SubjectDraft = ({
  String name,
  double credits,
  int absenceLimit,
  int? remindMinutes,
  String notes,
});

/// Edits [subject], or a new subject that starts with [defaults].
Future<SubjectDraft?> showSubjectEditor(
  BuildContext context, {
  required LessonDefaults defaults,
  Subject? subject,
}) => showDialog<SubjectDraft>(
  context: context,
  builder: (_) => _SubjectEditor(defaults: defaults, subject: subject),
);

class _SubjectEditor extends StatefulWidget {
  const _SubjectEditor({required this.defaults, this.subject});

  final LessonDefaults defaults;
  final Subject? subject;

  @override
  State<_SubjectEditor> createState() => _SubjectEditorState();
}

class _SubjectEditorState extends State<_SubjectEditor> {
  late final _name = TextEditingController(text: widget.subject?.name ?? '');
  late final _credits = TextEditingController(
    text: widget.subject == null || widget.subject!.credits == 0
        ? ''
        : _plain(widget.subject!.credits),
  );
  late final _limit = TextEditingController(
    text: '${widget.subject?.absenceLimit ?? widget.defaults.absenceLimit}',
  );
  late final _notes = TextEditingController(text: widget.subject?.notes ?? '');
  late int? _remind = widget.subject == null
      ? widget.defaults.remindMinutes
      : widget.subject!.remindMinutes;

  static String _plain(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : '$v';

  @override
  void dispose() {
    _name.dispose();
    _credits.dispose();
    _limit.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop((
      name: name,
      credits: double.tryParse(_credits.text) ?? 0,
      absenceLimit: (int.tryParse(_limit.text) ?? 15).clamp(0, 100),
      remindMinutes: _remind,
      notes: _notes.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choices = [
      ...classRemindChoices,
      if (!classRemindChoices.contains(_remind)) _remind,
    ];
    return AlertDialog(
      title: Text(
        widget.subject == null
            ? l10n.lessonsAddSubject
            : l10n.lessonsEditSubject,
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('subject-name'),
                controller: _name,
                autofocus: widget.subject == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l10n.lessonsName),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: Spacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('subject-credits'),
                      controller: _credits,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [numberInput],
                      decoration: InputDecoration(
                        labelText: l10n.lessonsCredits,
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('subject-limit'),
                      controller: _limit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [numberInput],
                      decoration: InputDecoration(
                        labelText: l10n.lessonsAbsenceLimit,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              DropdownButtonFormField<int?>(
                isExpanded: true,
                key: const ValueKey('subject-remind'),
                initialValue: _remind,
                decoration: InputDecoration(labelText: l10n.lessonsReminder),
                items: [
                  for (final m in choices)
                    DropdownMenuItem(value: m, child: Text(l10n.remindName(m))),
                ],
                onChanged: (m) => setState(() => _remind = m),
              ),
              const SizedBox(height: Spacing.md),
              TextField(
                controller: _notes,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(labelText: l10n.lessonsNotes),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('subject-save'),
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Edits one class time; [slot] is null for a new one.
Future<ClassTime?> showClassTimeEditor(
  BuildContext context, {
  required String newId,
  required TimeFormat format,
  ClassTime? slot,
}) => showDialog<ClassTime>(
  context: context,
  builder: (_) => _ClassTimeEditor(newId: newId, format: format, slot: slot),
);

class _ClassTimeEditor extends StatefulWidget {
  const _ClassTimeEditor({
    required this.newId,
    required this.format,
    this.slot,
  });

  final String newId;
  final TimeFormat format;
  final ClassTime? slot;

  @override
  State<_ClassTimeEditor> createState() => _ClassTimeEditorState();
}

class _ClassTimeEditorState extends State<_ClassTimeEditor> {
  late int _weekday = widget.slot?.weekday ?? DateTime.monday;
  late int _start = widget.slot?.start ?? 9 * 60;
  late int _end = widget.slot?.end ?? 10 * 60 + 30;
  late final _room = TextEditingController(text: widget.slot?.room ?? '');

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool start}) async {
    final current = start ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null) return;
    final minutes = picked.hour * 60 + picked.minute;
    setState(() {
      if (start) {
        final length = _end - _start;
        _start = minutes;
        if (_end <= _start) {
          _end = (_start + (length > 0 ? length : 60)).clamp(0, 24 * 60 - 1);
        }
      } else {
        _end = minutes;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = widget.format;
    final room = _room.text.trim();
    return AlertDialog(
      title: Text(l10n.lessonsEditClassTime),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<int>(
              isExpanded: true,
              key: const ValueKey('class-day'),
              initialValue: _weekday,
              decoration: InputDecoration(labelText: l10n.lessonsDay),
              items: [
                for (var d = 1; d <= 7; d++)
                  DropdownMenuItem(value: d, child: Text(l10n.weekdayName(d))),
              ],
              onChanged: (d) => setState(() => _weekday = d ?? _weekday),
            ),
            const SizedBox(height: Spacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('class-start'),
                    onPressed: () => _pick(start: true),
                    icon: const Icon(Icons.schedule),
                    label: Text(l10n.clockTime(_start, format)),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: Spacing.sm),
                  child: Text('–'),
                ),
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('class-end'),
                    onPressed: () => _pick(start: false),
                    child: Text(l10n.clockTime(_end, format)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            TextField(
              key: const ValueKey('class-room'),
              controller: _room,
              decoration: InputDecoration(labelText: l10n.lessonsRoom),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('class-save'),
          onPressed: _end <= _start
              ? null
              : () => Navigator.of(context).pop(
                  ClassTime(
                    id: widget.slot?.id ?? widget.newId,
                    weekday: _weekday,
                    start: _start,
                    end: _end,
                    room: room.isEmpty ? null : room,
                  ),
                ),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
