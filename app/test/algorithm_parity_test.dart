/// Permanent algorithm parity & invariant regression gate.
///
/// Guards:
/// 1. Official `fsrs-rs` v6 oracle match (`initDifficulty(4)` unclamped in mean reversion);
/// 2. Zero divergence between `Fsrs.apply` and `ExpScheduler.applyReview` across 500
///    randomized multi-day / rollover / intraday sequences (incl. 2.5x short-term cap,
///    `learning + Easy` floor, and `review + Again` stability ceiling);
/// 3. `DB` cross-day burying is restricted to mature cards (`reps >= 2 && ivl >= 3`),
///    eliminating the `DE+DB` first-review overdue confound;
/// 4. `planPostpone` targets 08:00 AM (not 12:00 noon) and uses 04:00 logical days.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import 'package:katamemo/exp_db.dart';
import 'package:katamemo/exp_scheduler.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/fsrs_personalize.dart';
import 'package:katamemo/fsrs_queue_tools.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('Fsrs, ExpFsrsMath, and official fsrs-rs v6 oracle match identically', () {
    // Official fsrs-rs oracle for D=5.0 -> G=1..4 after mean reversion
    const oracle = [8.341763, 6.6659956, 4.990228, 3.3144615];
    for (var g = 1; g <= 4; g++) {
      expect(Fsrs.nextDifficulty(5.0, g), closeTo(oracle[g - 1], 1e-6));
      expect(ExpFsrsMath.nextDifficulty(5.0, g), closeTo(oracle[g - 1], 1e-6));
    }

    final rng = math.Random(20261226);
    final baseTime = DateTime(2026, 12, 1, 12, 0);

    for (var trial = 0; trial < 500; trial++) {
      FsrsState? fs;
      var es = const ExpCardState(
        cardId: 'c0',
        rootId: 'r0',
        condition: ExpCondition.deCi,
      );
      final events = <List<int>>[];
      var now = baseTime.add(Duration(hours: rng.nextInt(48)));

      for (var step = 0; step < 12; step++) {
        if (step > 0) {
          final mode = rng.nextInt(5);
          if (mode == 0) {
            now = now.add(Duration(minutes: 5 + rng.nextInt(120)));
          } else if (mode == 1) {
            now = DateTime(now.year, now.month, now.day + 1, 3, 55);
          } else if (mode == 2) {
            now = DateTime(now.year, now.month, now.day, 4, 5);
            if (!now.isAfter(fs!.lastReview!)) {
              now = now.add(const Duration(days: 1));
            }
          } else {
            now = now.add(Duration(days: 1 + rng.nextInt(14)));
          }
        }
        final rating = rng.nextInt(4);
        final elFsrs =
            fs == null ? 0.0 : Fsrs.elapsedDaysSince(fs.lastReview, now);
        final elExp = ExpFsrsMath.elapsedDays(
          lastReviewTs: es.lastReviewTs,
          lastReviewDay: es.lastReviewDay,
          now: now,
        );
        expect(elExp, closeTo(elFsrs, 1e-9));

        final nextFs = Fsrs.apply(fs, rating, elapsedDays: elFsrs, now: now);
        final outExp = ExpScheduler.applyReview(
          current: es,
          rating: rating,
          now: now,
          allStates: {es.cardId: es},
        );
        events.add([Fsrs.dayIndexLocal(now), rating + 1]);

        expect(nextFs.stability.isFinite, isTrue);
        expect(nextFs.difficulty.isFinite, isTrue);
        expect(outExp.nextState.stability, closeTo(nextFs.stability, 1e-6),
            reason:
                'S divergence trial=$trial step=$step prev=${fs?.state} r=$rating el=$elFsrs');
        expect(outExp.nextState.difficulty, closeTo(nextFs.difficulty, 1e-6),
            reason:
                'D divergence trial=$trial step=$step prev=${fs?.state} r=$rating el=$elFsrs');

        final d1 = Fsrs.dayIndexLocal(now);
        final d2 = FsrsPersonalize.dayIndexLocal(now.millisecondsSinceEpoch);
        expect(d2, equals(d1));

        fs = nextFs;
        es = outExp.nextState;
      }

      for (final p in FsrsPersonalize.replay(Fsrs.defaultW, events)) {
        expect(p[0].isFinite && p[0] >= 0.0 && p[0] <= 1.0, isTrue);
      }
    }
  });

  test('planPostpone schedules at 08:00 AM (tomorrowStart 04:00 + 4h) and fuzz never regresses', () {
    final tomorrow4am = DateTime(2026, 12, 27, 4, 0).millisecondsSinceEpoch;
    final plan = planPostpone(
      [(cardId: 'a', stability: 5.0, dueMs: tomorrow4am - 86400000)],
      postponeDays: 3,
      ratio: 1.0,
      tomorrowStartMs: tomorrow4am,
    );
    expect(DateTime.fromMillisecondsSinceEpoch(plan.first.newDueMs).hour, 8);

    for (final ivl in [2.5, 3.0, 7.0, 20.0, 100.0]) {
      for (final el in [0, 1, 2, 5, 10]) {
        final r = ankiFuzzRange(ivl, elapsedDays: el);
        expect(r.minIvl, greaterThanOrEqualTo(1));
        expect(r.maxIvl, greaterThanOrEqualTo(r.minIvl));
        if (ivl > el) {
          expect(r.minIvl, greaterThanOrEqualTo(el + 1));
        }
      }
    }
  });

  test('DB Option A: zero first-review cross-day burying on short 2d cards', () async {
    final corpus = ExpCorpus.fromJsonString(
      File('assets/data/exp_corpus_v1.json').readAsStringSync(),
    );
    final rng = math.Random(42);
    final firstRevBuried = <String, int>{};
    final firstRevTotal = <String, int>{};

    for (var p = 0; p < 8; p++) {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = await ExpDb.open(pathOverride: inMemoryDatabasePath);
      final day0 = DateTime(2026, 12, 1, 20, 0);
      await db.enrollRandomAnonymous(corpus: corpus, now: day0, debugArm: p % 4);

      for (var d = 0; d < 12; d++) {
        final now = day0.add(Duration(days: d));
        final q = await db.loadTodayQueue(now);
        final queue = List<String>.from(q.combinedCardIds);
        var guard = 0;
        while (queue.isNotEmpty && guard++ < 200) {
          final cid = queue.removeAt(0);
          final out = await db.recordReview(
            cardId: cid,
            rating: 2, // Good (S0=2.31d -> raw ivl=2d, reps=1)
            flipMs: 1500,
            backMs: 1000,
            audioPlays: 1,
            now: now,
            sessionIdx: q.activeSessionIdx,
          );
          for (final b in out.buriedSiblings) {
            queue.remove(b.cardId);
          }
          if (out.requeueIntraday && rng.nextBool()) {
            queue.insert(math.min(queue.length, kExpRelearnGap), cid);
          }
        }
      }

      final payload = await db.buildExportPayload(now: day0.add(const Duration(days: 13)));
      final logs = payload['logs'] as List<Map<String, Object?>>;
      final seen = <String>{};
      for (final row in logs) {
        final isNew = (row['is_new'] as int) == 1;
        final isIntraday = (row['is_intraday'] as int) == 1;
        final cid = row['card_id'] as String;
        if (!isNew && !isIntraday && seen.add(cid)) {
          final cond = row['cond'] as String;
          firstRevTotal[cond] = (firstRevTotal[cond] ?? 0) + 1;
          if ((row['buried_before'] as int) > 0) {
            firstRevBuried[cond] = (firstRevBuried[cond] ?? 0) + 1;
          }
        }
      }
      await db.close();
    }

    // Under Option A, brand-new cards graduating with Good (reps=1, ivl=2d) must NEVER be cross-day buried
    expect(firstRevBuried['de_db'] ?? 0, 0);
    expect(firstRevBuried['ce_db'] ?? 0, 0);
    expect((firstRevTotal['de_db'] ?? 0), greaterThan(0));
  });
}
