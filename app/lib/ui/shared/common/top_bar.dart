import 'package:flutter/material.dart';

/// Puts [bar] above the app; with none, only [child] shows. The bar keeps
/// clear of the status bar ([SafeArea]), so [child] doesn't have to.
class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.bar,
    required this.color,
    required this.child,
  });

  final Widget? bar;

  /// Behind the bar, and behind the status bar above it.
  final Color color;

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (bar case final bar?)
        Material(
          color: color,
          child: SafeArea(bottom: false, child: bar),
        )
      else
        const SizedBox.shrink(),
      Expanded(
        child: MediaQuery.removePadding(
          context: context,
          removeTop: bar != null,
          child: child,
        ),
      ),
    ],
  );
}

/// The colour a [MaterialBanner] has in this design.
Color topBannerColor(BuildContext context) =>
    MaterialBannerTheme.of(context).backgroundColor ??
    Theme.of(context).colorScheme.surfaceContainerLow;
