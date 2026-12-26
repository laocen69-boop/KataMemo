/// 印尼语 FSRS-6 2×2 实验沙盒调度引擎（纯 Dart · 零主库依赖 · 零全局状态污染）。
///
/// 算法每一层均严格对齐开源社区与官方参考实现，不拍脑袋魔改核心参数：
/// 1. **核心记忆模型（FSRS-6）**：逐字对齐 `open-spaced-repetition/fsrs-rs`
///    （`src/model.rs` + `src/inference.rs`，官方默认 21 权重 `Fsrs.defaultW`）与
///    `ts-fsrs`（`next_short_term_stability` 同日短时公式 $w_{17}\text{–}w_{19}$）；
///    强制锁死 `Fsrs.defaultW` 与 `kExpRetention = 0.90`，不受主 App 个性化权重或设置影响。
/// 2. **合法 Fuzz 区间**：逐字移植 Anki 官方 Rust 后端
///    `rslib/src/scheduler/states/fuzz.rs` 的 `FUZZ_RANGES` 分段积分公式
///    （`<2.5d` 零扰动、`[2.5, 7)` 15%、`[7, 20)` 10%、`[20, ∞)` 5%）。
/// 3. **复习期同根分散（`DB` 主动层）**：移植 `open-spaced-repetition/fsrs4anki-helper`
///    `schedule/disperse_siblings.py` 思路——严格限定在合法 Fuzz 区间内，
///    选择使同词根兄弟卡最小间隔最大化的 `targetDay`，不破坏目标保留率曲线。
/// 4. **复习期同根非破坏性埋葬（`DB` 被动层）**：逐字对齐 Anki V3 `sched-buried`
///    非破坏性「答题触发临时埋葬（bury-on-answer）」机制——打开页面预览绝不改写库；
///    仅当用户实际作答某张 `DB` 卡时，将其余当日到期且未达上限的同根 `review` 兄弟卡
///    标记 `buriedUntilDay = todayDay`（**绝不篡改原始 `dueDay`**，次日 04:00 切日自动解埋），
///    并设 `kMaxConsecutiveBuries = 2` 防饥饿闸门，记录 `buriedCount` 供统计协变量控制。
/// 5. **新学排课（`CE` vs `DE`）**：24 词根簇 × 4 词 = 96 词，采用 4 臂循环拉丁方与
///    3 × 4 会话对称块（每会话固定 8 新词），数学上保证四格平均首次学习会话严格相等
///    （`2.5 / 6.5 / 10.5`，全期 `6.500`），彻底消除近因效应。
library;

import 'dart:math' as math;

import 'fsrs.dart' show Fsrs;

/// 实验锁定目标保留率（Anki / FSRS 官方默认值）。
const double kExpDefaultRetention = 0.90;

/// 单卡连续被同根顺延的最大次数（防饥饿保护闸门）。
const int kMaxConsecutiveBuries = 2;

/// Anki 标准凌晨切日时间（04:00）：大学生 23:55–01:30 熬夜刷卡仍归属同一学习日，
/// 防止午夜 00:00 劈裂同一次新学会话或凌晨 00:01 提前解锁次日新词。
const int kExpRolloverHour = 4;

/// 组内答错回队间距（与主 App 一致，确保同簇 4 词对比完后再隔 2 张复测）。
const int kExpRelearnGap = 6;

/// 2×2 实验条件枚举（另含 `filler` 孤立填充词，走标准独立 FSRS-6，不计入 2×2 主效应）。
enum ExpCondition {
  ceCi('ce_ci', clusteredEncoding: true, dispersedReview: false),
  ceDb('ce_db', clusteredEncoding: true, dispersedReview: true),
  deCi('de_ci', clusteredEncoding: false, dispersedReview: false),
  deDb('de_db', clusteredEncoding: false, dispersedReview: true),
  filler('filler', clusteredEncoding: false, dispersedReview: false);

  final String code;
  final bool clusteredEncoding;
  final bool dispersedReview;
  const ExpCondition(
    this.code, {
    required this.clusteredEncoding,
    required this.dispersedReview,
  });

  bool get isExperimental => this != ExpCondition.filler;

  static const List<ExpCondition> experimentalValues = [
    ExpCondition.ceCi,
    ExpCondition.ceDb,
    ExpCondition.deCi,
    ExpCondition.deDb,
  ];

  static ExpCondition fromCode(String code) => ExpCondition.values.firstWhere(
        (c) => c.code == code,
        orElse: () => throw ArgumentError('Unknown ExpCondition: $code'),
      );
}

/// 沙盒内卡片状态枚举（对齐 Anki / FSRS-6 四态）。
enum ExpCardPhase {
  newCard(0),
  learning(1),
  review(2),
  relearning(3);

  final int code;
  const ExpCardPhase(this.code);

  static ExpCardPhase fromCode(int c) => ExpCardPhase.values.firstWhere(
        (p) => p.code == c,
        orElse: () => ExpCardPhase.newCard,
      );
}

/// 一个实验词根簇（固定 4 张同词根派生词）。
class ExpRootFamily {
  final String rootId;
  final int setIndex; // 0..3（配对等价的 4 个词组 G0..G3）
  final List<String> cardIds; // 长度必须为 4

  const ExpRootFamily({
    required this.rootId,
    required this.setIndex,
    required this.cardIds,
  }) : assert(cardIds.length == 4, 'Each root family must contain 4 cards');
}

