import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/database/providers.dart';

class BanksPage extends ConsumerWidget {
  const BanksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncBanks = ref.watch(banksStreamProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('鸿狐智题'),
        actions: [
          IconButton(
            tooltip: '统计',
            icon: const Icon(Icons.bar_chart_outlined),
            onPressed: () => context.go('/stats'),
          ),
        ],
      ),
      body: asyncBanks.when(
        data: (banks) {
          if (banks.isEmpty) {
            return const _EmptyBanks();
          }
          return ListView.separated(
            itemCount: banks.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) => _BankTile(bank: banks[i]),
          );
        },
        error: (e, _) => Center(child: Text('加载失败：$e')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/new'),
        icon: const Icon(Icons.add),
        label: const Text('新建题库'),
      ),
    );
  }
}

class _EmptyBanks extends StatelessWidget {
  const _EmptyBanks();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_outlined,
                size: 72, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text('还没有题库', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              '点击右下角新建题库，或先把一份 .docx 文本题库准备好。',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _BankTile extends ConsumerWidget {
  final Bank bank;
  const _BankTile({required this.bank});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      title: Text(bank.name),
      subtitle: bank.description == null
          ? null
          : Text(bank.description!, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go('/${bank.id}'),
      onLongPress: () => _confirmDelete(context, ref),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除题库'),
        content: Text('确定删除「${bank.name}」吗？题库下所有题目也会一并删除。'),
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
    if (ok == true) {
      await ref.read(databaseProvider).deleteBank(bank.id);
    }
  }
}
