import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

void main() {
  List<String> links(String text) => [
    for (final link in findLinks(text)) link.toString(),
  ];

  test('finds links in a text, each once and in order', () {
    expect(
      links(
        'Slides: https://example.com/a?b=1#c\nand www.example.org/x, '
        'again https://example.com/a?b=1#c',
      ),
      ['https://example.com/a?b=1#c', 'https://www.example.org/x'],
    );
    expect(links('الرابط:https://example.com/درس، شكرا').length, 1);
    expect(links('http://localhost:3000/x'), ['http://localhost:3000/x']);
  });

  test('the sentence around a link is not part of it', () {
    expect(links('See https://example.com.'), ['https://example.com']);
    expect(links('(https://example.com/a)'), ['https://example.com/a']);
    expect(links('https://en.wikipedia.org/wiki/Set_(card_game)'), [
      'https://en.wikipedia.org/wiki/Set_(card_game)',
    ]);
    expect(links('[docs](https://example.com/b)'), ['https://example.com/b']);
    expect(links('«https://example.com»؟'), ['https://example.com']);
  });

  test('other things stay text', () {
    for (final text in [
      '',
      'example.com',
      'me@www.example.com',
      'javascript:alert(1)',
      'file:///etc/passwd',
      'https://',
      'https://word',
      'www.',
    ]) {
      expect(links(text), isEmpty, reason: text);
    }
  });

  test('a label is short and readable', () {
    String label(String link) => linkLabel(Uri.parse(link));
    expect(label('https://www.example.com/'), 'example.com');
    expect(label('https://example.com/a?b=1'), 'example.com/a?b=1');
    expect(label('https://example.com/%D8%AF%D8%B1%D8%B3'), 'example.com/درس');
    expect(label('https://example.com/%FF'), 'example.com/%FF');
  });
}
