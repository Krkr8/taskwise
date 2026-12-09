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
    final done = data.done;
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
                        data.title,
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
                if (data.favourite)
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
    final skip = SkipColors.of(scheme);
    final clamped = value.clamp(0.0, 1.0).toDouble();
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final (
      Color fill,
      Color track,
      Color border,
      double borderWidth,
      Color labelColor,
      FontWeight labelWeight,
      IconData? icon,
    ) = switch (level) {
      MeterLevel.normal => (
        scheme.primary,
        scheme.surfaceContainerLow,
        scheme.outlineVariant.withValues(alpha: 0.9),
        1.0,
        scheme.onSurfaceVariant,
        FontWeight.w500,
        null,
      ),
      MeterLevel.warn => (
        dark ? skip.text : skip.accent,
        skip.container.withValues(alpha: dark ? 0.35 : 0.55),
        skip.accent.withValues(alpha: dark ? 0.6 : 0.55),
        1.25,
        skip.text,
        FontWeight.w600,
        Icons.warning_amber_rounded,
      ),
      MeterLevel.over => (
        scheme.error,
        scheme.errorContainer.withValues(alpha: dark ? 0.35 : 0.45),
        scheme.error.withValues(alpha: dark ? 0.75 : 0.7),
        1.5,
        scheme.error,
        FontWeight.w700,
        Icons.error_outline_rounded,
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.xs + 1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 14, color: labelColor),
                  ),
                  const SizedBox(width: Spacing.xs),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: labelColor,
                      fontWeight: labelWeight,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 7,
          child: CustomPaint(
            painter: _StudioMeterPainter(
              value: clamped,
              level: level,
              fill: fill,
              track: track,
              border: border,
              borderWidth: borderWidth,
              notchColor: scheme.surface.withValues(alpha: dark ? 0.7 : 0.85),
              rtl: rtl,
            ),
          ),
        ),
      ],
    );
  }
}

/// Slim, hairline-framed studio progress gauge for Slate's [ListsSkin.meter].
/// Normal is smooth; warn divides the fill with vertical studio ticks; over
/// adds crisp 45-degree hatch lines so the three levels differ beyond colour.
class _StudioMeterPainter extends CustomPainter {
  const _StudioMeterPainter({
    required this.value,
    required this.level,
    required this.fill,
    required this.track,
    required this.border,
    required this.borderWidth,
    required this.notchColor,
    required this.rtl,
  });

  final double value;
  final MeterLevel level;
  final Color fill;
  final Color track;
  final Color border;
  final double borderWidth;
  final Color notchColor;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final radius = Radius.circular(size.height / 2);
    final outer = RRect.fromRectAndRadius(box, radius);

    canvas.drawRRect(outer, Paint()..color = track);

    if (value > 0) {
      final fillWidth = (size.width * value).clamp(0.0, size.width);
      final fillRect = rtl
          ? Rect.fromLTWH(size.width - fillWidth, 0, fillWidth, size.height)
          : Rect.fromLTWH(0, 0, fillWidth, size.height);

      canvas.save();
      canvas.clipRRect(outer);
      canvas.clipRect(fillRect);

      canvas.drawRRect(
        RRect.fromRectAndRadius(fillRect, radius),
        Paint()..color = fill,
      );

      if (level == MeterLevel.warn) {
        final tickPaint = Paint()
          ..color = notchColor
          ..strokeWidth = 1.5;
        const step = 12.0;
        if (rtl) {
          for (var x = size.width - step; x > fillRect.left; x -= step) {
            canvas.drawLine(Offset(x, 0), Offset(x, size.height), tickPaint);
          }
        } else {
          for (var x = step; x < fillRect.right; x += step) {
            canvas.drawLine(Offset(x, 0), Offset(x, size.height), tickPaint);
          }
        }
      } else if (level == MeterLevel.over) {
        final hatchPaint = Paint()
          ..color = notchColor.withValues(alpha: 0.45)
          ..strokeWidth = 1.5;
        const step = 7.0;
        for (var x = -size.height; x < size.width + size.height; x += step) {
          canvas.drawLine(
            Offset(x, size.height),
            Offset(x + size.height, 0),
            hatchPaint,
          );
        }
      }

      canvas.restore();
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(box.deflate(borderWidth / 2), radius),
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  bool shouldRepaint(_StudioMeterPainter old) =>
      old.value != value ||
      old.level != level ||
      old.fill != fill ||
      old.track != track ||
      old.border != border ||
      old.borderWidth != borderWidth ||
      old.notchColor != notchColor ||
      old.rtl != rtl;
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
    final listColor = Color(data.colorValue);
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
                            data.name,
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
