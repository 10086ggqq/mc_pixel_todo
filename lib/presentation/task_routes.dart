import 'package:flutter/material.dart';
import 'todo/task_detail_page.dart';
import 'todo/task_editor.dart';

// ============ 任务页面路由（供各页面统一调用） ============

void showTaskDetail(BuildContext context, String taskId) {
  Navigator.of(context).push(
    PageRouteBuilder(
      pageBuilder: (_, __, ___) => TaskDetailPage(taskId: taskId),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
            .animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
    ),
  );
}

void showTaskEditor(
  BuildContext context, {
  String? taskId,
  String? parentId,
  String? folderId,
}) {
  Navigator.of(context).push(
    PageRouteBuilder(
      pageBuilder: (_, __, ___) => TaskEditorPage(
        taskId: taskId,
        parentId: parentId,
        folderId: folderId,
      ),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
            .animate(anim),
        child: FadeTransition(opacity: anim, child: child),
      ),
    ),
  );
}
