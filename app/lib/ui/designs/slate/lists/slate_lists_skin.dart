import 'package:flutter/material.dart';

import '../../../shared/lists/lists_skin.dart';
import '../common/hover_surface.dart';
import '../theme/tokens.dart';

/// Slate & Indigo's look for the Lists screens: each list is a layered folio
/// card with a tinted backing sheet peeking below, a tactile colour swatch,
/// whisper-thin hairline borders, and Slate's [HoverSurface] lift.
class SlateListsSkin extends ListsSkin {
  const SlateListsSkin();

  @override
  double get cardExtent => 336;

  @override
  Widget pageTitle(BuildContext context, String text) => Text(
    text,
    style: Theme.of(context).textTheme.headlineMedium
        ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
  );

  @override
  Widget listCard(BuildContext context, ListCardData data) =>
      _FolioListCard(data: data);

  @override
  Widget statTile(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.md,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.85),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: scheme.onSurface,
              height: 1.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget sectionHeader(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: Spacing.xl, bottom: Spacing.sm),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
      ),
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
        padding: const EdgeInsets.symmetric(
          vertical: Spacing.xl,
          horizontal: Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.4),
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.15),
                  width: 1.5,
                ),
              ),
              child: Center(child: Icon(icon, size: 34, color: scheme.primary)),
            ),
            const SizedBox(height: Spacing.lg),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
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
    final item = data.item;
    final done = item.done;
    final dark = scheme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(Radii.md);

    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.8),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: HoverSurface(
          onTap: data.onTap,
          borderRadius: radius,
          padding: EdgeInsetsDirectional.fromSTEB(
            data.leading == null ? Spacing.lg : Spacing.sm,
            Spacing.sm,
            data.trailing == null ? Spacing.md : Spacing.xs,
            Spacing.sm,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Row(
              children: [
                if (data.leading != null) ...[
                  data.leading!,
                  const SizedBox(width: Spacing.xs),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: done ? FontWeight.w400 : FontWeight.w600,
                          color: done
                              ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
                              : scheme.onSurface,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (data.subtitle.isNotEmpty || data.rating != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: DefaultTextStyle.merge(
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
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
                                  const SizedBox(width: Spacing.sm),
                                ?data.rating,
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (item.favourite)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
                    child: Icon(
                      Icons.favorite_rounded,
                      size: 17,
                      color: dark
                          ? const Color(0xFFFB7185)
                          : const Color(0xFFE11D48),
                    ),
                  ),
                ?data.trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget panel(BuildContext context, {required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.8),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: child,
      ),
    );
  }
}

/// A list card styled as a layered studio folio: a tinted backing sheet peeks
/// beneath a crisp hairline-bordered card that lifts gently under the cursor.
class _FolioListCard extends StatelessWidget {
  const _FolioListCard({required this.data});

  final ListCardData data;

  static const _sheetPeek = 6.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final listColor = Color(data.list.colorValue);
    final onSwatch = listColor.computeLuminance() > 0.35
        ? const Color(0xFF0F172A)
        : Colors.white;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final radius = BorderRadius.circular(Radii.lg);

    final backingColor = Color.alphaBlend(
      listColor.withValues(alpha: dark ? 0.22 : 0.12),
      scheme.surfaceContainerLow,
    );
    final backingBorder = listColor.withValues(alpha: dark ? 0.42 : 0.30);

    return Padding(
      // Leave 2px above for HoverSurface's -1px lift.
      padding: const EdgeInsets.only(top: 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Tucked folio backing sheet peeking beneath the main card.
          Positioned(
            left: Spacing.sm,
            right: Spacing.sm,
            top: _sheetPeek,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: backingColor,
                borderRadius: radius,
                border: Border.all(color: backingBorder, width: 1),
              ),
            ),
          ),
          // Main studio card lifting over the backing sheet.
          Padding(
            padding: const EdgeInsets.only(bottom: _sheetPeek),
            child: Material(
              color: scheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.85),
                  width: 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: HoverSurface(
                onTap: data.onTap,
                borderRadius: radius,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.md,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: listColor,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(
                          color: dark
                              ? Colors.white.withValues(alpha: 0.16)
                              : Colors.black.withValues(alpha: 0.06),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: listColor.withValues(
                              alpha: dark ? 0.24 : 0.18,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(data.icon, size: 22, color: onSwatch),
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.list.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                              color: scheme.onSurface,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            data.typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(Radii.full),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.75),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: listColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            data.countLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.xs),
                    Icon(
                      rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
