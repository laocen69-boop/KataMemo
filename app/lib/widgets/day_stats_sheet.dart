/// 「某一天的学习数据」底部弹窗（第五十七轮从 `profile_screen` 抽出）。
///
/// 原先只有「我的 → 打卡日历」能点开它；统计页的趋势图柱顶、热力图格子
/// 也要点开同一样东西。抽出来是因为**两份实现一定会漂**——上一轮
/// 「已选单词卡 / 词组卡片的分母不一致」就是这么来的（见 `db.dart` 的
/// `bookProgress` 注释）。现在两处 import 同一个 `showDayStatsSheet`。
///
/// 数字全部来自 `AppDb.dayStatsAt()`（口径与统计页/学习页同源）；
/// 没学过的那天也会弹，只是写「这天没有学习记录」——比「点了没反应」清楚。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/k_colors.dart';
import '../app_state.dart';
import '../db.dart';
import '../ratings.dart';
import 'speak_button.dart' show kSpeakGreen;

/// 已经有一个日详情弹窗开着：日历格子、趋势图柱顶连点不要再叠第二个。
/// （2026-10-31 用户：「这个弹窗在点击多次后会发生叠加」。）
bool _daySheetOpen = false;

/// 弹出「这一天」的学习数据。调用方传日期，其余自取。
Future<void> showDayStatsSheet(BuildContext context, DateTime day) async {
  if (_daySheetOpen) return;
  _daySheetOpen = true;
  try {
    await _showDayStatsSheetBody(context, day);
  } finally {
    _daySheetOpen = false;
  }
}

Future<void> _showDayStatsSheetBody(BuildContext context, DateTime day) async {
  final app = context.read<AppState>();
  final DayStats s = await app.db.dayStatsAt(day);
  // 签到态单独查（meta 的 `checkin:` 记录）：弹窗要多说一句
  // 「这天完成了全部任务」，用户才知道实心圆是什么意思。
  final signed = await app.db.isSignedDay(day);
  if (!context.mounted) return;
  const wk = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  final title = '${day.year}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')} · ${wk[day.weekday - 1]}';
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            if (s.isEmpty && !signed)
              Text('这天没有学习记录',
                  style: TextStyle(fontSize: 13, color: context.k.nT2))
            else ...[
              // 签到行（第三十三轮）：有签到记录就说清「完成了全部任务」，
              // 只学了但没做完的不写（那正是「学过 ≠ 签到」要表达的差别）。
              if (signed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Icon(Icons.check_circle, size: 16, color: kSpeakGreen),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text('这天完成了全部学习任务（已自动签到）',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: kSpeakGreen)),
                    ),
                  ]),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${s.words}',
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: kSpeakGreen)),
                  const SizedBox(width: 4),
                  const Text('词', style: TextStyle(fontSize: 13)),
                  const SizedBox(width: 14),
                  Text('作答 ${s.answers} 次',
                      style: TextStyle(fontSize: 13, color: context.k.nT2)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _DayChip(label: '新学', value: s.newWords, color: kSpeakGreen),
                  const SizedBox(width: 8),
                  _DayChip(
                      label: '复习',
                      value: s.reviewWords,
                      color: const Color(0xFF7A8B99)),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 10),
              // 四档配色与学习页四个评分键**同一份**（ratings.dart）。
              // 轻松必须单独列一格：2026-10-31 之前 dayStatsAt 只分三档，
              // rating=3 在 switch 里没有分支被丢掉，三档之和会小于上面的「词」数。
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DayChip(label: '轻松', value: s.easy, color: kRatingEasy),
                  _DayChip(label: '记得', value: s.know, color: kRatingKnow),
                  _DayChip(label: '吃力', value: s.fuzzy, color: kRatingFuzzy),
                  _DayChip(label: '再记', value: s.forget, color: kRatingForget),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '四档按「当天这个词第一次怎么答的」分档（与统计页趋势同一条口径，'
                '趋势图也是这四条线）；「词」是去重后的个数，'
                '「次」是作答次数（同一张卡答几遍算几次）。',
                style: TextStyle(
                    fontSize: 11.5, color: context.k.nFaint2, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _DayChip extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _DayChip(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: color)),
          const SizedBox(width: 6),
          Text('$value',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}
