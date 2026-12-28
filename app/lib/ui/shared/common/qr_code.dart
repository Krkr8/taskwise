import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// [data] as a QR code: always black on white, whatever the theme, so that
/// every camera reads it.
class QrCodeView extends StatefulWidget {
  const QrCodeView(this.data, {super.key, this.size = 240, this.label});

  final String data;
  final double size;

  /// For screen readers.
  final String? label;

  @override
  State<QrCodeView> createState() => _QrCodeViewState();
}

class _QrCodeViewState extends State<QrCodeView> {
  late QrImage _image = _make();

  QrImage _make() => QrImage(
    QrCode(
      payload: QrPayload.fromString(widget.data),
      errorCorrectLevel: QrErrorCorrectLevel.medium,
    ),
  );

  @override
  void didUpdateWidget(QrCodeView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _image = _make();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    image: true,
    child: CustomPaint(
      size: Size.square(widget.size),
      painter: _QrPainter(_image),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  /// White around the code, in modules: the standard asks for four.
  static const _quiet = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final count = image.moduleCount;
    final module = size.width / (count + 2 * _quiet);
    // Without smoothing: it would leave light lines between the modules.
    final black = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (!image.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (col + _quiet) * module,
            (row + _quiet) * module,
            module,
            module,
          ),
          black,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
