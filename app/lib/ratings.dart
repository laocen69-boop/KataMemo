/// 四档评分的**统一配色**：学习页的评分按钮、统计页趋势图的「记住」色、
/// 卡片页记忆历史的小格子都从这里取。
///
/// 为什么单列一份：2026-09-19 用户要「学习趋势那个进度条要显示记得模糊困难的
/// 区分」，这几档于是同时出现在多个页面。写在两处就会出现「按钮是砖红、
/// 图例是纯红」这种对不上——项目里同一个口径抄多份的教训见 AGENTS.md §7.54。
///
/// 配色是**本项目自定义**的（2026-10-04 第四十七轮调整：主色对齐品牌绿
/// `#4CAF8D` 系，降低饱和让四档在同一屏上不打架；旧值注释里自记取自竞品
/// 实机截图，属版权风险点，已全部换掉）。
///
/// ⚠️ 2026-11-02：趋势图补上第四档「轻松」（[kRatingEasy]）——此前 SQL 折叠
/// 只认 0/1/2，`rating 3` 整段丢失，图例与折线都少一条。
library;

import 'package:flutter/material.dart';

// 2026-10-24 用户：「那四个按键颜色也太浅了，轻松和认识都分不开了，很难看」
// ⇒ 四档拉成四个色相（蓝 / 绿 / 橙 / 红），饱和度整体调高；按钮底色也加深（见 `_RateButton`）。

/// 记得 / 认识（新学卡上写「认识」，复习卡上写「记得」，FSRS Good 主干档）
const Color kRatingKnow = Color(0xFF22A06B);

/// 吃力 / 有印象（FSRS Hard 低配通过档）
const Color kRatingFuzzy = Color(0xFFE8920C);

/// 再记 / 不认识（FSRS Again 重学档；柔化暖珊瑚红，降低惩罚压迫感）
const Color kRatingForget = Color(0xFFD65A47);

/// 秒答 / 早就会了（FSRS Easy 跳级档，视觉弱化引导少点）
const Color kRatingEasy = Color(0xFF2F7FD8);

/// 图例顺序：统计页趋势图**从左到右**就是这个顺序，与学习页评分按钮
/// （秒答 / 记得 / 吃力 / 再记）一致，用户不用重新认一遍配色。
const List<({String label, Color color})> kRatingLegend = [
  (label: '秒答', color: kRatingEasy),
  (label: '记得', color: kRatingKnow),
  (label: '吃力', color: kRatingFuzzy),
  (label: '再记', color: kRatingForget),
];

/// 评级（0 再记 / 1 吃力 / 2 记得 / 3 秒答）→ 颜色。
///
/// 学习页的评分按钮、统计页趋势图、卡片页的**记忆历史**小格子都走这一个出口。
Color ratingColor(int r) => r >= 3
    ? kRatingEasy
    : (r >= 2 ? kRatingKnow : (r == 1 ? kRatingFuzzy : kRatingForget));

/// 评级 → **记忆历史**格子上的标签。
String ratingName(int r) =>
    r >= 3 ? '秒答' : (r >= 2 ? '记得' : (r == 1 ? '吃力' : '再记'));
