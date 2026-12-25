import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import 'package:katamemo/exp_db.dart';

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
      // Verify 4 sets balanced (6 families each)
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
  });

  group('ExpDb isolated store lifecycle', () {
    late ExpDb expDb;
    late ExpCorpus corpus;

    setUp(() async {
      corpus = _loadRealCorpusFromDisk();
      expDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
    });

    tearDown(() async {
      await expDb.close();
    });

    test('enroll initializes 120 cards, 12x10 schedule, and idempotent daily queue', () async {
      final d1 = DateTime(2026, 12, 25, 10, 0);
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
      expect(meta.arm, 1); // (2 - 1) % 4
      expect(meta.covariates.priorAppUser, isTrue);
      expect(meta.covariates.mainAppOverlapCount, 3);

      final states = await expDb.loadAllStates();
      expect(states.length, 120);
      final sched = await expDb.loadSchedule();
      expect(sched.length, 12);
      expect(sched.every((s) => s.length == 10), isTrue);

      final q1 = await expDb.loadTodayQueue(d1);
      expect(q1.reviewCardIds, isEmpty);
      expect(q1.newCardIds.length, 10);
      expect(q1.activeSessionIdx, 0);

      // Complete all 10 new cards of Day 1 (rating 0..3 mix)
      for (var i = 0; i < q1.newCardIds.length; i++) {
        final cid = q1.newCardIds[i];
        final rating = i == 0 ? 3 : 2; // first card Easy -> priorKnown=true
        final out = await expDb.recordReview(
          cardId: cid,
          rating: rating,
          flipMs: 1200 + i * 50,
          backMs: 800,
          audioPlays: 1,
          now: d1.add(Duration(minutes: i)),
          sessionIdx: q1.activeSessionIdx,
        );
        expect(out.requeueIntraday, isFalse);
      }

      // Same day reopen: does NOT unlock session 1 until next calendar day!
      final q1After = await expDb.loadTodayQueue(d1.add(const Duration(hours: 2)));
      expect(q1After.newCardIds, isEmpty);
      expect(q1After.reviewCardIds, isEmpty);

      // Next day: unlocks session 1 (10 new cards)
      final d2 = DateTime(2026, 12, 26, 10, 0);
      final q2 = await expDb.loadTodayQueue(d2);
      expect(q2.activeSessionIdx, 1);
      expect(q2.newCardIds.length, 10);

      // Export payload has full auditable fields and zero PII
      final payload = await expDb.buildExportPayload(now: d2);
      expect(payload['format'], kExpExportFormat);
      final summary = payload['summary'] as Map<String, Object?>;
      expect(summary['learnedCards'], 10);
      expect(summary['priorKnownCount'], 1);
      expect(summary['totalLogs'], 10);
      final logs = payload['logs'] as List<dynamic>;
      expect(logs.length, 10);
      final firstLog = logs.first as Map<String, dynamic>;
      expect(firstLog['flip_ms'], 1200);
      expect(firstLog['back_ms'], 800);
      expect(firstLog['prior_known_marked'], 1);
      expect(jsonEncode(payload).contains('P02'), isTrue);
    });

    test('passive DB bury runs at most once per calendar day (idempotent reopen)', () async {
      final d1 = DateTime(2026, 12, 25, 10, 0);
      await expDb.enroll(rawParticipantId: 'P01', corpus: corpus, now: d1);
      final q1 = await expDb.loadTodayQueue(d1);

      // Rate all 10 cards on Day 1 as Hard (rating=1 -> ~1d interval -> due on Day 2)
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

      // Find any DB family cards that are due on d2
      final d2 = DateTime(2026, 12, 26, 10, 0);
      final firstOpen = await expDb.loadTodayQueue(d2);
      final statesAfterFirst = await expDb.loadAllStates();
      final totalBuriedAfterFirst = statesAfterFirst.values
          .fold<int>(0, (acc, s) => acc + s.totalBuriedCount);

      // Reopen on the same day d2 -> must NOT double-bury!
      final secondOpen = await expDb.loadTodayQueue(d2.add(const Duration(hours: 1)));
      final statesAfterSecond = await expDb.loadAllStates();
      final totalBuriedAfterSecond = statesAfterSecond.values
          .fold<int>(0, (acc, s) => acc + s.totalBuriedCount);

      expect(totalBuriedAfterSecond, totalBuriedAfterFirst);
      expect(secondOpen.reviewCardIds, firstOpen.reviewCardIds);
    });
  });
}
