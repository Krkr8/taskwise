import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Photos are stored this wide at most (a poster on a phone's screen).
const photoWidth = 600;

/// ... and at most this tall (a strip's or a scan's photo).
const photoMaxHeight = 1800;

/// A photo is made again at a lower quality until it's this small.
const photoTargetBytes = 80 * 1024;

/// The qualities tried, best first; the last one is kept even if it's
/// still bigger than [photoTargetBytes].
const _qualities = [82, 74, 66, 58, 50];

/// Thumbnails (list rows) are this wide at most: 40 px at 3× ...
const thumbWidth = 120;

/// ... and at most this tall.
const thumbMaxHeight = 360;

/// Pictures with more pixels than this aren't read: reading takes 3 or 4
/// bytes a pixel, so 52 million is about 200 MB (enough for a 50 MP
/// camera's photo).
const maxPickedPixels = 52 * 1000 * 1000;

/// A picked file that isn't a picture the app can read.
class PhotoFormatException implements Exception {
  const PhotoFormatException();

  @override
  String toString() => 'PhotoFormatException';
}

/// A picture with more than [maxPickedPixels] pixels.
class PhotoTooBigException implements Exception {
  const PhotoTooBigException();

  @override
  String toString() => 'PhotoTooBigException';
}

/// A photo as it's stored: the photo and its thumbnail, both JPEG.
typedef ShrunkPhoto = ({Uint8List photo, Uint8List thumb});

/// Where a photo's thumbnail is kept, here and on the server.
String photoThumbId(String photoId) => '$photoId.t';

/// [picked] (JPEG, PNG, WebP, GIF, BMP or TIFF) as a JPEG of at most
/// [photoWidth] × [photoMaxHeight] and [photoTargetBytes] where it can be,
/// turned upright, with its thumbnail. Off the main thread where there's
/// more than one.
Future<ShrunkPhoto> shrinkPhoto(Uint8List picked) async {
  final out = await compute(_shrink, picked);
  return switch (out) {
    (final photo?, final thumb?, _) => (photo: photo, thumb: thumb),
    (_, _, true) => throw const PhotoTooBigException(),
    _ => throw const PhotoFormatException(),
  };
}

/// A thumbnail of a stored [photo] (one stored without its thumbnail).
Future<Uint8List> photoThumb(Uint8List photo) async {
  final out = await compute(_thumbOf, photo);
  if (out == null) throw const PhotoFormatException();
  return out;
}

/// (photo, thumbnail, too big).
(Uint8List?, Uint8List?, bool) _shrink(Uint8List picked) {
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

Uint8List? _thumbOf(Uint8List photo) {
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

/// The first bytes of a sealed photo: `TWP1`, the key id's length, the key id.
final sealedPhotoMagic = ascii.encode('TWP1');

/// The key id a sealed photo names, or null for a plain one.
String? sealedPhotoKey(List<int> bytes) {
  if (bytes.length < 5) return null;
  for (var i = 0; i < 4; i++) {
    if (bytes[i] != sealedPhotoMagic[i]) return null;
  }
  final length = bytes[4];
  if (bytes.length < 5 + length) return null;
  try {
    return ascii.decode(bytes.sublist(5, 5 + length));
  } on FormatException {
    return null;
  }
}
