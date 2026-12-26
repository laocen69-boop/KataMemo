import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import 'package:katamemo/exp_db.dart';
import 'package:katamemo/exp_scheduler.dart';

ExpCorpus _loadRealCorpusFromDisk() {
  final file = File('assets/data/exp_corpus_v1.json');
  expect(file.existsSync(), isTrue, reason: 'exp_corpus_v1.json must exist');
  return ExpCorpus.fromJsonString(file.readAsStringSync());
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('ExpCorpus & SHA-256', () {
    test('real exp_corpus_v1.json loads 24 families (96) + 24 fillers = 120 self-contained cards', () {
      final corpus = _loadRealCorpusFromDisk();
      expect(corpus.families.length, 24);
      expect(corpus.fillerIds.length, 24);
      expect(corpus.totalCards, 120);
      for (final c in corpus.cardsById.values) {
        expect(c.word.isNotEmpty, isTrue);
        expect(c.zh.isNotEmpty, isTrue);
        expect(c.audio.isNotEmpty, isTrue);
        expect(c.exI.isNotEmpty, isTrue);
        expect(c.exZ.isNotEmpty, isTrue);
      }
      for (var s = 0; s < 4; s++) {
        expect(corpus.families.where((f) => f.setIndex == s).length, 6);
      }
    });

    test('pure Dart sha256Hex matches FIPS 180-4 test vectors', () {
      expect(
        sha256Hex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('Anki 04:00 rollover keeps 23:55 and 00:30 in the same logical study day', () {
      final lateNight = DateTime(2026, 12, 25, 23, 55);
      final afterMidnight = DateTime(2026, 12, 26, 0, 30);
      final nextMorning = DateTime(2026, 12, 26, 4, 5);
      expect(
        ExpFsrsMath.dayIndexLocal(afterMidnight),
        ExpFsrsMath.dayIndexLocal(lateNight),
      );
      expect(
        ExpFsrsMath.studyDateLocal(afterMidnight),
        '2026-12-25',
      );
      expect(
        ExpFsrsMath.dayIndexLocal(nextMorning),
        ExpFsrsMath.dayIndexLocal(lateNight) + 1,
      );
      // 03:30 (logical Dec 25) -> 07:00 (logical Dec 26, only 3.5h wall-clock) MUST have elapsedDays == 1.0!
      final at0330 = DateTime(2026, 12, 26, 3, 30);
      final at0700 = DateTime(2026, 12, 26, 7, 0);
      expect(
        ExpFsrsMath.elapsedDays(
          lastReviewTs: at0330.millisecondsSinceEpoch,
          lastReviewDay: ExpFsrsMath.dayIndexLocal(at0330),
          now: at0700,
        ),
        1.0,
      );
    });

    test('DE x DB prevents yesterday Hard review card from colliding with today same-root new card', () async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = await ExpDb.open(pathOverride: inMemoryDatabasePath);
      final corpus = _loadRealCorpusFromDisk();
      final d1 = DateTime(2026, 12, 25, 20, 0);
      await db.enroll(rawParticipantId: 'P01', corpus: corpus, now: d1);
      final q1 = await db.loadTodayQueue(d1);
      // Rate all Day-1 cards Hard (1) -> 1d interval -> due on Day 2
      for (final cid in q1.newCardIds) {
        await db.recordReview(
          cardId: cid,
          rating: 1,
          flipMs: 1200,
          backMs: 600,
          audioPlays: 1,
          now: d1,
          sessionIdx: 0,
        );
      }
      final d2 = DateTime(2026, 12, 26, 20, 0);
      final q2 = await db.loadTodayQueue(d2);
      final states = await db.loadAllStates();
      final newDbRoots = {
        for (final cid in q2.newCardIds)
          if (states[cid]!.condition.dispersedReview) states[cid]!.rootId,
      };
      final reviewDbRoots = {
        for (final cid in q2.reviewCardIds)
          if (states[cid]!.condition.dispersedReview) states[cid]!.rootId,
      };
      // Zero overlap between DB review roots and DB new-card roots on Day 2!
      expect(newDbRoots.intersection(reviewDbRoots), isEmpty);
      // While CI review roots from Day 1 still appear untouched on Day 2
      final reviewCiCount = q2.reviewCardIds
          .where((cid) => states[cid]!.condition == ExpCondition.deCi)
          .length;
      expect(reviewCiCount, greaterThan(0));
      await db.close();
    });
  });

  group('ExpDb isolated store lifecycle', () {
    late ExpDb expDb;
    late ExpCorpus corpus;

    setUp(() async {
      corpus = _loadRealCorpusFromDisk();
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      expDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
    });

    tearDown(() async {
      await expDb.close();
    });

    test('enroll initializes 120 cards, 12x10 schedule, and 04:00-safe daily queue', () async {
      final d1 = DateTime(2026, 12, 25, 23, 50);
      final meta = await expDb.enroll(
        rawParticipantId: 'P02',
        corpus: corpus,
        now: d1,
        covariates: const ExpMainAppCovariates(
          priorAppUser: true,
          priorMainSrsReps: 42,
          mainAppOverlapCount: 3,
        ),
      );
      expect(meta.participantId, 'P02');
      expect(meta.arm, 1);
      expect(meta.covariates.priorAppUser, isTrue);
      expect(meta.covariates.mainAppOverlapCount, 3);

      final q1 = await expDb.loadTodayQueue(d1);
      expect(q1.reviewCardIds, isEmpty);
      expect(q1.newCardIds.length, 10);
      expect(q1.activeSessionIdx, 0);

      // Finish 10 new cards crossing midnight (23:50 -> 00:08)
      for (var i = 0; i < q1.newCardIds.length; i++) {
        final cid = q1.newCardIds[i];
        final rating = i == 0 ? 3 : 2;
        await expDb.recordReview(
          cardId: cid,
          rating: rating,
          flipMs: 1200 + i * 50,
          backMs: 800,
          audioPlays: 1,
          now: d1.add(Duration(minutes: i * 2)),
          sessionIdx: q1.activeSessionIdx,
        );
      }

      // At 00:30 AM (before 04:00 rollover), session 1 MUST NOT unlock yet!
      final q1Midnight = await expDb.loadTodayQueue(DateTime(2026, 12, 26, 0, 30));
      expect(q1Midnight.newCardIds, isEmpty);

      // At 08:00 AM next morning (past 04:00 rollover), session 1 unlocks cleanly!
      final d2 = DateTime(2026, 12, 26, 8, 0);
      final q2 = await expDb.loadTodayQueue(d2);
      expect(q2.activeSessionIdx, 1);
      expect(q2.newCardIds.length, 10);

      final payload = await expDb.buildExportPayload(now: d2);
      expect(payload['format'], kExpExportFormat);
      final summary = payload['summary'] as Map<String, Object?>;
      expect(summary['learnedCards'], 10);
      expect(summary['priorKnownCount'], 1);
      expect(summary['totalLogs'], 10);
    });

    test('passive DB bury runs at most once per logical day (idempotent reopen)', () async {
      final d1 = DateTime(2026, 12, 25, 10, 0);
      await expDb.enroll(rawParticipantId: 'P01', corpus: corpus, now: d1);
      final q1 = await expDb.loadTodayQueue(d1);

      for (final cid in q1.newCardIds) {
        await expDb.recordReview(
          cardId: cid,
          rating: 1,
          flipMs: 1500,
          backMs: 900,
          audioPlays: 0,
          now: d1,
          sessionIdx: 0,
        );
      }

      final d2 = DateTime(2026, 12, 26, 10, 0);
      final firstOpen = await expDb.loadTodayQueue(d2);
      final statesAfterFirst = await expDb.loadAllStates();
      final totalBuriedAfterFirst = statesAfterFirst.values
          .fold<int>(0, (acc, s) => acc + s.totalBuriedCount);

      final secondOpen = await expDb.loadTodayQueue(d2.add(const Duration(hours: 1)));
      final statesAfterSecond = await expDb.loadAllStates();
      final totalBuriedAfterSecond = statesAfterSecond.values
          .fold<int>(0, (acc, s) => acc + s.totalBuriedCount);

      expect(totalBuriedAfterSecond, totalBuriedAfterFirst);
      expect(secondOpen.reviewCardIds, firstOpen.reviewCardIds);
    });

    test('reproducible 4-participant x 21-day Latin-square end-to-end simulation', () async {
      final simOutDir = Platform.environment['EXP_SIM_OUT_DIR'];
      final startDay = DateTime(2026, 12, 1, 20, 0);

      for (var pIdx = 1; pIdx <= 4; pIdx++) {
        final pid = 'P0$pIdx';
        final rng = math.Random(20261200 + pIdx);
        await databaseFactory.deleteDatabase(inMemoryDatabasePath);
        final simDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);

        await simDb.enroll(rawParticipantId: pid, corpus: corpus, now: startDay);

        for (var dayOff = 0; dayOff < 21; dayOff++) {
          // Simulate realistic missed day on Day 6 for P02 and Day 15 for P04
          if ((pIdx == 2 && dayOff == 5) || (pIdx == 4 && dayOff == 14)) {
            continue;
          }
          // Simulate midnight studying on day 3 (00:20 next calendar day -> still logical dayOff!)
          final now = dayOff == 3
              ? startDay.add(Duration(days: dayOff + 1)).copyWith(hour: 0, minute: 20)
              : startDay.add(Duration(days: dayOff));

          final q = await simDb.loadTodayQueue(now);
          final work = List<String>.from(q.combinedCardIds);
          var stepMin = 0;
          while (work.isNotEmpty) {
            final cid = work.removeAt(0);
            final all = await simDb.loadAllStates();
            final st = all[cid]!;
            final isNew = st.phase == ExpCardPhase.newCard;
            int rating;
            if (isNew) {
              final r = rng.nextDouble();
              rating = r < 0.08 ? 3 : (r < 0.25 ? 0 : (r < 0.50 ? 1 : 2));
            } else {
              final elapsed = ExpFsrsMath.elapsedDays(
                lastReviewTs: st.lastReviewTs,
                lastReviewDay: st.lastReviewDay,
                now: now,
              );
              final rTrue = ExpFsrsMath.retrievability(elapsed, st.stability);
              // Realistic recall probability around FSRS-6 R
              final ok = rng.nextDouble() < rTrue;
              rating = ok ? (rng.nextDouble() < 0.25 ? 1 : 2) : 0;
            }
            final out = await simDb.recordReview(
              cardId: cid,
              rating: rating,
              flipMs: 900 + rng.nextInt(2600),
              backMs: 600 + rng.nextInt(1400),
              audioPlays: 1,
              now: now.add(Duration(seconds: stepMin * 12)),
              sessionIdx: q.activeSessionIdx,
            );
            stepMin++;
            if (out.requeueIntraday) {
              work.insert(math.min(work.length, kExpRelearnGap), cid);
            }
          }
        }

        final exportTime = startDay.add(const Duration(days: 21));
        final payload = await simDb.buildExportPayload(now: exportTime);
        final summary = payload['summary'] as Map<String, Object?>;
        expect(summary['learnedCards'], 120, reason: '$pid should learn all 120 cards');
        expect((summary['totalLogs'] as int) > 350, isTrue);

        if (simOutDir != null && simOutDir.isNotEmpty) {
          final dir = Directory(simOutDir);
          if (!dir.existsSync()) dir.createSync(recursive: true);
          File('${dir.path}${Platform.pathSeparator}sim_$pid.json')
              .writeAsStringSync(jsonEncode(payload));
        }
        await simDb.close();
      }
    });
  });
}
