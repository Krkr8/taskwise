/// The web links in [text], each once, in the order they appear.
///
/// Only http and https, and `www.` addresses (opened as https). Punctuation
/// after a link belongs to the sentence, and so does a closing bracket that
/// was opened before it.
List<Uri> findLinks(String text) {
  final links = <Uri>{};
  for (final match in _link.allMatches(text)) {
    var link = match[0]!;
    while (link.isNotEmpty) {
      final last = link[link.length - 1];
      final open = _brackets[last];
      if (_trailing.contains(last) ||
          (open != null &&
              last.allMatches(link).length > open.allMatches(link).length)) {
        link = link.substring(0, link.length - 1);
      } else {
        break;
      }
    }
    final uri = Uri.tryParse(
      link.toLowerCase().startsWith('http') ? link : 'https://$link',
    );
    if (uri != null && uri.host.contains(_hostEnd)) links.add(uri);
  }
  return links.toList();
}

/// [link] as short as it can be read: without `https://` and `www.`.
String linkLabel(Uri link) {
  final host = link.host.startsWith('www.')
      ? link.host.substring(4)
      : link.host;
  var rest = link.toString().substring(
    link.toString().indexOf(link.host) + link.host.length,
  );
  if (rest == '/') rest = '';
  try {
    rest = Uri.decodeFull(rest);
  } on Object {
    // Not text once decoded (a FormatException or an ArgumentError): shown as
    // it is.
  }
  return '$host$rest';
}

final _link = RegExp(
  r'(?<![\p{L}\p{N}@/._-])(?:https?://|www\.)[^\s<>"«»]+',
  caseSensitive: false,
  unicode: true,
);

/// A name with a dot, `localhost`, or an address of a computer at home.
final _hostEnd = RegExp(r'[.:]|^localhost$');

const _trailing = '.,;:!?\'*_،؛؟…';
const _brackets = {')': '(', ']': '[', '}': '{'};
