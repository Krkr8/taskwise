import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise/photos/photo_codec.dart';

Uint8List _png(int width, int height) => img.encodePng(
  img.Image(width: width, height: height)..clear(img.ColorRgb8(200, 30, 60)),
);

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

void main() {
  group('shrinkPhoto', () {
    test('a big photo becomes a 600 px wide JPEG of a poster\'s size, '
        'with a 120 px thumbnail', () async {
      final out = await shrinkPhoto(_png(2000, 3000));
      final decoded = img.decodeJpg(out.photo)!;
      expect((decoded.width, decoded.height), (600, 900));
      expect(out.photo.length, lessThanOrEqualTo(photoTargetBytes));
      // A JPEG starts with FF D8.
      expect(out.photo.take(2), [0xFF, 0xD8]);
      final thumb = img.decodeJpg(out.thumb)!;
      expect((thumb.width, thumb.height), (120, 180));
      expect(out.thumb.length, lessThan(8 * 1024));
    });

    test('a detailed photo is made smaller until it fits the target', () async {
      final noisy = img.Image(width: 600, height: 900);
      final random = Random(7);
      for (final pixel in noisy) {
        final v = 100 + random.nextInt(60);
        pixel.setRgb(v, v + random.nextInt(30), 255 - v);
      }
      // At the first quality it's too big...
      expect(
        img.encodeJpg(noisy, quality: 82).length,
        greaterThan(photoTargetBytes),
      );
      // ... so it's made again at a lower one.
      final out = await shrinkPhoto(img.encodePng(noisy));
      expect(out.photo.length, lessThanOrEqualTo(photoTargetBytes));
    });

    test('a small photo keeps its size', () async {
      final decoded = img.decodeJpg((await shrinkPhoto(_png(300, 200))).photo)!;
      expect((decoded.width, decoded.height), (300, 200));
    });

    test('a very tall one is limited in height too', () async {
      final out = await shrinkPhoto(_png(1000, 10000));
      final decoded = img.decodeJpg(out.photo)!;
      expect(decoded.height, 1800);
      expect(decoded.width, 180);
      expect(img.decodeJpg(out.thumb)!.height, 360);
    });

    test('what isn\'t a picture is refused', () async {
      await expectLater(
        shrinkPhoto(Uint8List.fromList(List.filled(100, 7))),
        throwsA(isA<PhotoFormatException>()),
      );
    });

    test('a picture of more than 52 million pixels is refused before it is '
        'read', () async {
      // A small PNG whose header says 10,000 × 6,000: reading it would take
      // about a quarter of a gigabyte.
      final bytes = _png(10, 10);
      final data = ByteData.sublistView(bytes)
        ..setUint32(16, 10000)
        ..setUint32(20, 6000);
      // The header's checksum covers "IHDR" and its 13 bytes.
      data.setUint32(29, _crc32(bytes.sublist(12, 29)));
      await expectLater(
        shrinkPhoto(bytes),
        throwsA(isA<PhotoTooBigException>()),
      );
    });

    test('photoThumb makes a thumbnail of a stored photo', () async {
      final photo = (await shrinkPhoto(_png(2000, 3000))).photo;
      final thumb = img.decodeJpg(await photoThumb(photo))!;
      expect((thumb.width, thumb.height), (120, 180));
    });
  });

  group('sealed photos', () {
    late Vault vault;
    late Vault other;
    setUpAll(() async {
      vault = (await createVault('a long encryption key')).vault;
      other = (await createVault('another long key')).vault;
    });

    test('a damaged sealed photo never opens, and never crashes', () async {
      final sealed = await vault.sealPhoto('p1', Uint8List.fromList([1, 2, 3]));
      final head = 5 + vault.keyId.length;
      for (final damaged in [
        sealed.sublist(0, head),
        sealed.sublist(0, head + 10),
        sealed.sublist(0, sealed.length - 1),
        Uint8List.fromList([...sealed.sublist(0, head), ...List.filled(40, 0)]),
      ]) {
        await expectLater(
          vault.openPhoto('p1', damaged),
          throwsA(isA<VaultException>()),
        );
      }
      // A header whose key id runs past the end, or isn't text.
      expect(sealedPhotoKey([...'TWP1'.codeUnits, 200, 65]), isNull);
      expect(sealedPhotoKey([...'TWP1'.codeUnits, 2, 0xFF, 0xFE]), isNull);
      expect(sealedPhotoKey([...'TWP1'.codeUnits]), isNull);
    });

    test('a thumbnail and its photo can\'t be swapped', () async {
      final thumb = await vault.sealPhoto(
        photoThumbId('p1'),
        Uint8List.fromList([1, 2, 3]),
      );
      await expectLater(
        vault.openPhoto('p1', thumb),
        throwsA(isA<VaultException>()),
      );
      expect(await vault.openPhoto(photoThumbId('p1'), thumb), [1, 2, 3]);
    });

    test('open what was sealed, with the key id in front', () async {
      final plain = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3, 4, 5]);
      final sealed = await vault.sealPhoto('p1', plain);
      expect(sealedPhotoKey(sealed), vault.keyId);
      expect(sealedPhotoKey(plain), isNull);
      expect(sealed.length, greaterThan(plain.length + 28));
      expect(await vault.openPhoto('p1', sealed), plain);
    });

    test(
      'another key, another photo id or a changed byte don\'t open',
      () async {
        final sealed = await vault.sealPhoto(
          'p1',
          Uint8List.fromList([1, 2, 3]),
        );
        await expectLater(
          other.openPhoto('p1', sealed),
          throwsA(isA<VaultException>()),
        );
        await expectLater(
          vault.openPhoto('p2', sealed),
          throwsA(isA<VaultException>()),
        );
        final changed = Uint8List.fromList(sealed)..[sealed.length - 1] ^= 1;
        await expectLater(
          vault.openPhoto('p1', changed),
          throwsA(isA<VaultException>()),
        );
      },
    );
  });
}
