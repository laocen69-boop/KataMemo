import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/exp_scheduler.dart';
import 'package:katamemo/fsrs.dart';

List<ExpRootFamily> _mockFamilies() {
  final out = <ExpRootFamily>[];
  for (var setIdx = 0; setIdx < 4; setIdx++) {
    for (var j = 0; j < 6; j++) {
      final root = 'root_${setIdx}_$j';
      out.add(ExpRootFamily(
        rootId: root,
        setIndex: setIdx,
        cardIds: [for (var k = 0; k < 4; k++) '${root}_c$k'],
      ));
    }
  }
  return out;
}

void main() {
  tearDown(() {
    Fsrs.useWeights(null);
    Fsrs.requestedRetention = 0.9;
  });

  test('ExpFsrsMath matches official Fsrs.defaultW and stays immune to global mutations',
      () {
    // Deliberately mutate main App global FSRS state
    Fsrs.useWeights(List<double>.filled(21, 0.5));
    Fsrs.requestedRetention = 0.80;

    // ExpFsrsMath must remain locked to Fsrs.defaultW & 0.90
    expect(ExpFsrsMath.initStability(1), closeTo(0.212, 1e-9));
    expect(ExpFsrsMath.initStability(3), closeTo(2.3065, 1e-9));
    expect(ExpFsrsMath.initStability(4), closeTo(8.2956, 1e-9));

    final r5 = ExpFsrsMath.retrievability(5.0, 5.0);
    expect(r5, closeTo(0.90, 1e-6));
    expect(ExpFsrsMath.intervalFor(5.0), closeTo(5.0, 1e-6));

    // Verify 4-grade transition matches FSRS-6 reference values (S=5, D=5, t=5)
    expect(ExpFsrsMath.nextForgetStability(5.0, 5.0, r5), closeTo(0.95, 0.02));
    expect(ExpFsrsMath.nextSuccessStability(5.0, 5.0, r5, 2), closeTo(12.43, 0.05));
    expect(ExpFsrsMath.nextSuccessStability(5.0, 5.0, r5, 3), closeTo(17.36, 0.05));
    expect(ExpFsrsMath.nextSuccessStability(5.0, 5.0, r5, 4), closeTo(28.15, 0.05));

    // Short-term w17-w19: Good on S=0.212 never lowers stability
    final sShort = ExpFsrsMath.nextShortTermStability(0.212, 3);
    expect(sShort, greaterThan(0.212));
  });

  test('AnkiFuzz matches official Anki rslib/src/scheduler/states/fuzz.rs bounds', () {
    expect(AnkiFuzz.getFuzzRange(1.0), (minIvl: 1, maxIvl: 1));
    expect(AnkiFuzz.getFuzzRange(2.3), (minIvl: 2, maxIvl: 2));
    expect(AnkiFuzz.getFuzzRange(3.0), (minIvl: 2, maxIvl: 4));
    expect(AnkiFuzz.getFuzzRange(7.0), (minIvl: 5, maxIvl: 9));
    // Passing review must not shrink below elapsedDays + 1
    expect(AnkiFuzz.getFuzzRange(7.0, elapsedDays: 6), (minIvl: 7, maxIvl: 9));
  });

  test('Latin-square 3x4 symmetric schedule balances mean intro session and spacing exactly',
      () {
    final fams = _mockFamilies();
    expect(fams.length, 24);

    // Every family rotates across all 4 conditions over P01..P04
    final familyConds = <String, Set<ExpCondition>>{};
    for (var p = 1; p <= 4; p++) {
      final arm = ExpScheduler.armForParticipant('P0$p');
      expect(arm, p - 1);
      final states = ExpScheduler.initializeCards(fams, arm: arm);
      expect(states.length, 96);
      for (final f in fams) {
        familyConds
            .putIfAbsent(f.rootId, () => <ExpCondition>{})
            .add(states[f.cardIds.first]!.condition);
      }

      final sessions = ExpScheduler.buildSymmetricEncodingSchedule(fams, arm: arm);
      expect(sessions.length, 12);
      final seenCards = <String>{};
      final sumSessionByCond = <ExpCondition, double>{
        for (final c in ExpCondition.experimentalValues) c: 0.0,
      };
      final countByCond = <ExpCondition, int>{
        for (final c in ExpCondition.experimentalValues) c: 0,
      };
      final sessionsByRoot = <String, List<int>>{};

      for (var sIdx = 0; sIdx < sessions.length; sIdx++) {
        final batch = sessions[sIdx];
        expect(batch.length, 8);
        for (final cid in batch) {
          expect(seenCards.add(cid), isTrue, reason: 'Duplicate $cid');
          final st = states[cid]!;
          sumSessionByCond[st.condition] =
              sumSessionByCond[st.condition]! + (sIdx + 1);
          countByCond[st.condition] = countByCond[st.condition]! + 1;
          sessionsByRoot.putIfAbsent(st.rootId, () => []).add(sIdx + 1);
        }

        // Check CE block is 4 cards seamlessly adjacent in this session
        final ceIndices = <int>[
          for (var i = 0; i < batch.length; i++)
            if (states[batch[i]]!.condition.clusteredEncoding) i,
        ];
        expect(ceIndices.length, 4);
        expect(ceIndices.last - ceIndices.first, 3,
            reason: 'CE cards must be seamlessly adjacent');
        final ceRoots = {for (final i in ceIndices) states[batch[i]]!.rootId};
        expect(ceRoots.length, 1, reason: 'All 4 CE cards share 1 root');

        // Check DE cards are from 4 distinct roots
        final deRoots = {
          for (final cid in batch)
            if (!states[cid]!.condition.clusteredEncoding) states[cid]!.rootId,
        };
        expect(deRoots.length, 4, reason: '4 DE cards must come from 4 roots');
      }

      expect(seenCards.length, 96);
      // Exact equal mean introduction session = 6.500 across ALL 4 cells!
      for (final c in ExpCondition.experimentalValues) {
        expect(countByCond[c], 24);
        expect(sumSessionByCond[c]! / countByCond[c]!, closeTo(6.5, 1e-9));
      }

      // CE roots all appear in 1 session; DE roots span 4 distinct sessions
      for (final f in fams) {
        final cond = states[f.cardIds.first]!.condition;
        final uniqueDays = sessionsByRoot[f.rootId]!.toSet();
        if (cond.clusteredEncoding) {
          expect(uniqueDays.length, 1);
        } else {
          expect(uniqueDays.length, 4);
        }
      }
    }

    for (final f in fams) {
      expect(familyConds[f.rootId]!.length, 4);
    }
  });

  test('DB proactive dispersion + Anki V3 non-destructive bury-on-answer separates siblings without starving, CI untouched',
      () {
    // Proactive dispersion within Anki fuzz range [5, 9] for ivl=7
    final pick = ExpScheduler.pickDispersedDueDay(
      todayDay: 100,
      rawIntervalDays: 7.0,
      elapsedDays: 2,
      siblingDueDays: [107, 106],
    );
    expect(pick.dispersed, isTrue);
    expect(pick.targetDay, 109); // max gap inside [105, 109]

    // Anki V3 non-destructive bury-on-answer on short-interval collision (ivl=2, fuzz=[2,2])
    final day100 = DateTime(2026, 12, 1, 10, 0);
    final d100 = ExpFsrsMath.dayIndexLocal(day100);
    final d102 = d100 + 2;
    final states = <String, ExpCardState>{
      for (var i = 0; i < 4; i++)
        'db_$i': ExpCardState(
          cardId: 'db_$i',
          rootId: 'batas',
          condition: ExpCondition.ceDb,
          phase: ExpCardPhase.review,
          stability: 6.5,
          difficulty: 5.0,
          reps: 2,
          firstSeenDay: d100 - 6,
          lastReviewDay: d100 - 6,
          lastReviewTs: day100.subtract(const Duration(days: 6)).millisecondsSinceEpoch,
          dueDay: d102,
        ),
      for (var i = 0; i < 4; i++)
        'ci_$i': ExpCardState(
          cardId: 'ci_$i',
          rootId: 'ganti',
          condition: ExpCondition.ceCi,
          phase: ExpCardPhase.review,
          stability: 6.5,
          difficulty: 5.0,
          reps: 2,
          firstSeenDay: d100 - 6,
          lastReviewDay: d100 - 6,
          lastReviewTs: day100.subtract(const Duration(days: 6)).millisecondsSinceEpoch,
          dueDay: d102,
        ),
    };

    // Day 102 read-only gather: CI releases all 4, DB releases 1 and defers 3 (ZERO mutations yet!)
    final g1 = ExpScheduler.gatherDailyReviews(states, todayDay: d102);
    expect(g1.dueCardIds.where((id) => id.startsWith('ci_')).length, 4);
    expect(g1.dueCardIds.where((id) => id.startsWith('db_')).length, 1);
    expect(g1.deferredSiblingIds.length, 3);
    for (final id in g1.deferredSiblingIds) {
      expect(states[id]!.buriedCount, 0);
      expect(states[id]!.buriedUntilDay, isNull);
      expect(states[id]!.dueDay, d102);
    }

    // Answer the 1 released DB card -> triggers Anki V3 bury-on-answer for the 3 siblings WITHOUT touching their dueDay!
    final released1 = g1.dueCardIds.firstWhere((id) => id.startsWith('db_'));
    final out1 = ExpScheduler.applyReview(
      current: states[released1]!,
      rating: 2,
      now: day100.add(const Duration(days: 2)),
      allStates: states,
    );
    states[released1] = out1.nextState;
    expect(out1.buriedSiblings.length, 3);
    for (final b in out1.buriedSiblings) {
      expect(b.buriedUntilDay, d102);
      expect(b.buriedCount, 1);
      expect(b.totalBuriedCount, 1);
      expect(b.dueDay, d102, reason: 'Anki V3 bury must NEVER mutate original dueDay');
      states[b.cardId] = b;
    }

    // Re-gathering on same Day 102 hides all 3 already-buried DB siblings
    final g1After = ExpScheduler.gatherDailyReviews(states, todayDay: d102);
    expect(g1After.dueCardIds.where((id) => id.startsWith('db_')), isEmpty);
    expect(g1After.alreadyBuriedTodayCount, 3);

    // Day 103: automatic 04:00 unbury! DB releases 1 (buriedCount=1) and defers 2
    final g2 = ExpScheduler.gatherDailyReviews(states, todayDay: d102 + 1);
    expect(g2.dueCardIds.where((id) => id.startsWith('db_')).length, 1);
    expect(g2.deferredSiblingIds.length, 2);
    final released2 = g2.dueCardIds.firstWhere((id) => id.startsWith('db_'));
    final out2 = ExpScheduler.applyReview(
      current: states[released2]!,
      rating: 2,
      now: day100.add(const Duration(days: 3)),
      allStates: states,
    );
    expect(out2.nextState.buriedCount, 0);
    expect(out2.nextState.buriedUntilDay, isNull);
    states[released2] = out2.nextState;
    expect(out2.buriedSiblings.length, 2);
    for (final b in out2.buriedSiblings) {
      expect(b.buriedUntilDay, d102 + 1);
      expect(b.buriedCount, 2);
      expect(b.dueDay, d102, reason: 'Original dueDay still preserved across 2nd bury');
      states[b.cardId] = b;
    }

    // Day 104: remaining 2 cards hit maxConsecutiveBuries=2 -> both released & immune to burying (zero starvation!)
    final g3 = ExpScheduler.gatherDailyReviews(states, todayDay: d102 + 2);
    expect(g3.dueCardIds.where((id) => id.startsWith('db_')).length, 2);
    expect(g3.deferredSiblingIds, isEmpty);
    final released3 = g3.dueCardIds.firstWhere((id) => id.startsWith('db_'));
    final out3 = ExpScheduler.applyReview(
      current: states[released3]!,
      rating: 2,
      now: day100.add(const Duration(days: 4)),
      allStates: states,
    );
    expect(out3.buriedSiblings, isEmpty,
        reason: 'Sibling at maxConsecutiveBuries must not be buried again');
  });

  test('21-day Monte Carlo simulation confirms DB drastically reduces sibling collisions',
      () {
    final fams = _mockFamilies();
    final states = ExpScheduler.initializeCards(fams, arm: 0);
    final schedule = ExpScheduler.buildSymmetricEncodingSchedule(fams, arm: 0);
    final rng = math.Random(42);
    final baseDay = DateTime(2026, 12, 1, 10, 0);

    var ciCollisions = 0;
    var dbCollisions = 0;
    var totalReviews = 0;

    for (var day = 0; day < 21; day++) {
      final now = baseDay.add(Duration(days: day));
      final todayDay = ExpFsrsMath.dayIndexLocal(now);

      // 1) Read-only gather of due reviews
      final gather = ExpScheduler.gatherDailyReviews(states, todayDay: todayDay);

      // Count same-day sibling review collisions by condition
      final seenRootsCi = <String>{};
      final seenRootsDb = <String>{};
      for (final cid in gather.dueCardIds) {
        final st = states[cid]!;
        if (st.condition.dispersedReview) {
          if (!seenRootsDb.add(st.rootId)) dbCollisions++;
        } else {
          if (!seenRootsCi.add(st.rootId)) ciCollisions++;
        }
      }

      void simulateCard(String cid, DateTime t) {
        final st = states[cid]!;
        int rating;
        if (st.phase == ExpCardPhase.newCard) {
          final u = rng.nextDouble();
          rating = u < 0.15 ? 0 : (u < 0.35 ? 1 : (u < 0.90 ? 2 : 3));
        } else {
          final elapsed = ExpFsrsMath.elapsedDays(
            lastReviewTs: st.lastReviewTs,
            lastReviewDay: st.lastReviewDay,
            now: t,
          );
          final pRecall = ExpFsrsMath.retrievability(elapsed, st.stability);
          rating = rng.nextDouble() < pRecall
              ? (rng.nextDouble() < 0.2 ? 1 : 2)
              : 0;
        }
        final out = ExpScheduler.applyReview(
          current: st,
          rating: rating,
          now: t,
          allStates: states,
        );
        states[cid] = out.nextState;
        for (final b in out.buriedSiblings) {
          states[b.cardId] = b;
        }
        totalReviews++;
        if (out.requeueIntraday) {
          // Pass on intraday retry
          final retry = ExpScheduler.applyReview(
            current: out.nextState,
            rating: 2,
            now: t.add(const Duration(minutes: 3)),
            allStates: states,
          );
          states[cid] = retry.nextState;
          for (final b in retry.buriedSiblings) {
            states[b.cardId] = b;
          }
          expect(retry.requeueIntraday, isFalse);
        }
      }

      for (final cid in gather.dueCardIds) {
        simulateCard(cid, now);
      }
      if (day < 12) {
        for (final cid in schedule[day]) {
          simulateCard(cid, now.add(const Duration(minutes: 10)));
        }
      }
    }

    expect(totalReviews, greaterThan(200));
    expect(dbCollisions, lessThan(ciCollisions),
        reason: 'DB ($dbCollisions) must have far fewer same-day sibling collisions than CI ($ciCollisions)');
    // Verify no card was starved beyond cap
    for (final st in states.values) {
      expect(st.buriedCount, lessThanOrEqualTo(kMaxConsecutiveBuries));
    }
  });

  test('24 fillers weave cleanly (10/session = 120 total) without breaking CE adjacency or 6.500 balance',
      () {
    final fams = _mockFamilies();
    final fillers = [for (var i = 0; i < 24; i++) 'filler_$i'];
    final states =
        ExpScheduler.initializeCards(fams, arm: 2, fillerCardIds: fillers);
    expect(states.length, 120);
    final sessions = ExpScheduler.buildSymmetricEncodingSchedule(
      fams,
      arm: 2,
      fillerCardIds: fillers,
    );
    expect(sessions.length, 12);
    final seen = <String>{};
    for (final batch in sessions) {
      expect(batch.length, 10);
      final ceIdx = <int>[
        for (var i = 0; i < batch.length; i++)
          if (states[batch[i]]!.condition.clusteredEncoding) i,
      ];
      expect(ceIdx.length, 4);
      expect(ceIdx.last - ceIdx.first, 3);
      final fCnt =
          batch.where((id) => states[id]!.condition == ExpCondition.filler).length;
      expect(fCnt, 2);
      seen.addAll(batch);
    }
    expect(seen.length, 120);
  });
}
