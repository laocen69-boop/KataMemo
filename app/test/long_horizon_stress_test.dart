import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/data_repo.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/fsrs_queue_tools.dart';
import 'package:katamemo/text_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('长程模拟与极端边界压测', () {
    test('30天加速学习模拟 + Load Balance 削峰有效且无 NaN/负间隔', () {
      Fsrs.useWeights(null);
      Fsrs.requestedRetention = 0.9;

      final start = DateTime(2026, 1, 1, 9);
      final unbalancedByDay = <int, int>{};
      final balancedByDay = <int, int>{};
      final cardsUnbal = <String, FsrsState>{};
      final cardsBal = <String, FsrsState>{};

      for (var day = 0; day < 30; day++) {
        final now = start.add(Duration(days: day));

        for (var k = 0; k < 25; k++) {
          final id = 'w_${day}_$k';
          final rating = (k % 5 == 0) ? Fsrs.ratingEasy : Fsrs.ratingKnow;

          final u = Fsrs.apply(null, rating, now: now);
          expect(u.stability.isNaN || u.stability <= 0, isFalse);
          expect(u.difficulty.isNaN || u.difficulty < 1 || u.difficulty > 10,
              isFalse);
          final uDays = u.due.difference(now).inDays;
          expect(uDays, greaterThanOrEqualTo(1));
          cardsUnbal[id] = u;
          unbalancedByDay[day + uDays] =
              (unbalancedByDay[day + uDays] ?? 0) + 1;

          var b = Fsrs.apply(null, rating, now: now);
          final bRawDays = b.due.difference(now).inDays;
          final futureMap = <int, int>{
            for (var off = 1; off <= bRawDays + 10; off++)
              off: balancedByDay[day + off] ?? 0,
          };
          final bDays = chooseBalancedDays(bRawDays, futureMap);
          expect(bDays, greaterThanOrEqualTo(1));
          if (bDays != bRawDays) {
            b = FsrsState(
              stability: b.stability,
              difficulty: b.difficulty,
              due: b.due.add(Duration(days: bDays - bRawDays)),
              reps: b.reps,
              lapses: b.lapses,
              state: b.state,
              lastReview: b.lastReview,
              step: b.step,
            );
          }
          cardsBal[id] = b;
          balancedByDay[day + bDays] = (balancedByDay[day + bDays] ?? 0) + 1;
        }

        for (final entry in cardsUnbal.entries.toList()) {
          if (entry.value.due.difference(now).inDays == 0) {
            final elapsed =
                now.difference(entry.value.lastReview!).inHours / 24.0;
            final next = Fsrs.apply(entry.value, Fsrs.ratingKnow,
                elapsedDays: elapsed, now: now);
            expect(next.stability.isNaN, isFalse);
            final ivl = next.due.difference(now).inDays;
            expect(ivl, greaterThanOrEqualTo(1));
            cardsUnbal[entry.key] = next;
            unbalancedByDay[day + ivl] =
                (unbalancedByDay[day + ivl] ?? 0) + 1;
          }
        }
        for (final entry in cardsBal.entries.toList()) {
          if (entry.value.due.difference(now).inDays == 0) {
            final elapsed =
                now.difference(entry.value.lastReview!).inHours / 24.0;
            var next = Fsrs.apply(entry.value, Fsrs.ratingKnow,
                elapsedDays: elapsed, now: now);
            final rawDays = next.due.difference(now).inDays;
            final futureMap = <int, int>{
              for (var off = 1; off <= rawDays + 10; off++)
                off: balancedByDay[day + off] ?? 0,
            };
            final bDays = chooseBalancedDays(rawDays, futureMap);
            if (bDays != rawDays) {
              next = FsrsState(
                stability: next.stability,
                difficulty: next.difficulty,
                due: next.due.add(Duration(days: bDays - rawDays)),
                reps: next.reps,
                lapses: next.lapses,
                state: next.state,
                lastReview: next.lastReview,
                step: next.step,
              );
            }
            cardsBal[entry.key] = next;
            balancedByDay[day + bDays] =
                (balancedByDay[day + bDays] ?? 0) + 1;
          }
        }
      }

      final unbalPeak =
          unbalancedByDay.values.reduce((a, b) => a > b ? a : b);
      final balPeak = balancedByDay.values.reduce((a, b) => a > b ? a : b);
      expect(balPeak, lessThanOrEqualTo(unbalPeak));
    });

    test('断签14天积压250+张逾期卡：Postpone 精准顺延且 TodayPlan 守恒', () async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      final d = await db.db;

      final todayStart = AppDb.dayStartMs();
      final yesterday = todayStart - Duration.millisecondsPerDay;
      final twoWeeksAgo = todayStart - 14 * Duration.millisecondsPerDay;

      final batch = d.batch();
      for (var i = 0; i < 250; i++) {
        final id = 'r_$i';
        batch.insert('words', {
          'id': id,
          'word': id,
          'zh': '词$i',
          'tier': 't1',
          'enabled': 1,
          'rank': i + 1,
        });
        batch.insert('srs', {
          'card_id': id,
          'stability': 1.0 + i,
          'difficulty': 5.0,
          'due': yesterday - (i % 10) * Duration.millisecondsPerDay,
          'last_review': twoWeeksAgo,
          'reps': 4,
          'lapses': 0,
          'state': FsrsState.review,
          'first_seen': twoWeeksAgo,
          'step': 0,
        });
      }
      for (var i = 0; i < 15; i++) {
        final id = 'relearn_$i';
        batch.insert('words', {
          'id': id,
          'word': id,
          'zh': '重学$i',
          'tier': 't1',
          'enabled': 1,
          'rank': 500 + i,
        });
        batch.insert('srs', {
          'card_id': id,
          'stability': 2.0,
          'difficulty': 6.0,
          'due': yesterday,
          'last_review': yesterday,
          'reps': 2,
          'lapses': 2,
          'state': FsrsState.relearning,
          'first_seen': twoWeeksAgo,
          'step': 0,
        });
      }
      for (var i = 0; i < 10; i++) {
        final id = 'new_$i';
        batch.insert('words', {
          'id': id,
          'word': id,
          'zh': '新$i',
          'tier': 't1',
          'enabled': 1,
          'rank': 600 + i,
        });
        batch.insert('srs', {
          'card_id': id,
          'stability': 1.0,
          'difficulty': 5.0,
          'due': yesterday,
          'last_review': todayStart + 1000,
          'reps': 1,
          'lapses': 0,
          'state': FsrsState.review,
          'first_seen': todayStart + 1000,
          'step': 0,
        });
      }
      await batch.commit(noResult: true);

      expect(await db.overdueReviewCount(), 250);
      final moved = await db.postponeOverdueReviews(postponeDays: 7, ratio: 0.5);
      expect(moved, 125);
      expect(await db.overdueReviewCount(), 125);

      final hi = await db.getSrs('r_249');
      final lo = await db.getSrs('r_0');
      final re = await db.getSrs('relearn_0');
      expect(hi!.due.millisecondsSinceEpoch,
          greaterThanOrEqualTo(todayStart + Duration.millisecondsPerDay));
      expect(hi.lastReview!.millisecondsSinceEpoch, twoWeeksAgo);
      expect(lo!.due.millisecondsSinceEpoch, lessThan(todayStart));
      expect(re!.due.millisecondsSinceEpoch, yesterday);

      final p0 = await db.todayPlan(dailyQuota: 0);
      expect(p0.taskLeft, 0);
      final pMax = await db.todayPlan(dailyQuota: 9999);
      expect(pMax.taskLeft, greaterThanOrEqualTo(0));

      await db.close();
    });

    test('3000词长文阅读分析 + 极端空文本/纯标点/中文 + 旧功能回归', () async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      await DataRepo(db).ensureImported();

      for (final edge in ['', '   \n\t  ', '！？。…😊🔥', '今天天气真好']) {
        final r = await analyzeReadingText(db, edge);
        expect(r.totalWords, 0);
        expect(r.coveragePct, 0);
      }

      const para =
          'Banyak orang-orang pergi ke rumah sakit baru untuk bekerja dan belajar bahasa Indonesia bersama teman-teman. ';
      final bigText = List.filled(200, para).join('\n');
      final sw = Stopwatch()..start();
      final res = await analyzeReadingText(db, bigText);
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(5000));
      expect(res.totalWords, greaterThan(1000));
      expect(res.uniqueCards.any((c) => c.id == 'rumah sakit'), isTrue);

      expect(await db.searchAll(''), isEmpty);
      expect(() => db.searchAll("%_'\"\\()[]"), returnsNormally);
      final longQ = List.filled(300, 'a').join();
      expect(() => db.searchAll(longQ), returnsNormally);
      final realHits = await db.searchAll('rumah');
      expect(realHits, isNotEmpty);

      await db.createUserWord(
        word: 'tesuji-stress',
        zh: '测试词条',
        wordClass: 'n',
        examples: [(i: 'Ini adalah tesuji-stress.', z: '这是一个测试词条。')],
      );
      final created = await db.wordsByIds(['tesuji-stress']);
      expect(created.length, 1);
      await db.updateUserWord(
        'tesuji-stress',
        word: 'tesuji-stress',
        zh: '测试词条改',
        wordClass: 'v',
      );
      final updated = await db.wordsByIds(['tesuji-stress']);
      expect(updated.first.zh, contains('测试词条改'));
      await db.deleteUserWord('tesuji-stress');
      expect(await db.wordsByIds(['tesuji-stress']), isEmpty);

      await db.close();
    });
  });
}
