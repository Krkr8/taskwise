import 'package:flutter/material.dart';

import '../../../shared/location/location_picker_types.dart';
import '../common/brutal_widgets.dart';
import '../theme/brutal.dart';

/// Brutal's touches on the shared map picker: a yellow search button, ink
/// rules above and below the map, and room for the cards' hard shadow.
class BrutalPickerLook extends LocationPickerLook {
  const BrutalPickerLook();

  @override
  Widget searchButton(
    BuildContext context, {
    required String tooltip,
    required VoidCallback onPressed,
  }) => BrutalIconButton(
    size: 46,
    color: BrutalTheme.of(context).yellow,
    iconColor: BrutalTheme.of(context).onAccent,
    tooltip: tooltip,
    icon: const Icon(Icons.arrow_forward),
    onPressed: onPressed,
  );

  @override
  Widget mapFrame(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.symmetric(
        horizontal: BorderSide(
          color: BrutalTheme.of(context).ink,
          width: BrutalTheme.line,
        ),
      ),
    ),
  );

  @override
  double get cardEndInset => BrutalTheme.depth;

  @override
  double? get resultsElevation => null;
}
