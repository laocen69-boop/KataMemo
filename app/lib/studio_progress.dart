/// 听 / 说 / 写三大工坊共用的间隔复习与错题进度模型（纯 Dart · 零 Flutter 依赖）。
///
/// 原本 `ListeningProgress`、`SpeakingProgress`、`WritingProgress` 三份逐字复制，
/// 统一收口到这里并通过 `typedef` 保持原有类名与全部构造函数/序列化格式 100% 兼容。
library;

import 'dart:convert';
import 'dart:math' as math;

class StudioProgressData {
  static const List<int> dayIntervals = [3, 7, 18, 45];

  final Set<String> doneIds;
  final Set<String> wrongIds;
  final Map<String, int> nextReviewMs;
  final Map<String, int> masteryReps;

  const StudioProgressData({
    this.doneIds = const {},
    this.wrongIds = const {},
    this.nextReviewMs = const {},
    this.masteryReps = const {},
  });

  bool isDueReview(String itemId, int nowMs) {
    final due = nextReviewMs[itemId];
    return due != null && due <= nowMs;
  }

  int dueReviewCount(Iterable<String> candidateIds, int nowMs) {
    var count = 0;
    for (final id in candidateIds) {
      if (isDueReview(id, nowMs)) count++;
    }
    return count;
  }

  StudioProgressData recordResult(
    String itemId, {
    required bool mastered,
    int? nowMs,
  }) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    const dayMs = 86400000;
    final nextDone = {...doneIds};
    final nextWrong = {...wrongIds};
    final nextDue = {...nextReviewMs};
    final nextReps = {...masteryReps};

    if (mastered) {
      nextDone.add(itemId);
      nextWrong.remove(itemId);
      final reps = (nextReps[itemId] ?? 0) + 1;
      nextReps[itemId] = reps;
      final days = dayIntervals[math.min(reps - 1, dayIntervals.length - 1)];
      nextDue[itemId] = now + days * dayMs;
    } else {
      nextWrong.add(itemId);
      nextReps[itemId] = 0;
      nextDue[itemId] = now + dayMs;
    }

    return StudioProgressData(
      doneIds: nextDone,
      wrongIds: nextWrong,
      nextReviewMs: nextDue,
      masteryReps: nextReps,
    );
  }

  String toJsonString() => jsonEncode({
        'done': doneIds.toList(),
        'wrong': wrongIds.toList(),
        'nextReviewMs': nextReviewMs,
        'masteryReps': masteryReps,
      });

  factory StudioProgressData.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const StudioProgressData();
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map) return const StudioProgressData();
      Set<String> readSet(String k) => {
            for (final v in (obj[k] as List? ?? const []))
              if (v != null && v.toString().isNotEmpty) v.toString(),
          };
      Map<String, int> readIntMap(String k) {
        final rawMap = obj[k];
        if (rawMap is! Map) return const {};
        return {
          for (final e in rawMap.entries)
            if (e.value is num) e.key.toString(): (e.value as num).toInt(),
        };
      }

      return StudioProgressData(
        doneIds: readSet('done'),
        wrongIds: readSet('wrong'),
        nextReviewMs: readIntMap('nextReviewMs'),
        masteryReps: readIntMap('masteryReps'),
      );
    } catch (_) {
      return const StudioProgressData();
    }
  }
}

/// 实战工坊续学游标存储键（仅存轻量的当前题号/级别/模式，零 Schema 改动）。
const String kStudioResumeMetaKey = 'studio_resume_v1';

/// 从 `studio_resume_v1` JSON 字符串读取指定工坊的游标字典。
Map<String, dynamic> parseStudioResumeSection(String? raw, String section) {
  if (raw == null || raw.trim().isEmpty) return const {};
  try {
    final obj = jsonDecode(raw);
    if (obj is! Map) return const {};
    final sec = obj[section];
    if (sec is! Map) return const {};
    return Map<String, dynamic>.from(sec);
  } catch (_) {
    return const {};
  }
}

/// 合并更新 `studio_resume_v1` 中指定工坊的游标，保留其他工坊数据。
String mergeStudioResumeSection(
  String? existingRaw,
  String section,
  Map<String, Object?> data,
) {
  final root = <String, dynamic>{};
  if (existingRaw != null && existingRaw.trim().isNotEmpty) {
    try {
      final obj = jsonDecode(existingRaw);
      if (obj is Map) root.addAll(Map<String, dynamic>.from(obj));
    } catch (_) {}
  }
  root[section] = data;
  return jsonEncode(root);
}
