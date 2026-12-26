import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/speaking_lab_screen.dart';
import 'package:katamemo/speaking_studio.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/translation_studio.dart' show runEydVDiagnostics;
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Speaking Studio Corpus & Engine', () {
    test('1. 43 drills (BIPA 1-3: 5 each; BIPA 4-7: 7 each) with valid keyPhrases', () {
      expect(kSpeakingDrills.length, 43);
      final stageCounts = <int, int>{};
      final ids = <String>{};

      for (final d in kSpeakingDrills) {
        expect(ids.add(d.id), isTrue, reason: 'Duplicate id ${d.id}');
        stageCounts[d.stage] = (stageCounts[d.stage] ?? 0) + 1;
        expect(d.zhPrompt.trim(), isNotEmpty);
        expect(d.idModel.trim(), isNotEmpty);
        expect(d.keyPhrases, isNotEmpty);
        expect(d.pronunciationTip.trim(), isNotEmpty);
      }

      for (var s = 1; s <= 7; s++) {
        final expected = s <= 3 ? 5 : 7;
        expect(stageCounts[s], expected, reason: 'Stage $s must have $expected drills');
      }
    });

    test('2. Speaking evaluation, polarity guard, and EYD V deduction', () {
      final first = kSpeakingDrills.first; // sp-b1-01 (has jangan)
      final exact = evaluateSpeakingTranscript(first, first.idModel);
      expect(exact.score, greaterThanOrEqualTo(98.0));
      expect(exact.polarityMismatch, isFalse);
      expect(exact.missedPhrases, isEmpty);

      final flipped = evaluateSpeakingTranscript(
        first,
        'Pak, saya pesan nasi goreng satu, pedas ya, terima kasih.',
      );
      expect(flipped.polarityMismatch, isTrue);
      expect(flipped.score, lessThanOrEqualTo(45.0));

      final eydBad = evaluateSpeakingTranscript(
        kSpeakingDrills[4], // sp-b1-05 (di sini)
        'Permisi, disini bisa bayar pakai QRIS?',
      );
      expect(eydBad.eydIssues, isNotEmpty);
      expect(eydBad.score, lessThan(95.0));
    });

    test('3. SpeakingProgress FSRS intervals & serialization round-trip', () {
      const baseMs = 1700000000000;
      const dayMs = 86400000;
      var prog = const SpeakingProgress();

      prog = prog.recordResult('sp-b1-01', mastered: true, nowMs: baseMs);
      expect(prog.doneIds, contains('sp-b1-01'));
      expect(prog.nextReviewMs['sp-b1-01'], baseMs + 3 * dayMs);

      prog = prog.recordResult('sp-b1-02', mastered: false, nowMs: baseMs);
      expect(prog.wrongIds, contains('sp-b1-02'));

      final restored = SpeakingProgress.fromJsonString(prog.toJsonString());
      expect(restored.doneIds, prog.doneIds);
      expect(restored.wrongIds, prog.wrongIds);
      expect(restored.nextReviewMs, prog.nextReviewMs);
      expect(
        restored.dueReviewCount(['sp-b1-01', 'sp-b1-02'], baseMs + 2 * dayMs),
        1,
      );
    });

    testWidgets('4. SpeakingLabScreen tab switching & roleplay filter work',
        (tester) async {
      final app = (await tester.runAsync(() async {
        await databaseFactory.deleteDatabase(inMemoryDatabasePath);
        final db = AppDb(dbPath: inMemoryDatabasePath);
        final s = AppState(db);
        await s.init();
        return s;
      }))!;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: ThemeData(
              splashFactory: InkRipple.splashFactory,
              extensions: const [KColors.light],
            ),
            home: const SpeakingLabScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('情景跟读'), findsOneWidget);
      expect(find.byKey(const ValueKey('sp-tab-roleplay')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sp-tab-roleplay')));
      await tester.pumpAndSettle();

      expect(find.text('DeepSeek TTS / ASR 语音陪练通道'), findsOneWidget);
      expect(find.text('全部场景 (18)'), findsOneWidget);

      await tester.tap(find.text('中资出海职场'));
      await tester.pumpAndSettle();
      expect(find.textContaining('车间 K3 安全早会'), findsOneWidget);

      await tester.runAsync(() => app.db.close());
    });

    test('5. idAlt polarity parity, word-boundary keyPhrases & anti-stuffing floor',
        () {
      // sp-b2-01, sp-b3-01, sp-b6-03 idAlt must not trigger polarityMismatch
      for (final id in const ['sp-b2-01', 'sp-b3-01', 'sp-b6-03']) {
        final d = kSpeakingDrills.firstWhere((e) => e.id == id);
        final r = evaluateSpeakingTranscript(d, d.idAlt);
        expect(r.polarityMismatch, isFalse, reason: '$id idAlt false polarity');
        expect(r.score, greaterThanOrEqualTo(90.0), reason: '$id idAlt score');
      }

      // 'AC' in sp-b2-03 must not match 'baca'
      final b23 = kSpeakingDrills.firstWhere((e) => e.id == 'sp-b2-03');
      final bacaR = evaluateSpeakingTranscript(
        b23,
        'Saya suka baca buku setiap pagi di rumah.',
      );
      expect(bacaR.hitPhrases, isNot(contains('AC')));

      // Pure keyPhrase stuffing must not get 72.0 floor
      final b11 = kSpeakingDrills.firstWhere((e) => e.id == 'sp-b1-01');
      final stuffedR = evaluateSpeakingTranscript(
        b11,
        'pesan nasi goreng terlalu pedas',
      );
      expect(stuffedR.score, lessThan(72.0));
    });

    test('6. Pragmatic speaking track (12 items) has clean Baku pairs & casual tolerance',
        () {
      expect(kPragmaticSpeakingDrills.length, 12);
      final stdIds = kSpeakingDrills.map((e) => e.id).toSet();
      final pgIds = <String>{};
      for (final d in kPragmaticSpeakingDrills) {
        expect(pgIds.add(d.id), isTrue, reason: 'Duplicate id ${d.id}');
        expect(stdIds.contains(d.id), isFalse, reason: 'Collides with std ${d.id}');
        expect(d.idBaku.trim(), isNotEmpty, reason: '${d.id} missing idBaku');
        expect(
          runEydVDiagnostics(d.idBaku),
          isEmpty,
          reason: '${d.id} idBaku failed EYD V',
        );
        final r = evaluateSpeakingTranscript(d, d.idModel);
        expect(r.polarityMismatch, isFalse, reason: '${d.id} polarity');
        expect(r.eydIssues, isEmpty, reason: '${d.id} casual EYD false hit');
        expect(r.score, greaterThanOrEqualTo(98.0), reason: '${d.id} self score');
        if (d.idAlt.isNotEmpty) {
          final altR = evaluateSpeakingTranscript(d, d.idAlt);
          expect(altR.polarityMismatch, isFalse, reason: '${d.id} idAlt polarity');
        }
      }
    });
  });
}