/// 沙盒单卡状态（持久化于 `katamemo_exp_v1.db` 的 `exp_srs` 表）。
class ExpCardState {
  final String cardId;
  final String rootId;
  final ExpCondition condition;
  final ExpCardPhase phase;
  final double stability;
  final double difficulty;
  final int reps;
  final int lapses;
  final int? firstSeenDay; // 本地日历天索引（days since epoch）
  final int? lastReviewDay; // 本地日历天索引
  final int? lastReviewTs; // 毫秒时间戳（用于 4h 会话边界判定）
  final int? dueDay; // 原始 FSRS 计划到期日历天索引（Anki V3 原则：埋葬绝不篡改此字段）
  final int? buriedUntilDay; // Anki V3 sched-buried：临时埋葬截止逻辑日（次日 04:00 自动解埋）
  final int buriedCount; // 当前连续被同根埋葬次数（复习后清零）
  final int totalBuriedCount; // 全期累计被埋葬次数（供论文汇报代价）
  final bool priorKnown; // 首见即点 Easy（「已掌握」）标记

  const ExpCardState({
    required this.cardId,
    required this.rootId,
    required this.condition,
    this.phase = ExpCardPhase.newCard,
    this.stability = 0.0,
    this.difficulty = 5.0,
    this.reps = 0,
    this.lapses = 0,
    this.firstSeenDay,
    this.lastReviewDay,
    this.lastReviewTs,
    this.dueDay,
    this.buriedUntilDay,
    this.buriedCount = 0,
    this.totalBuriedCount = 0,
    this.priorKnown = false,
  });

  bool get isIntradayStep =>
      phase == ExpCardPhase.learning || phase == ExpCardPhase.relearning;

  /// 是否在指定逻辑学习日处于 Anki V3 临时埋葬态（次日 04:00 自动解埋）。
  bool isBuriedOn(int todayDay) =>
      buriedUntilDay != null && buriedUntilDay! >= todayDay;

  /// 是否满足「跨天同根埋葬」成熟门槛（方案 A：保护 2d 短间隔不被早埋葬强制逾期）：
  /// 仅对已完成至少 2 次作答且原始排定间隔 >= 3 天的成熟 `review` 卡执行跨天埋葬；
  /// 首复与短间隔卡仅在当组队列内通过 `_separateSameRootInQueue` 拉开间距。
  bool get isMatureForCrossDayBury =>
      phase == ExpCardPhase.review &&
      reps >= 2 &&
      lastReviewDay != null &&
      dueDay != null &&
      (dueDay! - lastReviewDay!) >= 3;

  ExpCardState copyWith({
    ExpCardPhase? phase,
    double? stability,
    double? difficulty,
    int? reps,
    int? lapses,
    int? firstSeenDay,
    int? lastReviewDay,
    int? lastReviewTs,
    int? dueDay,
    int? buriedUntilDay,
    bool clearBuriedUntilDay = false,
    int? buriedCount,
    int? totalBuriedCount,
    bool? priorKnown,
  }) =>
      ExpCardState(
        cardId: cardId,
        rootId: rootId,
        condition: condition,
        phase: phase ?? this.phase,
        stability: stability ?? this.stability,
        difficulty: difficulty ?? this.difficulty,
        reps: reps ?? this.reps,
        lapses: lapses ?? this.lapses,
        firstSeenDay: firstSeenDay ?? this.firstSeenDay,
        lastReviewDay: lastReviewDay ?? this.lastReviewDay,
        lastReviewTs: lastReviewTs ?? this.lastReviewTs,
        dueDay: dueDay ?? this.dueDay,
        buriedUntilDay:
            clearBuriedUntilDay ? null : (buriedUntilDay ?? this.buriedUntilDay),
        buriedCount: buriedCount ?? this.buriedCount,
        totalBuriedCount: totalBuriedCount ?? this.totalBuriedCount,
        priorKnown: priorKnown ?? this.priorKnown,
      );
}

/// 单次评分的完整可审计输出（直接写入 `exp_log`，零事后复算误差）。
class ExpReviewOutcome {
  final ExpCardState nextState;
  final bool requeueIntraday; // 仅 Again（或学习步内 Again）为 true
  final double elapsedDays;
  final double rPredBefore; // 评分前 FSRS-6 实时预测提取率 R̂
  final double rawIntervalDays; // 调度分散前 FSRS-6 原生计算间隔
  final int scheduledIntervalDays; // 经 Fuzz/Disperse 后最终排定间隔
  final int fuzzMinIvl;
  final int fuzzMaxIvl;
  final bool dispersedByFuzz; // 是否因同根冲突在 Fuzz 窗内偏移
  final int buriedCountBefore;
  /// 本次作答触发的 Anki V3 非破坏性同根临时埋葬清单（原 `dueDay` 不变，`buriedUntilDay = todayDay`）。
  final List<ExpCardState> buriedSiblings;

  const ExpReviewOutcome({
    required this.nextState,
    required this.requeueIntraday,
    required this.elapsedDays,
    required this.rPredBefore,
    required this.rawIntervalDays,
    required this.scheduledIntervalDays,
    required this.fuzzMinIvl,
    required this.fuzzMaxIvl,
    required this.dispersedByFuzz,
    required this.buriedCountBefore,
    this.buriedSiblings = const [],
  });
}

