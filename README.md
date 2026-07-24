# 鸿狐智题 (Honghu Smart Quiz)

![App 图标](assets/icon.png)

Android 优先的**离线刷题 App**。第一版从 `.docx` 文本题库导入题目，单选 / 多选顺序或随机练习，进度自动保存，练习历史可查。

## 第一版已涵盖

- 题库的新建 / 删除，题目的手动添加
- `.docx` 文件选择与解析预览（用户确认后入库）
- 单选 + 多选题：顺序练习 / 随机练习
- 按题型数量自选（如"单选 10 道，多选 5 道"；填 `0` 表示不练该题型）
- 进度自动保存，关闭后再开可继续上次
- 题库练习历史（每场练习的正确率）
- 全局统计：总完成次数、总作答数、总正确率与各题库分布

## 第一版不做

- PDF（按计划延后阶段加入适配器）
- 图片、公式、复杂表格 OCR
- 错题本 / 记忆曲线 / 复习计划
- 趋势图表 / 云同步 / 账号

## 环境要求

- Flutter SDK 3.27+
- Dart 3.12+
- Android SDK 21+（compileSdk = 36）

## 启动

应用代码在 `honghusmartquiz/` 子目录下，所有命令需要先 `cd` 进去：

```bash
cd honghusmartquiz
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift codegen
flutter analyze                                            # 静态检查
flutter test                                               # 运行测试
flutter run                                                # 真机 / 模拟器
```

修改 Drift schema 或重建导入时，再次运行 `dart run build_runner build`。

## 数据存储

所有数据保存在 Android 设备本地 SQLite（`honghu_smart_quiz.sqlite`），**完全离线**。联网不是 App 启动或刷题的前置条件。

## 项目结构

```text
honghusmartquiz/
├── lib/
│   ├── app/                  # 应用启动、路由、主题
│   ├── core/
│   │   ├── database/         # Drift 数据库与 DAO
│   │   └── parsing/          # .docx 文本提取与题目解析
│   └── features/
│       ├── banks/            # 题库列表与详情
│       ├── import_document/  # .docx 导入流程
│       ├── practice/         # 顺序 / 随机练习与自选配置
│       └── statistics/       # 统计入口
└── assets/icon/icon.png      # 应用图标源图（1024×1024）
```

详细的开发约束与流程说明见仓库根 `CLAUDE.md`，产品定义见 `design.md`。

## 许可

本项目基于 [MIT License](LICENSE) 开源。