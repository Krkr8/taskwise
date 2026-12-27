/// Makes [text] ready to compare: lower case, and one spelling for the
/// Arabic letters people write in more than one way.
///
/// Arabic keyboards and habits differ: "أحمد" and "احمد", "مدرسة" and
/// "مدرسه", "على" and "علي". Vowel marks and the stretching line (ـ) go, and
/// Arabic and Persian digits become 0-9, so "٥" and "5" are the same.
String foldText(String text) {
  final lower = text.toLowerCase();
  if (!_arabic.hasMatch(lower)) return lower;
  final out = StringBuffer();
  for (final unit in lower.codeUnits) {
    switch (unit) {
      // أ إ آ ٱ
      case 0x0623 || 0x0625 || 0x0622 || 0x0671:
        out.writeCharCode(0x0627); // ا
      // ى, and the Persian ی
      case 0x0649 || 0x06CC:
        out.writeCharCode(0x064A); // ي
      case 0x0629: // ة
        out.writeCharCode(0x0647); // ه
      case 0x0624: // ؤ
        out.writeCharCode(0x0648); // و
      case 0x0626: // ئ
        out.writeCharCode(0x064A); // ي
      case 0x06A9: // the Persian ک
        out.writeCharCode(0x0643); // ك
      // The stretching line, vowel marks and the small alef.
      case 0x0640 || >= 0x064B && <= 0x065F || 0x0670:
        break;
      case >= 0x0660 && <= 0x0669:
        out.writeCharCode(0x30 + unit - 0x0660);
      case >= 0x06F0 && <= 0x06F9:
        out.writeCharCode(0x30 + unit - 0x06F0);
      default:
        out.writeCharCode(unit);
    }
  }
  return out.toString();
}

final _arabic = RegExp('[\u0600-\u06FF]');