/// 当日只读收集结果（完全非破坏性：不改写 `dueDay` 或 `buriedCount`）。
class ExpDailyReviewGather {
  final List<String> dueCardIds; // 今日实际应复习顺序
  final List<String> deferredSiblingIds; // 今日暂缓展示的 DB 同根到期卡（待首张同根作答后落盘埋葬）
  final int alreadyBuriedTodayCount; // 今日已因作答落盘埋葬的 DB 同根到期卡数

  const ExpDailyReviewGather({
    required this.dueCardIds,
    required this.deferredSiblingIds,
    this.alreadyBuriedTodayCount = 0,
  });

  int get totalHiddenTodayCount =>
      alreadyBuriedTodayCount + deferredSiblingIds.length;
}

// ============================================================================
// 1. 纯净 FSRS-6 核心数学（锁死 Fsrs.defaultW，不读任何可变全局状态）
// ============================================================================

class ExpFsrsMath {
  ExpFsrsMath._();

  static const List<double> w = Fsrs.defaultW;
  static const double sMin = 0.001;
  static const double sMax = 36500.0;
  static const double dMin = 1.0;
  static const double dMax = 10.0;

  static final double _decay = -w[20];
  static final double _factor = math.exp(math.log(0.9) / _decay) - 1.0;

  static double _clamp(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  /// $R(t, S) = (1 + \text{factor} \cdot t / S)^{-w_{20}}$
  static double retrievability(double elapsedDays, double stability) {
    if (!stability.isFinite || stability <= 0) return 1.0;
    if (!elapsedDays.isFinite || elapsedDays <= 0) return 1.0;
    final r =
        math.pow(elapsedDays / stability * _factor + 1.0, _decay).toDouble();
    return r.isFinite ? _clamp(r, 0.0, 1.0) : 1.0;
  }

  /// $I(S, r) = \frac{S}{\text{factor}} (r^{-1/w_{20}} - 1)$
  static double intervalFor(double stability,
      {double retention = kExpDefaultRetention}) {
    if (!stability.isFinite || stability <= 0 || !retention.isFinite) {
      return 1.0;
    }
    if (retention >= 1.0) return 0.0;
    if (retention <= 0.0) return sMax;
    final ivl = stability / _factor * (math.pow(retention, 1 / _decay) - 1);
    return ivl.isFinite ? (ivl < 0 ? 0.0 : ivl) : 1.0;
  }

  static double initStability(int g) => w[g.clamp(1, 4) - 1];

  /// 原始难度 D0(G) = w4 − e^{w5·(G−1)} + 1（**不钳位**，严格对齐官方 `fsrs-rs`：
  /// `nextDifficulty` 均值回归目标使用未钳位的 `initDifficulty(4) = -4.7716`；
  /// 仅在新卡写入 `D0` 状态时钳位到 `[1.0, 10.0]`）。
  static double initDifficulty(int g) =>
      w[4] - math.exp(w[5] * (g - 1)) + 1.0;

  static double nextDifficulty(double d, int g) {
    final safeD = d.isFinite ? _clamp(d, dMin, dMax) : 5.0;
    final deltaD = -w[6] * (g - 3);
    final nextD = safeD + deltaD * (10.0 - safeD) / 9.0;
    final reverted = w[7] * (initDifficulty(4) - nextD) + nextD;
    return reverted.isFinite ? _clamp(reverted, dMin, dMax) : 5.0;
  }

  static double nextForgetStability(double s, double d, double r) {
    final safeS = s.isFinite && s > 0 ? _clamp(s, sMin, sMax) : sMin;
    final safeD = d.isFinite ? _clamp(d, dMin, dMax) : 5.0;
    final safeR = r.isFinite ? _clamp(r, 0.0, 1.0) : 0.9;
    final v = w[11] *
        math.pow(safeD, -w[12]) *
        (math.pow(safeS + 1.0, w[13]) - 1.0) *
        math.exp(w[14] * (1.0 - safeR));
    return v.isFinite ? _clamp(v, sMin, sMax) : sMin;
  }

  static double nextSuccessStability(double s, double d, double r, int g) {
    final safeS = s.isFinite && s > 0 ? _clamp(s, sMin, sMax) : sMin;
    final safeD = d.isFinite ? _clamp(d, dMin, dMax) : 5.0;
    final safeR = r.isFinite ? _clamp(r, 0.0, 1.0) : 0.9;
    final hardPenalty = g == 2 ? w[15] : 1.0;
    final easyBonus = g == 4 ? w[16] : 1.0;
    final v = safeS *
        (1.0 +
            math.exp(w[8]) *
                (11.0 - safeD) *
                math.pow(safeS, -w[9]) *
                (math.exp(w[10] * (1.0 - safeR)) - 1.0) *
                hardPenalty *
                easyBonus);
    return v.isFinite ? _clamp(v, sMin, sMax) : sMin;
  }

  /// 同日短时稳定性公式（对齐 `ts-fsrs` / `fsrs-rs` FSRS-6 $w_{17}\text{–}w_{19}$）。
  static double nextShortTermStability(double s, int g) {
    final safeS = s.isFinite && s > 0 ? _clamp(s, sMin, sMax) : sMin;
    final sinc = math.pow(safeS, -w[19]) * math.exp(w[17] * (g - 3 + w[18]));
    final masked = g >= 2 ? math.max(sinc, 1.0) : sinc;
    final v = safeS * masked;
    return v.isFinite ? _clamp(v, sMin, sMax) : sMin;
  }

  /// 逻辑学习日索引（对齐 Anki 默认凌晨 04:00 切日，防午夜刷卡劈裂会话）。
  static int dayIndexLocal(DateTime t) {
    final shifted = t.subtract(const Duration(hours: kExpRolloverHour));
    return DateTime.utc(shifted.year, shifted.month, shifted.day)
            .millisecondsSinceEpoch ~/
        86400000;
  }

  /// 逻辑学习日 `YYYY-MM-DD`（与 [dayIndexLocal] 同源，凌晨 00:00–03:59 归前一日）。
  static String studyDateLocal(DateTime t) {
    final s = t.subtract(const Duration(hours: kExpRolloverHour));
    return '${s.year.toString().padLeft(4, '0')}-'
        '${s.month.toString().padLeft(2, '0')}-'
        '${s.day.toString().padLeft(2, '0')}';
  }

  /// 计算逻辑跨天数（与 Anki 04:00 切日完全一致，防时钟回拨；
  /// 已跨过 04:00 切日线的复习永不退化为 0.0）。
  static double elapsedDays({
    required int? lastReviewTs,
    required int? lastReviewDay,
    required DateTime now,
  }) {
    if (lastReviewTs == null || lastReviewDay == null) return 0.0;
    final diffMs = now.millisecondsSinceEpoch - lastReviewTs;
    if (diffMs < 0) return 0.0;
    final dayDiff = dayIndexLocal(now) - lastReviewDay;
    return dayDiff >= 1 ? dayDiff.toDouble() : 0.0;
  }
}

// ============================================================================
// 2. Anki 官方 Fuzz 区间（移植自 anki/rslib/src/scheduler/states/fuzz.rs）
// ============================================================================

class AnkiFuzz {
  AnkiFuzz._();

