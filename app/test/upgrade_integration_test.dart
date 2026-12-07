import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/ai_chat.dart' show AiSpeechConfig, kAiQuickHints;
import 'package:katamemo/ai_tts.dart' show buildAiTtsPayload;
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/indo_morph.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/screens/text_reader_screen.dart'
    show TextReaderScreen, extractSentenceForToken;
import 'package:katamemo/theme/k_colors.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    for (final ch in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
  });

  test('indoMorphParses handles reduplication, circumfixes, prefixes, suffix',
      () {
    expect(
      indoMorphParses('buku-buku').any((p) => p.root == 'buku' && p.suffix == '重叠式'),
      isTrue,
    );
    expect(
      indoMorphParses('berlari-lari')
          .any((p) => p.root == 'lari' && p.suffix == 'ber-...-重叠式'),
      isTrue,
    );
    expect(
      indoMorphParses('pembersihan')
          .any((p) => p.root == 'bersih' && p.suffix == 'peN-...-an'),
      isTrue,
    );
    expect(
      indoMorphParses('pembelajaran')
          .any((p) => p.root == 'ajar' || p.root == 'belajar'),
      isTrue,
    );
    expect(
      indoMorphParses('terbaca')
          .any((p) => p.root == 'baca' && p.suffix == 'ter-'),
      isTrue,
    );
    expect(
      indoMorphParses('menulis')
          .any((p) => p.root == 'tulis' && p.suffix == 'meN-'),
      isTrue,
    );
    expect(
      indoMorphParses('memukul')
          .any((p) => p.root == 'pukul' && p.suffix == 'meN-'),
      isTrue,
    );
    expect(
      indoMorphParses('menyapu')
          .any((p) => p.root == 'sapu' && p.suffix == 'meN-'),
      isTrue,
    );
    expect(
      indoMorphParses('mengambil')
          .any((p) => p.root == 'ambil' && p.suffix == 'meN-'),
      isTrue,
    );
    expect(
      indoMorphParses('makanan')
          .any((p) => p.root == 'makan' && p.suffix == 'an'),
      isTrue,
    );
  });

  test('extractSentenceForToken isolates matching sentence or falls back', () {
    const para =
        'Pagi ini cuaca cerah. Ibu pergi ke pasar membeli buah segar. Setelah itu kami pulang.';
    expect(
      extractSentenceForToken(para, 'pasar'),
      'Ibu pergi ke pasar membeli buah segar.',
    );
    expect(
      extractSentenceForToken('Satu kalimat pendek saja', 'tidakada'),
      'Satu kalimat pendek saja',
    );
  });

  test('leechCards and recentMistakeCards query SRS and study_log cleanly',
      () async {
    final db = AppDb(dbPath: inMemoryDatabasePath);
    final raw = await db.db;
    final now = DateTime.now().millisecondsSinceEpoch;

    await raw.insert('words', {
      'id': 'uji1',
      'word': 'uji1',
      'zh': '测试1',
      'enabled': 1,
    });
    await raw.insert('words', {
      'id': 'uji2',
      'word': 'uji2',
      'zh': '测试2',
      'enabled': 1,
    });
    await raw.insert('srs', {
      'card_id': 'uji1',
      'stability': 1.0,
      'difficulty': 7.5,
      'due': now + 1000,
      'last_review': now,
      'reps': 4,
      'lapses': 3,
      'state': 2,
      'step': 0,
      'first_seen': now - 86400000,
    });
    await raw.insert('study_log', {
      'card_id': 'uji2',
      'rating': 0,
      'ts': now - 3600000,
    });

    final leeches = await db.leechCards(minLapses: 2);
    expect(leeches.map((c) => c.id), ['uji1']);

    final mistakes = await db.recentMistakeCards(days: 7);
    expect(mistakes.map((c) => c.id), ['uji2']);

    await db.close();
  });

  test('matchesBookQuery, kAiQuickHints and buildAiTtsPayload work cleanly',
      () {
    const book = BookNode(
      id: 'topic_family',
      name: '亲属称谓',
      count: 10,
      aliases: ['家庭'],
    );
    expect(book.matchesBookQuery('家庭'), isTrue);
    expect(kAiQuickHints['情景对话'], contains('18 个'));

    final p1 = buildAiTtsPayload(
      const AiSpeechConfig(enabled: true, endpoint: '', model: 'tts-1|nova', apiKey: ''),
      'Selamat pagi',
    );
    expect(p1['model'], 'tts-1');
    expect(p1['voice'], 'nova');

    final p2 = buildAiTtsPayload(
      const AiSpeechConfig(enabled: true, endpoint: '', model: 'stella', apiKey: ''),
      'Selamat pagi',
    );
    expect(p2['model'], 'tts-1');
    expect(p2['voice'], 'stella');
  });

  testWidgets(
      'TextReaderScreen E2E: morph WordSheet banner, unmatched sheet, and sentence mining',
      (tester) async {
    final app = (await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        {
          'id': 'meja',
          'word': 'meja',
          'tier': 't1',
          'rank': 120,
          'word_class': 'n',
          'zh': '桌子',
          'enabled': 1,
          'favorite': 0,
        },
        {
          'id': 'bagus',
          'word': 'bagus',
          'tier': 't1',
          'rank': 80,
          'word_class': 'a',
          'zh': '好',
          'enabled': 1,
          'favorite': 0,
        },
      ]);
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
          home: const TextReaderScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('自由粘贴'));
    await tester.pump(const Duration(milliseconds: 200));

    const testSentence = 'Meja-meja itu bagus dan KopiUnknownTest.';
    await tester.enterText(find.byType(TextField), testSentence);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('reader-analyze-btn')));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('Meja-meja').evaluate().isNotEmpty) break;
    }

    expect(find.text('Meja-meja'), findsOneWidget);

    await tester.tap(find.text('Meja-meja'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('meja-meja').evaluate().isNotEmpty) break;
    }
    expect(find.text('meja-meja'), findsOneWidget);
    expect(find.text('meja（重叠式）'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('KopiUnknownTest'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.text('全库搜词').evaluate().isNotEmpty) break;
    }
    expect(find.text('全库搜词'), findsOneWidget);
    expect(find.text('自建卡片'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.longPress(find.text('Meja-meja'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('reader-save-sentence')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reader-save-sentence')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump(const Duration(milliseconds: 300));

    final updatedMeja = await tester.runAsync(() => app.db.getWord('meja'));
    expect(
      updatedMeja?.examples.any((e) => e.text == testSentence),
      isTrue,
      reason: '阅读器长按存句必须把原句写入 meja 的例句列表',
    );

    await tester.runAsync(() => app.db.close());
  });
}
