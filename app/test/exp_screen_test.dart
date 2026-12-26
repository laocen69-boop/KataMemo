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

  testWidgets('ExpScreen one-tap random enroll -> study -> save katamemo-exp JSON -> manual submit',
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
    Map<String, Object?>? submittedPayload;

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
          debugArm: 2,
          submitter: (payload) async {
            submittedPayload = payload;
            return const ExpUploadResult(
              ok: true,
              receiptId: 'REC-WEB-001',
              message: '匿名实验数据已发送成功',
              statusCode: 200,
            );
          },
        ),
      ),
    );
    await flushDb();

    // 1. One-tap informed consent screen: zero input box, clear disclosure
    expect(find.byKey(const Key('exp.pidField')), findsNothing);
    expect(find.text('知情同意'), findsOneWidget);
    await tester.tap(find.byKey(const Key('exp.enrollBtn')));
    await flushDb();

    // 2. Dashboard visible: pure random EXP-A2-*, blind to condition tags
    expect(find.textContaining('EXP-A2-'), findsOneWidget);
    expect(find.textContaining('ce_ci'), findsNothing);
    expect(find.textContaining('de_db'), findsNothing);
    expect(find.byKey(const Key('exp.startStudyBtn')), findsOneWidget);

    // 3. Start today's session -> front -> flip -> rate Good (2)
    await tester.tap(find.byKey(const Key('exp.startStudyBtn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exp.frontWord')), findsOneWidget);
    await tester.tap(find.byKey(const Key('exp.showAnswerBtn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('exp.backZh')), findsOneWidget);
    expect(find.byKey(const Key('exp.exampleBox')), findsOneWidget);
    // Sandbox 3-button mode (no Hard) + mandatory Again hint + Easy(blue) smaller, Know/Forget equal width
    expect(find.byKey(const Key('exp.againHint')), findsOneWidget);
    expect(find.textContaining('必按「不认识」'), findsOneWidget);
    expect(find.text('已掌握'), findsOneWidget);
    expect(find.text('认识'), findsOneWidget);
    expect(find.text('不认识'), findsOneWidget);
    expect(find.byKey(const Key('exp.rate.1')), findsNothing);
    expect(find.text('有印象'), findsNothing);
    expect(find.text('勉强'), findsNothing);
    final wEasy = tester.getSize(find.byKey(const Key('exp.rate.3'))).width;
    final wKnow = tester.getSize(find.byKey(const Key('exp.rate.2'))).width;
    final wForget = tester.getSize(find.byKey(const Key('exp.rate.0'))).width;
    expect(wEasy, lessThan(wKnow));
    expect((wKnow - wForget).abs(), lessThan(1.0));
    await tester.tap(find.byKey(const Key('exp.rate.2')));
    await flushDb();

    // 4. Exit back to dashboard -> verify local katamemo-exp-*.json export (Web-compatible prefix!)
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
    final fileName = exportedFiles.first.path.split(Platform.pathSeparator).last;
    expect(fileName.startsWith('katamemo-exp-'), isTrue);
    final decoded =
        jsonDecode(exportedFiles.first.readAsStringSync()) as Map<String, dynamic>;
    final meta = decoded['meta'] as Map<String, dynamic>;
    expect(meta['arm'], 2);
    expect(meta['platform'], isNotEmpty);

    // 5. Verify manual user-clicked anonymous submit works & records receipt
    await tester.ensureVisible(find.byKey(const Key('exp.uploadBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exp.uploadBtn')));
    await flushDb();
    await flushDb();
    expect(submittedPayload, isNotNull);
    expect(find.byKey(const Key('exp.uploadReceipt')), findsOneWidget);
    expect(find.text('最近手动发送回执：REC-WEB-001'), findsOneWidget);

    await tester.runAsync(() async {
      await expDb.close();
      tmpDir.deleteSync(recursive: true);
    });
  });

  testWidgets('ExpScreen review phase is strictly binary (no Easy, no Hard, 50:50)',
      (tester) async {
    late ExpDb expDb;
    await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      expDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
    });
    final corpus = _loadCorpus();
    var fakeNow = DateTime(2026, 12, 25, 14, 0);

    Future<void> flushDb() async {
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Widget buildApp() => MaterialApp(
          theme: ThemeData.light().copyWith(extensions: const [KColors.light]),
          home: ExpScreen(
            debugExpDb: expDb,
            debugCorpus: corpus,
            nowProvider: () => fakeNow,
            debugArm: 0,
          ),
        );

    await tester.pumpWidget(buildApp());
    await flushDb();
    await tester.tap(find.byKey(const Key('exp.enrollBtn')));
    await flushDb();
    await tester.tap(find.byKey(const Key('exp.startStudyBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exp.showAnswerBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exp.rate.2')));
    await flushDb();

    // Advance 10 days so the graduated card returns as a due review card (first in queue)
    fakeNow = fakeNow.add(const Duration(days: 10));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(buildApp());
    await flushDb();
    await tester.tap(find.byKey(const Key('exp.startStudyBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('exp.showAnswerBtn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('exp.againHint')), findsOneWidget);
    expect(find.textContaining('必按「再记」'), findsOneWidget);
    expect(find.text('记得'), findsOneWidget);
    expect(find.text('再记'), findsOneWidget);
    expect(find.byKey(const Key('exp.rate.3')), findsNothing);
    expect(find.byKey(const Key('exp.rate.1')), findsNothing);
    expect(find.text('轻松'), findsNothing);
    expect(find.text('吃力'), findsNothing);
    final wKnow = tester.getSize(find.byKey(const Key('exp.rate.2'))).width;
    final wForget = tester.getSize(find.byKey(const Key('exp.rate.0'))).width;
    expect((wKnow - wForget).abs(), lessThan(1.0));

    await tester.runAsync(() async {
      await expDb.close();
    });
  });
}
