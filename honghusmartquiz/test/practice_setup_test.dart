import 'package:flutter_test/flutter_test.dart';
import 'package:honghusmartquiz/core/database/app_database.dart';
import 'package:honghusmartquiz/features/practice/practice_page.dart';
import 'package:honghusmartquiz/features/practice/practice_setup_sheet.dart';

Question _q(int id, String type) => Question(
      id: id,
      bankId: 1,
      type: type,
      stem: '',
      options: '[]',
      answer: 'A',
      position: id,
    );

void main() {
  group('PracticeConfig.fromQuery', () {
    test('合法值', () {
      final c = PracticeConfig.fromQuery({
        'single': '5',
        'multiple': '3',
        'random': '1',
      });
      expect(c.singleCount, 5);
      expect(c.multipleCount, 3);
      expect(c.random, isTrue);
    });

    test('缺 key 视为 0；random 缺/非 "1" 视为 false', () {
      final c = PracticeConfig.fromQuery({});
      expect(c.singleCount, 0);
      expect(c.multipleCount, 0);
      expect(c.random, isFalse);
    });

    test('负数 / 非法值视为 0', () {
      final c = PracticeConfig.fromQuery({
        'single': '-2',
        'multiple': 'abc',
      });
      expect(c.singleCount, 0);
      expect(c.multipleCount, 0);
    });
  });

  group('pickQuestionOrder', () {
    final all = [
      _q(1, 'single'),
      _q(2, 'single'),
      _q(3, 'single'),
      _q(4, 'multiple'),
      _q(5, 'multiple'),
      _q(6, 'single'),
    ];

    test('顺序模式：单选在前、多选在后，保持 position 升序', () {
      final ids = pickQuestionOrder(
        all,
        const PracticeConfig(
          singleCount: 2,
          multipleCount: 1,
          random: false,
        ),
      );
      // 单选 position 升序 [1,2,3,6]，取前 2 = [1,2]；多选 [4,5]，取前 1 = [4]
      expect(ids, [1, 2, 4]);
    });

    test('count > pool.length 时钳到 pool.length', () {
      final ids = pickQuestionOrder(
        all,
        const PracticeConfig(
          singleCount: 999,
          multipleCount: 999,
          random: false,
        ),
      );
      expect(ids, [1, 2, 3, 6, 4, 5]);
    });

    test('count = 0 时该题型不出现在结果中', () {
      final ids = pickQuestionOrder(
        all,
        const PracticeConfig(
          singleCount: 0,
          multipleCount: 2,
          random: false,
        ),
      );
      expect(ids, [4, 5]);
    });

    test('全题型都 0 → 返回空', () {
      final ids = pickQuestionOrder(
        all,
        const PracticeConfig(
          singleCount: 0,
          multipleCount: 0,
          random: false,
        ),
      );
      expect(ids, isEmpty);
    });

    test('随机模式：结果是池子的子集且大小正确', () {
      final ids = pickQuestionOrder(
        all,
        const PracticeConfig(
          singleCount: 2,
          multipleCount: 1,
          random: true,
        ),
      );
      expect(ids, hasLength(3));
      // 前半是单选子集，后半是多选子集
      expect({1, 2, 3, 6}.containsAll(ids.take(2)), isTrue);
      expect({4, 5}.containsAll(ids.skip(2)), isTrue);
    });
  });
}