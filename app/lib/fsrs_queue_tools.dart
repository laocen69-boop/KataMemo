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
