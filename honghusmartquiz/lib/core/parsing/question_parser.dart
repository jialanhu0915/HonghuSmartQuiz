import 'types.dart';

/// 把从 .docx 抽取的纯文本解析为 QuestionDraft。
///
/// 识别的文本形态（大小写、空格均宽松）：
///
/// ```
/// 1. 题干内容
/// A. 选项一
/// B. 选项二
/// C. 选项三
/// D. 选项四
/// 答案：A
/// （解析：… 可选）
///
/// 2. …
/// ```
///
/// 解析失败或不确定的部分以警告形式收集，**不静默丢弃**。
class QuestionParser {
  static final _stemStart = RegExp(r'^\s*(?:题目)?\s*(\d+)\s*[\.、]\s*(.+)$');
  // 选项起始：字母 A-J 后面接三类之一
  //   - 显式分隔符 . ) 、 ． : ：
  //   - 一个以上空白
  //   - 直接是 CJK / 全角字符 / 数字（没有分隔符但选项内容立刻开始，如 docx 展平结果）
  // 避免误匹配：后接 ASCII 字母不算（如 "Apple"、"AI"）
  static final _optionStart =
      RegExp(r'^\s*([A-J])(?:[\.\)、．:：]\s*|\s+|(?=[^\x00-\x7F]))\s*(.+)$');
  static final _answerLine =
      RegExp(r'^\s*(?:【)?\s*答案\s*(?:】|:|：)\s*(.+?)\s*(?:】)?\s*$', caseSensitive: false);
  static final _explanationLine =
      RegExp(r'^\s*(?:【)?\s*(?:解析|解释|说明)\s*(?:】|:|：)\s*(.+?)\s*$');
  // 答案嵌入题干任意位置（不只是末尾）
  // "...课程以（ D ）为主线" 与 "...弄清楚？（   AD  ）" 都通过。
  static final _embeddedAnswer =
      RegExp(r'[（(]\s*([A-J]{1,5})\s*[）)]');

  static ParseResult parse(String rawText) {
    final rawLines = rawText.split(RegExp(r'\r?\n'));
    // 把行内多个选项拆成多行（例如 "A xxx ... B yyy"）
    final lines = <String>[];
    for (final raw in rawLines) {
      lines.addAll(_splitInlineOptions(raw));
    }
    final drafts = <QuestionDraft>[];
    final warnings = <String>[];
    final unrecognized = <String>[];

    QuestionDraft? current;
    bool seenOptions = false;
    bool seenAnswer = false;

    void commitCurrent() {
      final initial = current;
      if (initial == null) return;
      var q = initial;
      // 没有独立「答案：X」行但题干里有（X）/（XYZ）时，取最后一个作为答案
      if (q.answer.isEmpty && q.options.isNotEmpty) {
        final matches = _embeddedAnswer.allMatches(q.stem).toList();
        if (matches.isNotEmpty) {
          final last = matches.last;
          final letters = last.group(1)!.toUpperCase();
          if (letters.isNotEmpty) {
            final kind = letters.length > 1
                ? QuestionKind.multiple
                : QuestionKind.single;
            q = _copyWithAnswer(q, letters, kind);
          }
        }
      }
      if (q.options.isEmpty) {
        warnings.add('题号未识别选项：${q.stem.split("\n").first}');
      } else if (q.answer.isEmpty) {
        warnings.add('题号未识别答案：${q.stem.split("\n").first}');
      } else {
        drafts.add(q);
      }
      current = null;
      seenOptions = false;
      seenAnswer = false;
    }

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) {
        continue;
      }

      final stemMatch = _stemStart.firstMatch(line);
      if (stemMatch != null) {
        commitCurrent();
        current = QuestionDraft(
          kind: QuestionKind.single,
          stem: stemMatch.group(2)!.trim(),
          options: const [],
          answer: '',
        );
        seenOptions = false;
        seenAnswer = false;
        continue;
      }

      final prev = current;
      if (prev == null) {
        unrecognized.add(line);
        continue;
      }

      // 引入局部非空别名。每条分支改动 `next` 后回写到 `current`。
      var next = prev;

      final optionMatch = _optionStart.firstMatch(line);
      if (optionMatch != null) {
        seenOptions = true;
        final letter = optionMatch.group(1)!;
        final body = optionMatch.group(2)!.trim();
        next = _copyWithOption(next, letter, body);
        current = next;
        continue;
      }

      final answerMatch = _answerLine.firstMatch(line);
      if (answerMatch != null) {
        seenAnswer = true;
        final raw2 =
            answerMatch.group(1)!.toUpperCase().replaceAll(RegExp(r'\s+'), '');
        final letters = raw2.replaceAll(RegExp(r'[^A-J]'), '');
        final kind =
            letters.length > 1 ? QuestionKind.multiple : QuestionKind.single;
        next = _copyWithAnswer(next, letters, kind);
        current = next;
        continue;
      }

      final explanationMatch = _explanationLine.firstMatch(line);
      if (explanationMatch != null && seenAnswer) {
        next = _copyWithExplanation(next, explanationMatch.group(1)!.trim());
        current = next;
        continue;
      }

