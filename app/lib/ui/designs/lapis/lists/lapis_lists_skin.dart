import 'package:flutter/material.dart';

import '../../../shared/lists/lists_skin.dart';
import '../theme/tokens.dart';

/// Lapis's Lists screens use quiet white planner sheets with a small
/// list-coloured index tab at the binding edge.
class LapisListsSkin extends ListsSkin {
  const LapisListsSkin();

  @override
  double get cardExtent => 332;

  @override
  Widget pageTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: Spacing.xs),
    child: Text(text, style: Theme.of(context).textTheme.headlineLarge),
  );

  @override
  Widget listCard(BuildContext context, ListCardData data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final listColor = Color(data.list.colorValue);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: data.onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Spacing.sm,
            Spacing.md,
            Spacing.md,
            Spacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 5,
                height: 40,
                decoration: BoxDecoration(
                  color: listColor,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: Spacing.md),
              Icon(data.icon, color: scheme.primary, size: 22),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      data.list.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${data.typeLabel} · ${data.countLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Icon(
                Icons.chevron_right,
                color: scheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget statTile(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          Spacing.md,
          Spacing.sm,
          Spacing.md,
          Spacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget sectionHeader(BuildContext context, String text) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(0, Spacing.lg, 0, Spacing.sm),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  @override
  Widget emptyState(
    BuildContext context, {
    required IconData icon,
    required String text,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxl),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: LapisColors.of(context).line),
            ),
            child: Icon(icon, size: 26, color: scheme.primary),
          ),
          const SizedBox(height: Spacing.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget itemRow(BuildContext context, ItemRowData data) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = data.item.done;
    return Material(
      color: scheme.surfaceContainerLow,
      child: InkWell(
        onTap: data.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsetsDirectional.fromSTEB(
            Spacing.sm,
            Spacing.sm,
            Spacing.md,
            Spacing.sm,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: LapisColors.of(context).line),
            ),
          ),
          child: Row(
            children: [
              ?data.leading,
              if (data.leading != null) const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.item.title,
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
                      const SizedBox(height: 2),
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
                            if (data.subtitle.isNotEmpty && data.rating != null)
                              const SizedBox(width: Spacing.sm),
                            ?data.rating,
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (data.trailing != null) ...[
                const SizedBox(width: Spacing.sm),
                data.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget panel(BuildContext context, {required Widget child}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Spacing.md),
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}
