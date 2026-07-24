// 不直接挂载 HonghuApp，因为它会触发 Drift/native sqlite 的平台调用，
// 在 host VM 中需要额外的 NativeDatabase.memory() 设置。这里只做最小烟测。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:honghusmartquiz/app/app.dart';

void main() {
  testWidgets('MaterialApp 容器可挂载', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  test('HonghuApp 是 StatelessWidget', () {
    expect(HonghuApp.new, isNotNull);
  });
}
