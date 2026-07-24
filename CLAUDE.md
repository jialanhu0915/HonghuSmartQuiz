# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

鸿狐智题 已从设计阶段进入实现阶段。

- 产品定义：`design.md`
- Flutter 工程根目录：`honghusmartquiz/`
- 所有应用代码、构建/分析/测试命令都应在 `honghusmartquiz/` 内运行，而不是仓库根目录
- 平台目标：Android 优先，未来保留 iOS

## Development commands

所有命令都从 `honghusmartquiz/` 运行：

```bash
cd honghusmartquiz
flutter pub get          # 拉取依赖
dart run build_runner build --delete-conflicting-outputs
                         # 生成 Drift 的 app_database.g.dart
flutter analyze          # 静态检查
flutter test             # 运行测试
flutter run              # 在已连接的 Android 设备/模拟器上运行
flutter build apk --debug
flutter build apk --release
```

修改 Drift schema 或重建导入时，需要再次运行 `dart run build_runner build`。

## High-level architecture

鸿狐智题是**离线优先**的刷题 App，所有核心流程不需要网络。第一版专注于文本型 `.docx` 导入与顺序练习。

```text
lib/
├── main.dart                 # 入口：runApp(ProviderScope(child: HonghuApp()))
├── app/
│   ├── app.dart              # MaterialApp.router
│   ├── router.dart           # GoRouter 路由表
│   └── theme.dart            # Material 3 主题（seed: 火红 #D63A1E）
├── core/
│   ├── database/
│   │   ├── app_database.dart # Drift schema + DAO（由 build_runner 生成 .g.dart）
│   │   └── providers.dart    # Riverpod provider 入口
│   └── parsing/
│       ├── types.dart        # QuestionDraft / ParseResult / 选项编解码
│       ├── docx_text_extractor.dart  # 从 .docx 中提取纯文本
│       └── question_parser.dart      # 文本 -> QuestionDraft 列表
└── features/
    ├── banks/                # 题库列表/详情/手动建题
    ├── import_document/      # .docx 选择 + 解析预览 + 确认入库
    ├── practice/             # 顺序练习 + 进度恢复
    └── statistics/           # 占位页（后续阶段完善）
```

### Boundary rules

- `core/parsing/` **只产 `ParseResult`**，不写数据库。
- `features/import_document/` 负责把用户确认的 `QuestionDraft` 列表写入数据库。
- `features/practice/` 通过 Drift 的仓储方法访问题目，**不再读 `.docx` 文件**。
- 数据库存原始文件名 + 导入时间等元数据，但文件路径**不**作为题库内容的长期来源。

### Data model (Drift)

```text
Banks(id, name, description?, sourceFile?, createdAt)
Questions(id, bankId->Banks, type, stem, options JSON, answer, explanation?, position)
PracticeSessions(id, bankId->Banks, questionTypes JSON, ordering,
                 questionOrder JSON, currentIndex, correctCount,
                 totalAnswered, finished, startedAt, updatedAt)
QuestionAttempts(id, sessionId->PracticeSessions, questionId->Questions,
                 userAnswer, correct, answeredAt)
```

`options` 字段是 JSON 字符串，使用 `core/parsing/types.dart` 里的 `decodeOptions` 还原成 `List<String>`。

### Word parsing contract

```text
DocxTextExtractor.extract(File) -> String        // 纯文本
QuestionParser.parse(String)    -> ParseResult   // QuestionDraft + 警告 + 未识别段
QuestionDraft(kind, stem, options, answer, explanation?)
```

- 第一版只识别 `题号. 题干 / A. 选项 / 答案：X` 形态。
- 任何不能识别的段落以 `ParseResult.unrecognized` 返回，**不会静默丢弃**。
- 用户必须点击"确认导入"才把 `QuestionDraft` 写入数据库。

## Product scope (MVP)

第一版已涵盖：

- 题库的新建/删除
- 题库内题目的手动添加
- `.docx` 文件选择与解析预览
- 单选 + 多选题顺序 / 随机练习，支持按题型自选数量
- 答题正确率统计与进度恢复

**第一版不做**：

- PDF（按计划延后阶段加入适配器）
- 图片、公式、复杂表格 OCR
- 错题本
- 记忆曲线 / 复习计划
- 统计图表
- 云同步 / 账号 / 在线解析

## Key decisions

技术栈与离线原则的完整决策写在 `docs/decisions/` 中（后续阶段会创建）。当前核心约束：

1. **离线优先**：所有核心流程不依赖网络。Android 设备能否联网不构成启动或刷题的前置条件。
2. **解析有边界**：不承诺对任意 `.docx` 自动识别；解析后必须经用户确认。
3. **Dart 解析优先**：不引入 Kotlin/Java 平台桥接，除非验证 Dart 端确实不足。

## Repository-specific notes

- 仓库根目录有 Android Studio 为 Git 根目录生成的 `.idea/`。
- 不要在外层仓库目录中直接运行 `flutter` 命令。
- 没有 CI 配置；构建/测试依赖开发者本地的 Flutter 工具链。
