import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/database/providers.dart';

class QuestionFormPage extends ConsumerStatefulWidget {
  final int bankId;
  const QuestionFormPage({required this.bankId, super.key});

  @override
  ConsumerState<QuestionFormPage> createState() => _QuestionFormPageState();
}

class _QuestionFormPageState extends ConsumerState<QuestionFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _stemCtrl = TextEditingController();
  final _explanationCtrl = TextEditingController();
  final List<TextEditingController> _optionCtrls = List.generate(
    4,
    (_) => TextEditingController(),
  );
  String _type = 'single';
  final Set<int> _answer = {};

  @override
  void dispose() {
    _stemCtrl.dispose();
    _explanationCtrl.dispose();
    for (final c in _optionCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final letters = ['A', 'B', 'C', 'D'];
    return Scaffold(
      appBar: AppBar(title: const Text('手动添加题目')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'single', label: Text('单选')),
                ButtonSegment(value: 'multiple', label: Text('多选')),
              ],
              selected: {_type},
              onSelectionChanged: (s) {
                setState(() {
                  _type = s.first;
                  if (_type == 'single' && _answer.length > 1) {
                    _answer.clear();
                  }
                });
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _stemCtrl,
              decoration: const InputDecoration(
                labelText: '题干',
                border: OutlineInputBorder(),
              ),
              minLines: 2,
              maxLines: 4,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请输入题干' : null,
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < letters.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  controller: _optionCtrls[i],
                  decoration: InputDecoration(
                    labelText: '${letters[i]}. 选项',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '请输入选项' : null,
                ),
              ),
            const SizedBox(height: 8),
            Text('正确答案', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: letters.map((l) {
                final idx = letters.indexOf(l);
                final selected = _answer.contains(idx);
                return FilterChip(
                  label: Text(l),
                  selected: selected,
                  onSelected: (s) => setState(() {
                    if (_type == 'single') {
                      _answer
                        ..clear()
                        ..add(idx);
                    } else {
                      if (s) {
                        _answer.add(idx);
                      } else {
                        _answer.remove(idx);
                      }
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _explanationCtrl,
              decoration: const InputDecoration(
                labelText: '解析（可选）',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.save_outlined),
              label: const Text('保存题目'),
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_answer.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请至少选择一个正确答案')),
      );
      return;
    }
    final sorted = _answer.toList()..sort();
    final letters = sorted.map((i) => String.fromCharCode(0x41 + i)).join();
    final options = List.generate(
      4,
      (i) => '${String.fromCharCode(0x41 + i)}. ${_optionCtrls[i].text.trim()}',
    );
    final db = ref.read(databaseProvider);
    final count = await db
        .watchQuestions(widget.bankId)
        .first;
    await db.insertQuestion(QuestionsCompanion.insert(
      bankId: widget.bankId,
      type: _type,
      stem: _stemCtrl.text.trim(),
      options: _encode(options),
      answer: letters,
      explanation: Value(_explanationCtrl.text.trim().isEmpty
          ? null
          : _explanationCtrl.text.trim()),
      position: Value(count.length),
    ));
    if (!mounted) return;
    context.pop();
  }
}

String _encode(List<String> options) {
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
