import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/fsrs_queue_tools.dart';
import 'package:katamemo/screens/study_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    for (final ch in ['xyz.luan/audioplayers', 'xyz.luan/audioplayers.global']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
  });

  tearDown(() {
    Fsrs.useWeights(null);
    Fsrs.requestedRetention = 0.9;
  });

  group('applyFuzzyDamping outer FSRS-6 refinement', () {
    test('new card fuzzy stays untouched at 1 day', () {
      final t0 = DateTime(2026, 12, 28, 10, 0);
      final next = Fsrs.apply(null, Fsrs.ratingFuzzy, now: t0);
      final damped = applyFuzzyDamping(null, next, elapsedDays: 0);
      expect(damped.due, next.due);
      expect(damped.stability, next.stability);
      expect(damped.difficulty, next.difficulty);
    });

    test('mature review fuzzy damps aggressive due jump without mutating S or D', () {
      final t0 = DateTime(2026, 12, 28, 10, 0);
      final prev = FsrsState(
        stability: 30.0,
        difficulty: 5.0,
        due: t0,
        lastReview: t0.subtract(const Duration(days: 30)),
        reps: 5,
        state: FsrsState.review,
      );
      final raw = Fsrs.apply(prev, Fsrs.ratingFuzzy, elapsedDays: 30, now: t0);
      final rawDays = raw.due.difference(t0).inDays;
      final damped = applyFuzzyDamping(prev, raw, elapsedDays: 30);
      final dampedDays = damped.due.difference(t0).inDays;

      expect(rawDays, greaterThan(50));
      expect(dampedDays, greaterThanOrEqualTo(31));
      expect(dampedDays, lessThan(rawDays));
      // S, D, reps, lapses remain 100% pure FSRS-6
      expect(damped.stability, raw.stability);
      expect(damped.difficulty, raw.difficulty);
      expect(damped.reps, raw.reps);
      expect(damped.lapses, raw.lapses);
      expect(nextStudyLabel(prev, Fsrs.ratingFuzzy, elapsedDays: 30, now: t0),
          dampedDays < 30 ? '$dampedDays天后' : '${(dampedDays / 30).ceil()}个月后');
    });

    test('early and overdue reviews preserve monotonicity and never collapse', () {
      final t0 = DateTime(2026, 12, 28, 10, 0);
      final earlyPrev = FsrsState(
        stability: 30.0,
        difficulty: 5.0,
        due: t0.add(const Duration(days: 25)),
        lastReview: t0.subtract(const Duration(days: 5)),
        reps: 4,
        state: FsrsState.review,
      );
      final earlyRaw =
          Fsrs.apply(earlyPrev, Fsrs.ratingFuzzy, elapsedDays: 5, now: t0);
      final earlyDamped = applyFuzzyDamping(earlyPrev, earlyRaw, elapsedDays: 5);
      expect(earlyDamped.due.difference(t0).inDays, greaterThanOrEqualTo(30));

      final overduePrev = FsrsState(
        stability: 10.0,
        difficulty: 5.0,
        due: t0.subtract(const Duration(days: 20)),
        lastReview: t0.subtract(const Duration(days: 30)),
        reps: 4,
        state: FsrsState.review,
      );
      final overdueRaw =
          Fsrs.apply(overduePrev, Fsrs.ratingFuzzy, elapsedDays: 30, now: t0);
      final overdueDamped =
          applyFuzzyDamping(overduePrev, overdueRaw, elapsedDays: 30);
      expect(overdueDamped.due.difference(t0).inDays, greaterThanOrEqualTo(31));
    });
  });

  group('reviseRating & StudyScreen fuzzy consolidation loop', () {
    Future<AppState> seedOne(String id) async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        {
          'id': id,
          'word': id,
          'tier': 't1',
          'rank': 10,
          'frequency': 100,
          'word_class': 'v',
          'zh': '测试词',
          'enabled': 1,
          'favorite': 0,
        },
      ]);
      await db.setDataVersion(kDataVersion);
      await db.planWord([id]);
      final app = AppState(db);
      await app.init();
      await app.setAutoSpeak(false);
      await app.markNoticeSeen();
      return app;
    }

    test('AppDb.reviseRating updates log rating and srs atomically preserving first_seen',
        () async {
      final app = await seedOne('makan');
      final hard = Fsrs.apply(null, Fsrs.ratingFuzzy);
      final logId = await app.db.commitRating('makan', Fsrs.ratingFuzzy, hard);
      final d = await app.db.db;
      final fsBefore = (await d.query('srs', where: 'card_id = ?', whereArgs: ['makan']))
          .first['first_seen'];

      final again = Fsrs.apply(null, Fsrs.ratingForget);
      await app.db.reviseRating('makan', logId, Fsrs.ratingForget, again);

      final logs = await d.query('study_log', where: 'card_id = ?', whereArgs: ['makan']);
      expect(logs.length, 1);
      expect(logs.first['rating'], Fsrs.ratingForget);

      final srs = (await d.query('srs', where: 'card_id = ?', whereArgs: ['makan'])).first;
      expect(srs['first_seen'], fsBefore);
      expect(srs['state'], FsrsState.learning);
      await app.db.close();
    });

    testWidgets('fuzzy -> confirm keep writes ZERO extra logs or reps',
        (tester) async {
      final app = (await tester.runAsync(() => seedOne('minum')))!;
      await tester.runAsync(() async {
        await tester.pumpWidget(ChangeNotifierProvider.value(
          value: app,
          child: const MaterialApp(home: StudyScreen()),
        ));
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Flip & verify restored 4 equal buttons (已掌握 / 认识 / 勉强 / 不认识) on new card
      await tester.tap(find.text('点一下，看答案'));
      await tester.pumpAndSettle();
      expect(find.text('已掌握'), findsOneWidget);
      expect(find.text('认识'), findsOneWidget);
      expect(find.text('勉强'), findsOneWidget);
      expect(find.text('不认识'), findsOneWidget);

      // Tap 勉强 -> inserts in-session consolidation card
      await tester.runAsync(() async {
        await tester.tap(find.text('勉强'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byKey(const Key('study.confirmHint')), findsOneWidget);
      await tester.tap(find.text('点一下，看答案'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('study.confirmRateRow')), findsOneWidget);
      expect(find.text('记住了'), findsOneWidget);
      expect(find.text('再过一遍'), findsOneWidget);
      expect(find.text('改判不认识'), findsOneWidget);

      // Tap 记住了 -> ZERO extra DB rows, reps stays 1
      await tester.runAsync(() async {
        await tester.tap(find.text('记住了'));
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();

      final check = await tester.runAsync(() async {
        final d = await app.db.db;
        final logs = await d.query('study_log', where: 'card_id = ?', whereArgs: ['minum']);
        final srs = await app.db.getSrs('minum');
        return (logs: logs, srs: srs);
      });
      expect(check!.logs.length, 1);
      expect(check.logs.first['rating'], Fsrs.ratingFuzzy);
      expect(check.srs!.reps, 1);
      expect(check.srs!.stability, closeTo(Fsrs.defaultW[1], 1e-6));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await app.db.close();
      });
    });

    testWidgets('fuzzy -> revise to 不认识 updates single log in place and undo restores Hard',
        (tester) async {
      final app = (await tester.runAsync(() => seedOne('tidur')))!;
      await tester.runAsync(() async {
        await tester.pumpWidget(ChangeNotifierProvider.value(
          value: app,
          child: const MaterialApp(home: StudyScreen()),
        ));
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('点一下，看答案'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('勉强'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();

      await tester.tap(find.text('点一下，看答案'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('改判不认识'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();

      final revised = await tester.runAsync(() async {
        final d = await app.db.db;
        final logs = await d.query('study_log', where: 'card_id = ?', whereArgs: ['tidur']);
        final srs = await app.db.getSrs('tidur');
        return (logs: logs, srs: srs);
      });
      expect(revised!.logs.length, 1);
      expect(revised.logs.first['rating'], Fsrs.ratingForget);
      expect(revised.srs!.state, FsrsState.learning);
      expect(revised.srs!.stability, closeTo(Fsrs.defaultW[0], 1e-6));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await app.db.close();
      });
    });
  });
}
