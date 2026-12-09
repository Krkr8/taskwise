import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../../state/providers.dart';
import '../../tasks/labels.dart';
import '../../theme/tokens.dart';
import '../lists_skin.dart';
import 'lesson_labels.dart';
import 'semester_editor.dart';

/// Lesson defaults: what new semesters and subjects start with. Synced to
/// every device; changing them never changes what already exists.
class LessonDefaultsPage extends ConsumerStatefulWidget {
  const LessonDefaultsPage({super.key});

  @override
  ConsumerState<LessonDefaultsPage> createState() => _LessonDefaultsPageState();
}

class _LessonDefaultsPageState extends ConsumerState<LessonDefaultsPage> {
  late LessonDefaults _defaults = ref.read(appSettingsProvider).lessonDefaults;
  late final _limit = TextEditingController(text: '${_defaults.absenceLimit}');

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  void _save(LessonDefaults defaults) {
    setState(() => _defaults = defaults);
    ref.read(settingsRepositoryProvider).setLessonDefaults(defaults);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final theme = Theme.of(context);
    final remindChoices = [
      ...classRemindChoices,
      if (!classRemindChoices.contains(_defaults.remindMinutes))
        _defaults.remindMinutes,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.lessonsDefaults)),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: centeredPadding(
            constraints.maxWidth,
            const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.lg,
              Spacing.xl,
            ),
          ),
          children: [
            Text(l10n.lessonsDefaultsHelp, style: theme.textTheme.bodyMedium),
            skin.sectionHeader(context, l10n.lessonsDefaultsSystem),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                for (final system in GradingSystem.values)
                  ChoiceChip(
                    key: ValueKey('defaults-system-${system.name}'),
                    label: Text(l10n.systemName(system)),
                    selected: _defaults.system == system,
                    onSelected: (_) =>
                        _save(_defaults.copyWith(system: system)),
                  ),
              ],
            ),
            for (final system in GradingSystem.values) ...[
              skin.sectionHeader(context, l10n.systemName(system)),
              skin.panel(
                context,
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.md),
                  child: GradingScaleEditor(
                    key: ValueKey('defaults-scale-${system.name}'),
                    scale: _defaults.scaleFor(system),
                    defaults: _defaults,
                    showSystem: false,
                    onChanged: (scale) => _save(
                      _defaults.copyWith(
                        scales: {..._defaults.scales, system: scale},
                      ),
                    ),
                  ),
                ),
              ),
            ],
            skin.sectionHeader(context, l10n.lessonsSubjectsHeader),
            TextField(
              key: const ValueKey('defaults-absence'),
              controller: _limit,
              keyboardType: TextInputType.number,
              inputFormatters: [numberInput],
              decoration: InputDecoration(
                labelText: l10n.lessonsDefaultsAbsence,
              ),
              onChanged: (text) {
                final limit = int.tryParse(text);
                if (limit != null) {
                  _save(_defaults.copyWith(absenceLimit: limit.clamp(0, 100)));
                }
              },
            ),
            const SizedBox(height: Spacing.md),
            DropdownButtonFormField<int?>(
              isExpanded: true,
              key: const ValueKey('defaults-remind'),
              initialValue: _defaults.remindMinutes,
              decoration: InputDecoration(
                labelText: l10n.lessonsDefaultsReminder,
              ),
              items: [
                for (final m in remindChoices)
                  DropdownMenuItem(value: m, child: Text(l10n.remindName(m))),
              ],
              onChanged: (m) =>
                  _save(_defaults.copyWith(remindMinutes: () => m)),
            ),
          ],
        ),
      ),
    );
  }
}
