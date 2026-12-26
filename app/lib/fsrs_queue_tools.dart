/// FSRS 队列管理工具：负荷均衡（Load Balance）与断签温和顺延（Postpone）。
///
/// 严格放在 `Fsrs._applyScheduling` / `Fsrs.apply` 外层：
///   - 绝不修改 FSRS 公式本体（保证与官方 `fsrs-rs` 24 项 oracle 用例逐字对拍）；
///   - 顺延只改 `srs.due`，绝不改 `last_review` / `stability` / `difficulty` / `study_log`。
library;

import 'dart:math' as math;

import 'fsrs.dart';

/// Anki 官方 `rslib/src/scheduler/states/fuzz.rs` 分段积分 Fuzz 窗口：
/// `<2.5d` 零扰动、`[2.5, 7)` 15%、`[7, 20)` 10%、`[20, ∞)` 5%，
/// 且通过复习满足 `minIvl >= elapsedDays + 1`，防止间隔倒退。
({int minIvl, int maxIvl}) ankiFuzzRange(
  double interval, {
  int elapsedDays = 0,
  int maxInterval = 36500,
}) {
  if (!interval.isFinite || interval < 2.5) {
    final v = interval.isFinite ? interval.round().clamp(1, maxInterval) : 1;
    return (minIvl: v, maxIvl: v);
  }
  const ranges = [
    (start: 2.5, end: 7.0, factor: 0.15),
    (start: 7.0, end: 20.0, factor: 0.10),
    (start: 20.0, end: double.infinity, factor: 0.05),
  ];
  var delta = 1.0;
  for (final r in ranges) {
    final span = math.min(interval, r.end) - r.start;
    if (span > 0) delta += r.factor * span;
  }
  var minIvl = (interval - delta).round();
  var maxIvl = (interval + delta).round();
  minIvl = math.max(2, minIvl);
  maxIvl = math.min(maxIvl, maxInterval);
  if (interval > elapsedDays) {
    minIvl = math.max(minIvl, elapsedDays + 1);
  }
  minIvl = math.min(minIvl, maxIvl);
  return (minIvl: minIvl, maxIvl: maxIvl);
}

/// 为复习卡挑选负载最轻的到期天数（升级为 Anki 官方 `fuzz.rs` 合法窗 + `elapsedDays + 1` 下界）。
///
/// [rawDays] 为 FSRS 原算出的间隔天数；[dayCounts] 为未来各天（相对今天的天数偏移）
/// 当前已排的到期复习卡数。间隔低于 [minDaysForBalance]（默认 3 天）直接原样返回；
/// 否则严格在 [ankiFuzzRange] 合法窗内选到期最少的一天，相等时优先离 [rawDays] 最近的天数。
int chooseBalancedDays(
  int rawDays,
  Map<int, int> dayCounts, {
  int elapsedDays = 0,
  int minDaysForBalance = 3,
}) {
  if (rawDays < minDaysForBalance) return rawDays;
  final fuzz = ankiFuzzRange(rawDays.toDouble(), elapsedDays: elapsedDays);
  final lo = fuzz.minIvl;
  final hi = fuzz.maxIvl;
  if (lo >= hi) return rawDays.clamp(lo, hi);

  var bestDay = rawDays.clamp(lo, hi);
  var bestCount = dayCounts[bestDay] ?? 0;
  for (var d = lo; d <= hi; d++) {
    final c = dayCounts[d] ?? 0;
    final dist = (d - rawDays).abs();
    final bestDist = (bestDay - rawDays).abs();
    final symPreferRight =
        c == bestCount &&
        dist == bestDist &&
        bestDay != rawDays &&
        ((rawDays + c) & 1) == 1 &&
        d > bestDay;
    if (c < bestCount || (c == bestCount && dist < bestDist) || symPreferRight) {
      bestCount = c;
      bestDay = d;
    }
  }
  return bestDay;
}

