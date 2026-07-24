import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/database/providers.dart';
import '../../core/parsing/types.dart';
import 'practice_setup_sheet.dart';

class PracticePage extends ConsumerStatefulWidget {
  final int bankId;
  const PracticePage({required this.bankId, super.key});

  @override
  ConsumerState<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends ConsumerState<PracticePage> {
  PracticeSession? _session;
  List<Question> _orderedQuestions = [];
  bool _loading = true;
  String? _error;
  Set<int> _selectedIndices = {}; // 多选题存多个；单选等价于 size==1
  bool _isSubmitting = false; // 防 DB 写入期间连点重复提交
  String? _lastResult; // 'right' or 'wrong'

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final loc = GoRouterState.of(context).uri;
      final qp = loc.queryParameters;
      final db = ref.read(databaseProvider);

      // 1. resume 优先：从「继续上次练习」进来。
      if (qp['resume'] != null) {
        final session = await _findSession(int.parse(qp['resume']!));
        if (session != null) {
          await _loadSession(session);
          setState(() => _loading = false);
          return;
        }
      }

      // 2. 没有 resume：先结束这个题库里所有旧 active session，再开新。
      //    否则旧的 questionOrder 会被复用，新增的题不会进当前练习。
      await db.endActiveSessions(widget.bankId);

      // 3. 拉所有题目
      final allQs = await _allQuestions();
      if (allQs.isEmpty) {
        setState(() {
          _loading = false;
          _error = '这个题库还没有题目';
        });
        return;
      }

      // 4. 解析 setup。带 single/multiple query 视为自选；否则默认全选。
      PracticeConfig? cfg;
      if (qp.containsKey('single') || qp.containsKey('multiple')) {
        cfg = PracticeConfig.fromQuery(qp);
      }

      // 5. 选题（顺序/随机 + 类型筛选 + 上限钳到题库数）
      final ids = cfg == null
          ? allQs.map((qq) => qq.id).toList()
          : pickQuestionOrder(allQs, cfg);
      if (ids.isEmpty) {
        setState(() {
          _loading = false;
          _error = '所选题型在题库中没有题目';
        });
        return;
      }

      // 6. 建 session
      final orderingValue = cfg?.random == true ? 'random' : 'sequential';
      final id = await db.createSession(PracticeSessionsCompanion.insert(
        bankId: widget.bankId,
        questionTypes: jsonEncode(['single', 'multiple']),
        ordering: Value(orderingValue),
        questionOrder: jsonEncode(ids),
      ));
      final created = await _findSession(id);
      await _loadSession(created!);
      setState(() => _loading = false);
    } catch (e) {
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<List<Question>> _allQuestions() async {
    final db = ref.read(databaseProvider);
    return db.watchQuestions(widget.bankId).first;
  }

  Future<PracticeSession?> _findSession(int id) async {
    final db = ref.read(databaseProvider);
    final rows = await (db.select(db.practiceSessions)
          ..where((s) => s.id.equals(id)))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _loadSession(PracticeSession s) async {
    final ids = (jsonDecode(s.questionOrder) as List).cast<int>();
    final db = ref.read(databaseProvider);
    final qs = <Question>[];
    for (final id in ids) {
      final rows = await (db.select(db.questions)..where((q) => q.id.equals(id)))
          .get();
      if (rows.isNotEmpty) qs.add(rows.first);
    }
    setState(() {
      _session = s;
      _orderedQuestions = qs;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
          body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('顺序练习')),
        body: Center(child: Text(_error!)),
      );
    }
    final total = _orderedQuestions.length;
    final idx = _session!.currentIndex;
    if (idx >= total) {
      return _finishedView();
    }
    final q = _orderedQuestions[idx];
    final options = decodeOptions(q.options);
    final isMulti = q.type == 'multiple';

    return Scaffold(
      appBar: AppBar(
        title: Text('${idx + 1} / $total'),
        actions: [
          IconButton(
            tooltip: '退出（保留进度）',
            icon: const Icon(Icons.close),
            onPressed: () => context.go('/${widget.bankId}'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (idx + 1) / total,
            backgroundColor: Colors.transparent,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isMulti ? '多选题' : '单选题',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.primary),
                  ),
                  const SizedBox(height: 8),
                  Text(stripEmbeddedAnswer(q.stem),
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  for (var i = 0; i < options.length; i++)
                    _OptionTile(
                      letter: indexToAnswerLetter(i),
                      text: options[i],
                      selected: _selectedIndices.contains(i),
                      revealedCorrect: _lastResult != null
                          ? q.answer.contains(indexToAnswerLetter(i))
                          : null,
                      onTap: _lastResult != null
                          ? null
                          : () => setState(() {
                                if (isMulti) {
                                  if (_selectedIndices.contains(i)) {
                                    _selectedIndices.remove(i);
                                  } else {
                                    _selectedIndices.add(i);
                                  }
                                } else {
                                  _selectedIndices = {i};
                                }
                              }),
                    ),
                  if (_lastResult != null && q.explanation != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('解析：${q.explanation}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _lastResult == null
                  ? FilledButton(
                      onPressed: (_selectedIndices.isEmpty || _isSubmitting)
                          ? null
                          : _submit,
                      child: const Text('提交'),
                    )
                  : FilledButton(
                      onPressed: _next,
                      child: Text(
                          _session!.currentIndex + 1 >= total ? '查看结果' : '下一题'),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _finishedView() {
    final total = _session!.totalAnswered;
    final right = _session!.correctCount;
    final rate = total == 0 ? 0 : ((right / total) * 100).round();
    return Scaffold(
      appBar: AppBar(title: const Text('练习完成')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('本次完成 ${_orderedQuestions.length} 题',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text('答对 $right / $total 题 · 正确率 $rate%'),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go('/${widget.bankId}'),
              child: const Text('返回题库'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final q = _orderedQuestions[_session!.currentIndex];
      // 把选中的下标按字母序拼成答案字符串（多选题时为多字母）
      final picked = encodeAnswerLetters(_selectedIndices);
      final isRight = _isAnswerCorrect(q.answer, picked);
      final db = ref.read(databaseProvider);

      await db.insertAttempt(QuestionAttemptsCompanion.insert(
        sessionId: _session!.id,
        questionId: q.id,
        userAnswer: picked,
        correct: isRight,
      ));

      // 仅更新计数，currentIndex 在 _next 推进。
      final prev = _session!;
      final updated = PracticeSession(
        id: prev.id,
        bankId: prev.bankId,
        questionTypes: prev.questionTypes,
        ordering: prev.ordering,
        questionOrder: prev.questionOrder,
        currentIndex: prev.currentIndex,
        correctCount: prev.correctCount + (isRight ? 1 : 0),
        totalAnswered: prev.totalAnswered + 1,
        finished: prev.finished,
        startedAt: prev.startedAt,
        updatedAt: DateTime.now(),
      );
      await db.updateSession(PracticeSessionsCompanion(
        id: Value(updated.id),
        bankId: Value(updated.bankId),
        questionTypes: Value(updated.questionTypes),
        ordering: Value(updated.ordering),
        questionOrder: Value(updated.questionOrder),
        currentIndex: Value(updated.currentIndex),
        correctCount: Value(updated.correctCount),
        totalAnswered: Value(updated.totalAnswered),
        finished: Value(updated.finished),
        startedAt: Value(updated.startedAt),
        updatedAt: Value(updated.updatedAt),
      ));

      if (!mounted) return;
      setState(() {
        _lastResult = isRight ? 'right' : 'wrong';
        _session = updated;
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _next() async {
    final prev = _session!;
    final newIdx = prev.currentIndex + 1;
    final finished = newIdx >= _orderedQuestions.length;
    final updated = PracticeSession(
      id: prev.id,
      bankId: prev.bankId,
      questionTypes: prev.questionTypes,
      ordering: prev.ordering,
      questionOrder: prev.questionOrder,
      currentIndex: newIdx,
      correctCount: prev.correctCount,
      totalAnswered: prev.totalAnswered,
      finished: prev.finished,
      startedAt: prev.startedAt,
      updatedAt: DateTime.now(),
    );
    final db = ref.read(databaseProvider);
    await db.updateSession(PracticeSessionsCompanion(
      id: Value(updated.id),
      bankId: Value(updated.bankId),
      questionTypes: Value(updated.questionTypes),
      ordering: Value(updated.ordering),
      questionOrder: Value(updated.questionOrder),
      currentIndex: Value(updated.currentIndex),
      correctCount: Value(updated.correctCount),
      totalAnswered: Value(updated.totalAnswered),
      finished: Value(updated.finished),
      startedAt: Value(updated.startedAt),
      updatedAt: Value(updated.updatedAt),
    ));

    if (finished) {
      await db.markSessionFinished(updated.id);
    }

    if (!mounted) return;
    setState(() {
      _session = updated;
      _selectedIndices = {};
      _lastResult = null;
    });
  }

  bool _isAnswerCorrect(String expected, String picked) {
    if (expected.length == 1) {
      return expected == picked;
    }
    return _sort(expected) == _sort(picked);
  }

  String _sort(String s) {
    final cs = s.split('')..sort();
    return cs.join();
  }
}

/// 从题库中按 PracticeConfig 选出本次练习的题目 id 列表。
///
/// - 单选在前、多选在后（保持类型分组连续，方便 UI 渲染）。
/// - `random=true` 时分别 shuffle 两个池子再取前 N 道。
/// - `count > pool.length` 时取整个池子（钳到题库上限）。
List<int> pickQuestionOrder(List<Question> all, PracticeConfig cfg) {
  final singles = all.where((q) => q.type == 'single').toList();
  final multiples = all.where((q) => q.type == 'multiple').toList();
  if (cfg.random) {
    singles.shuffle();
    multiples.shuffle();
  }
  int take(List<Question> pool, int n) {
    if (n <= 0) return 0;
    return n > pool.length ? pool.length : n;
  }

  return [
    ...singles.take(take(singles, cfg.singleCount)).map((q) => q.id),
    ...multiples.take(take(multiples, cfg.multipleCount)).map((q) => q.id),
  ];
}

class _OptionTile extends StatelessWidget {
  final String letter;
  final String text;
  final bool selected;
  final bool? revealedCorrect;
  final VoidCallback? onTap;

  const _OptionTile({
    required this.letter,
    required this.text,
    required this.selected,
    required this.revealedCorrect,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color border = scheme.outline;
    Color bg = scheme.surface;
    IconData? icon;
    if (revealedCorrect != null) {
      if (revealedCorrect == true) {
        border = Colors.green;
        bg = Colors.green.withValues(alpha: 0.10);
        icon = Icons.check_circle_outline;
      } else if (selected) {
        border = Colors.red;
        bg = Colors.red.withValues(alpha: 0.10);
        icon = Icons.cancel_outlined;
      }
    } else if (selected) {
      border = scheme.primary;
      bg = scheme.primaryContainer;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: border, width: 1.5),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Text(letter,
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: border)),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
                if (icon != null) Icon(icon, color: border),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
