import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/banks/bank_detail_page.dart';
import '../features/banks/bank_form_page.dart';
import '../features/banks/banks_page.dart';
import '../features/banks/question_form_page.dart';
import '../features/import_document/import_preview_page.dart';
import '../features/practice/practice_page.dart';
import '../features/statistics/statistics_page.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const BanksPage(),
      routes: [
        GoRoute(
          path: 'new',
          builder: (context, state) => const BankFormPage(),
        ),
        GoRoute(
          path: 'stats',
          builder: (context, state) => const StatisticsPage(),
        ),
        GoRoute(
          path: ':bankId',
          builder: (context, state) => BankDetailPage(
            bankId: int.parse(state.pathParameters['bankId']!),
          ),
          routes: [
            GoRoute(
              path: 'add',
              builder: (context, state) => QuestionFormPage(
                bankId: int.parse(state.pathParameters['bankId']!),
              ),
            ),
            GoRoute(
              path: 'import',
              builder: (context, state) => ImportPreviewPage(
                bankId: int.parse(state.pathParameters['bankId']!),
              ),
            ),
            GoRoute(
              path: 'practice',
              builder: (context, state) => PracticePage(
                bankId: int.parse(state.pathParameters['bankId']!),
              ),
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('出错了')),
    body: Center(child: Text(state.error?.toString() ?? '未知错误')),
  ),
);
