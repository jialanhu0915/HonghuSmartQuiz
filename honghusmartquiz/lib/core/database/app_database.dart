import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

part 'app_database.g.dart';

/// 题库
class Banks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 64)();
  TextColumn get description => text().nullable()();
  TextColumn get sourceFile => text().nullable()();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// 题目：JSON 编码的选项在 [options]；[answer] 存选项字母，例如 "A" 或 "ACD"。
class Questions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bankId =>
      integer().references(Banks, #id, onDelete: KeyAction.cascade)();
  TextColumn get type => text()(); // 'single' | 'multiple'
  TextColumn get stem => text()();
  TextColumn get options => text()(); // JSON: ["A. ...", "B. ..."]
  TextColumn get answer => text()();
  TextColumn get explanation => text().nullable()();
  IntColumn get position => integer().withDefault(const Constant(0))();
}

/// 练习进度：[ordering] = 'sequential' | 'random'
/// 只有未结束的会话是“恢复进度”。
class PracticeSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bankId =>
      integer().references(Banks, #id, onDelete: KeyAction.cascade)();
  TextColumn get questionTypes => text()(); // JSON: ["single","multiple"]
  TextColumn get ordering => text().withDefault(const Constant('sequential'))();
  TextColumn get questionOrder => text()(); // JSON: [qid, qid, ...]
  IntColumn get currentIndex => integer().withDefault(const Constant(0))();
  IntColumn get correctCount => integer().withDefault(const Constant(0))();
  IntColumn get totalAnswered => integer().withDefault(const Constant(0))();
  BoolColumn get finished => boolean().withDefault(const Constant(false))();
  DateTimeColumn get startedAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// 每次作答记录
class QuestionAttempts extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId => integer().references(
        PracticeSessions,
        #id,
        onDelete: KeyAction.cascade,
      )();
  IntColumn get questionId =>
      integer().references(Questions, #id, onDelete: KeyAction.cascade)();
  TextColumn get userAnswer => text()();
  BoolColumn get correct => boolean()();
  DateTimeColumn get answeredAt =>
      dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [Banks, Questions, PracticeSessions, QuestionAttempts])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  // --- 题库 ---

  Stream<List<Bank>> watchBanks() =>
      (select(banks)..orderBy([(b) => OrderingTerm.desc(b.createdAt)])).watch();

  Future<int> createBank({
    required String name,
    String? description,
    String? sourceFile,
  }) {
    return into(banks).insert(BanksCompanion.insert(
      name: name,
      description: Value(description),
      sourceFile: Value(sourceFile),
    ));
  }

  Future<Bank?> findBank(int id) =>
      (select(banks)..where((b) => b.id.equals(id))).getSingleOrNull();

  Future<void> deleteBank(int id) =>
      (delete(banks)..where((b) => b.id.equals(id))).go();

  // --- 题目 ---

  Stream<List<Question>> watchQuestions(int bankId) =>
      (select(questions)
            ..where((q) => q.bankId.equals(bankId))
            ..orderBy([(q) => OrderingTerm.asc(q.position)]))
          .watch();

  Future<int> insertQuestion(QuestionsCompanion data) =>
      into(questions).insert(data);

  Future<void> insertQuestions(List<QuestionsCompanion> rows) async {
    await batch((b) => b.insertAll(questions, rows));
  }

  Future<void> deleteQuestionsOfBank(int bankId) =>
      (delete(questions)..where((q) => q.bankId.equals(bankId))).go();

  // --- 会话 ---

  Stream<List<PracticeSession>> watchActiveSessions(int bankId) =>
      (select(practiceSessions)
            ..where((s) =>
                s.bankId.equals(bankId) & s.finished.equals(false)))
          .watch();

  /// 最近一条 active 会话（updatedAt desc，limit 1）。题库详情页的「继续上次练习」用。
  Stream<PracticeSession?> watchLatestActiveSession(int bankId) =>
      (select(practiceSessions)
            ..where((s) =>
                s.bankId.equals(bankId) & s.finished.equals(false))
            ..orderBy([(s) => OrderingTerm.desc(s.updatedAt)])
            ..limit(1))
          .watchSingleOrNull();

  /// 已完成的会话（按 updatedAt desc），用于题库详情页的练习历史列表。
  Stream<List<PracticeSession>> watchCompletedSessions(int bankId) =>
      (select(practiceSessions)
            ..where((s) =>
                s.bankId.equals(bankId) & s.finished.equals(true))
            ..orderBy([(s) => OrderingTerm.desc(s.updatedAt)]))
          .watch();

  /// 全部已完成的会话（按 updatedAt desc），用于全局统计页。
  Stream<List<PracticeSession>> watchAllCompletedSessions() =>
      (select(practiceSessions)
            ..where((s) => s.finished.equals(true))
            ..orderBy([(s) => OrderingTerm.desc(s.updatedAt)]))
          .watch();

  Future<int> createSession(PracticeSessionsCompanion data) =>
      into(practiceSessions).insert(data);

  Future<void> updateSession(PracticeSessionsCompanion data) =>
      update(practiceSessions).replace(data);

  Future<void> markSessionFinished(int sessionId) async {
    await (update(practiceSessions)..where((s) => s.id.equals(sessionId)))
        .write(const PracticeSessionsCompanion(finished: Value(true)));
  }

  /// 把指定题库下所有未结束的 active 会话标记为已结束。
  /// 用于「开始顺序练习」时，确保新建会话前旧会话不再被复用，
  /// 避免旧 questionOrder 与新导入题目不一致。
  Future<int> endActiveSessions(int bankId) async {
    return (update(practiceSessions)
          ..where((s) => s.bankId.equals(bankId) & s.finished.equals(false)))
        .write(const PracticeSessionsCompanion(finished: Value(true)));
  }

  // --- 作答 ---

  Future<int> insertAttempt(QuestionAttemptsCompanion data) =>
      into(questionAttempts).insert(data);

  Stream<int> watchCorrectCount(int bankId) {
    final query = select(questionAttempts).join([
      innerJoin(
        practiceSessions,
        practiceSessions.id.equalsExp(questionAttempts.sessionId),
      ),
    ])
      ..where(practiceSessions.bankId.equals(bankId));
    return query.watch().map((rows) =>
        rows.where((r) => r.readTable(questionAttempts).correct).length);
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'honghu_smart_quiz.sqlite'));
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }
    return NativeDatabase.createInBackground(file);
  });
}
