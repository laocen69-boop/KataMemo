/// 中-印尼模式（`zh2id`）客观计时与印尼语词长自适应流畅度引擎。
///
/// 设计依据（ACT-R / SlimStampen 反应时驱动记忆思路 × 印尼语黏着语特征）：
///   1. 印尼语多词缀派生词常见 10–18 字母（如 `mempertimbangkan`、`pertanggungjawaban`），
///      不可采用固定 5 秒阈值一刀切，必须按目标词有效字母数线性放宽；
///   2. 仅作正向轻量计时（不做制造焦虑的倒计时），切后台自动停表；
///   3. 拼写题答对时：
///      - 用过渐进提示、或因同根/近义重试、或耗时超出词长自适应流畅上限 → 客观记为
///        `Fsrs.ratingFuzzy`（吃力想起，安排更早巩固）；
///      - 其余流畅答对 → 记为 `Fsrs.ratingKnow`（记得）；
///   4. 非拼写中-印尼看义想词卡：翻面后提供温和的客观耗时参考锚点，帮助用户减少主观纠结。
library;

import 'fsrs.dart';

/// 格式化客观回忆时长（如 `2.4s` / `1m05s`），封顶 5 分钟防止极端值干扰显示。
String formatRecallDuration(int ms) {
  final safe = ms.clamp(0, 300000);
  if (safe < 60000) {
    return '${(safe / 1000.0).toStringAsFixed(1)}s';
  }
  final totalSec = safe ~/ 1000;
  final m = totalSec ~/ 60;
  final s = (totalSec % 60).toString().padLeft(2, '0');
  return '${m}m${s}s';
}

/// 按印尼语目标词有效字母数计算拼写流畅度阈值 `(fastMs, slowMs)`：
/// - 4 字母短词：`fast = 2.6s`, `slow = 6.6s`
/// - 8 字母中词：`fast = 4.0s`, `slow = 9.2s`
/// - 14 字母长派生词：`fast = 6.1s`, `slow = 13.1s`
/// - 封顶：`slowMs <= 20000`（20 秒）
({int fastMs, int slowMs}) zh2idFluencyThresholds(String targetWord) {
  final letters = targetWord.replaceAll(RegExp(r'[^A-Za-z]'), '').length;
  final effectiveLen = letters.clamp(2, 24);
  final fastMs = (1200 + effectiveLen * 350).clamp(1800, 10000);
  final slowMs = (4000 + effectiveLen * 650).clamp(5500, 20000);
  return (fastMs: fastMs, slowMs: slowMs);
}

/// 拼写题答对后的客观评级结果。
class Zh2IdTimingVerdict {
  final int rating;
  final int elapsedMs;
  final bool slowDowngraded;
  final String feedback;

  const Zh2IdTimingVerdict({
    required this.rating,
    required this.elapsedMs,
    required this.slowDowngraded,
    required this.feedback,
  });
}

/// 根据客观耗时、提示使用与同根/近义重试情况，计算拼写题答对后的 FSRS 客观评级。
Zh2IdTimingVerdict zh2idObjectiveSpellVerdict({
  required int elapsedMs,
  required String targetWord,
  required bool usedHint,
  required bool retriedNearMiss,
}) {
  final safeMs = elapsedMs.clamp(0, 300000);
  final tStr = formatRecallDuration(safeMs);
  if (usedHint) {
    return Zh2IdTimingVerdict(
      rating: Fsrs.ratingFuzzy,
      elapsedMs: safeMs,
      slowDowngraded: false,
      feedback: '$tStr · 用提示答对，记为「吃力」（本轮再巩固）',
    );
  }
  if (retriedNearMiss) {
    return Zh2IdTimingVerdict(
      rating: Fsrs.ratingFuzzy,
      elapsedMs: safeMs,
      slowDowngraded: false,
      feedback: '$tStr · 修正后答对，记为「吃力」（本轮再巩固）',
    );
  }
  final th = zh2idFluencyThresholds(targetWord);
  if (safeMs > th.slowMs) {
    return Zh2IdTimingVerdict(
      rating: Fsrs.ratingFuzzy,
      elapsedMs: safeMs,
      slowDowngraded: true,
      feedback: '$tStr · 提取偏慢，已按「吃力」安排本轮巩固与保守排期',
    );
  }
  if (safeMs <= th.fastMs) {
    return Zh2IdTimingVerdict(
      rating: Fsrs.ratingKnow,
      elapsedMs: safeMs,
      slowDowngraded: false,
      feedback: '$tStr · 流畅拼出',
    );
  }
  return Zh2IdTimingVerdict(
    rating: Fsrs.ratingKnow,
    elapsedMs: safeMs,
    slowDowngraded: false,
    feedback: '$tStr · 拼写正确',
  );
}

/// 非拼写 `zh2id`（看中文想印尼语翻面自评）翻面后的温和客观参考提示。
String zh2idFlipAdvice(int elapsedMs, {required bool isNew}) {
  final safeMs = elapsedMs.clamp(0, 300000);
  final tStr = formatRecallDuration(safeMs);
  if (safeMs <= 2200) {
    return '本次回忆 $tStr · 脱口而出${isNew ? '（已掌握/认识）' : '（轻松/记得）'}';
  }
  if (safeMs <= 5500) {
    return '本次回忆 $tStr · 节奏正常${isNew ? '（认识）' : '（记得）'}';
  }
  return '本次回忆 $tStr · 若自己想起了可点「${isNew ? '勉强' : '吃力'}」（本轮再巩固），忘了或只眼熟必按「${isNew ? '不认识' : '再记'}」';
}
