import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// 从 .docx 中抽取可见文本。
///
/// .docx 实质上是 zip 包，里面的 `word/document.xml` 是正文 XML，
/// 文本段落落在 `<w:p>` 里的 `<w:t>`。这里只关心文本内容，
/// 忽略样式、表格、图片和公式。
class DocxTextExtractor {
  static Future<String> extract(File file) => extractBytes(file.readAsBytes());

  static Future<String> extractBytes(Future<List<int>> bytesFuture) async {
    final bytes = await bytesFuture;
    return _extractSync(bytes);
  }

  static String _extractSync(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final docEntry = archive.files.firstWhere(
      (e) => e.name == 'word/document.xml',
      orElse: () => throw const FormatException('不是有效的 .docx：缺少 document.xml'),
    );
    final xmlString = utf8.decode(docEntry.content as List<int>);
    final document = XmlDocument.parse(xmlString);
    final buffer = StringBuffer();
    for (final paragraph in document.findAllElements('w:p')) {
      final paraText = _paragraphText(paragraph);
      if (paraText.isNotEmpty) {
        buffer.writeln(paraText);
      }
    }
    return buffer.toString();
  }

  static String _paragraphText(XmlElement paragraph) {
    final sb = StringBuffer();
    for (final t in paragraph.findAllElements('w:t')) {
      sb.write(t.innerText);
    }
    // 段落内 `<w:br>` 表示换行；用空格保留，避免标签粘连
    return sb.toString().trim();
  }
}
