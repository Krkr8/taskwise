import 'package:flutter/material.dart';

import '../../../shared/lists/lists_skin.dart';
import '../common/brutal_widgets.dart';
import '../theme/brutal.dart';
import '../theme/tokens.dart';

/// Brutal's look for the Lists screens: each list is a ticket (name and
/// type on the left, a stub in the list's colour with the count, torn off
/// along a perforation); everything else is Brutal's quiet card blocks.
class BrutalListsSkin extends ListsSkin {
  const BrutalListsSkin();

  @override
  double get cardExtent => 336;

  @override
  Widget pageTitle(BuildContext context, String text) =>
      Text(text, style: Theme.of(context).textTheme.headlineLarge);

  @override
  Widget listCard(BuildContext context, ListCardData data) =>
      _Ticket(data: data);

  @override
  Widget statTile(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final b = BrutalTheme.of(context);
    final theme = Theme.of(context);
    return Padding(
      // Room for the hard shadow.
      padding: const EdgeInsetsDirectional.only(
        end: BrutalTheme.depthSmall,
        bottom: BrutalTheme.depthSmall,
      ),
      child: BrutalBox(
        depth: BrutalTheme.depthSmall,
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.sm + 2,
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
                fontWeight: FontWeight.w800,
                color: b.ink,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: b.ink.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget sectionHeader(BuildContext context, String text) => BrutalLabel(
    text,
    padding: const EdgeInsets.fromLTRB(0, Spacing.xl, 0, Spacing.sm),
  );

  @override
  Widget emptyState(
    BuildContext context, {
    required IconData icon,
    required String text,
  }) {
    final b = BrutalTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xl),
      child: Column(
        children: [
          BrutalBox(
            color: b.yellow,
            depth: BrutalTheme.depthSmall,
            padding: const EdgeInsets.all(Spacing.md),
            child: Icon(icon, size: 32, color: b.onAccent),
          ),
          const SizedBox(height: Spacing.lg),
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
    final b = BrutalTheme.of(context);
    final theme = Theme.of(context);
    final item = data.item;
    final faded = item.done;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        end: BrutalTheme.depthSmall,
        bottom: Spacing.sm + BrutalTheme.depthSmall,
      ),
      child: BrutalPressable(
        onTap: data.onTap,
        depth: BrutalTheme.depthSmall,
        padding: EdgeInsetsDirectional.fromSTEB(
          data.leading == null ? Spacing.lg : Spacing.xs,
          Spacing.sm,
          data.trailing == null ? Spacing.lg : Spacing.xs,
          Spacing.sm,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              ?data.leading,
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: faded ? b.ink.withValues(alpha: 0.5) : b.ink,
                        decoration: faded ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (data.subtitle.isNotEmpty || data.rating != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: DefaultTextStyle.merge(
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: b.ink.withValues(alpha: 0.7),
                          ),
                          child: Row(
                            children: [
                              if (data.subtitle.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    data.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              if (data.subtitle.isNotEmpty &&
                                  data.rating != null)
                                const SizedBox(width: Spacing.md),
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
                  child: Icon(Icons.favorite, size: 18, color: b.tomato),
                ),
              ?data.trailing,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget panel(BuildContext context, {required Widget child}) => Padding(
    padding: const EdgeInsetsDirectional.only(
      end: BrutalTheme.depth,
      bottom: BrutalTheme.depth,
    ),
    child: BrutalBox(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.lg,
        Spacing.md,
      ),
      // List tiles inside paint their ink on this.
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}

/// A list as a ticket: the main part with the name and type, a perforation
/// with notches cut through the outline and the shadow, and a stub in the
/// list's colour with the count.
class _Ticket extends StatelessWidget {
  const _Ticket({required this.data});

  final ListCardData data;

  static const _stubWidth = 96.0;
  static const _notch = 7.0;

  @override
  Widget build(BuildContext context) {
    final b = BrutalTheme.of(context);
    final theme = Theme.of(context);
    final stub = Color(data.list.colorValue);
    final onStub = stub.computeLuminance() > 0.35
        ? const Color(0xFF141414)
        : Colors.white;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final face = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.md,
                Spacing.md,
                Spacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    data.list.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: b.ink,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  Sticker(
                    label: data.typeLabel,
                    dense: true,
                    leading: Icon(data.icon),
                  ),
                ],
              ),
            ),
          ),
          CustomPaint(
            size: const Size(BrutalTheme.line, double.infinity),
            painter: _Perforation(color: b.ink),
          ),
          SizedBox(
            width: _stubWidth,
            child: ColoredBox(
              color: stub,
              child: Padding(
                padding: const EdgeInsets.all(Spacing.sm),
                child: Center(
                  child: Text(
                    data.countLabel,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: onStub,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsetsDirectional.only(
        end: BrutalTheme.depth,
        bottom: BrutalTheme.depth,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          BrutalPressable(
            onTap: data.onTap,
            depth: BrutalTheme.depth,
            radius: Radii.md,
            // The face sits inside the outline, its corners rounded to match.
            child: Padding(
              padding: const EdgeInsets.all(BrutalTheme.line),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  Radii.md - BrutalTheme.line,
                ),
                child: face,
              ),
            ),
          ),
          // The notches sit on the perforation, over the outline.
          for (final top in [true, false])
            Positioned(
              left: rtl ? _stubWidth + 3 - _notch : null,
              right: rtl ? null : _stubWidth + 3 - _notch,
              top: top ? -_notch : null,
              bottom: top ? null : -_notch,
              child: IgnorePointer(
                child: CustomPaint(
                  size: const Size.square(_notch * 2),
                  painter: _Notch(paper: b.paper, ink: b.ink, opensDown: top),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The dashed line the stub tears off along.
class _Perforation extends CustomPainter {
  const _Perforation({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width;
    const dash = 5.0;
    const gap = 4.0;
    final x = size.width / 2;
    for (var y = 9.0; y < size.height - 9; y += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, (y + dash).clamp(0, size.height - 9)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => old.color != color;
}

/// A half-round bite out of the ticket's edge: paper fills the circle (over
/// the outline and the shadow), then ink draws the half inside the ticket.
class _Notch extends CustomPainter {
  const _Notch({
    required this.paper,
    required this.ink,
    required this.opensDown,
  });

  final Color paper;
  final Color ink;

  /// The top notch bites down into the ticket; the bottom one bites up.
  final bool opensDown;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawCircle(rect.center, size.width / 2, Paint()..color = paper);
    canvas.drawArc(
      rect.deflate(BrutalTheme.line / 2),
      opensDown ? 0 : 3.14159,
      3.14159,
      false,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = BrutalTheme.line,
    );
  }

  @override
  bool shouldRepaint(_Notch old) =>
      old.paper != paper || old.ink != ink || old.opensDown != opensDown;
}
