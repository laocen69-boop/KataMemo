import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import 'package:katamemo/exp_db.dart';
import 'package:katamemo/screens/exp_screen.dart';
import 'package:katamemo/theme/k_colors.dart';

ExpCorpus _loadCorpus() {
  final file = File('assets/data/exp_corpus_v1.json');
  return ExpCorpus.fromJsonString(file.readAsStringSync());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('ExpScreen pure-offline flow: throwaway seed -> study -> flip -> rate -> save JSON',
      (tester) async {
    late ExpDb expDb;
    late Directory tmpDir;
    await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      expDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
      tmpDir = Directory.systemTemp.createTempSync('km_exp_ui_test_');
    });
    final corpus = _loadCorpus();
    final fakeNow = DateTime(2026, 12, 25, 14, 0);

    Future<void> flushDb() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: const [KColors.light]),
        home: ExpScreen(
          debugExpDb: expDb,
          debugCorpus: corpus,
          nowProvider: () => fakeNow,
          debugExportDir: tmpDir,
        ),
      ),
    );
    await flushDb();

    // 1. Enrollment screen visible: blank or non-numeric input must be rejected
    expect(find.byKey(const Key('exp.pidField')), findsOneWidget);
    await tester.tap(find.byKey(const Key('exp.enrollBtn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('请输入 1–99 之间的整数'), findsOneWidget);

    // Enter throwaway seed number '27' -> arm = (27-1)%4 = 2, seed destroyed!
    await tester.enterText(find.byKey(const Key('exp.pidField')), '27');
    await tester.tap(find.byKey(const Key('exp.enrollBtn')));
    await flushDb();

    // 2. Dashboard visible: anonymous ID starts with EXP-A2-, zero condition leaks, zero online upload button
    expect(find.textContaining('EXP-A2-'), findsOneWidget);
    expect(find.textContaining('ce_ci'), findsNothing);
    expect(find.textContaining('de_db'), findsNothing);
    expect(find.byKey(const Key('exp.uploadBtn')), findsNothing);
    expect(find.byKey(const Key('exp.startStudyBtn')), findsOneWidget);

    // 3. Start today's session -> front face shows word only (minimalist)
    await tester.tap(find.byKey(const Key('exp.startStudyBtn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exp.frontWord')), findsOneWidget);
    expect(find.byKey(const Key('exp.backZh')), findsNothing);
    expect(find.byKey(const Key('exp.showAnswerBtn')), findsOneWidget);

    // 4. Flip card -> back face shows gloss + example + 4 unambiguous buttons
    await tester.tap(find.byKey(const Key('exp.showAnswerBtn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exp.backZh')), findsOneWidget);
    expect(find.byKey(const Key('exp.exampleBox')), findsOneWidget);
    expect(find.text('完全陌生'), findsOneWidget);
    expect(find.text('吃力看懂'), findsOneWidget);
    expect(find.text('看懂了'), findsOneWidget);
    expect(find.text('我已认识'), findsOneWidget);

    // 5. Rate card Good (2) -> advances to next card & logs to exp_log
    await tester.tap(find.byKey(const Key('exp.rate.2')));
    await flushDb();

    // 6. Exit back to dashboard and save offline anonymous JSON file
    await tester.tap(find.byKey(const Key('exp.exitStudyBtn')));
    await flushDb();
    expect(find.textContaining('已学 1/120 词'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('exp.saveFileBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exp.saveFileBtn')));
    await flushDb();
    await flushDb();
    expect(find.byKey(const Key('exp.savedFilePath')), findsOneWidget);

    final exportedFiles = tmpDir.listSync().whereType<File>().toList();
    expect(exportedFiles.length, 1);
    final raw = exportedFiles.first.readAsStringSync();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    expect(decoded['format'], kExpExportFormat);
    final meta = decoded['meta'] as Map<String, dynamic>;
    expect(meta['arm'], 2);
    expect((meta['participantId'] as String).startsWith('EXP-A2-'), isTrue);
    expect(meta.containsKey('seedNumber'), isFalse);

    await tester.runAsync(() async {
      await expDb.close();
      tmpDir.deleteSync(recursive: true);
    });
  });
}
