// main.dart 完整修改建议

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/routing/app_router.dart';
import 'features/home/providers/theme_provider.dart';

void main() {
  // 建议：确保插件初始化
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();


  runApp(
    UncontrolledProviderScope( // 注意：如果你在 main 里用了 container，建议用 Uncontrolled
      container: container,
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: '筑语巡匠',
      debugShowCheckedModeBanner: false, // 去掉右上角 DEBUG 标志
      theme: ref.watch(appThemeProvider),

      // ✅ 国际化配置开始
      locale: const Locale('zh', 'CN'), // 强制指定中文
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('zh', 'CN'), // 中文简体
        Locale('en', 'US'), // 英文
      ],
      // ✅ 国际化配置结束

      routerConfig: router,
    );
  }
}