  static const List<({double start, double end, double factor})> ranges = [
    (start: 2.5, end: 7.0, factor: 0.15),
    (start: 7.0, end: 20.0, factor: 0.10),
    (start: 20.0, end: double.infinity, factor: 0.05),
  ];

  /// 逐字对应 Anki `fuzz_delta(interval)`。
  static double fuzzDelta(double interval) {
    if (!interval.isFinite || interval < 2.5) return 0.0;
    var delta = 1.0;
    for (final r in ranges) {
      final span = math.min(interval, r.end) - r.start;
      if (span > 0) delta += r.factor * span;
    }
    return delta;
  }

  /// 逐字对应 Anki / `fsrs4anki-helper` 的 `get_fuzz_range(interval, elapsedDays)`。
  static ({int minIvl, int maxIvl}) getFuzzRange(
    double interval, {
    int elapsedDays = 0,
    int maxInterval = 36500,
  }) {
    if (!interval.isFinite || interval < 2.5) {
      final v = interval.isFinite ? interval.round().clamp(1, maxInterval) : 1;
      return (minIvl: v, maxIvl: v);
    }
    final delta = fuzzDelta(interval);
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

  /// 标准 Anki 对照组确定性随机 Fuzz（同 `[minIvl, maxIvl]` 窗口内均匀取值，
  /// 盲于词根但 100% 可复现，彻底消除「DB 赢在 Fuzz 而非同根分散」的方法论质疑）。
  static int deterministicFuzzInterval({
    required double rawIntervalDays,
    required int elapsedDays,
    required String seedKey,
  }) {
    final r = getFuzzRange(rawIntervalDays, elapsedDays: elapsedDays);
    if (r.minIvl >= r.maxIvl) return math.max(1, r.minIvl);
    var h = 0x811c9dc5;
    for (final code in seedKey.codeUnits) {
      h ^= code;
      h = (h * 0x01000193) & 0xffffffff;
    }
    final span = r.maxIvl - r.minIvl + 1;
    return r.minIvl + (h % span);
  }
}

// ============================================================================
// 3. 2×2 拉丁方分臂、3×4 对称排课与同根分散调度器
// ============================================================================

class ExpScheduler {
  ExpScheduler._();

  /// 4 臂循环拉丁方：将 G0..G3 映射到 4 个实验条件（每 4 位被试 1:1:1:1 严格平衡）。
  static const List<List<ExpCondition>> latinSquare = [
    [ExpCondition.ceCi, ExpCondition.ceDb, ExpCondition.deCi, ExpCondition.deDb],
    [ExpCondition.ceDb, ExpCondition.deCi, ExpCondition.deDb, ExpCondition.ceCi],
    [ExpCondition.deCi, ExpCondition.deDb, ExpCondition.ceCi, ExpCondition.ceDb],
    [ExpCondition.deDb, ExpCondition.ceCi, ExpCondition.ceDb, ExpCondition.deCi],
  ];