/// 规划断签逾期复习卡的顺延排期（Postpone）。
///
/// 只应传入 `state == review` 且已逾期的复习卡：当提供 [nowMs] 与 [lastReviewByCard] 时，
/// 按当前预测可提取性 $R(t, S)$ 从高到低排序（保留率越高越安全，最先顺延），
/// 否则退化为按稳定度 [stability] 降序；取前 `ratio` 比例均匀摊到
/// `[tomorrowStartMs, tomorrowStartMs + postponeDays - 1]` 每天的 08:00。
List<({String cardId, int newDueMs})> planPostpone(
  List<({String cardId, double stability, int dueMs})> overdueReviewCards, {
  required int postponeDays,
  required double ratio,
  required int tomorrowStartMs,
  int? nowMs,
  Map<String, int>? lastReviewByCard,
}) {
  if (overdueReviewCards.isEmpty || postponeDays <= 0 || ratio <= 0) {
    return const [];
  }
  final sorted = [...overdueReviewCards];
  if (nowMs != null && lastReviewByCard != null) {
    double retrOf(({String cardId, double stability, int dueMs}) c) {
      final lr = lastReviewByCard[c.cardId];
      if (lr == null || lr >= nowMs) return 1.0;
      final elapsed = Fsrs.elapsedDaysSince(
        DateTime.fromMillisecondsSinceEpoch(lr),
        DateTime.fromMillisecondsSinceEpoch(nowMs),
      );
      return Fsrs.retrievability(elapsed, c.stability);
    }

    sorted.sort((a, b) {
      final cmp = retrOf(b).compareTo(retrOf(a));
      return cmp != 0 ? cmp : b.stability.compareTo(a.stability);
    });
  } else {
    sorted.sort((a, b) => b.stability.compareTo(a.stability));
  }
  final count = (sorted.length * ratio).round().clamp(1, sorted.length);
  // tomorrowStartMs 是次日 04:00 逻辑切日线，+4h 才落在真实 08:00 AM。
  const fourHoursMs = 4 * Duration.millisecondsPerHour;
  final out = <({String cardId, int newDueMs})>[];
  for (var i = 0; i < count; i++) {
    final dayOffset = i % postponeDays;
    final newDueMs = tomorrowStartMs +
        dayOffset * Duration.millisecondsPerDay +
        fourHoursMs;
    out.add((cardId: sorted[i].cardId, newDueMs: newDueMs));
  }
  return out;
}

/// 抽取印尼语词卡的近似词根桶（用于组内同根/形近词防干扰打散）。
String cardStemBucket(String cardId) {
  final tokens = cardId
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
      .split(RegExp(r'[\s-]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return cardId.toLowerCase();
  tokens.sort((a, b) => b.length.compareTo(a.length));
  var stem = tokens.first;
  if (stem.length >= 6) {
    final p = RegExp(
      r'^(?:meng|meny|mem|men|me|peng|peny|pem|pen|pe|ber|ter|per|di|ke|se)',
    ).firstMatch(stem);
    if (p != null && stem.length - p.end >= 3) {
      stem = stem.substring(p.end);
    }
  }
  if (stem.length >= 5) {
    final s = RegExp(r'(?:kannya|kan|nya|ku|mu|an|i)$').firstMatch(stem);
    if (s != null && s.start >= 3) {
      stem = stem.substring(0, s.start);
    }
  }
  return stem;
}

/// 组内同根/形近词防干扰打散（优先采用数据库真实词根 `baseWords[id]`，
/// 缺失时才回退 `cardStemBucket`；仅在局部窗口内将相邻同根词至少隔开 [minGap] 张）。
List<String> disperseSimilarCardIds(
  List<String> ids, {
  int minGap = 4,
  int lookahead = 12,
  Map<String, String>? baseWords,
}) {
  if (ids.length <= 2 || minGap <= 0) return List<String>.from(ids);
  String bucketOf(String id) {
    final bw = baseWords?[id]?.trim().toLowerCase() ?? '';
    if (bw.isNotEmpty) return 'root:$bw';
    return cardStemBucket(id);
  }

  final remaining = List<String>.from(ids);
  final out = <String>[];
  final recentStems = <String>[];

  while (remaining.isNotEmpty) {
    var pickIdx = 0;
    final limit = math.min(remaining.length, lookahead + 1);
    for (var i = 0; i < limit; i++) {
      final stem = bucketOf(remaining[i]);
      if (!recentStems.contains(stem)) {
        pickIdx = i;
        break;
      }
    }
    final chosen = remaining.removeAt(pickIdx);
    out.add(chosen);
    recentStems.add(bucketOf(chosen));
    if (recentStems.length > minGap) {
      recentStems.removeAt(0);
    }
  }
  return out;
}
