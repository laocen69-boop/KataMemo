import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/backup_pack.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('FSRS NaN/Infinity/negative guards', () {
    test('retrievability and intervalFor never return NaN/Infinity/negative', () {
      for (final s in [0.0, -5.0, double.nan, double.infinity, -double.infinity]) {
        for (final t in [-10.0, 0.0, 5.0, double.nan, double.infinity]) {
          final r = Fsrs.retrievability(t, s);
          expect(r.isFinite, isTrue, reason: 'r($t, $s)');
          expect(r, inInclusiveRange(0.0, 1.0));
        }
        for (final targetR in [-0.5, 0.0, 0.9, 1.0, 1.5, double.nan]) {
          final ivl = Fsrs.intervalFor(s, targetR);
          expect(ivl.isFinite, isTrue, reason: 'ivl($s, $targetR)');
          expect(ivl, greaterThanOrEqualTo(0.0));
        }
      }
      expect(Fsrs.intervalFor(5.0, 1.0), 0.0);
      expect(Fsrs.intervalFor(5.0, 0.0), 36500.0);
      expect(Fsrs.retrievability(-3.0, 5.0), 1.0);
    });

    test('state transitions survive corrupted NaN/negative FsrsState', () {
      final bad = FsrsState.fromMap({
        'stability': double.nan,
        'difficulty': double.infinity,
        'due': 0,
        'last_review': 0,
        'reps': 3,
        'lapses': 1,
        'state': FsrsState.review,
        'step': 0,
      });
      expect(bad.stability, 0.0);
      expect(bad.difficulty, 5.0);

      for (final st in [FsrsState.newCard, FsrsState.learning, FsrsState.review, FsrsState.relearning]) {
        final corrupted = FsrsState(
          stability: double.nan,
          difficulty: double.negativeInfinity,
          state: st,
          reps: 2,
          lastReview: DateTime(2025, 1, 1),
        );
        for (final rating in [0, 1, 2, 3]) {
          for (final elapsed in [-5.0, 0.0, 10.0, double.nan]) {
            final next = Fsrs.apply(corrupted, rating, elapsedDays: elapsed);
            expect(next.stability.isFinite, isTrue);
            expect(next.difficulty.isFinite, isTrue);
          }
        }
      }
    });
  });

  group('BackupPack validation & allowlist', () {
    Future<Database> openAppSchema(String tag) async {
      final path =
          '${Directory.systemTemp.path}/km_p1_${tag}_${DateTime.now().microsecondsSinceEpoch}.db';
      final appDb = AppDb(dbPath: path);
      final d = await appDb.db;
      addTearDown(() async {
        await appDb.close();
        await databaseFactoryFfi.deleteDatabase(path);
      });
      await d.insert('words', {'id': 'w1', 'word': 'makan', 'user_word': 0, 'enabled': 1});
      return d;
    }

    test('filters unknown columns and forces user_word=1 for customWords', () async {
      final d = await openAppSchema('allow');
      final rep = await d.transaction((txn) => BackupPack.import(
            txn,
            {
              'format': kPackFormat,
              'formatVersion': kPackFormatVersion,
              'schemaVersion': kSchemaVersion,
              'customWords': [
                {
                  'id': 'u1',
                  'word': 'santai',
                  'zh': '随和',
                  'user_word': 0,
                  'bogus_col': 'evil',
                }
              ],
            },
            localSchemaVersion: kSchemaVersion,
          ));
      expect(rep.customAdded, 1);
      final row = (await d.query('words', where: 'id = ?', whereArgs: ['u1'])).single;
      expect(row['user_word'], 1);
      expect(row['zh'], '随和');
    });

    test('malformed payloads throw PackException and roll back atomically', () async {
      final d = await openAppSchema('bad');
      final badPacks = <Map<String, Object?>>[
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'customWords': [{'id': 'u2', 'word': 123}],
        },
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'srs': [{'card_id': 'w1', 'stability': 'not-a-num'}],
        },
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'studyLog': [['w1', 'bad', 100]],
        },
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'plan': [{'card_id': 'w1'}],
        },
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'wordFlags': [{'id': 'w1', 'enabled': 'no'}],
        },
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'meta': [{'k': 'new_quota', 'v': 40}],
        },
        {
          'format': kPackFormat,
          'formatVersion': 1,
          'schemaVersion': kSchemaVersion,
          'customWords': [{'id': 'u3', 'word': 'aman'}],
          'studyLog': ['not-a-list'],
        },
      ];

      for (final p in badPacks) {
        await expectLater(
          d.transaction((txn) => BackupPack.import(txn, p, localSchemaVersion: kSchemaVersion)),
          throwsA(isA<PackException>()),
        );
      }
      final words = await d.query('words');
      expect(words.map((w) => w['id']).toList(), ['w1']);
    });
  });

  group('AppDb atomic commitRating / undoRating', () {
    test('commits and undoes rating + log atomically while preserving first_seen', () async {
      final path =
          '${Directory.systemTemp.path}/km_p1_atomic_${DateTime.now().microsecondsSinceEpoch}.db';
      final appDb = AppDb(dbPath: path);
      final d = await appDb.db;
      addTearDown(() async {
        await appDb.close();
        await databaseFactoryFfi.deleteDatabase(path);
      });
      await d.insert('words', {'id': 'makan', 'word': 'makan', 'enabled': 1});

      final s1 = Fsrs.apply(null, Fsrs.ratingKnow);
      final log1 = await appDb.commitRating('makan', Fsrs.ratingKnow, s1);
      final row1 = (await d.query('srs', where: 'card_id = ?', whereArgs: ['makan'])).single;
      final firstSeen = row1['first_seen'] as int;
      expect((await d.query('study_log')).length, 1);

      await Future<void>.delayed(const Duration(milliseconds: 10));
      final s2 = Fsrs.apply(s1, Fsrs.ratingForget);
      final log2 = await appDb.commitRating('makan', Fsrs.ratingForget, s2);
      final row2 = (await d.query('srs', where: 'card_id = ?', whereArgs: ['makan'])).single;
      expect(row2['first_seen'], firstSeen);
      expect((await d.query('study_log')).length, 2);

      await appDb.undoRating('makan', log2, s1);
      final afterUndo2 = await appDb.getSrs('makan');
      expect(afterUndo2?.state, s1.state);
      expect(afterUndo2?.reps, s1.reps);
      expect((await d.query('study_log')).length, 1);

      await appDb.undoRating('makan', log1, null);
      expect(await appDb.getSrs('makan'), isNull);
      expect(await d.query('study_log'), isEmpty);
    });
  });
}
