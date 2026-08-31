import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/theme.dart';
import 'state/app_state.dart';
import 'presentation/shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final app = MultiProvider(
    providers: [ChangeNotifierProvider(create: (_) => AppModel()..load())],
    child: const McTodoApp(),
  );
  runApp(app);
}

class McTodoApp extends StatelessWidget {
  const McTodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 只依赖主题模式：避免专注计时每秒 notifyListeners 时
    // 整个 MaterialApp（含所有输入页面）被重建
    final themeMode = context.select<AppModel, String>((a) => a.settings.themeMode);
    return MaterialApp(
      title: 'MC Pixel Todo',
      debugShowCheckedModeBanner: false,
      theme: buildMcTheme(Brightness.light),
      darkTheme: buildMcTheme(Brightness.dark),
      themeMode: switch (themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      home: const AppShell(),
    );
  }
}
