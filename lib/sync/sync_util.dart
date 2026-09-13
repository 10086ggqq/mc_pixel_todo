import 'dart:convert';

import 'package:crypto/crypto.dart';

// ============ 同步层公共工具：规范化 JSON / 哈希 / 实体字段读取 ============
// 同步层完全不认识 TaskItem / Folder 等模型类，只操作 Map<String, dynamic>，
// 这样换实体、换 Provider、做 E2E 加密都不需要改动同步算法。

/// 递归按 key 排序，保证同一份数据在任何设备上得到相同的 JSON 字符串
Object? canonicalize(Object? value) {
  if (value is Map) {
    final byKey = <String, Object?>{};
    for (final e in value.entries) {
      byKey[e.key.toString()] = e.value;
    }
    final keys = byKey.keys.toList()..sort();
    return {for (final k in keys) k: canonicalize(byKey[k])};
  }
  if (value is List) {
    return value.map(canonicalize).toList();
  }
  return value;
}

String canonicalJson(Object? value) => jsonEncode(canonicalize(value));

/// 内容哈希：集合级与实体级变化检测都基于它
String hashOf(Object? value) =>
    sha256.convert(utf8.encode(canonicalJson(value))).toString();

/// 深拷贝，避免同步过程改动到内存中的原始对象
Map<String, dynamic> deepCopy(Map<String, dynamic> src) =>
    jsonDecode(jsonEncode(src)) as Map<String, dynamic>;

// ---------- 实体字段读取（对旧 JSON 容错） ----------

String entityId(Map<String, dynamic> e) => (e['id'] ?? '').toString();

/// 任务用 title，文件夹用 name
String entityTitle(Map<String, dynamic> e) =>
    (e['title'] ?? e['name'] ?? '').toString();

void setEntityTitle(Map<String, dynamic> e, String title) {
  if (e.containsKey('title') || !e.containsKey('name')) {
    e['title'] = title;
  } else {
    e['name'] = title;
  }
}

DateTime? parseTime(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString());

DateTime epoch() => DateTime.fromMillisecondsSinceEpoch(0);

/// 实体最后修改时间：旧 JSON 没有 updatedAt 时回退到 createdAt
DateTime entityUpdatedAt(Map<String, dynamic> e) =>
    parseTime(e['updatedAt']) ?? parseTime(e['createdAt']) ?? epoch();

/// 该 JSON 条目是不是墓碑（软删除记录）
bool isTombstone(Map<String, dynamic> e) => parseTime(e['deletedAt']) != null;

// ---------- 同步字段的附加 / 剥离 ----------
//
// 业务模型（TaskItem / Folder …）本身不感知同步，
// 版本号、设备号、删除标记只在同步层以 JSON 字段形式承载（§22）。

/// 附加同步字段 -> 实体在远端 / 在同步层的形态
Map<String, dynamic> withSyncFields(
  Map<String, dynamic> entity, {
  required int version,
  required String deviceId,
}) {
  final out = Map<String, dynamic>.from(entity);
  out['version'] = version;
  out['deviceId'] = deviceId;
  // 旧 JSON 没有 updatedAt 时补一个，保证 LWW 有可比字段（§22）
  out['updatedAt'] = entityUpdatedAt(entity).toIso8601String();
  return out;
}

/// 剥离同步专用字段 -> 纯业务内容（写回本地 / 计算内容哈希时使用）
Map<String, dynamic> stripSync(Map<String, dynamic> json) {
  final out = Map<String, dynamic>.from(json);
  out.remove('version');
  out.remove('deviceId');
  out.remove('deletedAt');
  out.remove('hash');
  out.remove('lastSynced');
  return out;
}
