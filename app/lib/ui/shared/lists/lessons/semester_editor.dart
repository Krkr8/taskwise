import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import 'lesson_labels.dart';

typedef SemesterDraft = ({
  String name,
  int colorValue,
  LocalDate start,
  LocalDate end,
  double? totalCredits,
  GradingScale grading,
});

/// Asks for a semester's name, colour, dates, credits and grading. A new
/// one starts from [defaults]; with [semester] it edits that one.
Future<SemesterDraft?> showSemesterEditor(
  BuildContext context, {
  required LocalDate today,
  required LessonDefaults defaults,
  Semester? semester,
}) => Navigator.of(context).push<SemesterDraft>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) =>
        _SemesterEditor(today: today, defaults: defaults, semester: semester),
  ),
);

class _SemesterEditor extends StatefulWidget {
  const _SemesterEditor({
    required this.today,
    required this.defaults,
    this.semester,
  });

  final LocalDate today;
  final LessonDefaults defaults;
  final Semester? semester;

  @override
  State<_SemesterEditor> createState() => _SemesterEditorState();
}

class _SemesterEditorState extends State<_SemesterEditor> {
  late final _name = TextEditingController(text: widget.semester?.name ?? '');
  late final _credits = TextEditingController(
    text: switch (widget.semester?.totalCredits) {
      final c? => _plain(c),
      null => '',
    },
  );
  late int _color = widget.semester?.colorValue ?? categoryPalette[5];
  late LocalDate _start = widget.semester?.start ?? widget.today;
  late LocalDate _end =
      widget.semester?.end ?? widget.today.addDays(7 * 16 - 1);
  late GradingScale _grading =
      widget.semester?.grading ??
      widget.defaults.scaleFor(widget.defaults.system);

  @override
  void dispose() {
    _name.dispose();
    _credits.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty && !_end.isBefore(_start);

  void _save() {
    if (!_valid) return;
    Navigator.of(context).pop((
      name: _name.text.trim(),
      colorValue: _color,
      start: _start,
      end: _end,
      totalCredits: double.tryParse(_credits.text.trim()),
      grading: _grading,
    ));
  }

  Future<void> _pickDate({required bool start}) async {
    final current = start ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.atLocalTime(),
      firstDate: widget.today.addDays(-365 * 6).atLocalTime(),
      lastDate: widget.today.addDays(365 * 6).atLocalTime(),
    );
    if (picked == null) return;
    setState(() {
      final date = LocalDate.fromDateTime(picked);
      start ? _start = date : _end = date;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.semester == null
              ? l10n.lessonsAddSemester
              : l10n.lessonsEditSemester,
        ),
        actions: [
          TextButton(onPressed: _valid ? _save : null, child: Text(l10n.save)),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: centeredPadding(
            constraints.maxWidth,
            const EdgeInsets.all(Spacing.lg),
          ),
          children: [
            TextField(
              controller: _name,
              autofocus: widget.semester == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.lessonsName),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Spacing.md),
            ColorChoices(
              value: _color,
              onChanged: (c) => setState(() => _color = c),
            ),
            const SizedBox(height: Spacing.md),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(l10n.lessonsStarts),
              subtitle: Text(l10n.longDate(_start)),
              onTap: () => _pickDate(start: true),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_available_outlined),
              title: Text(l10n.lessonsEnds),
              subtitle: Text(l10n.longDate(_end)),
              onTap: () => _pickDate(start: false),
            ),
            if (_end.isBefore(_start))
              Text(
                l10n.lessonsInvalidDates,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: Spacing.sm),
            TextField(
              controller: _credits,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [numberInput],
              decoration: InputDecoration(labelText: l10n.lessonsTotalCredits),
            ),
            const SizedBox(height: Spacing.lg),
            GradingScaleEditor(
              key: ValueKey(_grading.system),
              scale: _grading,
              defaults: widget.defaults,
              onChanged: (scale) => setState(() => _grading = scale),
            ),
          ],
        ),
      ),
    );
  }
}

/// Digits and one decimal point.
final numberInput = FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));

