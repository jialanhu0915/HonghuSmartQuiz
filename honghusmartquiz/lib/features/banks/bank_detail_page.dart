import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/database/providers.dart';
import '../practice/practice_setup_sheet.dart';

final questionsStreamProvider =
    StreamProvider.family<List<Question>, int>((ref, bankId) {
  return ref.watch(databaseProvider).watchQuestions(bankId);
});

final activeSessionProvider =
    FutureProvider.family<PracticeSession?, int>((ref, bankId) async {
  return ref.watch(databaseProvider).latestActiveSession(bankId);
});

final completedSessionsProvider =
    StreamProvider.family<List<PracticeSession>, int>((ref, bankId) {
  return ref.watch(databaseProvider).watchCompletedSessions(bankId);
});

class BankDetailPage extends ConsumerWidget {
  final int bankId;
  const BankDetailPage({required this.bankId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncBank = ref.watch(_bankProvider(bankId));
    final asyncQuestions = ref.watch(questionsStreamProvider(bankId));
    final asyncActive = ref.watch(activeSessionProvider(bankId));
    final asyncCompleted = ref.watch(completedSessionsProvider(bankId));

    return Scaffold(
      appBar: AppBar(
        title: asyncBank.maybeWhen(
          data: (b) => Text(b?.name ?? '题库'),
          orElse: () => const Text('题库'),
        ),
        actions: [
          asyncBank.maybeWhen(
            data: (b) => b == null
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: '删除题库',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _confirmDeleteBank(context, ref, b),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: asyncQuestions.when(
        data: (qs) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _ResumeCard(bankId: bankId, asyncActive: asyncActive),
              const SizedBox(height: 12),
              _ActionGrid(
                bankId: bankId,
                count: qs.length,
                onCustom: () => _openPracticeSetup(context, ref, bankId),
              ),
              const SizedBox(height: 16),
              Text('题目 (${qs.length})',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (qs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      '还没有题目。\n点击下方按钮导入 Word 或手动添加。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.outline),
                    ),
                  ),
                )
              else
                ...qs.asMap().entries.map((entry) => Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text('${entry.key + 1}')),
                        title: Text(
                          entry.value.stem,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          entry.value.type == 'multiple' ? '多选题' : '单选题',
                        ),
                      ),
                    )),
              const SizedBox(height: 24),
              _PracticeHistory(asyncCompleted: asyncCompleted),
            ],
          );
        },
        error: (e, _) => Center(child: Text('加载失败：$e')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

final _bankProvider =
    FutureProvider.family<Bank?, int>((ref, id) async {
  return ref.watch(databaseProvider).findBank(id);
});

class _ResumeCard extends StatelessWidget {
  final int bankId;
  final AsyncValue<PracticeSession?> asyncActive;
  const _ResumeCard({required this.bankId, required this.asyncActive});

  @override
  Widget build(BuildContext context) {
    return asyncActive.maybeWhen(
      data: (session) {
        if (session == null) return const SizedBox.shrink();
        final total = _decodeOrderLen(session.questionOrder);
        return Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: ListTile(
            leading: const Icon(Icons.replay_circle_filled_outlined),
            title: const Text('继续上次练习'),
            subtitle: Text(
              '${session.currentIndex + 1} / $total 题'
              ' · 已答对 ${session.correctCount} / ${session.totalAnswered}',
            ),
            trailing: const Icon(Icons.play_arrow),
            onTap: () => context.go('/$bankId/practice?resume=${session.id}'),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

int _decodeOrderLen(String json) {
  // JSON 形如 [1,2,3]，粗暴计数逗号
  final t = json.trim();
  if (!t.startsWith('[') || !t.endsWith(']')) return 0;
  final inner = t.substring(1, t.length - 1).trim();
  if (inner.isEmpty) return 0;
  return inner.split(',').length;
}

class _ActionGrid extends StatelessWidget {
  final int bankId;
  final int count;
  final VoidCallback? onCustom;
  const _ActionGrid({
    required this.bankId,
    required this.count,
    this.onCustom,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _ActionButton(
          icon: Icons.tune,
          label: '自选练习',
          onTap: count == 0 ? null : onCustom,
        ),
        _ActionButton(
          icon: Icons.upload_file_outlined,
          label: '导入 .docx',
          onTap: () => context.go('/$bankId/import'),
        ),
        _ActionButton(
          icon: Icons.edit_note_outlined,
          label: '手动添加题目',
          onTap: () => context.go('/$bankId/add'),
        ),
        _ActionButton(
          icon: Icons.play_circle_outline,
          label: '开始顺序练习',
          onTap: count == 0
              ? null
              : () => context.go('/$bankId/practice'),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _ActionButton({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: OutlinedButton.icon(
        icon: Icon(icon),
        label: Text(label),
        onPressed: onTap,
      ),
    );
  }
}

/// 每次完成练习的正确率历史。未完成的不显示；从未练习过则不渲染整块。
class _PracticeHistory extends StatelessWidget {
  final AsyncValue<List<PracticeSession>> asyncCompleted;
  const _PracticeHistory({required this.asyncCompleted});

  @override
  Widget build(BuildContext context) {
    final sessions = asyncCompleted.maybeWhen(
      data: (s) => s,
      orElse: () => null,
    );
    if (sessions == null || sessions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('练习历史', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final s in sessions) _HistoryRow(session: s),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final PracticeSession session;
  const _HistoryRow({required this.session});

  @override
  Widget build(BuildContext context) {
    final total = session.totalAnswered;
    final right = session.correctCount;
    final rate = total == 0 ? 0 : ((right / total) * 100).round();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.history),
        title: Text(_formatDateTime(session.updatedAt)),
        subtitle: Text('答对 $right / $total 题'),
        trailing: Text(
          '$rate%',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: rate >= 80
                ? Colors.green
                : rate >= 60
                    ? Colors.orange
                    : Colors.red,
          ),
        ),
      ),
    );
  }
}

String _formatDateTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}';
}

Future<void> _confirmDeleteBank(
  BuildContext context,
  WidgetRef ref,
  Bank bank,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('删除题库'),
      content: Text('确定删除「${bank.name}」吗？题库下所有题目、练习进度与作答记录也会一并删除，且不可恢复。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  await ref.read(databaseProvider).deleteBank(bank.id);
  if (context.mounted) context.go('/');
}

/// 打开「自选练习」sheet，按用户配置跳到对应 practice 页。
Future<void> _openPracticeSetup(
  BuildContext context,
  WidgetRef ref,
  int bankId,
) async {
  final db = ref.read(databaseProvider);
  final qs = await db.watchQuestions(bankId).first;
  if (!context.mounted) return;
  final cfg = await showPracticeSetupSheet(
    context,
    singlesInBank: qs.where((q) => q.type == 'single').length,
    multiplesInBank: qs.where((q) => q.type == 'multiple').length,
  );
  if (cfg == null) return;
  if (!context.mounted) return;
  final uri = Uri(
    path: '/$bankId/practice',
    queryParameters: cfg.toQuery(),
  );
  context.go(uri.toString());
}
