import 'package:flutter/material.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../data/app_settings.dart';
import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import 'lesson_labels.dart';
import 'semester_editor.dart';

/// What the lecture editor returns.
typedef LectureDraft = ({
  String title,
  LocalDate? date,
  LectureStatus status,
  List<String> links,
  String notes,
});

/// Picks a date, starting at [initial] or [today].
Future<LocalDate?> pickLessonDate(
  BuildContext context, {
  required LocalDate today,
  LocalDate? initial,
}) async {
  final picked = await showDatePicker(
    context: context,
    initialDate: (initial ?? today).atLocalTime(),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );
  return picked == null ? null : LocalDate.fromDateTime(picked);
}

/// Edits [lecture], or a new one.
Future<LectureDraft?> showLectureEditor(
  BuildContext context, {
  required LocalDate today,
  Lecture? lecture,
}) => showDialog<LectureDraft>(
  context: context,
  builder: (_) => _LectureEditor(today: today, lecture: lecture),
);

class _LectureEditor extends StatefulWidget {
  const _LectureEditor({required this.today, this.lecture});

  final LocalDate today;
  final Lecture? lecture;

  @override
  State<_LectureEditor> createState() => _LectureEditorState();
}

class _LectureEditorState extends State<_LectureEditor> {
  late final _title = TextEditingController(text: widget.lecture?.title ?? '');
  late final _notes = TextEditingController(text: widget.lecture?.notes ?? '');
  final _link = TextEditingController();
  late LocalDate? _date = widget.lecture?.date;
  late LectureStatus _status = widget.lecture?.status ?? LectureStatus.none;
  late final List<String> _links = [...?widget.lecture?.links];

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _link.dispose();
    super.dispose();
  }

  void _addLink() {
    final link = _link.text.trim();
    if (link.isEmpty) return;
    setState(() {
      _links.add(link);
      _link.clear();
    });
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final pending = _link.text.trim();
    Navigator.of(context).pop((
      title: title,
      date: _date,
      status: _status,
      links: [..._links, if (pending.isNotEmpty) pending],
      notes: _notes.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.lecture == null
            ? l10n.lessonsAddLecture
            : l10n.lessonsEditLecture,
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('lecture-title'),
                controller: _title,
                autofocus: widget.lecture == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n.lessonsLectureTitle,
                ),
              ),
              const SizedBox(height: Spacing.md),
              _DateField(
                label: l10n.lessonsDate,
                value: _date,
                onPick: () async {
                  final date = await pickLessonDate(
                    context,
                    today: widget.today,
                    initial: _date,
                  );
                  if (date != null) setState(() => _date = date);
                },
                onClear: () => setState(() => _date = null),
              ),
              const SizedBox(height: Spacing.md),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final status in LectureStatus.values)
                    ChoiceChip(
                      label: Text(l10n.lectureStatusName(status)),
                      selected: _status == status,
                      onSelected: (_) => setState(() => _status = status),
                    ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              Text(
                l10n.lessonsLinks,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final (index, link) in _links.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.link),
                  title: Text(
                    link,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: l10n.lessonsRemoveLink,
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _links.removeAt(index)),
                  ),
                ),
              TextField(
                key: const ValueKey('lecture-link'),
                controller: _link,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  hintText: l10n.lessonsAddLink,
                  suffixIcon: IconButton(
                    tooltip: l10n.lessonsAddLink,
                    icon: const Icon(Icons.add),
                    onPressed: _addLink,
                  ),
                ),
                onSubmitted: (_) => _addLink(),
              ),
              const SizedBox(height: Spacing.md),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 6,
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
          key: const ValueKey('lecture-save'),
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// What the grade item editor returns.
typedef GradeItemDraft = ({
  String name,
  GradeKind kind,
  double? score,
  double fullMark,
  LocalDate? date,
  int? timeMinutes,
  int? remindMinutes,
});

/// Edits [item], or a new grade item.
Future<GradeItemDraft?> showGradeItemEditor(
  BuildContext context, {
  required LocalDate today,
  required TimeFormat format,
  GradeItem? item,
}) => showDialog<GradeItemDraft>(
  context: context,
  builder: (_) => _GradeItemEditor(today: today, format: format, item: item),
);

class _GradeItemEditor extends StatefulWidget {
  const _GradeItemEditor({
    required this.today,
    required this.format,
    this.item,
  });

  final LocalDate today;
  final TimeFormat format;
  final GradeItem? item;

  @override
  State<_GradeItemEditor> createState() => _GradeItemEditorState();
}

