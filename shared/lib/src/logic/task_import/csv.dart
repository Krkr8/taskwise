/// Reads comma-separated text (RFC 4180): cells in quotes may hold commas,
/// line breaks and doubled quotes. A file that a spreadsheet saved with
/// semicolons or tabs is read too. Empty lines are left out.
List<List<String>> readCsv(String text) {
  final separator = _separatorOf(text);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;

  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.any((value) => value.isNotEmpty)) rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        cell.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' && cell.isEmpty) {
      quoted = true;
    } else if (char == separator) {
      endCell();
    } else if (char == '\n') {
      endRow();
    } else if (char != '\r') {
      cell.write(char);
    }
  }
  endRow();
  return rows;
}

/// The separator the first line uses most.
String _separatorOf(String text) {
  final first = text.trimLeft().split('\n').first;
  int count(String separator) => separator.allMatches(first).length;
  return const [',', ';', '\t'].reduce((a, b) => count(b) > count(a) ? b : a);
}
