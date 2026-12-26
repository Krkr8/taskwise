import 'package:taskwise_shared/taskwise_shared.dart';
import 'package:test/test.dart';

void main() {
  test('one spelling for the letters Arabic is written with', () {
    for (final (a, b) in [
      ('أحمد', 'احمد'),
      ('إجازة', 'اجازه'),
      ('آخر', 'اخر'),
      ('على', 'علي'),
      ('مسؤول', 'مسوول'),
      ('قائمة', 'قايمه'),
      ('مُدَرِّسَة', 'مدرسة'),
      ('غدًا', 'غدا'),
      ('مـــوعد', 'موعد'),
      ('کتاب', 'كتاب'),
      ('٥:٣٠', '5:30'),
      ('۵', '5'),
    ]) {
      expect(foldText(a), foldText(b), reason: '$a and $b');
    }
  });

  test('other letters stay different', () {
    expect(foldText('كلب'), isNot(foldText('قلب')));
    expect(foldText('سماء'), isNot(foldText('سما')));
  });

  test('other text only gets lower case', () {
    expect(foldText('Buy MILK, 5 €'), 'buy milk, 5 €');
    expect(foldText(''), '');
  });
}
