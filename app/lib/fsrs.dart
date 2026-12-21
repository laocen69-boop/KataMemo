library;

import 'dart:math' as math;

class Fsrs {

  static const List<double> defaultW = [
    0.212, 1.2931, 2.3065, 8.2956,
    6.4133, 0.8334, 3.0194, 0.001,
    1.8722, 0.1666, 0.796,
    1.4835, 0.0614, 0.2629, 1.6483,
    0.6014, 1.8729,
    0.5425, 0.0912, 0.0658,
    0.1542,
  ];

  static List<double> W = defaultW;

  static void useWeights(List<double>? w) =>
      W = w == null ? defaultW : List.unmodifiable(w);

  static const double sMin = 0.001;
  static const double sMax = 36500.0;
  static const double dMin = 1.0;
  static const double dMax = 10.0;

  static const Duration relearnStep = Duration(minutes: 10);

  static double requestedRetention = 0.9;

  static const int ratingForget = 0;
  static const int ratingFuzzy = 1;
  static const int ratingKnow = 2;

  static const int ratingEasy = 3;

  static double get _decay => -W[20];
  static double get _factor => math.exp(math.log(0.9) / _decay) - 1.0;

  static double _clamp(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  static double retrievability(double elapsedDays, double stability) {
    if (!stability.isFinite || stability <= 0) return 1.0;
    if (!elapsedDays.isFinite || elapsedDays <= 0) return 1.0;
    final r =
        math.pow(elapsedDays / stability * _factor + 1.0, _decay).toDouble();
    return r.isFinite ? _clamp(r, 0.0, 1.0) : 1.0;
  }

  static double intervalFor(double stability, double r) {
    if (!stability.isFinite || stability <= 0 || !r.isFinite) return 1.0;
    if (r >= 1.0) return 0.0;
    if (r <= 0.0) return 36500.0;
    final ivl = stability / _factor * (math.pow(r, 1 / _decay) - 1);
    return ivl.isFinite ? (ivl < 0 ? 0.0 : ivl) : 1.0;
  }

  static double initStability(int g) => W[g.clamp(1, 4) - 1];

  static double initDifficulty(int g) => W[4] - math.exp(W[5] * (g - 1)) + 1.0;

  static double nextDifficulty(double d, int g) {
    final safeD = d.isFinite ? _clamp(d, dMin, dMax) : 5.0;
    final deltaD = -W[6] * (g - 3);
    final nextD = safeD + deltaD * (10 - safeD) / 9.0;
    final reverted = W[7] * (initDifficulty(4) - nextD) + nextD;
    return reverted.isFinite ? _clamp(reverted, dMin, dMax) : 5.0;
  }

  static double nextForgetStability(double s, double d, double r) {
    final safeS = s.isFinite && s > 0 ? _clamp(s, sMin, sMax) : sMin;
    final safeD = d.isFinite ? _clamp(d, dMin, dMax) : 5.0;
    final safeR = r.isFinite ? _clamp(r, 0.0, 1.0) : 0.9;
    final v = W[11] *
        math.pow(safeD, -W[12]) *
        (math.pow(safeS + 1, W[13]) - 1) *
        math.exp(W[14] * (1 - safeR));
    return v.isFinite ? _clamp(v, sMin, sMax) : sMin;
  }

  static double nextSuccessStability(double s, double d, double r, int g) {
    final safeS = s.isFinite && s > 0 ? _clamp(s, sMin, sMax) : sMin;
    final safeD = d.isFinite ? _clamp(d, dMin, dMax) : 5.0;
    final safeR = r.isFinite ? _clamp(r, 0.0, 1.0) : 0.9;
    final hardPenalty = g == 2 ? W[15] : 1.0;
    final easyBonus = g == 4 ? W[16] : 1.0;
    final v = safeS *
        (1 +
            math.exp(W[8]) *
                (11 - safeD) *
                math.pow(safeS, -W[9]) *
                (math.exp(W[10] * (1 - safeR)) - 1) *
                hardPenalty *
                easyBonus);
    return v.isFinite ? _clamp(v, sMin, sMax) : sMin;
  }

  static double nextShortTermStability(double s, int g) {
    final safeS = s.isFinite && s > 0 ? _clamp(s, sMin, sMax) : sMin;
    final sinc = math.pow(safeS, -W[19]) * math.exp(W[17] * (g - 3 + W[18]));
    final masked = g >= 2 ? math.max(sinc, 1.0) : sinc;
    final v = safeS * masked;
    return v.isFinite ? _clamp(v, sMin, sMax) : sMin;
  }

  static const int kKnowStepsNeeded = 2;

  static int dayIndexLocal(DateTime t) =>
      DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ 86400000;

  static double elapsedDaysSince(DateTime? lastReview, [DateTime? now]) {
    if (lastReview == null) return 0.0;
    final current = now ?? DateTime.now();
    final diff = current.difference(lastReview);
    if (diff.isNegative || diff.inMinutes < 240) return 0.0;
    final dayDiff = dayIndexLocal(current) - dayIndexLocal(lastReview);
    return dayDiff >= 1 ? dayDiff.toDouble() : 0.0;
  }

  static FsrsState apply(FsrsState? prev, int rating,
      {double elapsedDays = 0, DateTime? now}) {
    final t = now ?? DateTime.now();
    final s = prev ?? FsrsState();
    final next = _applyScheduling(s, rating, elapsedDays: elapsedDays, t: t);
    return _applyKnowGate(s, next, rating, t);
  }

  static FsrsState _applyKnowGate(
      FsrsState prev, FsrsState next, int rating, DateTime t) {
    final inLearn =
        prev.state == FsrsState.learning || prev.state == FsrsState.relearning;

    final fuzzyFromReview =
        rating == ratingFuzzy && prev.state == FsrsState.review;
    if (!inLearn && !fuzzyFromReview) return next;

    final banked = rating == ratingForget
        ? 0
        : (rating == ratingFuzzy ? 1 : prev.step + 1);

    if (rating == ratingEasy) return next;

    if (rating == ratingKnow && banked >= kKnowStepsNeeded) return next;

    return FsrsState(
      stability: next.stability,
      difficulty: next.difficulty,
      due: t.add(relearnStep),
      reps: next.reps,
      lapses: next.lapses,
      state: inLearn ? prev.state : FsrsState.relearning,
      lastReview: t,
      step: banked,
    );
  }

  static FsrsState _applyScheduling(FsrsState s, int rating,
      {double elapsedDays = 0, required DateTime t}) {
    final g = rating + 1;
    final safeElapsed =
        elapsedDays.isFinite && elapsedDays > 0 ? elapsedDays : 0.0;
    final safeStability = s.stability.isFinite && s.stability > 0
        ? _clamp(s.stability, sMin, sMax)
        : 0.0;
    final safeDifficulty =
        s.difficulty.isFinite ? _clamp(s.difficulty, dMin, dMax) : 5.0;

    if (s.state == FsrsState.newCard) {
      final st = initStability(g);
      final d = initDifficulty(g);
      if (g >= 3) {

        return FsrsState(
          stability: st,
          difficulty: _clamp(d, dMin, dMax),
          due: t.add(Duration(
              days:
                  intervalFor(st, requestedRetention).round().clamp(1, 3650))),
          reps: 1,
          lapses: 0,
          state: FsrsState.review,
          lastReview: t,
          step: 0,
        );
      }

      return FsrsState(
        stability: st,
        difficulty: _clamp(d, dMin, dMax),
        due: t.add(relearnStep),
        reps: 1,
        lapses: 0,
        state: FsrsState.learning,
        lastReview: t,
        step: rating == 0 ? 0 : 1,
      );
    }

    if (s.state == FsrsState.learning && safeElapsed < 1.0) {
      final st0 = safeStability > 0 ? safeStability : initStability(g);
      final d0 = s.difficulty.isFinite && s.difficulty > 0
          ? safeDifficulty
          : initDifficulty(g);
      final dd = nextDifficulty(d0, g);
      if (rating == ratingEasy) {
        final st = _clamp(
            math.max(nextShortTermStability(st0, g), initStability(4)),
            sMin,
            sMax);
        return FsrsState(
          stability: st,
          difficulty: dd,
          due: t.add(Duration(
              days:
                  intervalFor(st, requestedRetention).round().clamp(1, 3650))),
          reps: s.reps + 1,
          lapses: s.lapses,
          state: FsrsState.review,
          lastReview: t,
          step: 0,
        );
      }
      final rawSinc =
          math.pow(st0, -W[19]) * math.exp(W[17] * (g - 3 + W[18]));
      final masked =
          g >= 2 ? math.min(math.max(rawSinc, 1.0), 2.5) : rawSinc;
      final st = _clamp(st0 * masked, sMin, sMax);
      if (rating >= ratingKnow) {
        return FsrsState(
          stability: st,
          difficulty: dd,
          due: t.add(Duration(
              days:
                  intervalFor(st, requestedRetention).round().clamp(1, 3650))),
          reps: s.reps + 1,
          lapses: s.lapses,
          state: FsrsState.review,
          lastReview: t,
          step: 0,
        );
      }
      return FsrsState(
        stability: st,
        difficulty: dd,
        due: t.add(relearnStep),
        reps: s.reps + 1,
        lapses: s.lapses,
        state: FsrsState.learning,
        lastReview: t,
        step: rating == 0 ? 0 : (s.step + 1),
      );
    }

    if (safeElapsed < 1.0) {
      final stBase = safeStability > 0 ? safeStability : initStability(g);
      final double st;
      if (s.state == FsrsState.relearning && g >= 2) {
        final rawSinc =
            math.pow(stBase, -W[19]) * math.exp(W[17] * (g - 3 + W[18]));
        st = _clamp(
            stBase * math.min(math.max(rawSinc, 1.0), 2.5), sMin, sMax);
      } else {
        st = nextShortTermStability(stBase, g);
      }
      final dd = nextDifficulty(safeDifficulty, g);
      if (rating == ratingForget) {
        return FsrsState(
          stability: st,
          difficulty: dd,
          due: t.add(relearnStep),
          reps: s.reps + 1,
          lapses: s.lapses + 1,
          state: FsrsState.relearning,
          lastReview: t,
          step: 0,
        );
      }
      final ivl0 = intervalFor(st, requestedRetention).round().clamp(1, 3650);
      return FsrsState(
        stability: st,
        difficulty: dd,
        due: t.add(Duration(days: ivl0)),
        reps: s.reps + 1,
        lapses: s.lapses,
        state: FsrsState.review,
        lastReview: t,
        step: 0,
      );
    }

    final stSafe = safeStability > 0 ? safeStability : initStability(g);
    final r = retrievability(safeElapsed, stSafe);
    if (rating == ratingForget) {
      final raw = nextForgetStability(stSafe, safeDifficulty, r);
      final ns = _clamp(
          math.min(raw, stSafe / math.exp(W[17] * W[18])), sMin, sMax);
      final nd = nextDifficulty(safeDifficulty, 1);
      return FsrsState(
        stability: ns,
        difficulty: nd,
        due: t.add(relearnStep),
        reps: s.reps + 1,
        lapses: s.state == FsrsState.learning ? s.lapses : s.lapses + 1,
        state: FsrsState.relearning,
        lastReview: t,
        step: 0,
      );
    }

    final ns = nextSuccessStability(stSafe, safeDifficulty, r, g);
    final nd = nextDifficulty(safeDifficulty, g);
    final ivl = intervalFor(ns, requestedRetention).round().clamp(1, 3650);
    return FsrsState(
      stability: ns,
      difficulty: nd,
      due: t.add(Duration(days: ivl)),
      reps: s.reps + 1,
      lapses: s.lapses,
      state: FsrsState.review,
      lastReview: t,
      step: 0,
    );
  }

  static String nextLabel(FsrsState? prev, int rating,
      {double elapsedDays = 0, DateTime? now}) {
    final t = now ?? DateTime.now();
    final s = apply(prev, rating, elapsedDays: elapsedDays, now: t);
    if (s.state == FsrsState.learning || s.state == FsrsState.relearning) {
      return '重学';
    }
    final days =
        (s.due.difference(t).inMilliseconds / Duration.millisecondsPerDay)
            .round();
    if (days <= 0) return '今天';
    if (days == 1) return '1天后';
    if (days < 30) return '$days天后';
    return '${(days / 30).ceil()}个月后';
  }
}

class FsrsState {
  static const int newCard = 0;
  static const int learning = 1;
  static const int review = 2;
  static const int relearning = 3;

