import 'package:flutter/material.dart';

import '../../../shared/lists/lists_skin.dart';
import '../../../shared/theme/tokens.dart';
import '../common/hover_surface.dart';

/// Classic's look for the Lists screens: idiomatic Material 3 tonal surfaces
/// with Classic's teal accent, [HoverSurface] rows, and list cards crowned by
/// a colour-keyed stadium pill over a subtly harmonized tonal surface.
class ClassicListsSkin extends ListsSkin {
  const ClassicListsSkin();

  @override
  double get cardExtent => 338;

  /// Material 3's current progress bar (a gap before the track and a stop
  /// dot at its end) in Classic's teal; amber close to the limit, the error
  /// colour over it, each with an icon and a heavier label.
  @override
  Widget meter(
    BuildContext context, {
    required double value,
    MeterLevel level = MeterLevel.normal,
    String? label,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final (Color color, IconData? icon) = switch (level) {
      MeterLevel.normal => (scheme.primary, null),
      MeterLevel.warn => (
        dark ? const Color(0xFFFFCC80) : const Color(0xFFB45309),
        Icons.warning_amber_rounded,
      ),
      MeterLevel.over => (scheme.error, Icons.error_outline),
    };
    final normal = level == MeterLevel.normal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.xs),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: Spacing.xs),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: normal ? scheme.onSurfaceVariant : color,
                      fontWeight: normal ? null : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        LinearProgressIndicator(
          value: value.clamp(0.0, 1.0).toDouble(),
          // The only switch to the 2024 look (gap and stop dot) for now;
          // deprecated until it becomes the default.
          // ignore: deprecated_member_use
          year2023: false,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
          color: color,
          stopIndicatorColor: color,
          backgroundColor: normal
              ? scheme.secondaryContainer
              : color.withValues(alpha: 0.22),
        ),
      ],
    );
  }

  @override
  Widget pageTitle(BuildContext context, String text) =>
      Text(text, style: Theme.of(context).textTheme.headlineSmall);

  @override
  Widget listCard(BuildContext context, ListCardData data) =>
      _ClassicListCard(data: data);

  @override
  Widget statTile(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget sectionHeader(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: Spacing.xl, bottom: Spacing.sm),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  @override
  Widget emptyState(
    BuildContext context, {
    required IconData icon,
    required String text,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: scheme.outline),
            const SizedBox(height: Spacing.md),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget itemRow(BuildContext context, ItemRowData data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = data.done;

    return HoverSurface(
      onTap: data.onTap,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          data.leading == null ? Spacing.md : Spacing.xs,
          Spacing.xs,
          data.trailing == null ? Spacing.md : Spacing.xs,
          Spacing.xs,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              if (data.leading != null) ...[
                data.leading!,
                const SizedBox(width: Spacing.xs),
              ],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: done
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (data.subtitle.isNotEmpty || data.rating != null) ...[
                        const SizedBox(height: Spacing.xs),
                        DefaultTextStyle.merge(
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          child: Row(
                            children: [
                              if (data.subtitle.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    data.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              if (data.subtitle.isNotEmpty &&
                                  data.rating != null)
                                const SizedBox(width: Spacing.md),
                              ?data.rating,
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (data.favourite)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
                  child: Icon(Icons.favorite, size: 18, color: scheme.primary),
                ),
              ?data.trailing,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget panel(BuildContext context, {required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(Spacing.lg), child: child),
    );
  }
}

/// A Material 3 tonal list card: a stadium type pill in the list's own colour
/// paired with a gently harmonized surface tint and clean full-width title.
class _ClassicListCard extends StatelessWidget {
  const _ClassicListCard({required this.data});

  final ListCardData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final listColor = Color(data.colorValue);
    final onPill = listColor.computeLuminance() > 0.35
        ? const Color(0xFF1C1B1F)
        : Colors.white;
    final cardSurface = Color.alphaBlend(
      listColor.withValues(alpha: dark ? 0.11 : 0.06),
      scheme.surfaceContainerLow,
    );
    final radius = BorderRadius.circular(Radii.lg);

    return Material(
      color: cardSurface,
      shape: RoundedRectangleBorder(borderRadius: radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: radius,
        onTap: data.onTap,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: listColor,
                          shape: const StadiumBorder(),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(data.icon, size: 15, color: onPill),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  data.typeLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: onPill,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Text(
                    data.countLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: Spacing.xs),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              Text(
                data.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
