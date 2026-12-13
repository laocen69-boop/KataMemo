library;

import 'dart:math' as math;

import 'fsrs.dart';

int chooseBalancedDays(
  int rawDays,
  Map<int, int> dayCounts, {
  int minDaysForBalance = 4,
}) {
  if (rawDays < minDaysForBalance) return rawDays;
  final delta = math.max(1, (rawDays * 0.05).round()).clamp(1, 7);
  final lo = math.max(2, rawDays - delta);
  final hi = rawDays + delta;

  var bestDay = rawDays;
  var bestCount = dayCounts[rawDays] ?? 0;
  for (var d = lo; d <= hi; d++) {
    final c = dayCounts[d] ?? 0;
    final dist = (d - rawDays).abs();
    final bestDist = (bestDay - rawDays).abs();
    final symPreferRight =
        c == bestCount && dist == bestDist && bestDay != rawDays && ((rawDays + c) & 1) == 1 && d > bestDay;
    if (c < bestCount || (c == bestCount && dist < bestDist) || symPreferRight) {
      bestCount = c;
      bestDay = d;
    }
  }
  return bestDay;
}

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
      final elapsed = (nowMs - lr) / Duration.millisecondsPerDay;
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
  const eightHoursMs = 8 * Duration.millisecondsPerHour;
  final out = <({String cardId, int newDueMs})>[];
  for (var i = 0; i < count; i++) {
    final dayOffset = i % postponeDays;
    final newDueMs = tomorrowStartMs +
        dayOffset * Duration.millisecondsPerDay +
        eightHoursMs;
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

/// 组内同根/形近词防干扰打散（保持原桶边界，仅在局部窗口内把相邻同根词至少隔开 [minGap] 张）。
List<String> disperseSimilarCardIds(
  List<String> ids, {
  int minGap = 4,
  int lookahead = 12,
}) {
  if (ids.length <= 2 || minGap <= 0) return List<String>.from(ids);
  final remaining = List<String>.from(ids);
  final out = <String>[];
  final recentStems = <String>[];

  while (remaining.isNotEmpty) {
    var pickIdx = 0;
    final limit = math.min(remaining.length, lookahead + 1);
    for (var i = 0; i < limit; i++) {
      final stem = cardStemBucket(remaining[i]);
      if (!recentStems.contains(stem)) {
        pickIdx = i;
        break;
      }
    }
    final chosen = remaining.removeAt(pickIdx);
    out.add(chosen);
    recentStems.add(cardStemBucket(chosen));
    if (recentStems.length > minGap) {
      recentStems.removeAt(0);
    }
  }
  return out;
}