  double stability;
  double difficulty;
  DateTime due;
  DateTime? lastReview;
  int reps;
  int lapses;
  int state;
  int step;

  FsrsState({
    this.stability = 0,
    this.difficulty = 5,
    DateTime? due,
    this.lastReview,
    this.reps = 0,
    this.lapses = 0,
    this.state = newCard,
    this.step = 0,
  }) : due = due ?? DateTime.now();

  Map<String, Object?> toMap(String cardId) => {
        'card_id': cardId,
        'stability': stability,
        'difficulty': difficulty,
        'due': due.millisecondsSinceEpoch,
        'last_review': lastReview?.millisecondsSinceEpoch,
        'reps': reps,
        'lapses': lapses,
        'state': state,
        'step': step,
      };

  factory FsrsState.fromMap(Map<String, Object?> m) {
    final rawS = (m['stability'] as num?)?.toDouble() ?? 0;
    final rawD = (m['difficulty'] as num?)?.toDouble() ?? 5;
    return FsrsState(
      stability: rawS.isFinite && rawS >= 0 ? rawS : 0,
      difficulty:
          rawD.isFinite ? Fsrs._clamp(rawD, Fsrs.dMin, Fsrs.dMax) : 5.0,
      due: DateTime.fromMillisecondsSinceEpoch(m['due'] as int? ?? 0),
      lastReview: m['last_review'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(m['last_review'] as int),
      reps: m['reps'] as int? ?? 0,
      lapses: m['lapses'] as int? ?? 0,
      state: m['state'] as int? ?? 0,
      step: m['step'] as int? ?? 0,
    );
  }
}
