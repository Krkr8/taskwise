import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'photo_codec.dart';

// Reading and writing pictures (photo_codec.dart loads this deferred: the
// `image` package is a big part of the web app's code, and only photos
// need it).

/// The qualities tried, best first; the last one is kept even if it's
/// still bigger than [photoTargetBytes].
const _qualities = [82, 74, 66, 58, 50];

/// [picked] made into a photo and its thumbnail (see `shrinkPhoto`):
/// (photo, thumbnail, too big).
(Uint8List?, Uint8List?, bool) shrinkPicked(Uint8List picked) {
  final img.Image? decoded;
  try {
    final decoder = img.findDecoderForData(picked);
    final info = decoder?.startDecode(picked);
    if (decoder == null || info == null) return (null, null, false);
    if (info.width * info.height > maxPickedPixels) return (null, null, true);
    // Only the first frame of an animation.
    decoded = decoder.decode(picked, frame: 0);
  } on Object {
    return (null, null, false);
  }
  if (decoded == null) return (null, null, false);
  final photo = _fit(img.bakeOrientation(decoded), photoWidth, photoMaxHeight);
  var bytes = Uint8List(0);
  for (final quality in _qualities) {
    bytes = img.encodeJpg(photo, quality: quality);
    if (bytes.length <= photoTargetBytes) break;
  }
  // Still too big at the lowest quality (a very detailed picture): smaller,
  // down to half the size.
  var smaller = photo;
  while (bytes.length > photoTargetBytes && smaller.width > photo.width ~/ 2) {
    smaller = _fit(
      smaller,
      (smaller.width * 0.85).floor(),
      (smaller.height * 0.85).floor(),
    );
    bytes = img.encodeJpg(smaller, quality: _qualities.last);
  }
  return (bytes, _encodeThumb(photo), false);
}

/// A thumbnail of [photo] (see `photoThumb`); null if it isn't a picture.
Uint8List? thumbOf(Uint8List photo) {
  try {
    final decoded = img.decodeImage(photo);
    return decoded == null ? null : _encodeThumb(decoded);
  } on Object {
    return null;
  }
}

Uint8List _encodeThumb(img.Image photo) =>
    img.encodeJpg(_fit(photo, thumbWidth, thumbMaxHeight), quality: 70);

/// [image] made smaller (never bigger) to fit [width] × [height].
img.Image _fit(img.Image image, int width, int height) {
  final scale = [
    1.0,
    width / image.width,
    height / image.height,
  ].reduce((a, b) => a < b ? a : b);
  if (scale >= 1) return image;
  return img.copyResize(
    image,
    width: (image.width * scale).round().clamp(1, width),
    height: (image.height * scale).round().clamp(1, height),
    interpolation: img.Interpolation.average,
  );
}