  /// 由测试者编号确定性算出分臂（`0..3`）：
  /// 若末尾含数字（如 `P01`、`S12`）直接取 `(数字 - 1) % 4` 便于人工精准配平；
  /// 否则做确定性 FNV-1a 哈希取模 4。
  static int armForParticipant(String participantId) {
    final trimmed = participantId.trim();
    final m = RegExp(r'(\d+)$').firstMatch(trimmed);
    if (m != null) {
      final numVal = int.tryParse(m.group(1)!);
      if (numVal != null && numVal > 0) return (numVal - 1) % 4;
    }
    var h = 0x811c9dc5;
    for (final code in trimmed.toLowerCase().codeUnits) {
      h ^= code;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h % 4;
  }

  /// 为指定分臂初始化全部实验卡（24 簇 × 4 词 = 96 词，外加可选 24 个孤立填充词 = 120 词）。
  static Map<String, ExpCardState> initializeCards(
    List<ExpRootFamily> families, {
    required int arm,
    List<String> fillerCardIds = const [],
  }) {
    final row = latinSquare[arm.abs() % 4];
    final out = <String, ExpCardState>{};
    for (final fam in families) {
      final cond = row[fam.setIndex.clamp(0, 3)];
      for (final cid in fam.cardIds) {
        out[cid] = ExpCardState(
          cardId: cid,
          rootId: fam.rootId,
          condition: cond,
        );
      }
    }
    for (final fid in fillerCardIds) {
      out[fid] = ExpCardState(
        cardId: fid,
        rootId: 'filler:$fid',
        condition: ExpCondition.filler,
      );
    }
    return out;
  }

  /// 生成 12 个新学会话（Sessions 1..12）的**严格对称排课表**（3 个 4 会话周期）。
  ///
  /// 要求：24 个词根簇，4 个等价词组（`setIndex = 0..3`）各 6 簇，每簇 4 词 = 96 词；
  /// 若传入 24 个无关填充词（`fillerCardIds`），每会话插入 2 个（置中隔开 CE 与 DE，
  /// 末尾 1 个，共 10 新词/会话 = 120 词），同时完整保留 CE 4 词无缝相邻与四格均值 6.500。
  static List<List<String>> buildSymmetricEncodingSchedule(
    List<ExpRootFamily> families, {
    required int arm,
    List<String> fillerCardIds = const [],
  }) {
    if (fillerCardIds.isNotEmpty && fillerCardIds.length != 24) {
      throw ArgumentError(
        'fillerCardIds must be empty or length 24, got ${fillerCardIds.length}',
      );
    }
    final row = latinSquare[arm.abs() % 4];
    final byCond = <ExpCondition, List<ExpRootFamily>>{
      for (final c in ExpCondition.experimentalValues) c: <ExpRootFamily>[],
    };
    for (final f in families) {
      byCond[row[f.setIndex.clamp(0, 3)]]!.add(f);
    }
    for (final c in ExpCondition.experimentalValues) {
      if (byCond[c]!.length != 6) {
        throw ArgumentError(
          'Expected 6 families for ${c.code}, got ${byCond[c]!.length}',
        );
      }
    }

    final ceCi = byCond[ExpCondition.ceCi]!;
    final ceDb = byCond[ExpCondition.ceDb]!;
    final deCi = byCond[ExpCondition.deCi]!;
    final deDb = byCond[ExpCondition.deDb]!;

    final sessions = <List<String>>[];
    for (var cycle = 0; cycle < 3; cycle++) {
      final ceOrder = <ExpRootFamily>[
        ceCi[cycle * 2], // offset 0 -> mean (0+3)/2 = 1.5 (+1 = 2.5)
        ceDb[cycle * 2], // offset 1 -> mean (1+2)/2 = 1.5 (+1 = 2.5)
        ceDb[cycle * 2 + 1], // offset 2
        ceCi[cycle * 2 + 1], // offset 3
      ];
      final dePool = <ExpRootFamily>[
        deCi[cycle * 2],
        deDb[cycle * 2],
        deCi[cycle * 2 + 1],
        deDb[cycle * 2 + 1],
      ];

      for (var offset = 0; offset < 4; offset++) {
        final sIdx = cycle * 4 + offset;
        // 无缝衔接的 4 词成簇块
        final ceCards = List<String>.from(ceOrder[offset].cardIds);
        // 来自 4 个不同词根簇的各 1 词（打散；顺位微轮换避免固定同序）
        final deCards = <String>[
          for (var k = 0; k < 4; k++)
            dePool[(k + offset) % 4].cardIds[offset],
        ];
        final ceFirst = (offset % 2 == 0);
        if (fillerCardIds.isEmpty) {
          sessions.add(
              ceFirst ? [...ceCards, ...deCards] : [...deCards, ...ceCards]);
        } else {
          final f1 = fillerCardIds[sIdx * 2];
          final f2 = fillerCardIds[sIdx * 2 + 1];
          sessions.add(ceFirst
              ? [...ceCards, f1, ...deCards, f2]
              : [...deCards, f1, ...ceCards, f2]);
        }
      }
    }
    return sessions;
  }

  /// 移植自 `fsrs4anki-helper/schedule/disperse_siblings.py`：
  /// 在合法 Fuzz 区间 `[today + minIvl, today + maxIvl]` 内，
  /// 选择最大化到所有同根兄弟卡 `dueDay` 最小距离的目标日。
  static ({int targetDay, bool dispersed}) pickDispersedDueDay({
    required int todayDay,
    required double rawIntervalDays,
    required int elapsedDays,
    required List<int> siblingDueDays,
  }) {
    final int rawDueDay = todayDay + math.max<int>(1, rawIntervalDays.round());
    final fuzz = AnkiFuzz.getFuzzRange(
      rawIntervalDays,
      elapsedDays: elapsedDays,
    );
    final minDay = todayDay + fuzz.minIvl;
    final maxDay = todayDay + fuzz.maxIvl;
    final clampedRawDay = rawDueDay.clamp(minDay, maxDay).toInt();
    if (siblingDueDays.isEmpty || minDay >= maxDay) {
      return (targetDay: clampedRawDay, dispersed: false);
    }

    var bestDay = clampedRawDay;
    var bestMinGap = -1;
    var bestPenalty = double.infinity;
    var bestDistFromRaw = 1 << 30;

    for (var d = minDay; d <= maxDay; d++) {
      var minGap = 1 << 30;
      var penalty = 0.0;
      for (final sDay in siblingDueDays) {
        final gap = (d - sDay).abs();
        if (gap < minGap) minGap = gap;
        // 同天高惩罚、越近惩罚越高（用于最小距离相等时细排）
        penalty += 1.0 / (gap + 0.5);
      }
      final distFromRaw = (d - rawDueDay).abs();
      final better = (minGap > bestMinGap) ||
          (minGap == bestMinGap && penalty < bestPenalty - 1e-9) ||
          (minGap == bestMinGap &&
              (penalty - bestPenalty).abs() <= 1e-9 &&
              distFromRaw < bestDistFromRaw);
      if (better) {
        bestDay = d;
        bestMinGap = minGap;
        bestPenalty = penalty;
        bestDistFromRaw = distFromRaw;
      }
    }
    return (targetDay: bestDay, dispersed: bestDay != rawDueDay);
  }

  /// 只读收集今日到期复习队列（严格对齐 Anki V3 收集序 + 非破坏性同根埋葬预览）。
  ///
  /// 规则（**纯只读，绝不写库、绝不篡改 `dueDay` 或提前累加 `buriedCount`**）：
  /// 1. 仅处理 `dueDay <= todayDay` 的已学卡（到期复习**全量放行，不设总额度截断**）；
  /// 2. 已在今日作答时标记 `isBuriedOn(todayDay)` 的卡直接跳过（次日 04:00 自动解埋）；
  /// 3. 组内优先级：当日未完成学习/重学步（`learning/relearning`）最先且**永不埋葬**，
  ///    其次按 `buriedCount` 降序、当前预测可提取性 $R$ 升序（越快忘越先复）；
  /// 4. 对 `DB` 条件（`ce_db` / `de_db`）：若同一 `rootId` 今日已由更高优先级 `DB` 复习/学习步
  ///    或今日新词（`blockedDbRootsToday`）占用，且本卡未达 `kMaxConsecutiveBuries` 上限，
  ///    则暂缓放入 `deferredSiblingIds`（**仅在用户真正作答同根卡时由 [applyReview] 落盘埋葬**）；
  ///    若用户只打开看一眼未作答，账本零污染；已达防饥饿上限的卡强制放行；
  /// 5. 对 `CI` / `filler` 条件：完全独立，**绝不**暂缓或埋葬任何同根卡。
  static ExpDailyReviewGather gatherDailyReviews(
    Map<String, ExpCardState> allStates, {
    required int todayDay,
    int maxConsecutiveBuries = kMaxConsecutiveBuries,
    Set<String> blockedDbRootsToday = const {},
  }) {
    final intraday = <ExpCardState>[];
    final dueReviews = <ExpCardState>[];
    var alreadyBuriedToday = 0;

    for (final st in allStates.values) {
      if (st.phase == ExpCardPhase.newCard) continue;
      if (st.isIntradayStep) {
        intraday.add(st);
      } else if (st.dueDay != null && st.dueDay! <= todayDay) {
        if (st.isBuriedOn(todayDay)) {
          alreadyBuriedToday++;
        } else {
          dueReviews.add(st);
        }
      }
    }

    double urgencyR(ExpCardState st) {
      final elapsed = st.lastReviewDay == null
          ? 1.0
          : math.max(0.0, (todayDay - st.lastReviewDay!).toDouble());
      return ExpFsrsMath.retrievability(elapsed, st.stability);
    }

    int compareReview(ExpCardState a, ExpCardState b) {
      // 曾被埋葬过的优先，避免反复被压
      final bCmp = b.buriedCount.compareTo(a.buriedCount);
      if (bCmp != 0) return bCmp;
      // 预测可提取性越低（越快忘）越先复
      final rCmp = urgencyR(a).compareTo(urgencyR(b));
      if (rCmp != 0) return rCmp;
      final dCmp = (a.dueDay ?? 0).compareTo(b.dueDay ?? 0);
      if (dCmp != 0) return dCmp;
      return a.cardId.compareTo(b.cardId);
    }

    intraday.sort((a, b) => a.cardId.compareTo(b.cardId));
    dueReviews.sort(compareReview);

    final activeRootsToday = <String>{
      ...blockedDbRootsToday,
      for (final st in intraday)
        if (st.condition.dispersedReview) st.rootId,
    };

    final selectedReviews = <ExpCardState>[];
    final deferredIds = <String>[];

    for (final st in dueReviews) {
      if (!st.condition.dispersedReview || !st.isMatureForCrossDayBury) {
        // CI / filler 或短间隔/首复 DB 卡（<3d）：绝不跨天埋葬（消除 DE+DB 首复逾期偏差）
        selectedReviews.add(st);
        continue;
      }
      if (!activeRootsToday.contains(st.rootId)) {
        activeRootsToday.add(st.rootId);
        selectedReviews.add(st);
      } else if (st.buriedCount < maxConsecutiveBuries) {
        deferredIds.add(st.cardId);
      } else {
        // 达到防饥饿上限：强制放行今日复习
        selectedReviews.add(st);
      }
    }

    // 若极少数情况因防饥饿闸门导致同根两张 DB 卡同日放行，将它们在队列内拉开间距
    final orderedReviews = _separateSameRootInQueue(selectedReviews);

    return ExpDailyReviewGather(
      dueCardIds: [
        for (final st in intraday) st.cardId,
        for (final st in orderedReviews) st.cardId,
      ],
      deferredSiblingIds: deferredIds,
      alreadyBuriedTodayCount: alreadyBuriedToday,
    );
  }

  /// 对同日放行的复习队列做最小干扰整理（仅拉开撞车的 `DB` 同根卡，不动 `CI` 相对序）。
  static List<ExpCardState> _separateSameRootInQueue(List<ExpCardState> list) {
    if (list.length <= 2) return list;
    final rem = List<ExpCardState>.from(list);
    final out = <ExpCardState>[];
    final recentDbRoots = <String>[];
    while (rem.isNotEmpty) {
      var pick = 0;
      for (var i = 0; i < rem.length; i++) {
        final cand = rem[i];
        if (!cand.condition.dispersedReview ||
            !recentDbRoots.contains(cand.rootId)) {
          pick = i;
          break;
        }
      }
      final chosen = rem.removeAt(pick);
      out.add(chosen);
      if (chosen.condition.dispersedReview) {
        recentDbRoots.add(chosen.rootId);
        if (recentDbRoots.length > 4) recentDbRoots.removeAt(0);
      }
    }
    return out;
  }

  /// 执行一次评分并返回完整可审计结果（标准 FSRS-6 + Anki 单学习步 + `DB` 主动 Fuzz 分散
  /// + Anki V3 非破坏性答题触发同根埋葬）。
  ///
  /// [rating]：`0 = Again (忘了)`、`1 = Hard (吃力想起)`、`2 = Good (正常想起)`、`3 = Easy (秒答/我已认识)`。
  static ExpReviewOutcome applyReview({
    required ExpCardState current,
    required int rating,
    required DateTime now,
    required Map<String, ExpCardState> allStates,
    double retention = kExpDefaultRetention,
    String fuzzSeedPrefix = '',
    int maxConsecutiveBuries = kMaxConsecutiveBuries,
  }) {
    final g = rating.clamp(0, 3) + 1; // 1..4
    final todayDay = ExpFsrsMath.dayIndexLocal(now);
    final nowMs = now.millisecondsSinceEpoch;
    final elapsed = ExpFsrsMath.elapsedDays(
      lastReviewTs: current.lastReviewTs,
      lastReviewDay: current.lastReviewDay,
      now: now,
    );
    final rBefore = current.phase == ExpCardPhase.newCard
        ? 1.0
        : ExpFsrsMath.retrievability(elapsed, current.stability);

    double nextS;
    double nextD;
    ExpCardPhase nextPhase;
    var nextLapses = current.lapses;
    var requeue = false;
    final isBrandNew = current.phase == ExpCardPhase.newCard;
    final markPriorKnown = isBrandNew && g == 4;

    if (isBrandNew) {
      nextS = ExpFsrsMath.initStability(g);
      nextD = ExpFsrsMath._clamp(
        ExpFsrsMath.initDifficulty(g),
        ExpFsrsMath.dMin,
        ExpFsrsMath.dMax,
      );
      if (g == 1) {
        // 标准 Anki 单学习步：新卡点 Again 进 learning 并在组内回队 1 次
        nextPhase = ExpCardPhase.learning;
        requeue = true;
      } else {
        // Hard(2) / Good(3) / Easy(4) 均按 FSRS-6 官方通过语义直接毕业进 review
        nextPhase = ExpCardPhase.review;
      }
    } else if (current.isIntradayStep) {
      // 组内学习/重学步：逐行对齐 `Fsrs._applyScheduling` 与 `FsrsPersonalize.replay`
      if (elapsed < 1.0) {
        if (current.phase == ExpCardPhase.learning && g == 4) {
          nextS = ExpFsrsMath._clamp(
            math.max(
              ExpFsrsMath.nextShortTermStability(current.stability, g),
              ExpFsrsMath.initStability(4),
            ),
            ExpFsrsMath.sMin,
            ExpFsrsMath.sMax,
          );
        } else {
          final st0 = current.stability.isFinite && current.stability > 0
              ? ExpFsrsMath._clamp(
                  current.stability, ExpFsrsMath.sMin, ExpFsrsMath.sMax)
              : ExpFsrsMath.initStability(g);
          final rawSinc = math.pow(st0, -ExpFsrsMath.w[19]) *
              math.exp(ExpFsrsMath.w[17] * (g - 3 + ExpFsrsMath.w[18]));
          final masked =
              g >= 2 ? math.min(math.max(rawSinc, 1.0), 2.5) : rawSinc;
          nextS = ExpFsrsMath._clamp(
            st0 * masked,
            ExpFsrsMath.sMin,
            ExpFsrsMath.sMax,
          );
        }
      } else if (g == 1) {
        final raw = ExpFsrsMath.nextForgetStability(
            current.stability, current.difficulty, rBefore);
        nextS = ExpFsrsMath._clamp(
          math.min(
            raw,
            current.stability / math.exp(ExpFsrsMath.w[17] * ExpFsrsMath.w[18]),
          ),
          ExpFsrsMath.sMin,
          ExpFsrsMath.sMax,
        );
      } else {
        nextS = ExpFsrsMath.nextSuccessStability(
            current.stability, current.difficulty, rBefore, g);
      }
      nextD = ExpFsrsMath.nextDifficulty(current.difficulty, g);
      if (g == 1) {
        nextPhase = elapsed >= 1.0 ? ExpCardPhase.relearning : current.phase;
        requeue = true;
      } else {
        // 只要本次答对（Hard/Good/Easy）即从单学习步毕业
        nextPhase = ExpCardPhase.review;
      }
    } else {
      // 成熟复习卡（state == review）
      if (elapsed < 1.0) {
        nextS = ExpFsrsMath.nextShortTermStability(current.stability, g);
      } else if (g == 1) {
        final raw = ExpFsrsMath.nextForgetStability(
            current.stability, current.difficulty, rBefore);
        nextS = ExpFsrsMath._clamp(
          math.min(
            raw,
            current.stability / math.exp(ExpFsrsMath.w[17] * ExpFsrsMath.w[18]),
          ),
          ExpFsrsMath.sMin,
          ExpFsrsMath.sMax,
        );
      } else {
        nextS = ExpFsrsMath.nextSuccessStability(
            current.stability, current.difficulty, rBefore, g);
      }
      nextD = ExpFsrsMath.nextDifficulty(current.difficulty, g);
      if (g == 1) {
        nextLapses++;
        nextPhase = ExpCardPhase.relearning;
        requeue = true;
      } else {
        // Hard(2) / Good(3) / Easy(4) 均为通过评级，不强制回队
        nextPhase = ExpCardPhase.review;
      }
    }

    final rawIvl = requeue
        ? 0.0
        : math.max(1.0, ExpFsrsMath.intervalFor(nextS, retention: retention));
    final fuzz = requeue
        ? (minIvl: 0, maxIvl: 0)
        : AnkiFuzz.getFuzzRange(rawIvl, elapsedDays: elapsed.round());

    // Anki V3 非破坏性答题触发埋葬（bury-on-answer）：
    // 只要本次作答的是 DB 条件卡（无论新学还是复习），将同词根其余当日到期且未达上限的
    // 成熟 review 兄弟卡标记 `buriedUntilDay = todayDay`（绝不修改其原始 `dueDay`，
    // 绝不埋葬 newCard 或 learning/relearning，且同日幂等至多触发一次）。
    final buriedSiblings = <ExpCardState>[];
    final buriedById = <String, ExpCardState>{};
    if (current.condition.dispersedReview && maxConsecutiveBuries > 0) {
      for (final other in allStates.values) {
        if (other.cardId == current.cardId) continue;
        if (other.rootId != current.rootId) continue;
        if (!other.condition.dispersedReview) continue;
        if (!other.isMatureForCrossDayBury) continue;
        if (other.dueDay! > todayDay) continue;
        if (other.isBuriedOn(todayDay)) continue;
        if (other.buriedCount >= maxConsecutiveBuries) continue;
        final updated = other.copyWith(
          buriedUntilDay: todayDay,
          buriedCount: other.buriedCount + 1,
          totalBuriedCount: other.totalBuriedCount + 1,
        );
        buriedSiblings.add(updated);
        buriedById[updated.cardId] = updated;
      }
      buriedSiblings.sort((a, b) => a.cardId.compareTo(b.cardId));
    }

    int dueDay;
    var dispersed = false;
    if (requeue) {
      dueDay = todayDay;
    } else if (current.condition.dispersedReview) {
      final siblingDueDays = <int>[
        for (final rawOther in allStates.values)
          if (rawOther.cardId != current.cardId &&
              rawOther.rootId == current.rootId &&
              rawOther.phase != ExpCardPhase.newCard &&
              rawOther.dueDay != null)
            (() {
              final eff = buriedById[rawOther.cardId] ?? rawOther;
              // 若兄弟卡今日已被埋葬，其最早实际出现日为明日（todayDay + 1），
              // 据此分散可避免将本卡排到紧贴明日的位置。
              return eff.isBuriedOn(todayDay)
                  ? math.max(eff.dueDay!, todayDay + 1)
                  : eff.dueDay!;
            })(),
      ];
      final picked = pickDispersedDueDay(
        todayDay: todayDay,
        rawIntervalDays: rawIvl,
        elapsedDays: elapsed.round(),
        siblingDueDays: siblingDueDays,
      );
      dueDay = picked.targetDay;
      dispersed = picked.dispersed;
    } else {
      // CI / filler 对照组走标准 Anki 同窗口确定性随机 Fuzz（盲于词根，与 DB 共享期望间隔）
      final ivl = AnkiFuzz.deterministicFuzzInterval(
        rawIntervalDays: rawIvl,
        elapsedDays: elapsed.round(),
        seedKey: '$fuzzSeedPrefix:${current.cardId}:${current.reps}',
      );
      dueDay = todayDay + math.max(1, ivl);
    }

    final nextState = current.copyWith(
      phase: nextPhase,
      stability: nextS,
      difficulty: nextD,
      reps: current.reps + 1,
      lapses: nextLapses,
      firstSeenDay: current.firstSeenDay ?? todayDay,
      lastReviewDay: todayDay,
      lastReviewTs: nowMs,
      dueDay: dueDay,
      clearBuriedUntilDay: true, // 本次已复习，清除临时埋葬标志
      buriedCount: 0, // 本次已复习，连续埋葬计数清零
      priorKnown: current.priorKnown || markPriorKnown,
    );

    return ExpReviewOutcome(
      nextState: nextState,
      requeueIntraday: requeue,
      elapsedDays: elapsed,
      rPredBefore: rBefore,
      rawIntervalDays: rawIvl,
      scheduledIntervalDays: requeue ? 0 : (dueDay - todayDay),
      fuzzMinIvl: fuzz.minIvl,
      fuzzMaxIvl: fuzz.maxIvl,
      dispersedByFuzz: dispersed,
      buriedCountBefore: current.buriedCount,
      buriedSiblings: buriedSiblings,
    );
  }
}
