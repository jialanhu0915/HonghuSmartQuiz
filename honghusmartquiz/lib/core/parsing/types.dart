import '../database/app_database.dart';
import 'package:drift/drift.dart';

enum QuestionKind { single, multiple }

QuestionKind kindFromString(String s) =>
    s == 'multiple' ? QuestionKind.multiple : QuestionKind.single;
String kindToString(QuestionKind k) => k == QuestionKind.multiple ? 'multiple' : 'single';

/// 文档解析的中间产物。**不写入数据库**，仅供预览与确认。
class QuestionDraft {
  final QuestionKind kind;
  final String stem;
  final List<String> options; // 例如 ["A. ...", "B. ..."]
  final String answer; // 例如 "A" 或 "ACD"
  final String? explanation;

  const QuestionDraft({
    required this.kind,
    required this.stem,
    required this.options,
    required this.answer,
    this.explanation,
  });

  QuestionsCompanion toCompanion(int bankId, int position) {
    return QuestionsCompanion.insert(
      bankId: bankId,
      type: kindToString(kind),
      stem: stem,
      options: _encodeOptions(options),
      answer: answer,
      explanation: Value(explanation),
      position: Value(position),
    );
  }
}

/// 解析结果。可能包含警告与未识别段。
class ParseResult {
  final List<QuestionDraft> questions;
  final List<String> warnings;
  final List<String> unrecognized;

  const ParseResult({
    required this.questions,
    this.warnings = const [],
    this.unrecognized = const [],
  });
}

String _encodeOptions(List<String> options) {
  // 最朴素的 JSON 字符串字面量编码。不依赖 dart:convert 也能工作。
  final sb = StringBuffer('[');
  for (var i = 0; i < options.length; i++) {
    if (i > 0) sb.write(',');
    sb.write('"');
    sb.write(options[i]
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', ' '));
    sb.write('"');
  }
  sb.write(']');
  return sb.toString();
}

/// 反序列化从数据库读出的 JSON 选项。供预览/练习渲染使用。
List<String> decodeOptions(String json) {
  final trimmed = json.trim();
  if (!trimmed.startsWith('[') || !trimmed.endsWith(']')) return const [];
  final inner = trimmed.substring(1, trimmed.length - 1);
  if (inner.isEmpty) return const [];
  final out = <String>[];
  var i = 0;
  while (i < inner.length) {
    final quote = inner.indexOf('"', i);
    if (quote < 0) break;
    final end = _findStringEnd(inner, quote + 1);
    if (end < 0) break;
    out.add(_unescape(inner.substring(quote + 1, end)));
    i = end + 1;
    final next = inner.indexOf(',', i);
    if (next < 0) break;
    i = next + 1;
  }
  return out;
}

int _findStringEnd(String s, int start) {
  var i = start;
  while (i < s.length) {
    final c = s.codeUnitAt(i);
    if (c == 0x5C /* \ */) {
      i += 2;
      continue;
    }
    if (c == 0x22 /* " */) return i;
    i++;
  }
  return -1;
}

String _unescape(String s) {
  // 逐个 \\X 转义符做 JSON 兼容 unescape。
  // 顺序无关：因为正则一次只匹配一个转义单元。
  return s.replaceAllMapped(RegExp(r'\\(.)'), (m) {
    return switch (m.group(1)) {
      'n' => '\n',
      'r' => '\r',
      't' => '\t',
      '\\' => '\\',
      '"' => '"',
      _ => m.group(0)!, // 未知转义保留原样
    };
  });
}

/// 嵌入答案正则："(X)" / "(XYZ)" / "（ D ）" / "（  AD  ）"。
final _embeddedAnswerRe = RegExp(r'[（(]\s*([A-J]{1,5})\s*[）)]');

/// 把题干里所有 (X) / (XYZ) 形包裹的答案剥掉，避免在练习/预览时泄题。
String stripEmbeddedAnswer(String stem) {
  return stem.replaceAll(_embeddedAnswerRe, '').trim();
}

/// 选项下标（0-based）转答案字母：A、B、…、J。越界返回空串。
String indexToAnswerLetter(int index) {
  if (index < 0 || index > 9) return '';
  return String.fromCharCode(0x41 + index);
}

/// 把选中的选项下标按字母序拼成答案字符串（如 {0,2,4} → "ACE"）。
/// 多选题用 `_isAnswerCorrect` 做 sort 比较，所以顺序无关但这里仍排序以稳定输出。
String encodeAnswerLetters(Iterable<int> indices) {
  final sorted = indices.toList()..sort();
  return String.fromCharCodes(sorted.map((i) => 0x41 + i));
}
