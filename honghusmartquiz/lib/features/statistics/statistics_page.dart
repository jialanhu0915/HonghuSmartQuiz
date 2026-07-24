import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/providers.dart';
import '../../core/format.dart';

/// 全局已结束会话流，供统计页使用。
final _allCompletedProvider = StreamProvider<List<PracticeSession>>((ref) {
  return ref.watch(databaseProvider).watchAllCompletedSessions();
});

class StatisticsPage extends ConsumerWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncSessions = ref.watch(_allCompletedProvider);
    final asyncBanks = ref.watch(banksStreamProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('统计')),
      body: asyncSessions.when(
        data: (sessions) => asyncBanks.when(
          data: (banks) => _buildBody(context, sessions, banks),
          error: (e, _) => Center(child: Text('加载题库失败：$e')),
          loading: () => const Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<PracticeSession> sessions,
    List<Bank> banks,
  ) {
    if (sessions.isEmpty) return _emptyState(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _overviewSection(context, sessions),
        const SizedBox(height: 24),
        _perBankSection(context, banks, sessions),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _emptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bar_chart_outlined,
                size: 72, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有完成过练习',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              '完成一次练习后会在这里看到总览和各题库的分布。',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// 概览：总完成次数 / 总作答数 / 总正确率。
Widget _overviewSection(BuildContext context, List<PracticeSession> sessions) {
  final totalSessions = sessions.length;
  final totalAnswered =
      sessions.fold<int>(0, (s, x) => s + x.totalAnswered);
  final totalCorrect = sessions.fold<int>(0, (s, x) => s + x.correctCount);
  final rate = totalAnswered == 0
      ? 0
      : ((totalCorrect / totalAnswered) * 100).round();
  return Row(
    children: [
      Expanded(
        child: _statCard(context, '总完成次数', '$totalSessions', null),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _statCard(context, '总作答数', '$totalAnswered', null),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _statCard(context, '总正确率', '$rate%', rateColor(rate)),
      ),
    ],
  );
}

Widget _statCard(
  BuildContext context,
  String label,
  String value,
  Color? valueColor,
) {
  return Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

/// 按题库聚合：列出有练习记录的题库、该题库练习次数和累计正确率。
Widget _perBankSection(
  BuildContext context,
  List<Bank> banks,
  List<PracticeSession> sessions,
) {
  final rows = banks
      .map((b) => (bank: b, bankSessions: sessions.where((s) => s.bankId == b.id).toList()))
      .where((r) => r.bankSessions.isNotEmpty)
      .toList();
  if (rows.isEmpty) return const SizedBox.shrink();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('各题库情况', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final r in rows) ...[
        _bankStatRow(context, r.bank, r.bankSessions),
        const SizedBox(height: 8),
      ],
    ],
  );
}

Widget _bankStatRow(
  BuildContext context,
  Bank bank,
  List<PracticeSession> sessions,
) {
  final n = sessions.length;
  final answered = sessions.fold<int>(0, (s, x) => s + x.totalAnswered);
  final correct = sessions.fold<int>(0, (s, x) => s + x.correctCount);
  final rate =
      answered == 0 ? 0 : ((correct / answered) * 100).round();
  return Card(
    child: ListTile(
      leading: const Icon(Icons.menu_book_outlined),
      title: Text(bank.name),
      subtitle: Text('$n 次练习 · 答对 $correct / $answered'),
      trailing: Text(
        '$rate%',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: rateColor(rate),
        ),
      ),
    ),
  );
}