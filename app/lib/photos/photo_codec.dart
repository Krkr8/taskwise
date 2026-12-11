import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'photo_image.dart' deferred as image;

/// Photos are stored this wide at most (a poster on a phone's screen).
const photoWidth = 600;

/// ... and at most this tall (a strip's or a scan's photo).
const photoMaxHeight = 1800;

/// A photo is made again at a lower quality until it's this small.
const photoTargetBytes = 80 * 1024;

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

var _imageLoaded = false;

/// Loads the picture code (the `image` package), which the web app
/// downloads only when a photo needs it (M22). Tests call it before their
/// fake clock starts: inside it, a load never completes.
Future<void> preloadPhotoImage() async {
  if (_imageLoaded) return;
  await image.loadLibrary();
  _imageLoaded = true;
}

/// Where a photo's thumbnail is kept, here and on the server.
String photoThumbId(String photoId) => '$photoId.t';

/// [picked] (JPEG, PNG, WebP, GIF, BMP or TIFF) as a JPEG of at most
/// [photoWidth] × [photoMaxHeight] and [photoTargetBytes] where it can be,
/// turned upright, with its thumbnail. Off the main thread where there's
/// more than one.
Future<ShrunkPhoto> shrinkPhoto(Uint8List picked) async {
  await preloadPhotoImage();
  final out = await compute(image.shrinkPicked, picked);
  return switch (out) {
    (final photo?, final thumb?, _) => (photo: photo, thumb: thumb),
    (_, _, true) => throw const PhotoTooBigException(),
    _ => throw const PhotoFormatException(),
  };
}

/// A thumbnail of a stored [photo] (one stored without its thumbnail).
Future<Uint8List> photoThumb(Uint8List photo) async {
  await preloadPhotoImage();
  final out = await compute(image.thumbOf, photo);
  if (out == null) throw const PhotoFormatException();
  return out;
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
