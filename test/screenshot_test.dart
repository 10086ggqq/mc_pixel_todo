import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mc_pixel_todo/models/models.dart';
import 'package:mc_pixel_todo/presentation/quadrant/quadrant_page.dart';
import 'package:mc_pixel_todo/presentation/stats/stats_page.dart';
import 'package:mc_pixel_todo/presentation/timer/timer_dialog.dart';
import 'package:mc_pixel_todo/presentation/todo/todo_page.dart';
import 'package:mc_pixel_todo/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============ README 截图生成（flutter test --update-goldens test/screenshot_test.dart）============
// 输出到 test/screenshots/*.png，再拷贝到 git/docs/screenshots/
//
// 像素字体已通过 pubspec 打包（google_fonts/ 目录），测试中从 assets 加载；
// 中文正文注册系统微软雅黑（C:\Windows\Fonts\，Windows 自带；其他系统请替换）。
// 仅用于本地生成 README 截图，不参与 CI 回归。

Future<void> _registerFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

void main() {
  setUpAll(() async {
    // 字体已打包进 assets，禁止联网取字体
    GoogleFonts.config.allowRuntimeFetching = false;
    try {
      // 正文中文：注册系统微软雅黑
      await _registerFont('Microsoft YaHei', r'C:\Windows\Fonts\msyh.ttc');
    } catch (_) {
      try {
        await _registerFont('Microsoft YaHei', r'C:\Windows\Fonts\simhei.ttf');
      } catch (_) {
        // 无中文字体时跳过（中文将显示为占位方块，不影响像素字体部分）
      }
    }
  });
  Future<AppModel> seed() async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final now = DateTime.now();

    // 文件夹
    final work = await app.addFolder('工作', colorIndex: 0);
    final life = await app.addFolder('生活', colorIndex: 3);

    // 顶层任务：四象限各一
    final release = await app.addTask(
        title: '上线 v2.0 版本', folderId: work.id, colorIndex: 0);
    await app.addTask(title: '写季度复盘报告', folderId: work.id, colorIndex: 1);
    await app.addTask(title: '回复合作方邮件', folderId: work.id, colorIndex: 2);
    await app.addTask(title: '整理桌面文件', folderId: life.id, colorIndex: 3);

    // 父任务的子任务（最后未完成的「发布更新公告」会作为封面显示）
    await app.addTask(
        title: '完成服务器部署', parentId: release.id, colorIndex: 0);
    await app.addTask(title: '修复登录 Bug', parentId: release.id, colorIndex: 0);
    await app.addTask(title: '发布更新公告', parentId: release.id, colorIndex: 0);
    await app.toggleTask(app.topTasksOf(work.id).last.id); // 完成第一个子任务

    // 每日打卡 + 习惯养成（连续 5 天 / 目标 60 天）
    final drink = await app.addTask(
        title: '每天锻炼 30 分钟',
        folderId: life.id,
        colorIndex: 1,
        isDaily: true,
        habitTargetDays: 60);
    final t = app.taskById(drink.id)!;
    t.checkinDates = [
      for (var i = 5; i >= 1; i--)
        TaskItem.dayKey(now.subtract(Duration(days: i)))
    ];
    await app.updateTask(t);

    // 已完成任务（让文件夹计数有区分度）
    for (var i = 1; i <= 2; i++) {
      final d = await app.addTask(title: '旧需求归档 $i', folderId: work.id);
      await app.toggleTask(d.id);
    }

    // 专注记录（近 7 天，供可视化图表）
    final titles = ['上线 v2.0 版本', '写季度复盘报告', '每天锻炼 30 分钟'];
    final mins = [25, 45, 30, 50, 25];
    for (var i = 0; i < 5; i++) {
      final day = now.subtract(Duration(days: 6 - i));
      app.db.sessions.add(FocusSession(
        id: 'focus-$i',
        taskId: 'task-$i',
        taskTitle: titles[i % titles.length],
        startAt: day.subtract(Duration(minutes: mins[i])),
        endAt: day,
        durationSec: mins[i] * 60,
        type: TimerType.countdown,
        comment: '',
      ));
    }
    app.settings.totalXp = 320;
    return app;
  }

  Future<void> shot(WidgetTester tester, Widget page, String file,
      {Size size = const Size(1280, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    final app = await seed();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: MaterialApp(home: page),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(
      find.byType(page.runtimeType).first,
      matchesGoldenFile('screenshots/$file'),
    );
    app.dispose();
    await tester.pump();
  }

  testWidgets('截图：待办主页', (tester) async {
    await shot(tester, const TodoPage(), 'todo.png');
  });

  testWidgets('截图：四象限矩阵', (tester) async {
    await shot(tester, const QuadrantPage(), 'quadrant.png');
  });

  testWidgets('截图：数据可视化', (tester) async {
    await shot(tester, const StatsPage(), 'stats.png');
  });

  testWidgets('截图：专注计时', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    final app = await seed();
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: MaterialApp(navigatorKey: navKey, home: const TodoPage()),
    ));
    await tester.pump();

    final task = app.db.tasks.firstWhere((t) => t.title == '上线 v2.0 版本');
    app.startCountdown(task.id, 25);
    app.debugBackdateRunStart(const Duration(minutes: 10)); // 剩 15:00，进度 40%
    navKey.currentState!.push(PageRouteBuilder(
      opaque: false,
      pageBuilder: (_, __, ___) => const TimerScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(
      find.byType(TimerScreen),
      matchesGoldenFile('screenshots/timer.png'),
    );
    app.dispose();
    await tester.pump();
  });
}
