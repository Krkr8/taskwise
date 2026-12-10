import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../photos/photo_providers.dart';
import '../../../photos/photo_service.dart';
import '../tasks/labels.dart';
import '../theme/tokens.dart';
import 'lists_skin.dart';

const _pictures = XTypeGroup(
  label: 'Pictures',
  extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'],
  mimeTypes: [
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'image/bmp',
  ],
  uniformTypeIdentifiers: ['public.image'],
  // The iPhone turns its own photos into JPEGs for "image/*".
  webWildCards: ['image/*'],
);

/// Asks the person for a picture file; null when they cancel.
final photoPickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final file = await openFile(acceptedTypeGroups: const [_pictures]);
    return file?.readAsBytes();
  },
);

/// The photo of an item, at the top of its page: add, change or remove it.
class ItemPhotoPanel extends ConsumerStatefulWidget {
  const ItemPhotoPanel({super.key, required this.item, this.beforeChange});

  final ListItem item;

  /// Saves the page's unsaved edits first (they'd write the old photo back).
  final VoidCallback? beforeChange;

  @override
  ConsumerState<ItemPhotoPanel> createState() => _ItemPhotoPanelState();
}

class _ItemPhotoPanelState extends ConsumerState<ItemPhotoPanel> {
  Future<void> _remove() async {
    widget.beforeChange?.call();
    await ref.read(photoServiceProvider).removePhoto(widget.item.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    ref.listen(photoProblemProvider, (_, problem) {
      if (problem == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (problem) {
            PhotoProblem.full => l10n.photoFull,
            PhotoProblem.tooLarge => l10n.photoTooLarge,
          }),
        ),
      );
      ref.read(photoProblemProvider.notifier).clear();
    });
    // 2.0.0: photos can't be added any more; one added before still shows
    // and can be removed.
    final photoId = widget.item.photoId;
    if (photoId == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: skin.panel(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ConstrainedBox(
                key: const ValueKey('item-photo-big'),
                constraints: const BoxConstraints(
                  maxWidth: 240,
                  maxHeight: 360,
                ),
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: skin.photoFrame(
                    context,
                    ItemPhotoImage(photoId: photoId),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Spacing.sm,
              children: [
                TextButton.icon(
                  onPressed: _remove,
                  icon: const Icon(Icons.hide_image_outlined),
                  label: Text(l10n.photoRemove),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A list row's small photo.
class ItemPhotoThumb extends StatelessWidget {
  const ItemPhotoThumb({super.key, required String this.photoId});

  /// An empty place as wide as a thumbnail, for a row without a photo.
  const ItemPhotoThumb.gap({super.key}) : photoId = null;

  final String? photoId;

  @override
  Widget build(BuildContext context) {
    final id = photoId;
    return Padding(
      key: id == null ? null : ValueKey('item-photo-$id'),
      padding: const EdgeInsetsDirectional.only(end: Spacing.sm),
      child: SizedBox(
        width: 40,
        height: id == null ? 0 : 60,
        child: id == null
            ? null
            : ListsSkinScope.of(context).photoFrame(
                context,
                ItemPhotoImage(photoId: id, small: true),
                small: true,
              ),
      ),
    );
  }
}

/// A photo as the service has it: the picture, a lock, or a placeholder.
class ItemPhotoImage extends ConsumerWidget {
  const ItemPhotoImage({super.key, required this.photoId, this.small = false});

  final String photoId;

  /// In a list row: no text, a smaller decode.
  final bool small;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref
        .watch((small ? photoThumbProvider : photoViewProvider)(photoId))
        .value;
    if (view case PhotoReady(:final bytes)) {
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: small ? 120 : null,
        semanticLabel: l10n.photoLabel,
        // Bytes that aren't a picture show the placeholder, not an error.
        errorBuilder: (context, _, _) =>
            _placeholder(context, const PhotoMissing()),
      );
    }
    return _placeholder(context, view);
  }

  Widget _placeholder(BuildContext context, PhotoView? view) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final locked = view is PhotoLocked;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked ? Icons.lock_outline : Icons.image_outlined,
              color: scheme.onSurfaceVariant,
              size: small ? 18 : 40,
            ),
            if (!small && view != null) ...[
              const SizedBox(height: Spacing.sm),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                child: Text(
                  locked ? l10n.photoLocked : l10n.photoMissing,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
