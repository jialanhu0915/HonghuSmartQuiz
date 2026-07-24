import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// 单例数据库。App 生命周期内只有一个连接。
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final banksStreamProvider = StreamProvider<List<Bank>>((ref) {
  return ref.watch(databaseProvider).watchBanks();
});
