/// Anki 风格近 12 周学习热力图（纯 Flutter，基于每日 study_log 作答次数）。
library;

import 'package:flutter/material.dart';

import '../fsrs.dart' show Fsrs;
import '../theme/k_colors.dart';

class HeatmapCell {
  final String dateKey;
  final int count;
  final int level; // 0..4

  const HeatmapCell({
    required this.dateKey,
    required this.count,
    required this.level,
  });
}

class HeatmapGridData {
  final List<List<HeatmapCell?>> columns;
  final int activeDays;
  final int totalReviews;
  final int totalDays;

  const HeatmapGridData({
    required this.columns,
    required this.activeDays,
    required this.totalReviews,
    required this.totalDays,
  });
}

int _heatmapLevel(int count) {
  if (count <= 0) return 0;
  if (count < 10) return 1;
  if (count < 25) return 2;
  if (count < 50) return 3;
  return 4;
}

String _fmtDateKey(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

HeatmapGridData buildHeatmapGrid(
  Map<String, ({int easy, int know, int fuzzy, int forget})> daily, {
  int weeks = 12,
  DateTime? today,
}) {
  final shifted = (today ?? DateTime.now()).subtract(
    const Duration(hours: Fsrs.kRolloverHour),
  );
  final endDay = DateTime(shifted.year, shifted.month, shifted.day);
  // 周一为每周第 1 行（weekday: 1=Mon..7=Sun）
  final thisMonday = endDay.subtract(Duration(days: endDay.weekday - 1));
  final startMonday = thisMonday.subtract(Duration(days: (weeks - 1) * 7));

  final columns = <List<HeatmapCell?>>[];
  var activeDays = 0;
  var totalReviews = 0;
  var totalDays = 0;

  for (var w = 0; w < weeks; w++) {
    final col = <HeatmapCell?>[];
    for (var dow = 0; dow < 7; dow++) {
      final d = startMonday.add(Duration(days: w * 7 + dow));
      if (d.isAfter(endDay)) {
        col.add(null);
        continue;
      }
      totalDays++;
      final key = _fmtDateKey(d);
      final rec = daily[key];
      final count = rec == null
          ? 0
          : (rec.easy + rec.know + rec.fuzzy + rec.forget);
      if (count > 0) {
        activeDays++;
        totalReviews += count;
      }
      col.add(HeatmapCell(
        dateKey: key,
        count: count,
        level: _heatmapLevel(count),
      ));
    }
    columns.add(col);
  }

  return HeatmapGridData(
    columns: columns,
    activeDays: activeDays,
    totalReviews: totalReviews,
    totalDays: totalDays,
  );
}

class ReviewHeatmapCard extends StatelessWidget {
  final Map<String, ({int easy, int know, int fuzzy, int forget})> daily;
  final int weeks;
  final DateTime? today;

  const ReviewHeatmapCard({
    super.key = const ValueKey('stats.reviewHeatmap'),
    required this.daily,
    this.weeks = 12,
    this.today,
  });

  Color _cellColor(KColors k, int level) => switch (level) {
        1 => k.brand.withValues(alpha: 0.22),
        2 => k.brand.withValues(alpha: 0.45),
        3 => k.brand.withValues(alpha: 0.72),
        4 => k.brand,
        _ => k.nFaint2.withValues(alpha: 0.14),
      };

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final grid = buildHeatmapGrid(daily, weeks: weeks, today: today);
    const weekLabels = ['一', '', '三', '', '五', '', '日'];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '近 $weeks 周学习热力图',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: k.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '活跃 ${grid.activeDays} 天 · 共 ${grid.totalReviews} 词次',
                style: TextStyle(fontSize: 11.5, color: k.t3),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  for (var r = 0; r < 7; r++)
                    Container(
                      width: 16,
                      height: 14,
                      margin: EdgeInsets.only(bottom: r < 6 ? 4 : 0),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        weekLabels[r],
                        style: TextStyle(fontSize: 10, color: k.t3),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final col in grid.columns)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            children: [
                              for (var r = 0; r < 7; r++)
                                Padding(
                                  padding: EdgeInsets.only(bottom: r < 6 ? 4 : 0),
                                  child: col[r] == null
                                      ? const SizedBox(height: 14)
                                      : Tooltip(
                                          message:
                                              '${col[r]!.dateKey} · ${col[r]!.count} 词次',
                                          child: Container(
                                            height: 14,
                                            decoration: BoxDecoration(
                                              color: _cellColor(k, col[r]!.level),
                                              borderRadius:
                                                  BorderRadius.circular(3.5),
                                            ),
                                          ),
                                        ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text('少', style: TextStyle(fontSize: 10.5, color: k.t3)),
              const SizedBox(width: 5),
              for (var lv = 0; lv <= 4; lv++)
                Container(
                  width: 11,
                  height: 11,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: _cellColor(k, lv),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              const SizedBox(width: 5),
              Text('多', style: TextStyle(fontSize: 10.5, color: k.t3)),
            ],
          ),
        ],
      ),
    );
  }
}
