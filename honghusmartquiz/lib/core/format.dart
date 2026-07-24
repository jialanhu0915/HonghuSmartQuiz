import 'package:flutter/material.dart';

/// 把 DateTime 格式化成 "YYYY-MM-DD HH:mm"。
String formatDateTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}';
}

/// 正确率（百分比 0–100）按 80/60 阈值映射到绿/橙/红。
/// 与 bank_detail_page.dart 练习历史行的着色约定保持一致。
Color rateColor(int rate) => rate >= 80
    ? Colors.green
    : rate >= 60
        ? Colors.orange
        : Colors.red;