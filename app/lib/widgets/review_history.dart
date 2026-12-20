import 'package:flutter/material.dart';

import '../ratings.dart';
import '../theme/k_colors.dart';

String formatReviewHistoryLine({
  required List<({DateTime day, int dayNo, int rating})> days,
  required int logs,
  List<int> today = const [],
  DateTime? now,
}) {
  if (days.isEmpty) return '';
  final last = days.last;
  final ref = now ?? DateTime.now();
  final todayUtc = DateTime.utc(ref.year, ref.month, ref.day);
  final lastUtc = DateTime.utc(last.day.year, last.day.month, last.day.day);
  final gap = todayUtc.difference(lastUtc).inDays;
  final when = gap == 0
      ? '今天'
      : gap == 1
          ? '昨天'
          : gap > 1
              ? '$gap 天前'
              : '${last.day.month}月${last.day.day}日';
  final count = logs > 0 ? logs : days.length;
  final lastRating = today.isNotEmpty ? today.last : last.rating;
  return '已学 $count 次 · 上次 $when（${ratingName(lastRating)}）';
}

class ReviewHistory extends StatelessWidget {
  const ReviewHistory({
    super.key,
    required this.days,
    required this.logs,
    this.today = const [],
    this.now,
    this.cardId,
  });

  final String? cardId;
  final List<({DateTime day, int dayNo, int rating})> days;
  final int logs;
  final List<int> today;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final text = formatReviewHistoryLine(
      days: days,
      logs: logs,
      today: today,
      now: now,
    );
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Center(
        child: Text(
          text,
          key: const ValueKey('review-history-line'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: context.k.g400),
        ),
      ),
    );
  }
}
