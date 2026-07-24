import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/database/providers.dart';
import '../../core/parsing/docx_text_extractor.dart';
import '../../core/parsing/question_parser.dart';
import '../../core/parsing/types.dart';

class ImportPreviewPage extends ConsumerStatefulWidget {
  final int bankId;
  const ImportPreviewPage({required this.bankId, super.key});

  @override
  ConsumerState<ImportPreviewPage> createState() => _ImportPreviewPageState();
}

class _ImportPreviewPageState extends ConsumerState<ImportPreviewPage> {
  ParseResult? _result;
  String? _sourceName;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pickAndParse());
  }

  Future<void> _pickAndParse() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final XFile? picked = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Word 文档', extensions: ['docx']),
        ],
      );
      if (picked == null) {
        setState(() {
          _busy = false;
        });
        return;
      }
      final text = await DocxTextExtractor.extractBytes(picked.readAsBytes());
      final result = QuestionParser.parse(text);
      setState(() {
        _result = result;
        _sourceName = picked.name;
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('导入预览'),
        actions: [
          IconButton(
            tooltip: '重新选择',
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : _pickAndParse,
          ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: _result == null || _busy || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: Text('确认导入 ${_result!.questions.length} 题'),
                  onPressed:
                      _result!.questions.isEmpty ? null : _confirmImport,
                ),
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text('解析失败：$_error'));
    if (_result == null) {
      return const Center(child: Text('请选择一个 .docx 文件'));
    }
    final r = _result!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_sourceName != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: Text(_sourceName!),
            subtitle: Text('共识别 ${r.questions.length} 题'),
          ),
        if (r.warnings.isNotEmpty) ...[
          const _SectionHeader('警告', icon: Icons.warning_amber_outlined),
          for (final w in r.warnings)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('• $w', style: const TextStyle(color: Colors.orange)),
            ),
          const SizedBox(height: 12),
        ],
        if (r.unrecognized.isNotEmpty) ...[
          const _SectionHeader('未识别段落（不会入库）',
              icon: Icons.help_outline),
          for (final u in r.unrecognized)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text('• $u',
                  style: const TextStyle(color: Colors.grey)),
            ),
          const SizedBox(height: 12),
        ],
        const _SectionHeader('题目录入预览', icon: Icons.list_alt_outlined),
        for (var i = 0; i < r.questions.length; i++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(child: Text('${i + 1}')),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text(
                          r.questions[i].kind == QuestionKind.multiple
                              ? '多选'
                              : '单选',
                        ),
                      ),
                      const Spacer(),
                      Text('答案 ${r.questions[i].answer}',
                          style: TextStyle(
                              color:
                                  Theme.of(context).colorScheme.primary)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(stripEmbeddedAnswer(r.questions[i].stem)),
                  const SizedBox(height: 8),
                  for (final opt in r.questions[i].options)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(opt),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _confirmImport() async {
    final db = ref.read(databaseProvider);
    final existing = await db.watchQuestions(widget.bankId).first;
    final base = existing.length;
    final rows = <QuestionsCompanion>[];
    for (var i = 0; i < _result!.questions.length; i++) {
      rows.add(_result!.questions[i].toCompanion(widget.bankId, base + i));
    }
    await db.insertQuestions(rows);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已导入 ${rows.length} 题')),
    );
    context.pop();
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  const _SectionHeader(this.title, {required this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 8),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}
