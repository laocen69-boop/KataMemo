import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/writing_lab_screen.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/translation_studio.dart' show kBipaStages, kBipaStagesFull;
import 'package:katamemo/writing_studio.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Writing Studio Corpus & 5-Dim Engine', () {
    test('1. All 32 kWritingTasks (BIPA 1-3: 4; BIPA 4-7: 5) pass EYD V, Badan Bahasa & >= 82 score',
        () {
      expect(kWritingTasks.length, 32);
      final stageCounts = <int, int>{};
      final ids = <String>{};

      for (final t in kWritingTasks) {
        expect(ids.add(t.id), isTrue, reason: 'Duplicate id ${t.id}');
        stageCounts[t.stage] = (stageCounts[t.stage] ?? 0) + 1;
        expect(t.title.trim(), isNotEmpty);
        expect(t.zhPrompt.trim(), isNotEmpty);
        expect(t.outlineSteps, isNotEmpty);
        expect(t.usefulPhrases, isNotEmpty);
        expect(t.checkpoints, isNotEmpty);
        expect(t.modelId.trim(), isNotEmpty);
        expect(t.modelZh.trim(), isNotEmpty);

        final report = evaluateWritingOffline(
          t.modelId,
          task: t,
          checkModelCopy: false,
        );
        expect(
          report.eydIssues,
          isEmpty,
          reason: '${t.id} modelId has EYD issues: ${report.eydIssues.map((e) => e.rule).toList()}',
        );
        final errors = report.normIssues
            .where((n) => n.severity == 'error')
            .toList();
        expect(
          errors,
          isEmpty,
          reason: '${t.id} modelId has Badan Bahasa errors: ${errors.map((e) => e.rule).toList()}',
        );
        expect(
          report.integrityFlags,
          isEmpty,
          reason: '${t.id} modelId triggered integrityFlags: ${report.integrityFlags}',
        );
        expect(
          report.totalScore,
          greaterThanOrEqualTo(82),
          reason: '${t.id} modelId scored ${report.totalScore} (< 82)',
        );
      }

      for (var s = 1; s <= 7; s++) {
        final expected = s <= 3 ? 4 : 5;
        expect(stageCounts[s], expected, reason: 'Stage $s must have $expected tasks');
      }
    });

    test('2. Badan Bahasa & Kalimat Efektif norm diagnostics catch all 8+ rules', () {
      const badLetter = '''Kepada Yth. Bapak Direktur
Jln. Sudirman No. 10, Jakarta

Dengan hormat
Para hadirin sekalian yang kami hormati, agar supaya rapat berjalan lancar, kami ingin membahas hal yang mana sangat penting. Dimana lokasi rapat adalah tempat di mana kita berkumpul. Atas perhatiannya, kami ucapkan terima kasih banyak.

Hormat saya
Budi''';

      final issues = runWritingNormDiagnostics(
        badLetter,
        genre: WritingGenre.letter,
        register: 'formal',
        signOffKind: 'personal',
      );
      final rules = issues.map((i) => i.rule).toSet();
      expect(rules, contains('称呼冗余 Kepada Yth.'));
      expect(rules, contains('公文地址道路全称'));
      expect(rules, contains('敬语行尾逗号'));
      expect(rules, contains('正式称谓替换 -nya'));
      expect(rules, contains('目的连词冗余'));
      expect(rules, contains('集合名词冗余'));
      expect(rules, contains('欧化关系词直译'));
    });

    test('3. 5-dim monotonicity: model outscores casual/short/error-ridden drafts', () {
      final emailTask =
          kWritingTasks.firstWhere((t) => t.id == 'wr-b3-02');
      final good = evaluateWritingOffline(emailTask.modelId, task: emailTask);
      final casual = evaluateWritingOffline(
        'Halo pak, gue gak bisa dateng nih soalnya lagi sibuk banget. Makasih ya.',
        task: emailTask,
      );
      final emptyShort = evaluateWritingOffline('ok', task: emailTask);

      expect(good.totalScore, greaterThan(casual.totalScore));
      expect(casual.totalScore, greaterThan(emptyShort.totalScore));
      expect(good.registerLexisScore, greaterThan(casual.registerLexisScore));
      expect(good.contentScore, greaterThan(emptyShort.contentScore));
    });

    test('4. Fuzz inputs: 8 edge cases produce 0 crashes and valid bounded scores', () {
      const fuzz = [
        '',
        '   \n\t  ',
        '???!!!...',
        '1234567890',
        'a',
        'di ke dari yang untuk pada dengan atau dan',
        'Kepada Yth. Yth. Dengan hormat Hormat saya Hormat kami atas perhatiannya agar supaya demi untuk para hadirin sekalian',
        'Saya belajar bahasa Indonesia setiap hari dengan tekun. Oleh karena itu, kemampuan menulis saya meningkat pesat.',
        '我想请假三天因为家里有事。',
        'I want to request leave for three days because of the family matter.',
      ];

      for (final f in fuzz) {
        for (final g in WritingGenre.values) {
          final r = evaluateWritingOffline(f, freeGenre: g, freeRegister: 'formal');
          expect(r.totalScore, inInclusiveRange(0, 100));
          expect(r.contentScore, inInclusiveRange(0, 100));
          expect(r.cohesionScore, inInclusiveRange(0, 100));
          expect(r.mechanicsScore, inInclusiveRange(0, 100));
          expect(r.grammarScore, inInclusiveRange(0, 100));
          expect(r.registerLexisScore, inInclusiveRange(0, 100));
          expect(r.band, isNotEmpty);
        }
      }
    });

    test('5. 500-cycle WritingProgress FSRS intervals & serialization round-trip', () {
      const baseMs = 1700000000000;
      const dayMs = 86400000;
      var prog = const WritingProgress();

      for (var i = 0; i < 500; i++) {
        final id = kWritingTasks[i % kWritingTasks.length].id;
        final mastered = i % 3 != 0;
        prog = prog.recordResult(id, mastered: mastered, nowMs: baseMs + i * dayMs);
      }

      final restored = WritingProgress.fromJsonString(prog.toJsonString());
      expect(restored.doneIds, prog.doneIds);
      expect(restored.wrongIds, prog.wrongIds);
      expect(restored.nextReviewMs, prog.nextReviewMs);
      expect(restored.masteryReps, prog.masteryReps);

      var fresh = const WritingProgress();
      fresh = fresh.recordResult('wr-b1-01', mastered: true, nowMs: baseMs);
      expect(fresh.nextReviewMs['wr-b1-01'], baseMs + 3 * dayMs);
      fresh = fresh.recordResult('wr-b1-01', mastered: true, nowMs: baseMs + 3 * dayMs);
      expect(fresh.nextReviewMs['wr-b1-01'], baseMs + 10 * dayMs);
    });

    test('6. parseWritingAiEval parses fenced JSON and rejects malformed output', () {
      const raw = '''```json
{
  "content": 88,
  "cohesion": 84,
  "mechanics": 90,
  "grammar": 82,
  "registerLexis": 86,
  "totalScore": 86,
  "notes": ["公文格式规范", "建议补充具体日期"],
  "improvedText": "Yth. Bapak Direktur,\\n\\nDengan hormat,\\nSaya mengajukan permohonan izin."
}
```''';
      final parsed = parseWritingAiEval(raw);
      expect(parsed, isNotNull);
      expect(parsed!.totalScore, 86);
      expect(parsed.notes.length, 2);
      expect(parsed.improvedText, contains('Dengan hormat'));

      expect(parseWritingAiEval('not json at all'), isNull);
      expect(parseWritingAiEval('{"totalScore": 80}'), isNull);
    });

    testWidgets('7. WritingLabScreen offline 5-dim eval & tab switch work',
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
            home: const WritingLabScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('应用文写作与评估工坊'), findsOneWidget);
      expect(find.byKey(const ValueKey('wr-tab-guided')), findsOneWidget);
      expect(find.byKey(const ValueKey('wr-tab-free')), findsOneWidget);
      expect(find.byKey(const ValueKey('wr-tab-guide')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('wr-input')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const ValueKey('wr-input')),
        kWritingTasks.first.modelId,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('wr-live-count')));
      expect(find.byKey(const ValueKey('wr-live-count')), findsOneWidget);
      expect(find.textContaining('已写 33 词'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('wr-eval-btn')));
      await tester.tap(find.byKey(const ValueKey('wr-eval-btn')));
      await tester.pumpAndSettle();

      expect(find.textContaining('参考档位：'), findsOneWidget);
      expect(find.textContaining('内容切题 (30%)'), findsOneWidget);
      expect(find.byKey(const ValueKey('wr-disclaimer')), findsOneWidget);
      expect(find.textContaining('与范文雷同'), findsWidgets);

      // Mastery gate blocks model_copy (score 40 / has integrityFlags)
      await tester.scrollUntilVisible(
        find.text('已掌握 · 下一题'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('已掌握 · 下一题'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('请先完成离线评估且得分 ≥ 60 分'),
        findsOneWidget,
      );

      // Draft preservation across task switching
      await tester.scrollUntilVisible(
        find.byIcon(Icons.chevron_right),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      expect(find.text('给朋友的致谢便条'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('wr-input')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final inputField =
          tester.widget<TextField>(find.byKey(const ValueKey('wr-input')));
      expect(inputField.controller?.text, kWritingTasks.first.modelId);

      await tester.tap(find.byKey(const ValueKey('wr-tab-free')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('wr-free-input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('wr-free-input')),
        'Yth. Ibu Manager,\n\nDengan hormat,\nSaya ingin mengonfirmasi jadwal rapat besok pagi.\n\nHormat saya,\nSiti',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('wr-free-eval-btn')));
      await tester.tap(find.byKey(const ValueKey('wr-free-eval-btn')));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.textContaining('参考档位：'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('参考档位：'), findsOneWidget);
      expect(find.textContaining('连贯衔接 (25%)'), findsOneWidget);
      expect(find.textContaining('内容切题'), findsNothing);

      await tester.pump(const Duration(seconds: 11));
      await tester.runAsync(() => app.db.close());
    });

    test('8. Anti-gaming & stage-aware rubric', () {
      final t32 = kWritingTasks.firstWhere((t) => t.id == 'wr-b3-02');
      final modelR =
          evaluateWritingOffline(t32.modelId, task: t32, checkModelCopy: false);
      final stuffedKw = [
        for (final cp in t32.checkpoints) ...cp.keywords,
      ].join(' ');
      final stuffed = List.filled(3, stuffedKw).join(' ');
      final stuffedR = evaluateWritingOffline(stuffed, task: t32);
      expect(stuffedR.integrityFlags, contains('keyword_stuffing'));
      expect(stuffedR.totalScore, lessThanOrEqualTo(45));
      expect(modelR.totalScore - stuffedR.totalScore, greaterThanOrEqualTo(30));

      final t21 = kWritingTasks.firstWhere((t) => t.id == 'wr-b2-01');
      final copyR = evaluateWritingOffline(t21.modelId, task: t21);
      expect(copyR.integrityFlags, contains('model_copy'));
      expect(copyR.totalScore, lessThanOrEqualTo(40));
      final copyR2 =
          evaluateWritingOffline('${t21.modelId} Terima kasih.', task: t21);
      expect(copyR2.integrityFlags, contains('model_copy'));

      final t31 = kWritingTasks.firstWhere((t) => t.id == 'wr-b3-01');
      final cjkR = evaluateWritingOffline(
        'Yth. Bapak, 我想请假三天，因为家里有事情需要处理，谢谢您的理解。',
        task: t31,
      );
      expect(cjkR.integrityFlags, contains('cjk_mixed'));
      expect(cjkR.totalScore, lessThanOrEqualTo(30));

      final t31ModelR =
          evaluateWritingOffline(t31.modelId, task: t31, checkModelCopy: false);
      final enR = evaluateWritingOffline(
        'Dengan hormat, I want to request leave for three days because of the family matter. Thank you and please approve this request.',
        task: t31,
      );
      expect(enR.integrityFlags, contains('english_mixed'));
      expect(enR.registerLexisScore, lessThan(t31ModelR.registerLexisScore));

      final b11 = kWritingTasks.firstWhere((t) => t.id == 'wr-b1-01');
      final b11R =
          evaluateWritingOffline(b11.modelId, task: b11, checkModelCopy: false);
      expect(b11R.cohesionScore, greaterThanOrEqualTo(85));
      expect(b11R.totalScore, greaterThanOrEqualTo(85));

      const forbidden = [
        'UKBI',
        'Unggul',
        'Madya',
        'Semenjana',
        'Marginal',
        'Terbatas',
        'Istimewa',
      ];
      for (var s = 0; s <= 100; s++) {
        final b = writingBandForScore(s);
        for (final f in forbidden) {
          expect(b.contains(f), isFalse, reason: 'Score $s band "$b" contains "$f"');
        }
      }

      expect(kBipaStagesFull.length, 7);
      expect(kBipaStagesFull.last.number, 7);
      expect(kBipaStages.length, 6);
    });

    test('9. Hardened anti-gaming, free-mode 4-dim & gibberish rejection', () {
      // Punctuated keyword stuffing must still be caught
      final t31 = kWritingTasks.firstWhere((t) => t.id == 'wr-b3-01');
      final punctStuffed = evaluateWritingOffline(
        'Izin cuti mendadak keluarga. Rapat proyek kantor penting. Surat permohonan jadwal kerja.',
        task: t31,
      );
      expect(punctStuffed.integrityFlags, contains('keyword_stuffing'));
      expect(punctStuffed.totalScore, lessThanOrEqualTo(45));

      // 60-word Latin gibberish in free mode -> non_indonesian + <= 25 + 4-dim
      final gibberish = List.generate(
        60,
        (i) => 'qxzm${i}plk',
      ).join(' ');
      final gibR = evaluateWritingOffline(
        '$gibberish.',
        freeGenre: WritingGenre.email,
        freeRegister: 'formal',
      );
      expect(gibR.isFreeMode, isTrue);
      expect(gibR.integrityFlags, contains('non_indonesian'));
      expect(gibR.totalScore, lessThanOrEqualTo(25));

      // Expanded English-Indonesian mix
      final enMix = evaluateWritingOffline(
        'Halo, my name from China, I live Jakarta, study language every day, sorry busy.',
        task: t31,
      );
      expect(enMix.integrityFlags, contains('english_mixed'));

      // Lightly modified model -> model_near_copy
      final b11 = kWritingTasks.firstWhere((t) => t.id == 'wr-b1-01');
      final nearCopy = b11.modelId
          .replaceAll('Budi Santoso', 'Andi Wijaya')
          .replaceAll('Jakarta', 'Bandung')
          .replaceAll('Tiongkok', 'Jepang');
      final nearR = evaluateWritingOffline(nearCopy, task: b11);
      expect(nearR.integrityFlags, contains('model_near_copy'));
      expect(nearR.totalScore, lessThanOrEqualTo(65));

      // Inline Dengan hormat missing comma
      final inlineNorm = runWritingNormDiagnostics(
        'Dengan hormat saya ingin mengajukan permohonan cuti.',
        genre: WritingGenre.letter,
        register: 'formal',
      );
      expect(inlineNorm.map((e) => e.rule), contains('敬语行尾逗号'));

      // Free mode org signOffKind catches Hormat saya,
      final freeOrg = evaluateWritingOffline(
        'Yth. Direktur,\n\nDengan hormat,\nKami sampaikan laporan bulanan.\n\nHormat saya,\nSekretariat',
        freeGenre: WritingGenre.letter,
        freeRegister: 'formal',
        freeSignOffKind: 'org',
      );
      expect(
        freeOrg.normIssues.map((e) => e.rule),
        contains('机构公文落款'),
      );

      // AI prompt includes Rubric anchors & offline diagnostics
      final prompt = buildWritingAiPrompt(
        t31,
        'Dengan hormat saya ingin cuti.',
        offlineReport: freeOrg,
      );
      expect(prompt, contains('90–100'));
      expect(prompt, contains('离线规则已检出问题'));
      expect(prompt, contains('机构公文落款'));

      // Formal letter with signature line & '?' in body must not get terminal-punct false penalty
      final letterWithQ = evaluateWritingOffline(
        'Yth. Ibu Manager,\n\nDengan hormat,\nApakah rapat besok tetap berjalan sesuai jadwal?\n\nHormat saya,\nSiti',
        freeGenre: WritingGenre.letter,
        freeRegister: 'formal',
        freeSignOffKind: 'personal',
      );
      expect(
        letterWithQ.eydIssues.map((e) => e.rule),
        isNot(contains('句末标点完整性')),
      );
    });
  });
}