class _GradeItemEditorState extends State<_GradeItemEditor> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  late final _score = TextEditingController(
    text: widget.item?.score == null ? '' : _plain(widget.item!.score!),
  );
  late final _full = TextEditingController(
    text: widget.item == null ? '' : _plain(widget.item!.fullMark),
  );
  late GradeKind _kind = widget.item?.kind ?? GradeKind.quiz;
  late LocalDate? _date = widget.item?.date;
  late int? _time = widget.item?.timeMinutes;
  late int? _remind = widget.item?.remindMinutes;

  static String _plain(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : '$v';

  @override
  void dispose() {
    _name.dispose();
    _score.dispose();
    _full.dispose();
    super.dispose();
  }

  double? get _fullMark => double.tryParse(_full.text);

  void _save() {
    final name = _name.text.trim();
    final full = _fullMark;
    if (name.isEmpty || full == null || full <= 0) return;
    Navigator.of(context).pop((
      name: name,
      kind: _kind,
      score: double.tryParse(_score.text),
      fullMark: full,
      date: _date,
      timeMinutes: _date == null ? null : _time,
      remindMinutes: _date == null ? null : _remind,
    ));
  }

  Future<void> _pickTime() async {
    final current = _time ?? 9 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null) {
      setState(() => _time = picked.hour * 60 + picked.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final remindChoices = [
      ...examRemindChoices,
      if (!examRemindChoices.contains(_remind)) _remind,
    ];
    return AlertDialog(
      title: Text(
        widget.item == null
            ? l10n.lessonsAddGradeItem
            : l10n.lessonsEditGradeItem,
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('grade-name'),
                controller: _name,
                autofocus: widget.item == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: l10n.lessonsName),
              ),
              const SizedBox(height: Spacing.md),
              DropdownButtonFormField<GradeKind>(
                isExpanded: true,
                key: const ValueKey('grade-kind'),
                initialValue: _kind,
                decoration: InputDecoration(labelText: l10n.lessonsKind),
                items: [
                  for (final kind in GradeKind.values)
                    DropdownMenuItem(
                      value: kind,
                      child: Row(
                        children: [
                          Icon(kindIcon(kind), size: 20),
                          const SizedBox(width: Spacing.sm),
                          Text(l10n.kindName(kind)),
                        ],
                      ),
                    ),
                ],
                onChanged: (kind) => setState(() => _kind = kind ?? _kind),
              ),
              const SizedBox(height: Spacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('grade-score'),
                      controller: _score,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [numberInput],
                      decoration: InputDecoration(labelText: l10n.lessonsScore),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: Spacing.sm),
                    child: Text('/'),
                  ),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('grade-full'),
                      controller: _full,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [numberInput],
                      decoration: InputDecoration(
                        labelText: l10n.lessonsFullMark,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              _DateField(
                key: const ValueKey('grade-date'),
                label: l10n.lessonsExamDate,
                value: _date,
                onPick: () async {
                  final date = await pickLessonDate(
                    context,
                    today: widget.today,
                    initial: _date,
                  );
                  if (date != null) setState(() => _date = date);
                },
                onClear: () => setState(() {
                  _date = null;
                  _time = null;
                  _remind = null;
                }),
              ),
              if (_date != null) ...[
                const SizedBox(height: Spacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('grade-time'),
                        onPressed: _pickTime,
                        icon: const Icon(Icons.schedule),
                        label: Text(
                          _time == null
                              ? l10n.lessonsAllDay
                              : l10n.clockTime(_time!, widget.format),
                        ),
                      ),
                    ),
                    if (_time != null)
                      IconButton(
                        tooltip: l10n.lessonsAllDay,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _time = null),
                      ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                DropdownButtonFormField<int?>(
                  isExpanded: true,
                  key: const ValueKey('grade-remind'),
                  initialValue: _remind,
                  decoration: InputDecoration(labelText: l10n.lessonsReminder),
                  items: [
                    for (final m in remindChoices)
                      DropdownMenuItem(
                        value: m,
                        child: Text(l10n.remindName(m)),
                      ),
                  ],
                  onChanged: (m) => setState(() => _remind = m),
                ),
              ],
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
          key: const ValueKey('grade-save'),
          onPressed: (_fullMark ?? 0) > 0 ? _save : null,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// A date button with a clear button once a date is set.
class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final LocalDate? value;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.event_outlined),
            label: Text(value == null ? label : l10n.longDate(value!)),
          ),
        ),
        if (value != null)
          IconButton(
            tooltip: l10n.lessonsClearDate,
            icon: const Icon(Icons.close),
            onPressed: onClear,
          ),
      ],
    );
  }
}
