import 'dart:async';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:taskwise_shared/taskwise_shared.dart';

import '../../../photos/photo_codec.dart';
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
  bool _busy = false;

  Future<void> _add() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final bytes = await ref.read(photoPickerProvider)();
    if (bytes == null || !mounted) return;
    widget.beforeChange?.call();
    setState(() => _busy = true);
    try {
      await ref.read(photoServiceProvider).addPhoto(widget.item.id, bytes);
    } on PhotoFormatException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.photoNotPicture)));
    } on PhotoTooBigException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.photoTooManyPixels)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    widget.beforeChange?.call();
    await ref.read(photoServiceProvider).removePhoto(widget.item.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final skin = ListsSkinScope.of(context);
    final theme = Theme.of(context);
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
    final quota = ref.watch(photoQuotaProvider).value;
    final photoId = widget.item.photoId;
    if (photoId == null && quota == null && !_busy) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: skin.panel(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (photoId != null)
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
            if (_busy) ...[
              const SizedBox(height: Spacing.md),
              // Still, not spinning: it takes a second or two.
              Text(
                l10n.photoAdding,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
            const SizedBox(height: Spacing.sm),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Spacing.sm,
              children: [
                if (quota != null)
                  TextButton.icon(
                    onPressed: _busy ? null : _add,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(
                      photoId == null ? l10n.photoAdd : l10n.photoChange,
                    ),
                  ),
                if (photoId != null)
                  TextButton.icon(
                    onPressed: _busy ? null : _remove,
                    icon: const Icon(Icons.hide_image_outlined),
                    label: Text(l10n.photoRemove),
                  ),
              ],
            ),
            if (quota != null)
              Text(
                l10n.photoSpace(
                  _megabytes(context, quota.usedBytes),
                  _megabytes(context, quota.quotaBytes),
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _megabytes(BuildContext context, int bytes) {
    // A few KB read as 0.1 MB, not as nothing used.
    final mb = bytes == 0 ? 0.0 : math.max(bytes / (1024 * 1024), 0.1);
    final format = NumberFormat(
      mb >= 10 || mb == 0 ? '0' : '0.#',
      Localizations.localeOf(context).toLanguageTag(),
    );
    return context.l10n.photoMegabytes(format.format(mb));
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
