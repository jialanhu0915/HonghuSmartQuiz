import 'package:flutter_test/flutter_test.dart';
import 'package:honghusmartquiz/core/parsing/types.dart';

void main() {
  group('decodeOptions', () {
    test('空数组', () {
      expect(decodeOptions('[]'), isEmpty);
    });

    test('三个简单选项', () {
      final result = decodeOptions('["A. 苹果","B. 香蕉","C. 葡萄"]');
      expect(result, ['A. 苹果', 'B. 香蕉', 'C. 葡萄']);
    });

    test('包含转义引号', () {
      final result =
          decodeOptions(r'["A. 引用\"x\"","B. \\反斜杠"]');
      expect(result, ['A. 引用"x"', 'B. \\反斜杠']);
    });

    test('JSON 转义 \\\\n 还原为换行', () {
      final result = decodeOptions(r'["A. 第一行\n第二行","B. ok"]');
      expect(result, hasLength(2));
      expect(result[0], 'A. 第一行\n第二行');
      expect(result[1], 'B. ok');
    });

    test('malformed 输入容错', () {
      expect(decodeOptions('not json'), isEmpty);
      expect(decodeOptions(''), isEmpty);
      expect(decodeOptions('[unterminated'), isEmpty);
    });
  });

  group('QuestionKind 与字符串互转', () {
    test('kindFromString', () {
      expect(kindFromString('multiple'), QuestionKind.multiple);
      expect(kindFromString('single'), QuestionKind.single);
      expect(kindFromString('other'), QuestionKind.single); // 默认单选
    });

    test('kindToString', () {
      expect(kindToString(QuestionKind.multiple), 'multiple');
      expect(kindToString(QuestionKind.single), 'single');
    });
  });
}