      if (!seenOptions) {
        // 还没出现选项：作为题干续行
        next = _copyWithStem(next, '${next.stem}\n$line');
        current = next;
        continue;
      }

      if (!seenAnswer && next.options.isNotEmpty) {
        // 选项区之后、答案之前：作为上一个选项的续行
        next = _copyWithOptionTail(next, next.options.last, line);
        current = next;
        continue;
      }

      unrecognized.add(line);
    }

    commitCurrent();
    return ParseResult(
      questions: drafts,
      warnings: warnings,
      unrecognized: unrecognized,
    );
  }

  static QuestionDraft _copyWithOption(
    QuestionDraft q,
    String letter,
    String body,
  ) {
    final next = List<String>.from(q.options)..add('$letter. $body');
    return QuestionDraft(
      kind: q.kind,
      stem: q.stem,
      options: next,
      answer: q.answer,
      explanation: q.explanation,
    );
  }

  static QuestionDraft _copyWithOptionTail(
    QuestionDraft q,
    String last,
    String tail,
  ) {
    final opts = List<String>.from(q.options);
    final idx = opts.lastIndexOf(last);
    if (idx >= 0) {
      opts[idx] = '${opts[idx]} $tail';
    }
    return QuestionDraft(
      kind: q.kind,
      stem: q.stem,
      options: opts,
      answer: q.answer,
      explanation: q.explanation,
    );
  }

  static QuestionDraft _copyWithAnswer(
    QuestionDraft q,
    String letters,
    QuestionKind kind,
  ) {
    return QuestionDraft(
      kind: kind,
      stem: q.stem,
      options: q.options,
      answer: letters,
      explanation: q.explanation,
    );
  }

  static QuestionDraft _copyWithExplanation(QuestionDraft q, String text) {
    return QuestionDraft(
      kind: q.kind,
      stem: q.stem,
      options: q.options,
      answer: q.answer,
      explanation: text,
    );
  }

  static QuestionDraft _copyWithStem(QuestionDraft q, String text) {
    return QuestionDraft(
      kind: q.kind,
      stem: text,
      options: q.options,
      answer: q.answer,
      explanation: q.explanation,
    );
  }

  /// 把行内多个选项切成多行，例如：
  /// "A 马克思主义理论               B 中国特色社会主义理论"
  /// → ["A 马克思主义理论", "B 中国特色社会主义理论"]
  ///
  /// 安全规则：
  /// - 括号内的字母不切（如题干末尾的 `(D)` 不能误切）
  /// - 字母后面只接右括号 + 可选空白也不切
  /// - 字母后直接接 CJK / 数字 / 标点都视为合法选项起点
  /// - 仅在后接 ASCII 字母时视为同一单词，不切（如 "AI" 不切）
  /// - 没发现多个切点时返回原行
  static List<String> _splitInlineOptions(String raw) {
    final line = raw.trim();
    if (line.isEmpty) return [raw];

    const leftParens = {0x28 /* ( */, 0xFF08 /* （ */};
    const rightParens = {0x29 /* ) */, 0xFF09 /* ） */};
    const separators = {
      0x2E, // .
      0x29, // )
      0x3001, // 、
      0xFF0E, // ．
      0x3A, // :
      0xFF1A, // ：
      0x20, // ' '
      0x09, // \t
      0x0A, // \n
      0x0D, // \r
      0xA0, // NBSP
      0x3000, // 全角空格
    };

    bool isAsciiLetter(int c) =>
        (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

    final splitPoints = <int>[];
    var parenDepth = 0;

    for (var i = 0; i < line.length; i++) {
      final c = line.codeUnitAt(i);

      if (leftParens.contains(c)) {
        parenDepth++;
        continue;
      }
      if (rightParens.contains(c)) {
        if (parenDepth > 0) parenDepth--;
        continue;
      }
      if (parenDepth > 0) continue;
      // 只考虑 A-J 作为选项起点
      if (c < 0x41 || c > 0x4A) continue;

      // 前一个字符必须是行首或空白类分隔符
      final precededByStart = i == 0;
      final precededBySpace =
          i > 0 && separators.contains(line.codeUnitAt(i - 1));
      if (!precededByStart && !precededBySpace) continue;

      // 必须有下一个字符
      if (i + 1 >= line.length) continue;

      // 后跟 ASCII 字母 → 视为同一单词（如 "AI"），不切
      if (isAsciiLetter(line.codeUnitAt(i + 1))) continue;

      // 向后跳过空白，看下一个非空白是否为右括号
      var j = i + 1;
      while (j < line.length && separators.contains(line.codeUnitAt(j))) {
        j++;
      }
      if (j < line.length && rightParens.contains(line.codeUnitAt(j))) {
        continue;
      }

      splitPoints.add(i);
    }

    if (splitPoints.length <= 1) return [raw];

    final out = <String>[];
    for (var i = 0; i < splitPoints.length; i++) {
      final start = splitPoints[i];
      final end =
          i + 1 < splitPoints.length ? splitPoints[i + 1] : line.length;
      if (start < end) {
        out.add(line.substring(start, end));
      }
    }
    return out;
  }
}