String _plain(double value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';

/// The palette's colours to pick one.
class ColorChoices extends StatelessWidget {
  const ColorChoices({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Spacing.sm,
    runSpacing: Spacing.sm,
    children: [
      for (final color in categoryPalette)
        Semantics(
          button: true,
          selected: color == value,
          child: InkResponse(
            onTap: () => onChanged(color),
            child: CircleAvatar(
              radius: 16,
              backgroundColor: Color(color),
              child: color == value
                  ? const Icon(Icons.check, size: 18, color: Colors.white)
                  : null,
            ),
          ),
        ),
    ],
  );
}

/// A grading system with its pass mark and bands. Switching the system
/// starts from [defaults]' scale for it.
class GradingScaleEditor extends StatefulWidget {
  const GradingScaleEditor({
    super.key,
    required this.scale,
    required this.defaults,
    required this.onChanged,
    this.showSystem = true,
  });

  final GradingScale scale;
  final LessonDefaults defaults;
  final ValueChanged<GradingScale> onChanged;

  /// False on the defaults page, where each system has its own editor.
  final bool showSystem;

  @override
  State<GradingScaleEditor> createState() => _GradingScaleEditorState();
}

class _GradingScaleEditorState extends State<GradingScaleEditor> {
  late final _pass = TextEditingController(text: _plain(widget.scale.passMark));
  late List<(TextEditingController, TextEditingController)> _bands = _fields(
    widget.scale.bands,
  );

  /// The preset grades' keys ("veryGood"): a field shows the name in the
  /// app's language, and that name is saved as the key again, so it still
  /// reads right in the other language.
  static const _presetKeys = [
    'excellent',
    'veryGood',
    'good',
    'fair',
    'pass',
    'fail',
  ];

  List<(TextEditingController, TextEditingController)> _fields(
    List<GradeBand> bands,
  ) => [
    for (final b in bands)
      (
        TextEditingController(text: context.l10n.bandName(b)),
        TextEditingController(text: _plain(b.min)),
      ),
  ];

  String _labelOf(String text) {
    final l10n = context.l10n;
    for (final key in _presetKeys) {
      if (l10n.bandName(GradeBand(label: key, min: 0)) == text) return key;
    }
    return text;
  }

  @override
  void dispose() {
    _pass.dispose();
    _disposeBands();
    super.dispose();
  }

  void _disposeBands() {
    for (final (a, b) in _bands) {
      a.dispose();
      b.dispose();
    }
  }

  void _emit() => widget.onChanged(
    widget.scale.copyWith(
      passMark: double.tryParse(_pass.text.trim()) ?? widget.scale.passMark,
      bands: [
        for (final (label, min) in _bands)
          if (label.text.trim().isNotEmpty)
            GradeBand(
              label: _labelOf(label.text.trim()),
              min: double.tryParse(min.text.trim()) ?? 0,
            ),
      ],
    ),
  );

  void _reset() {
    final preset = GradingScale.preset(widget.scale.system);
    setState(() {
      _disposeBands();
      _bands = _fields(preset.bands);
      _pass.text = _plain(preset.passMark);
    });
    widget.onChanged(preset);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showSystem) ...[
          Text(l10n.lessonsGrading, style: theme.textTheme.titleSmall),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final system in GradingSystem.values)
                ChoiceChip(
                  label: Text(l10n.systemName(system)),
                  selected: widget.scale.system == system,
                  onSelected: (_) {
                    if (system != widget.scale.system) {
                      widget.onChanged(widget.defaults.scaleFor(system));
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: Spacing.md),
        ],
        TextField(
          controller: _pass,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [numberInput],
          decoration: InputDecoration(labelText: l10n.lessonsPassMark),
          onChanged: (_) => _emit(),
        ),
        if (widget.scale.system != GradingSystem.custom ||
            _bands.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          Text(l10n.lessonsBands, style: theme.textTheme.labelLarge),
          for (final (i, (label, min)) in _bands.indexed)
            Padding(
              key: ObjectKey(label),
              // Room for each field's floating label.
              padding: const EdgeInsets.only(top: Spacing.md),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: label,
                      decoration: InputDecoration(
                        labelText: l10n.lessonsBandLabel,
                      ),
                      onChanged: (_) => _emit(),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: min,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [numberInput],
                      decoration: InputDecoration(
                        labelText: l10n.lessonsBandFrom,
                      ),
                      onChanged: (_) => _emit(),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.lessonsRemoveBand,
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () {
                      setState(() => _bands.removeAt(i));
                      _emit();
                    },
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          children: [
            TextButton.icon(
              onPressed: () => setState(
                () => _bands.add((
                  TextEditingController(),
                  TextEditingController(),
                )),
              ),
              icon: const Icon(Icons.add),
              label: Text(l10n.lessonsAddBand),
            ),
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt),
              label: Text(l10n.lessonsResetBands),
            ),
          ],
        ),
      ],
    );
  }
}
