import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:taskwise/encryption/vault.dart';
import 'package:taskwise/photos/photo_codec.dart';

Uint8List _png(int width, int height) => img.encodePng(
  img.Image(width: width, height: height)..clear(img.ColorRgb8(200, 30, 60)),
);

void main() {
  group('shrinkPhoto', () {
    test(
      'a big photo becomes a 600 px wide JPEG of a poster\'s size',
      () async {
        final out = await shrinkPhoto(_png(2000, 3000));
        final decoded = img.decodeJpg(out)!;
        expect((decoded.width, decoded.height), (600, 900));
        expect(out.length, lessThan(150 * 1024));
        // A JPEG starts with FF D8.
        expect(out.take(2), [0xFF, 0xD8]);
      },
    );

    test('a small photo keeps its size', () async {
      final decoded = img.decodeJpg(await shrinkPhoto(_png(300, 200)))!;
      expect((decoded.width, decoded.height), (300, 200));
    });

    test('a very tall one is limited in height too', () async {
      final decoded = img.decodeJpg(await shrinkPhoto(_png(1000, 10000)))!;
      expect(decoded.height, 1800);
      expect(decoded.width, 180);
    });

    test('what isn\'t a picture is refused', () async {
      await expectLater(
        shrinkPhoto(Uint8List.fromList(List.filled(100, 7))),
        throwsA(isA<PhotoFormatException>()),
      );
    });
  });

  group('sealed photos', () {
    late Vault vault;
    late Vault other;
    setUpAll(() async {
      vault = (await createVault('a long encryption key')).vault;
      other = (await createVault('another long key')).vault;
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
