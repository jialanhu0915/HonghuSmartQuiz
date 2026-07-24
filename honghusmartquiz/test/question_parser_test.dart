import 'package:flutter_test/flutter_test.dart';
import 'package:honghusmartquiz/core/parsing/question_parser.dart';
import 'package:honghusmartquiz/core/parsing/types.dart';

void main() {
  group('QuestionParser 基础单选', () {
    test('解析题号 + A-D + 答案', () {
      const input = '''
1. 北京是中国的首都吗？
A. 是
B. 否
C. 不确定
D. 不知道
答案：A
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      final q = r.questions.first;
      expect(q.kind, QuestionKind.single);
      expect(q.stem, '北京是中国的首都吗？');
      expect(q.options, ['A. 是', 'B. 否', 'C. 不确定', 'D. 不知道']);
      expect(q.answer, 'A');
      expect(r.warnings, isEmpty);
    });

    test('题号使用顿号也能识别', () {
      const input = '''
1、中华人民共和国成立于哪一年？
A、1949
B、1950
答案：B
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.answer, 'B');
    });

    test('多行题干会被合并', () {
      const input = '''
1. 这是一道
跨两行的题干
A. 选项一
B. 选项二
答案：A
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.stem, contains('跨两行的题干'));
    });

    test('解析为空文档时返回空结果', () {
      final r = QuestionParser.parse('');
      expect(r.questions, isEmpty);
      expect(r.warnings, isEmpty);
    });
  });

  group('QuestionParser 多选', () {
    test('多个字母的答案自动视为多选', () {
      const input = '''
1. 下列哪些是水果？
A. 苹果
B. 胡萝卜
C. 香蕉
D. 番茄
答案：ACD
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      final q = r.questions.first;
      expect(q.kind, QuestionKind.multiple);
      expect(q.answer, 'ACD');
    });

    test('字母顺序无关（ACD ≡ DAC 应同样识别）', () {
      const input = '''
1. 题
A. 1
B. 2
C. 3
D. 4
答案：DAC
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.answer, 'DAC');
    });
  });

  group('QuestionParser 警告与未识别', () {
    test('缺答案：进入 warnings', () {
      const input = '''
1. 没有答案的题
A. 选项一
B. 选项二
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, isEmpty,
          reason: '缺答案的题不应入库');
      expect(r.warnings.length, 1);
      expect(r.warnings.first, contains('未识别答案'));
    });

    test('缺选项：进入 warnings', () {
      const input = '''
1. 没有选项的题
答案：A
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, isEmpty);
      expect(r.warnings.first, contains('未识别选项'));
    });

    test('未识别段：题干前出现无规律的行', () {
      const input = '''
前言说明：这是一份试卷
1. 题一
A. a
B. b
答案：A
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.unrecognized, contains('前言说明：这是一份试卷'));
    });

    test('多题混合，部分失败部分成功', () {
      const input = '''
1. 题一
A. a
B. b
答案：A

2. 题二（无答案）
A. a
B. b

3. 题三
A. x
B. y
答案：B
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(2));
      expect(r.questions[0].answer, 'A');
      expect(r.questions[1].answer, 'B');
      expect(r.warnings.length, 1);
    });
  });

  group('QuestionParser 解析文本可选部分', () {
    test('解析：字段被识别并写入 explanation', () {
      const input = '''
1. 题
A. a
B. b
答案：A
解析：A 是常识
''';
      final r = QuestionParser.parse(input);
      expect(r.questions.single.explanation, 'A 是常识');
    });
  });

  group('QuestionParser 毛概题库格式', () {
    test('全角点选项分隔符（A．B．C．D．）', () {
      const input = '''
1. 题一
A．选项甲
B．选项乙
C．选项丙
D．选项丁
答案：A
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.options, [
        'A. 选项甲',
        'B. 选项乙',
        'C. 选项丙',
        'D. 选项丁',
      ]);
    });

    test('题干末尾嵌入答案（ D ）且无 答案： 行', () {
      const input = '''
1. "毛泽东思想"课程以（ D ）为主线
A．选项甲
B．选项乙
C．选项丙
D．选项丁
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.answer, 'D');
      expect(r.questions.first.kind, QuestionKind.single);
      expect(r.warnings, isEmpty);
    });

    test('题干末尾嵌入答案（多选）', () {
      const input = '''
1. 下面哪些是水果（ ACD ）
A．苹果
B．胡萝卜
C．香蕉
D．番茄
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.answer, 'ACD');
      expect(r.questions.first.kind, QuestionKind.multiple);
    });

    test('题干嵌入答案后面还跟文本', () {
      // （ D ）后面还有 "为主线" — 右括号不是题干末尾
      const input = '''
1. 课程以（ D ）为主线开展教学
A．选项甲
B．选项乙
C．选项丙
D．选项丁
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.answer, 'D');
    });

    test('题干同时有 答案： 行时优先用独立行', () {
      const input = '''
1. 题目（ X ）
A．a
B．b
答案：B
''';
      final r = QuestionParser.parse(input);
      expect(r.questions.single.answer, 'B');
    });

    test('选项用空格分隔（A xxx）', () {
      const input = '''
1. 题
A 马克思主义理论
B 中国特色社会主义理论
C 毛泽东思想
D 马克思主义中国化时代化
答案：D
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.options, hasLength(4));
      expect(r.questions.first.options[0], contains('马克思主义理论'));
      expect(r.questions.first.options[3], contains('马克思主义中国化时代化'));
    });

    test('同一行两个选项会被自动切分', () {
      const input = '''
1. "毛泽东思想和中国特色社会主义理论体系概论"课程以（ D ）为主线
A 马克思主义理论               B 中国特色社会主义理论
C 毛泽东思想                   D 马克思主义中国化时代化
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.options, hasLength(4));
      expect(r.questions.first.options[0], contains('马克思主义理论'));
      expect(r.questions.first.options[1], contains('中国特色社会主义理论'));
      expect(r.questions.first.options[2], contains('毛泽东思想'));
      expect(r.questions.first.options[3], contains('马克思主义中国化时代化'));
      expect(r.questions.first.answer, 'D');
      expect(r.questions.first.kind, QuestionKind.single);
    });

    test('字母直接接 CJK（无分隔符，无前导空白）也能识别为选项', () {
      // docx 文本抽取后，选项字母紧贴选项正文时（"D马克思主义..."）也能识别
      const input = '''
1. 题干
A选项一
B选项二
C选项三
D选项四
答案：D
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.options, hasLength(4));
      expect(r.questions.first.options[0], contains('选项一'));
      expect(r.questions.first.options[3], contains('选项四'));
    });

    test('毛概真实题例：嵌入多选答案（   AD  ）', () {
      const input = '''
25. 我国社会主义在改革开放前所经历的曲折和失误，归根到底就在于对以下哪个问题没有完全搞清楚？（   AD  ）
A.什么是社会主义
B.党的基本路线问题
C.社会主义发展战略
D. 怎样建设社会主义
E.党的思想路线
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      expect(r.questions.first.options, hasLength(5));
      expect(r.questions.first.answer, 'AD');
      expect(r.questions.first.kind, QuestionKind.multiple);
    });

    test('多选题答案含 E（5 选项 + 三字母答案 BDE）', () {
      const input = '''
1. 下列哪些是毛泽东思想活的灵魂？（ BDE ）
A. 统一战线
B. 实事求是
C. 武装斗争
D. 群众路线
E. 独立自主
''';
      final r = QuestionParser.parse(input);
      expect(r.questions, hasLength(1));
      final q = r.questions.first;
      expect(q.options, hasLength(5));
      expect(q.options[4], contains('独立自主'));
      expect(q.answer, 'BDE');
      expect(q.kind, QuestionKind.multiple);
    });
  });
}
