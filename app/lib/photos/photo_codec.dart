import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Photos are stored this wide at most (a poster on a phone's screen).
const photoWidth = 600;

/// ... and at most this tall (a strip's or a scan's photo).
const photoMaxHeight = 1800;

/// A picked file that isn't a picture the app can read.
class PhotoFormatException implements Exception {
  const PhotoFormatException();

  @override
  String toString() => 'PhotoFormatException';
}

/// [picked] (JPEG, PNG, WebP, GIF, BMP or TIFF) as a JPEG of at most
/// [photoWidth] × [photoMaxHeight], turned upright: about 50 to 150 KB.
/// Off the main thread where there's more than one.
Future<Uint8List> shrinkPhoto(Uint8List picked) async {
  final out = await compute(_shrink, picked);
  if (out == null) throw const PhotoFormatException();
  return out;
}

Uint8List? _shrink(Uint8List picked) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(picked);
  } on Object {
    return null;
  }
  if (decoded == null) return null;
  final upright = img.bakeOrientation(decoded);
  final scale = [
    1.0,
    photoWidth / upright.width,
    photoMaxHeight / upright.height,
  ].reduce((a, b) => a < b ? a : b);
  final sized = scale < 1
      ? img.copyResize(
          upright,
          width: (upright.width * scale).round().clamp(1, photoWidth),
          height: (upright.height * scale).round().clamp(1, photoMaxHeight),
          interpolation: img.Interpolation.average,
        )
      : upright;
  return img.encodeJpg(sized, quality: 82);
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
