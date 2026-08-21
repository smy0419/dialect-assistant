import 'package:dialectassistant/services/asr_stream.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assembles append and replacement ASR segments', () {
    final assembler = AsrResultAssembler();
    assembler.applyDecodedResult({
      'sn': 1,
      'pgs': 'apd',
      'ws': [
        {
          'cw': [
            {'w': '你'},
          ],
        },
        {
          'cw': [
            {'w': '弄啥'},
          ],
        },
      ],
    });
    expect(assembler.text, '你弄啥');
    assembler.applyDecodedResult({
      'sn': 2,
      'pgs': 'rpl',
      'rg': [1, 1],
      'ws': [
        {
          'cw': [
            {'w': '你在做什么'},
          ],
        },
      ],
    });
    expect(assembler.text, '你在做什么');
  });
}
