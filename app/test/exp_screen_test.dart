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

  testWidgets('ExpScreen full flow: enroll -> study -> flip -> rate -> upload',
      (tester) async {
    late ExpDb expDb;
    await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      expDb = await ExpDb.open(pathOverride: inMemoryDatabasePath);
    });
    final corpus = _loadCorpus();
    final fakeNow = DateTime(2026, 12, 25, 14, 0);
    Map<String, Object?>? uploadedPayload;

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
          submitter: (payload) async {
            uploadedPayload = payload;
            return const ExpUploadResult(
              ok: true,
              receiptId: 'REC-TEST-001',
              message: '匿名数据已安全上传',
              statusCode: 200,
            );
          },
        ),
      ),
    );
    await flushDb();

    // 1. Enrollment screen visible: blank PID must be rejected
    expect(find.byKey(const Key('exp.pidField')), findsOneWidget);
    await tester.tap(find.byKey(const Key('exp.enrollBtn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('顺号编号'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('exp.pidField')), 'P03');
    await tester.tap(find.byKey(const Key('exp.enrollBtn')));
    await flushDb();

    // 2. Dashboard visible (blind: no CE/DE/CI/DB condition strings leaked)
    expect(find.text('编号 P03'), findsOneWidget);
    expect(find.textContaining('ce_ci'), findsNothing);
    expect(find.textContaining('de_db'), findsNothing);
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

    // Exit back to dashboard and test anonymous upload button
    await tester.tap(find.byKey(const Key('exp.exitStudyBtn')));
    await flushDb();
    expect(find.textContaining('已学 1/120 词'), findsOneWidget);

    await tester.tap(find.byKey(const Key('exp.uploadBtn')));
    await flushDb();
    expect(uploadedPayload, isNotNull);
    expect(find.byKey(const Key('exp.uploadReceipt')), findsOneWidget);
    expect(find.text('最近上传成功回执：REC-TEST-001'), findsOneWidget);

    await tester.runAsync(() => expDb.close());
  });
}
