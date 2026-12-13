import 'package:flutter_test/flutter_test.dart';
import 'package:lumiai/ai.dart';
import 'package:lumiai/main.dart';

void main() {
  test('history round trip keeps roles and text', () {
    final msgs = [Msg(true, 'سؤال'), Msg(false, 'جواب'), Msg(true, 'ثاني')];
    final back = decodeHistory(encodeHistory(msgs));
    expect(back.map((m) => m.user), [true, false, true]);
    expect(back.map((m) => m.text), ['سؤال', 'جواب', 'ثاني']);
  });

  test('history drops empty text and caps at 80 messages', () {
    final msgs = [for (var i = 0; i < 100; i++) Msg(i.isEven, 'm$i')];
    msgs.add(Msg(true, ''));
    final back = decodeHistory(encodeHistory(msgs));
    expect(back.length, 80);
    expect(back.last.text, 'm99');
  });

  test('long texts are truncated and bad json gives empty history', () {
    final big = 'x' * 5000;
    final back = decodeHistory(encodeHistory([Msg(false, big)]));
    expect(back.single.text.length, 4000);
    expect(decodeHistory('{not json'), isEmpty);
    expect(decodeHistory(null), isEmpty);
    expect(decodeHistory(''), isEmpty);
  });
}
