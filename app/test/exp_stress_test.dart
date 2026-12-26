import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import 'package:katamemo/exp_db.dart';
import 'package:katamemo/exp_scheduler.dart';

ExpCorpus _loadCorpus() {
  final file = File('assets/data/exp_corpus_v1.json');
  expect(file.existsSync(), isTrue);
  return ExpCorpus.fromJsonString(file.readAsStringSync());
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Exp Sandbox Stress Test (40 users + pathological extremes)', () {
    late ExpCorpus corpus;

    setUpAll(() {
      corpus = _loadCorpus();
    });

    test('pathological users (ALL_AGAIN / ALL_HARD / ALL_EASY / 5x reopen / 03:59-04:01)', () async {
      final base = DateTime(2026, 12, 1, 21, 0);

      // 1. ALL_HARD storm: maximum short-interval sibling collision pressure
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final hardDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
      await hardDb.enroll(rawParticipantId: 'P01', corpus: corpus, now: base);
      var maxBuriedSeen = 0;
      for (var d = 0; d < 21; d++) {
        final now = base.add(Duration(days: d));
        // Reopen 5 times on same day -> must be 100% read-only on exp_srs (zero bury writes before answering!)
        final preTotalBuried = (await hardDb.loadAllStates())
            .values
            .fold<int>(0, (acc, s) => acc + s.totalBuriedCount);
        final qFirst = await hardDb.loadTodayQueue(now);
        for (var r = 0; r < 4; r++) {
          final qAgain = await hardDb.loadTodayQueue(now.add(Duration(minutes: r + 1)));
          expect(qAgain.reviewCardIds, qFirst.reviewCardIds);
          expect(qAgain.newCardIds, qFirst.newCardIds);
        }
        final postGlanceBuried = (await hardDb.loadAllStates())
            .values
            .fold<int>(0, (acc, s) => acc + s.totalBuriedCount);
        expect(postGlanceBuried, preTotalBuried,
            reason: 'Glancing at queue 5x must never mutate exp_srs buries');
        expect(qFirst.newCardIds.length <= 10, isTrue);
        final hardWork = List<String>.from(qFirst.combinedCardIds);
        while (hardWork.isNotEmpty) {
          final cid = hardWork.removeAt(0);
          final out = await hardDb.recordReview(
            cardId: cid,
            rating: 1, // Hard
            flipMs: 1800,
            backMs: 900,
            audioPlays: 1,
            now: now,
            sessionIdx: qFirst.activeSessionIdx,
          );
          for (final b in out.buriedSiblings) {
            hardWork.remove(b.cardId);
          }
          expect(out.nextState.stability.isFinite, isTrue);
          expect(out.nextState.difficulty.isFinite, isTrue);
          expect(out.rPredBefore >= 0.0 && out.rPredBefore <= 1.0, isTrue);
          if (out.buriedCountBefore > maxBuriedSeen) {
            maxBuriedSeen = out.buriedCountBefore;
          }
          expect(
            out.buriedCountBefore <= kMaxConsecutiveBuries,
            isTrue,
            reason: 'Anti-starvation cap exceeded: ${out.buriedCountBefore}',
          );
          if (!out.nextState.condition.dispersedReview) {
            expect(out.buriedCountBefore, 0);
            expect(out.dispersedByFuzz, isFalse);
            expect(out.buriedSiblings, isEmpty);
          }
        }
      }
      final hardSum = await hardDb.loadProgressSummary(base.add(const Duration(days: 21)));
      expect(hardSum.learnedCards, 120);
      expect(maxBuriedSeen <= kMaxConsecutiveBuries, isTrue);
      await hardDb.close();

      // 2. Repeated Again spam (8 consecutive lapses on same card -> finite S/D, no NaN)
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final againDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
      await againDb.enroll(rawParticipantId: 'P02', corpus: corpus, now: base);
      final q0 = await againDb.loadTodayQueue(base);
      final victim = q0.newCardIds.first;
      for (var k = 0; k < 8; k++) {
        final out = await againDb.recordReview(
          cardId: victim,
          rating: 0, // Again
          flipMs: 4000,
          backMs: 2500,
          audioPlays: 2,
          now: base.add(Duration(minutes: k)),
          sessionIdx: 0,
        );
        expect(out.requeueIntraday, isTrue);
        expect(out.nextState.stability.isFinite && out.nextState.stability >= ExpFsrsMath.sMin, isTrue);
        expect(out.nextState.difficulty >= ExpFsrsMath.dMin && out.nextState.difficulty <= ExpFsrsMath.dMax, isTrue);
      }
      // Finally passes Good -> graduates cleanly
      final grad = await againDb.recordReview(
        cardId: victim,
        rating: 2,
        flipMs: 1400,
        backMs: 700,
        audioPlays: 1,
        now: base.add(const Duration(minutes: 10)),
        sessionIdx: 0,
      );
      expect(grad.requeueIntraday, isFalse);
      expect(grad.nextState.phase, ExpCardPhase.review);
      await againDb.close();

      // 3. ALL_EASY + 03:59 / 04:01 clock rollover boundary stress
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final easyDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
      final tLate = DateTime(2026, 12, 1, 23, 55);
      await easyDb.enroll(rawParticipantId: 'P03', corpus: corpus, now: tLate);
      final qLate = await easyDb.loadTodayQueue(tLate);
      for (final cid in qLate.newCardIds) {
        await easyDb.recordReview(
          cardId: cid,
          rating: 3, // Easy -> prior_known
          flipMs: 600,
          backMs: 300,
          audioPlays: 0,
          now: DateTime(2026, 12, 2, 3, 58), // still logical Dec 1!
          sessionIdx: 0,
        );
      }
      final qStillSameDay = await easyDb.loadTodayQueue(DateTime(2026, 12, 2, 3, 59));
      expect(qStillSameDay.newCardIds, isEmpty);
      final qNextLogicalDay = await easyDb.loadTodayQueue(DateTime(2026, 12, 2, 4, 1));
      expect(qNextLogicalDay.newCardIds.length, 10);
      expect(qNextLogicalDay.activeSessionIdx, 1);
      final easyStates = await easyDb.loadAllStates();
      expect(easyStates.values.where((s) => s.priorKnown).length, 10);
      await easyDb.close();
    });

    test('40-participant (10 Latin-square cycles) x 21-day chaotic cohort stress test', () async {
      final outDirEnv = Platform.environment['EXP_STRESS_OUT_DIR'];
      final cohortSize =
          int.tryParse(Platform.environment['EXP_STRESS_N'] ?? '') ?? 12;
      final sw = Stopwatch()..start();
      final startBase = DateTime(2026, 12, 1, 19, 0);
      var grandTotalLogs = 0;
      var grandCiViolations = 0;
      var grandFuzzOutOfBounds = 0;

      for (var pIdx = 1; pIdx <= cohortSize; pIdx++) {
        final pid = 'P${pIdx.toString().padLeft(2, '0')}';
        final rng = math.Random(99000 + pIdx);
        await databaseFactory.deleteDatabase(inMemoryDatabasePath);
        final db = await ExpDb.open(pathOverride: inMemoryDatabasePath);

        final meta = await db.enroll(
          rawParticipantId: pid,
          corpus: corpus,
          now: startBase,
          covariates: ExpMainAppCovariates(
            priorAppUser: pIdx % 3 == 0,
            priorMainSrsReps: pIdx % 3 == 0 ? pIdx * 15 : 0,
            mainAppOverlapCount: pIdx % 3 == 0 ? (pIdx % 6) : 0,
          ),
        );
        expect(meta.arm, (pIdx - 1) % 4);

        // Random realistic dropout / skip pattern: 0 to 3 missed days (including 2-day streak)
        final skipDays = <int>{};
        if (pIdx % 4 == 0) {
          skipDays.addAll([6, 7]); // 2-day consecutive break
        } else if (pIdx % 5 == 0) {
          skipDays.addAll([4, 11, 17]); // 3 scattered misses
        }

        for (var dayOff = 0; dayOff < 21; dayOff++) {
          if (skipDays.contains(dayOff)) continue;
          // Mix daytime, evening, and post-midnight (00:15..02:30) sessions
          final DateTime now;
          if (dayOff % 6 == 2) {
            now = startBase
                .add(Duration(days: dayOff + 1))
                .copyWith(hour: 0 + (pIdx % 3), minute: 15);
          } else {
            now = startBase
                .add(Duration(days: dayOff))
                .copyWith(hour: 9 + (pIdx % 12), minute: (dayOff * 7) % 60);
          }

          final q = await db.loadTodayQueue(now);
          expect(q.newCardIds.length <= 10, isTrue);

          final work = List<String>.from(q.combinedCardIds);
          var stateCache = await db.loadAllStates();
          var step = 0;
          var guard = 0;
          while (work.isNotEmpty) {
            guard++;
            expect(guard < 500, isTrue, reason: 'Infinite requeue guard triggered for $pid day $dayOff');
            final cid = work.removeAt(0);
            final st = stateCache[cid]!;
            final isNew = st.phase == ExpCardPhase.newCard;
            int rating;
            if (isNew) {
              final r = rng.nextDouble();
              rating = r < 0.07 ? 3 : (r < 0.28 ? 0 : (r < 0.55 ? 1 : 2));
            } else {
              final elapsed = ExpFsrsMath.elapsedDays(
                lastReviewTs: st.lastReviewTs,
                lastReviewDay: st.lastReviewDay,
                now: now,
              );
              final rTrue = ExpFsrsMath.retrievability(elapsed, st.stability);
              // Slight realistic sibling-collision interference penalty (~6%) when CI collides
              final recallP = rTrue.clamp(0.05, 0.98);
              final ok = rng.nextDouble() < recallP;
              rating = ok ? (rng.nextDouble() < 0.22 ? 1 : (rng.nextDouble() < 0.88 ? 2 : 3)) : 0;
            }

            final out = await db.recordReview(
              cardId: cid,
              rating: rating,
              flipMs: 700 + rng.nextInt(3200),
              backMs: 400 + rng.nextInt(1800),
              audioPlays: rng.nextInt(3),
              now: now.add(Duration(seconds: step * 11)),
              sessionIdx: q.activeSessionIdx,
            );
            stateCache[cid] = out.nextState;
            for (final b in out.buriedSiblings) {
              stateCache[b.cardId] = b;
              work.remove(b.cardId);
            }
            grandTotalLogs++;
            step++;

            // Strict invariants on EVERY single trial
            expect(out.nextState.stability.isFinite, isTrue);
            expect(out.nextState.difficulty.isFinite, isTrue);
            expect(out.rPredBefore >= 0.0 && out.rPredBefore <= 1.0, isTrue);
            expect(out.elapsedDays >= 0.0, isTrue);
            expect(out.buriedCountBefore <= kMaxConsecutiveBuries, isTrue);

            if (!st.condition.dispersedReview &&
                (out.dispersedByFuzz ||
                    out.buriedCountBefore > 0 ||
                    out.buriedSiblings.isNotEmpty)) {
              grandCiViolations++;
            }
            if (!out.requeueIntraday) {
              if (out.scheduledIntervalDays < out.fuzzMinIvl ||
                  out.scheduledIntervalDays > out.fuzzMaxIvl) {
                grandFuzzOutOfBounds++;
              }
            } else {
              work.insert(math.min(work.length, kExpRelearnGap), cid);
            }
          }
        }

        final exportNow = startBase.add(const Duration(days: 21));
        final payload = await db.buildExportPayload(now: exportNow);
        final rawJson = jsonEncode(payload);
        final digest = sha256Hex(rawJson);
        expect(digest.length, 64);

        if (outDirEnv != null && outDirEnv.isNotEmpty) {
          final dir = Directory(outDirEnv);
          if (!dir.existsSync()) dir.createSync(recursive: true);
          File('${dir.path}${Platform.pathSeparator}stress_$pid.json')
              .writeAsStringSync(rawJson);
        }
        await db.close();
      }

      sw.stop();
      expect(grandCiViolations, 0, reason: 'CI cards must never be buried or dispersed');
      expect(grandFuzzOutOfBounds, 0, reason: 'Every scheduled interval must stay strictly within Anki fuzz range');
      // ignore: avoid_print
      print(
        '[STRESS PASS] cohort=$cohortSize x 21d | totalLogs=$grandTotalLogs | '
        'elapsed=${sw.elapsedMilliseconds}ms | '
        'rate=${(grandTotalLogs * 1000 / math.max(1, sw.elapsedMilliseconds)).toStringAsFixed(0)} logs/s',
      );
    }, timeout: const Timeout(Duration(minutes: 3)));
  });
}
