import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mc_pixel_todo/main.dart';
import 'package:mc_pixel_todo/models/models.dart';
import 'package:mc_pixel_todo/presentation/quadrant/quadrant_page.dart';
import 'package:mc_pixel_todo/presentation/todo/task_editor.dart';
import 'package:mc_pixel_todo/presentation/todo/todo_page.dart';
import 'package:mc_pixel_todo/presentation/timer/timer_dialog.dart';
import 'package:mc_pixel_todo/presentation/stats/stats_page.dart';
import 'package:mc_pixel_todo/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('TaskItem JSON 序列化往返', () {
    final t = TaskItem(
      id: 't1',
      title: '完成任务',
      createdAt: DateTime(2026, 8, 27),
      updatedAt: DateTime(2026, 8, 27),
    );
    final t2 = TaskItem.fromJson(t.toJson());
    expect(t2.title, '完成任务');
    expect(t2.id, 't1');
    expect(t2.status, TaskStatus.active);
  });

  test('AppSettings 等级计算', () {
    expect(AppSettings.xpLevel(0), 1);
    expect(AppSettings.xpLevel(AppSettings.xpForLevel(2)), 2);
    expect(AppSettings.xpLevel(AppSettings.xpForLevel(3) - 1), 2);
  });

  test('颜色即象限（红=I 黄=II 蓝=III 绿=IV）', () {
    for (var i = 0; i < 4; i++) {
      final t = TaskItem(
        id: 't$i',
        title: 'x',
        colorIndex: i,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      expect(t.quadrant, i + 1);
    }
  });

  testWidgets('StatsPage 宽屏渲染不抛异常', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: StatsPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    app.dispose();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  // 复现 PC 端「可视化」Unexpected null value：使用用户真实导出数据
  testWidgets('StatsPage 加载真实数据渲染不抛异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const realData = '''
{"schemaVersion":1,"exportedAt":"2026-08-27T22:37:07.063","appVersion":"1.0.0","data":{"folders":[{"id":"folder-1787838992912-4","name":"test","colorIndex":5,"sortOrder":0,"createdAt":"2026-08-27T21:56:32.912"},{"id":"folder-1787839301776-5","name":"ff","colorIndex":5,"sortOrder":1,"createdAt":"2026-08-27T22:01:41.776"}],"tasks":[{"id":"task-1787838434017-1","parentId":null,"folderId":null,"title":"雪飞","description":"","colorIndex":0,"priority":2,"status":1,"createdAt":"2026-08-27T21:47:14.017","updatedAt":"2026-08-27T21:47:14.017","completedAt":"2026-08-27T22:04:11.643","dueDate":null,"estimatedMinutes":0,"tags":[],"sortOrder":0,"reminder":0},{"id":"task-1787838474176-2","parentId":null,"folderId":null,"title":"测试普通","description":"","colorIndex":3,"priority":0,"status":1,"createdAt":"2026-08-27T21:47:54.176","updatedAt":"2026-08-27T21:47:54.176","completedAt":"2026-08-27T22:04:57.485","dueDate":null,"estimatedMinutes":0,"tags":[],"sortOrder":1,"reminder":0},{"id":"task-1787838533944-3","parentId":null,"folderId":null,"title":"测试较高","description":"","colorIndex":0,"priority":1,"status":1,"createdAt":"2026-08-27T21:48:53.944","updatedAt":"2026-08-27T21:48:53.944","completedAt":"2026-08-27T22:04:10.218","dueDate":null,"estimatedMinutes":0,"tags":[],"sortOrder":2,"reminder":0}],"sessions":[],"comments":[],"reviews":[],"achievements":[{"id":"first_task","unlockedAt":"2026-08-27T22:04:10.218"}],"xpLog":[{"at":"2026-08-27T22:04:10.218","amount":20,"reason":"完成任务: 测试较高"},{"at":"2026-08-27T22:04:11.643","amount":30,"reason":"完成任务: 雪飞"},{"at":"2026-08-27T22:04:57.485","amount":10,"reason":"完成任务: 测试普通"}],"settings":{"themeMode":"system","defaultTimerMinutes":25,"defaultColorIndex":0,"notifications":1,"userName":"矿工","totalXp":60,"lastActiveDate":"2026-08-27","streakDays":1,"comboCount":3}}}
''';

    final app = AppModel();
    await app.importJson(realData, overwrite: true);

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: StatsPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    app.dispose();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  // 完整 Shell 导航复现：真实数据 + 点击「可视化」tab
  testWidgets('完整应用点击可视化 tab 不抛异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const realData = '''
{"schemaVersion":1,"data":{"folders":[],"tasks":[{"id":"t1","parentId":null,"folderId":null,"title":"雪飞","description":"","colorIndex":0,"status":1,"createdAt":"2026-08-27T21:47:14.017","updatedAt":"2026-08-27T21:47:14.017","completedAt":"2026-08-27T22:04:11.643","dueDate":null,"estimatedMinutes":0,"tags":[],"sortOrder":0,"reminder":0}],"sessions":[],"comments":[],"reviews":[],"achievements":[],"xpLog":[{"at":"2026-08-27T22:04:10.218","amount":20,"reason":"完成任务: 测试"}],"settings":{"themeMode":"system","defaultTimerMinutes":25,"defaultColorIndex":0,"notifications":1,"userName":"矿工","totalXp":60,"lastActiveDate":"2026-08-27","streakDays":1,"comboCount":3}}}
''';

    final app = AppModel();
    await app.importJson(realData, overwrite: true);

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const McTodoApp(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 点击侧栏「可视化」
    await tester.tap(find.text('可视化'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final exception = tester.takeException();
    expect(exception, isNull,
        reason: '点击可视化后不应抛异常，实际: $exception');

    app.dispose();
    await tester.pump();
  });

  // 窄屏（<900 显示底部导航）下点击「可视化」
  testWidgets('窄屏完整应用点击可视化不抛异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const realData = '''
{"schemaVersion":1,"data":{"folders":[],"tasks":[{"id":"t1","parentId":null,"folderId":null,"title":"雪飞","description":"","colorIndex":0,"status":1,"createdAt":"2026-08-27T21:47:14.017","updatedAt":"2026-08-27T21:47:14.017","completedAt":"2026-08-27T22:04:11.643","dueDate":null,"estimatedMinutes":0,"tags":[],"sortOrder":0,"reminder":0}],"sessions":[],"comments":[],"reviews":[],"achievements":[],"xpLog":[{"at":"2026-08-27T22:04:10.218","amount":20,"reason":"完成任务: 测试"}],"settings":{"themeMode":"system","defaultTimerMinutes":25,"defaultColorIndex":0,"notifications":1,"userName":"矿工","totalXp":60,"lastActiveDate":"2026-08-27","streakDays":1,"comboCount":3}}}
''';

    final app = AppModel();
    await app.importJson(realData, overwrite: true);

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const McTodoApp(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('可视化'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final exception = tester.takeException();
    expect(exception, isNull,
        reason: '窄屏点击可视化后不应抛异常，实际: $exception');

    app.dispose();
    await tester.pump();
  });

  // 窄屏四象限：象限纵向堆叠、任务卡片占满整行宽度
  testWidgets('窄屏四象限任务区域全宽渲染不抛异常', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    for (var i = 1; i <= 3; i++) {
      app.db.tasks.add(TaskItem(
        id: 'q$i',
        title: '象限任务$i',
        colorIndex: 0,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: QuadrantPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 四个象限标题都在，且任务文字可见
    expect(find.text('I · 重要且紧急'), findsOneWidget);
    expect(find.text('IV · 不重要不紧急'), findsOneWidget);
    expect(find.text('象限任务1'), findsOneWidget);

    expect(tester.takeException(), isNull);
    app.dispose();
    await tester.pump();
  });

  // v1.4 复现：父任务展开后所有子任务都应可见且不重叠
  testWidgets('展开父任务后所有子任务可见且位置不重叠', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 'p1',
      title: '父任务',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    for (var i = 1; i <= 8; i++) {
      app.db.tasks.add(TaskItem(
        id: 'c$i',
        parentId: 'p1',
        title: '子任务$i',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: TodoPage()),
    ));
    await tester.pump();

    // 展开父任务
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 8 个子任务都应渲染，且已渲染的纵向位置互不重叠
    final rects = <double>[];
    for (var i = 1; i <= 8; i++) {
      final title = find.text('子任务$i');
      expect(title, findsOneWidget, reason: '子任务$i 未渲染');
      rects.add(tester.getTopLeft(title).dy);
    }
    rects.sort();
    for (var i = 1; i < rects.length; i++) {
      expect(rects[i] - rects[i - 1], greaterThan(20),
          reason: '子任务 $i 与上一个位置重叠: ${rects.map((r) => r.toStringAsFixed(1)).toList()}');
    }

    expect(tester.takeException(), isNull);
    app.dispose();
    await tester.pump();
  });

  // v1.4 复现：完整 App 中父任务 + 多个子任务，两个页面都应全部显示
  testWidgets('完整App中子任务在待办与四象限页全部可见', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 'p1',
      title: '父任务',
      colorIndex: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    for (var i = 1; i <= 3; i++) {
      app.db.tasks.add(TaskItem(
        id: 'c$i',
        parentId: 'p1',
        title: '子任务$i',
        colorIndex: 0,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const McTodoApp(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // --- 待办页：展开父任务 ---
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final ys = <double>[];
    for (var i = 1; i <= 3; i++) {
      final f = find.text('子任务$i');
      expect(f, findsOneWidget, reason: '待办页：子任务$i 未渲染');
      ys.add(tester.getTopLeft(f).dy);
    }
    ys.sort();
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i] - ys[i - 1], greaterThan(20),
          reason: '待办页：子任务位置重叠 $ys');
    }

    // --- 四象限页：父任务 + 3 个子任务都应在象限 I 中 ---
    await tester.tap(find.text('四象限'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    for (var i = 1; i <= 3; i++) {
      expect(find.text('子任务$i'), findsOneWidget,
          reason: '四象限页：子任务$i 未渲染');
    }

    expect(tester.takeException(), isNull);
    app.dispose();
    await tester.pump();
  });

  // v1.4：顶层父任务以「最后一个未完成子任务」为封面，父任务展开后排最下
  testWidgets('顶层父任务以最后一个未完成子任务为封面', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 'p1',
      title: '父任务',
      colorIndex: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    for (var i = 1; i <= 3; i++) {
      app.db.tasks.add(TaskItem(
        id: 'c$i',
        parentId: 'p1',
        title: '子任务$i',
        colorIndex: 0,
        sortOrder: i,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: TodoPage()),
    ));
    await tester.pump();

    // 折叠：只显示最后一个未完成子任务（封面），父任务与其余子任务隐藏
    expect(find.text('子任务3'), findsOneWidget);
    expect(find.text('子任务2'), findsNothing);
    expect(find.text('父任务'), findsNothing);

    // 展开：其余子任务在上，父任务（含进度条）排最下面
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('子任务1'), findsOneWidget);
    expect(find.text('子任务2'), findsOneWidget);
    expect(find.text('父任务'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('父任务')).dy,
      greaterThan(tester.getTopLeft(find.text('子任务2')).dy),
      reason: '父任务应排在子任务下面',
    );

    // 完成封面子任务后，新封面 = 剩余未完成中的最后一个
    await app.toggleTask('c3');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('子任务3'), findsNothing, reason: '已完成子任务应隐藏');
    expect(find.text('子任务2'), findsOneWidget);
    // 父任务卡片显示当前子任务
    expect(find.text('▸ 当前：子任务2'), findsOneWidget);

    expect(tester.takeException(), isNull);
    app.dispose();
    await tester.pump();
  });

  // v1.4：四象限父卡片显示当前子任务，子任务卡也各自保留
  testWidgets('四象限父卡片显示当前子任务', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 'p1',
      title: '父任务',
      colorIndex: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    for (var i = 1; i <= 2; i++) {
      app.db.tasks.add(TaskItem(
        id: 'c$i',
        parentId: 'p1',
        title: '子任务$i',
        colorIndex: 0,
        sortOrder: i,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: QuadrantPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // 父卡 + 子卡都显示，父卡上标出当前子任务（最后一个未完成）
    expect(find.text('父任务'), findsOneWidget);
    expect(find.text('子任务1'), findsOneWidget);
    expect(find.text('子任务2'), findsOneWidget);
    expect(find.text('▸ 当前：子任务2'), findsOneWidget);

    expect(tester.takeException(), isNull);
    app.dispose();
    await tester.pump();
  });

  // 移动端：文件夹过多时自动换行，「新建文件夹」无需滚动即始终可见
  testWidgets('窄屏多文件夹时新建文件夹按钮始终可见', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    for (var i = 1; i <= 6; i++) {
      app.db.folders.add(Folder(
        id: 'f$i',
        name: '文件夹$i',
        createdAt: DateTime.now(),
      ));
    }
    app.notifyListeners();

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const McTodoApp(),
    ));
    await tester.pump();

    // 不需要任何滚动，按钮必须在屏幕范围内可见
    final rect = tester.getRect(find.text('新建文件夹').first);
    expect(rect.right, lessThan(390), reason: '按钮不应超出屏幕右侧');
    expect(rect.left, greaterThan(0));
    expect(find.text('新建文件夹'), findsWidgets);
    expect(tester.takeException(), isNull);

    app.dispose();
    await tester.pump();
  });

  // PC 端：master 面板所有条目与「已完成 · 隐藏」按钮宽度一致
  testWidgets('宽屏 master 面板条目宽度统一对齐', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    for (var i = 1; i <= 3; i++) {
      app.db.folders.add(Folder(
        id: 'f$i',
        name: '文件夹$i',
        createdAt: DateTime.now(),
      ));
    }
    app.notifyListeners();

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const McTodoApp(),
    ));
    await tester.pump();

    double chipRight(int i) =>
        tester.getRect(find.text('文件夹$i').first).right;
    // 所有 chip 的右边缘一致（说明宽度统一、左对齐）
    expect(chipRight(1), moreOrLessEquals(chipRight(2), epsilon: 0.5));
    expect(chipRight(2), moreOrLessEquals(chipRight(3), epsilon: 0.5));
    expect(tester.takeException(), isNull);

    app.dispose();
    await tester.pump();
  });

  // v1.2：文件夹计数只统计未完成待办（7 个任务完成 5 个 → 显示 2）
  test('文件夹待办计数排除已完成', () {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    for (var i = 1; i <= 7; i++) {
      app.db.tasks.add(TaskItem(
        id: 't$i',
        folderId: 'f1',
        title: '任务$i',
        status: i <= 5 ? TaskStatus.completed : TaskStatus.active,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }
    expect(app.pendingCountOf('f1'), 2, reason: '7 个任务完成 5 个应显示 2');
    expect(app.pendingTotal, 2);
    app.dispose();
  });

  // v1.3：显示已完成时计数含已完成（动态切换）
  test('文件夹总数计数含已完成', () {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    for (var i = 1; i <= 7; i++) {
      app.db.tasks.add(TaskItem(
        id: 't$i',
        folderId: 'f1',
        title: '任务$i',
        status: i <= 5 ? TaskStatus.completed : TaskStatus.active,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }
    expect(app.totalCountOf('f1'), 7, reason: '总数应为 7（2 待办 + 5 已完成）');
    expect(app.totalTaskCount, 7);
    app.dispose();
  });

  // v1.3：编辑保存（copyWith 新对象必须替换列表中的旧对象）
  test('updateTask 替换旧对象（描述与颜色可二次修改）', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final t = await app.addTask(title: '原始', description: '旧描述');
    final oldId = t.id;

    // 第一次修改：改描述与颜色
    await app.updateTask(
        t.copyWith(title: '第一次', description: '新描述', colorIndex: 2));
    var saved = app.taskById(oldId)!;
    expect(saved.description, '新描述');
    expect(saved.colorIndex, 2);

    // 第二次修改：再次改描述与颜色（此前 bug：因对象未替换而失效）
    await app.updateTask(
        saved.copyWith(title: '第二次', description: '再次修改', colorIndex: 3));
    saved = app.taskById(oldId)!;
    expect(saved.title, '第二次');
    expect(saved.description, '再次修改');
    expect(saved.colorIndex, 3);
    app.dispose();
  });

  // v1.3：文件夹颜色可二次修改
  test('renameFolder 支持修改颜色', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final f = await app.addFolder('工作', colorIndex: 5);
    await app.renameFolder(f.id, '生活', colorIndex: 2);
    final saved = app.folderById(f.id)!;
    expect(saved.name, '生活');
    expect(saved.colorIndex, 2);
    app.dispose();
  });

  // v1.4：移动单任务到目标文件夹
  test('moveTaskToFolder 迁移任务并更新两侧计数', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final fA = await app.addFolder('A', colorIndex: 1);
    final fB = await app.addFolder('B', colorIndex: 2);
    final t = await app.addTask(title: '待搬运', folderId: fA.id);

    expect(app.pendingCountOf(fA.id), 1);
    expect(app.pendingCountOf(fB.id), 0);

    final moved = await app.moveTaskToFolder(t.id, fB.id);
    expect(moved, isTrue, reason: '跨文件夹移动应返回 true');
    expect(app.taskById(t.id)!.folderId, fB.id, reason: '任务应归入目标文件夹');
    // 源文件夹计数 -1、目标文件夹计数 +1
    expect(app.pendingCountOf(fA.id), 0);
    expect(app.pendingCountOf(fB.id), 1);
    expect(app.totalCountOf(fA.id), 0);
    expect(app.totalCountOf(fB.id), 1);
    // 列表归属也应同步
    expect(app.topTasksOf(fA.id), isEmpty);
    expect(app.topTasksOf(fB.id).map((x) => x.id), contains(t.id));

    app.dispose();
  });

  // v1.4：移动到当前所在文件夹不做任何操作
  test('moveTaskToFolder 同文件夹不执行任何操作', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final f = await app.addFolder('A');
    final t = await app.addTask(title: '原地不动', folderId: f.id);
    final before = app.taskById(t.id)!.sortOrder;

    final moved = await app.moveTaskToFolder(t.id, f.id);
    expect(moved, isFalse, reason: '同文件夹应返回 false');
    expect(app.taskById(t.id)!.folderId, f.id);
    expect(app.taskById(t.id)!.sortOrder, before, reason: '不应改动 sortOrder');
    expect(app.pendingCountOf(f.id), 1);

    app.dispose();
  });

  // v1.4：移动到「无文件夹」（folderId = null）
  test('moveTaskToFolder 支持移动到无文件夹', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final f = await app.addFolder('A');
    final t = await app.addTask(title: '移出', folderId: f.id);

    final moved = await app.moveTaskToFolder(t.id, null);
    expect(moved, isTrue);
    expect(app.taskById(t.id)!.folderId, isNull);
    expect(app.pendingCountOf(f.id), 0);
    expect(app.pendingCountOf(null), 1);

    app.dispose();
  });

  // v1.4：子任务被移动后提升为目标文件夹的顶层任务
  test('moveTaskToFolder 将子任务提升为顶层并归位末尾', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final fA = await app.addFolder('A');
    final fB = await app.addFolder('B');
    final parent = await app.addTask(title: '父任务', folderId: fA.id);
    final child = await app.addTask(title: '子任务', parentId: parent.id);
    await app.addTask(title: 'B 已有', folderId: fB.id);

    final moved = await app.moveTaskToFolder(child.id, fB.id);
    expect(moved, isTrue);

    final c = app.taskById(child.id)!;
    expect(c.parentId, isNull, reason: '移动后应成为顶层任务');
    expect(c.folderId, fB.id);
    // 排在目标文件夹顶层列表末尾
    final tops = app.topTasksOf(fB.id);
    expect(tops.last.id, child.id);
    expect(c.parentId, isNull);

    app.dispose();
  });

  // v1.4：任务不存在时安全返回 false
  test('moveTaskToFolder 对不存在的任务返回 false', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final moved = await app.moveTaskToFolder('ghost', 'f1');
    expect(moved, isFalse);
    app.dispose();
  });

  // v1.4：熄屏期间计时按墙钟结算（不再依赖每秒 tick 累加）
  test('熄屏期间倒计时按墙钟自动结算', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 't1',
      title: '专注任务',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    app.startCountdown('t1', 1); // 1 分钟倒计时
    // 模拟熄屏 61 秒：回拨运行段起点
    app.debugBackdateRunStart(const Duration(seconds: 61));
    expect(app.timerRemainingSec, 0, reason: '熄屏回来后剩余应立即归零');
    // ticker（1 秒周期）下次触发时自动完成
    await Future.delayed(const Duration(milliseconds: 1200));
    expect(app.timerActive, isFalse, reason: '到点后应自动结束');
    expect(app.db.sessions.last.durationSec, 60,
        reason: '记录时长应为计划的 60 秒（不因熄屏丢失）');
    app.dispose();
  });

  // v1.4.1：专注完成（正/倒计时通用）后任务自动完成
  test('专注完成后普通任务自动完成', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 't1',
      title: '写周报',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    app.startCountup('t1');
    app.debugBackdateRunStart(const Duration(minutes: 10));
    await app.finishTimer(completed: true);
    expect(app.taskById('t1')!.isDone, isTrue, reason: '专注完成后任务应自动完成');
    expect(app.db.sessions.last.durationSec, 600);
    app.dispose();
  });

  // v1.4.1：每日任务专注完成 → 自动打卡而非永久完成
  test('专注完成后每日任务自动打卡', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 'd1',
      title: '每天喝水',
      isDaily: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    app.startCountdown('d1', 5);
    app.debugBackdateRunStart(const Duration(minutes: 5));
    await app.finishTimer(completed: true);
    final t = app.taskById('d1')!;
    expect(t.checkedToday, isTrue, reason: '专注完成应自动打卡');
    expect(t.isDone, isFalse, reason: '每日任务不应被永久完成');
    app.dispose();
  });

  // v1.4.1：计时页点「完成」只关闭一次，不把主页面弹掉（黑屏修复）
  testWidgets('计时页完成后不黑屏且回到主页', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppModel();
    app.db.tasks.add(TaskItem(
      id: 't1',
      title: '专注任务',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: MaterialApp(navigatorKey: navKey, home: const TodoPage()),
    ));
    await tester.pump();

    app.startCountup('t1');
    navKey.currentState!.push(PageRouteBuilder(
      opaque: false,
      pageBuilder: (_, __, ___) => const TimerScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 点击「完成」（限定在计时页内，避免与底层页面同名文本歧义）
    await tester.tap(find.descendant(
      of: find.byType(TimerScreen),
      matching: find.text('完成'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 任务自动完成，列表隐藏后显示空状态
    expect(app.taskById('t1')!.isDone, isTrue);
    // 主页面仍在栈底（若被多余 pop 弹掉即为黑屏）
    expect(navKey.currentState!.canPop(), isFalse, reason: '发生了双重 pop（黑屏）');
    expect(find.text('世界还是空的'), findsOneWidget, reason: '应回到待办主页');

    expect(tester.takeException(), isNull);
    app.dispose();
    await tester.pump();
  });

  // v1.2：每日打卡 + 习惯养成
  test('每日打卡与习惯达成', () async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();
    final t = await app.addTask(
      title: '每天喝水',
      isDaily: true,
      habitTargetDays: 3,
    );
    expect(t.isHabit, isTrue);
    expect(t.pendingNow, isTrue, reason: '今日未打卡时应为待办');

    await app.toggleCheckin(t.id);
    expect(t.checkedToday, isTrue);
    expect(t.checkinCount, 1);
    expect(t.streakDays, 1);
    expect(t.pendingNow, isFalse, reason: '今日已打卡后不再是待办');
    expect(app.pendingCountOf(null), 0);

    // 取消打卡（误点纠正）
    await app.toggleCheckin(t.id);
    expect(t.checkedToday, isFalse);
    expect(t.checkinCount, 0);

    // 打满 3 天 → 习惯自动完成
    await app.toggleCheckin(t.id);
    t.checkinDates = [
      TaskItem.dayKey(DateTime.now().subtract(const Duration(days: 2))),
      TaskItem.dayKey(DateTime.now().subtract(const Duration(days: 1))),
    ];
    await app.toggleCheckin(t.id);
    expect(t.checkinCount, 3);
    expect(t.isDone, isTrue, reason: '达成目标天数后习惯应自动完成');
    expect(t.pendingNow, isFalse);
    app.dispose();
  });

  // v1.2：打卡数据序列化往返
  test('打卡字段 JSON 序列化往返', () {
    final t = TaskItem(
      id: 't9',
      title: '跑步',
      isDaily: true,
      habitTargetDays: 60,
      checkinDates: ['2026-08-01', '2026-08-02'],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final j = t.toJson();
    expect(j['isDaily'], 1);
    expect(j['habitTargetDays'], 60);
    expect(j['checkinDates'], ['2026-08-01', '2026-08-02']);

    final t2 = TaskItem.fromJson(j);
    expect(t2.isDaily, isTrue);
    expect(t2.habitTargetDays, 60);
    expect(t2.checkinDates, ['2026-08-01', '2026-08-02']);
    expect(t2.checkinCount, 2);

    // 旧数据（无新字段）兼容
    final legacy = TaskItem.fromJson({
      'id': 't0',
      'title': '旧任务',
      'createdAt': '2026-08-01T00:00:00',
      'updatedAt': '2026-08-01T00:00:00',
    });
    expect(legacy.isDaily, isFalse);
    expect(legacy.habitTargetDays, 0);
    expect(legacy.checkinDates, isEmpty);
  });

  // v1.2：描述保存回归测试（修复编辑器重建导致输入丢失）
  testWidgets('编辑器输入标题与描述后保存成功', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppModel();

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: app,
      child: const MaterialApp(home: TaskEditorPage()),
    ));
    await tester.pump();

    await tester.enterText(
        find.widgetWithText(TextField, '标题 *').first, '测试任务');
    await tester.enterText(find.widgetWithText(TextField, '描述').first, '这是描述内容');
    await tester.pump();

    // 模拟计时器每秒 notifyListeners（描述丢失 bug 的触发条件）
    app.notifyListeners();
    await tester.pump(const Duration(seconds: 1));
    app.notifyListeners();
    await tester.pump(const Duration(seconds: 1));

    // 输入未被重建清空
    expect(find.text('这是描述内容'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final saved = app.tasks.last;
    expect(saved.title, '测试任务');
    expect(saved.description, '这是描述内容');

    app.dispose();
    await tester.pump();
  });
}
