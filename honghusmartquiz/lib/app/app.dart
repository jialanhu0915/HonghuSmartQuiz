import 'package:flutter/material.dart';

import 'router.dart';
import 'theme.dart';

class HonghuApp extends StatelessWidget {
  const HonghuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: '鸿狐智题',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      routerConfig: appRouter,
    );
  }
}
