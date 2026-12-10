import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/screens/sentence_lab_screen.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/translation_studio.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

WordCard _word(String id, String word, String zh, List<(String, String)> ex) =>
    WordCard.fromDb({
      'id': id,
      'word': word,
      'tier': 't1',
      'rank': 1,
      'frequency': 100,
      'word_class': 'v',
      'zh': zh,
      'enabled': 1,
      'favorite': 0,
      'senses': '[]',
      'examples': '[${ex.map((e) => '{"i":"${e.$1}","z":"${e.$2}"}').join(',')}]',
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('30 道分级精编题库结构完整且符合 EYD V 硬规则', () {
    expect(kCuratedTranslations.length, 30);
    expect(
        kCuratedTranslations
            .where((e) => e.level == TranslateLevel.beginner)
            .length,
        10);
    expect(
        kCuratedTranslations
            .where((e) => e.level == TranslateLevel.intermediate)
            .length,
        10);
    expect(
        kCuratedTranslations
            .where((e) => e.level == TranslateLevel.advanced)
            .length,
        10);

    final ids = <String>{};
    final detachedClitic = RegExp(r'\s+(?:nya|ku|mu|lah|kah|tah)\b');
    final badSpell = RegExp(
        r'\b(?:Sumatera|lembab|handal|cendrawasih|kerjasama|sekedar|aktifitas|resiko|praktek|kwalitas|antrian)\b');

    for (final item in kCuratedTranslations) {
      expect(ids.add(item.id), isTrue, reason: 'Duplicate id: ${item.id}');
      expect(item.zh.trim(), isNotEmpty);
      expect(item.idFormal.trim(), isNotEmpty);
      expect(item.idCasual.trim(), isNotEmpty);
      expect(item.hints, isNotEmpty);
      expect(item.grammarPoint.trim(), isNotEmpty);
      expect(detachedClitic.hasMatch(item.idFormal), isFalse,
          reason: 'Detached clitic in ${item.id}: ${item.idFormal}');
      expect(badSpell.hasMatch(item.idFormal), isFalse,
          reason: 'Non-EYD spelling in ${item.id}: ${item.idFormal}');
    }
  });

  test('chrF++ 支持印尼语黏着词与中文，分数单调合理', () {
    const refId = 'Saya pergi ke pasar setiap pagi.';
    expect(chrfPlusPlus(refId, refId), 100.0);
    final partial = chrfPlusPlus('Saya pergi pasar pagi.', refId);
    final unrelated = chrfPlusPlus('Mereka makan nasi goreng.', refId);
    expect(partial, greaterThan(40.0));
    expect(partial, greaterThan(unrelated));

    const refZh = '今天下午可能会下大雨。';
    expect(chrfPlusPlus(refZh, refZh), 100.0);
    expect(chrfPlusPlus('今天下午可能下大雨', refZh), greaterThan(55.0));
    expect(chrfPlusPlus('我明天坐火车去雅加达', refZh), lessThan(25.0));
  });

  test('wordLevelLcsDiff 正确标注增删保留片段（印/中双语）', () {
    final idDiff = wordLevelLcsDiff(
      'Saya menulis surat kemarin',
      'Saya ditulis surat itu kemarin',
    );
    expect(idDiff.any((d) => d.type == 'del' && d.text == 'menulis'), isTrue);
    expect(idDiff.any((d) => d.type == 'add' && d.text.contains('ditulis')),
        isTrue);
    expect(idDiff.any((d) => d.type == 'keep' && d.text.contains('saya')),
        isTrue);

    final zhDiff = wordLevelLcsDiff('我去市场买水果', '我去菜市场买新鲜水果', isChinese: true);
    expect(zhDiff.any((d) => d.type == 'add' && d.text.contains('菜')), isTrue);
    expect(zhDiff.any((d) => d.type == 'keep' && d.text.contains('水果')), isTrue);
  });

  test('detectStemVoiceHints 识别词根命中但词缀/语态不同', () {
    final hints = detectStemVoiceHints(
      'Laporan ini sudah saya menulis',
      'Laporan ini sudah saya tulis',
    );
    expect(hints, isNotEmpty);
    expect(hints.first, contains('tulis'));
  });

  test('buildLearnedTranslationItems 按 i+1 已知词比例排序', () {
    final pool = [
      _word('w1', 'pasar', '市场',
          [('Saya pergi ke pasar setiap pagi.', '我每天早上去市场。')]),
      _word('w2', 'ekosistem', '生态系统',
          [('Keanekaragaman ekosistem terumbu karang sangat kompleks.', '珊瑚礁生态系统极其复杂。')]),
    ];
    final known = {'saya', 'pergi', 'pasar', 'setiap', 'pagi'};
    final items = buildLearnedTranslationItems(pool, known);
    expect(items.length, 2);
    expect(items.first.sourceWordId, 'w1');
  });

  test('parseTranslationEvalJson 与 TranslationProgress 编解码', () {
    final parsed = parseTranslationEvalJson('''```json
    {
      "score": 88,
      "dims": {"accuracy": 90, "grammar": 85, "register": 88, "naturalness": 89},
      "corrected": "Saya pergi ke pasar.",
      "casual_alt": "Saya ke pasar.",
      "diffs": [{"type": "keep", "text": "Saya"}, {"type": "add", "text": "pergi"}],
      "notes": ["补充动词 pergi"],
      "native_tip": "很自然"
    }
    ```''');
    expect(parsed, isNotNull);
    expect(parsed!.score, 88);
    expect(parsed.accuracy, 90);
    expect(parsed.casualAlt, 'Saya ke pasar.');
    expect(parseTranslationEvalJson('not json'), isNull);

    const prog = TranslationProgress(
        done: {'tr-beg-01'}, wrong: {'tr-mid-02'}, zh2idCount: 3, id2zhCount: 2);
    final restored = TranslationProgress.fromJsonString(prog.toJsonString());
    expect(restored.done, {'tr-beg-01'});
    expect(restored.wrong, {'tr-mid-02'});
    expect(restored.zh2idCount, 3);
    expect(restored.id2zhCount, 2);
  });

  testWidgets('造句与翻译工坊 3 Tab：无 AI Key 时可完整离线核对参考译文', (tester) async {
    final app = (await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        {
          'id': 'pasar',
          'word': 'pasar',
          'tier': 't1',
          'rank': 1,
          'frequency': 100,
          'word_class': 'n',
          'zh': '市场',
          'enabled': 1,
          'favorite': 0,
          'senses': '[]',
          'examples': '[]',
        },
      ]);
      return AppState(db);
    }))!;

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: ThemeData().copyWith(extensions: [KColors.light]),
            home: const SentenceLabScreen(initialTab: 1),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
    });
    await tester.pump();

    expect(find.text('造句与翻译工坊'), findsOneWidget);
    expect(find.text('自由造句'), findsOneWidget);
    expect(find.text('汉译印'), findsOneWidget);
    expect(find.text('印译汉'), findsOneWidget);
    expect(find.textContaining('炒饭'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('tr-input')),
      'Permisi, berapa harga nasi goreng ini?',
    );
    await tester.tap(find.byKey(const ValueKey('tr-check-offline')));
    await tester.pump();

    expect(find.byKey(const ValueKey('tr-offline-report')), findsOneWidget);
    expect(find.textContaining('离线对比结果（chrF++）'), findsOneWidget);
    expect(find.textContaining('标准书面参考'), findsOneWidget);
    expect(find.textContaining('日常口语参考'), findsOneWidget);
    expect(find.textContaining('考点：'), findsOneWidget);
  });
}
