import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/ai_asr.dart';
import 'package:katamemo/ai_chat.dart' show AiSpeechConfig;
import 'package:katamemo/ai_tts.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/sentence_lab_screen.dart';
import 'package:katamemo/screens/word_family_screen.dart';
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

  test('wordFamily returns root first followed by derived words', () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'mengajar',
        'word': 'mengajar',
        'tier': 't1',
        'rank': 300,
        'word_class': 'v',
        'base_word': 'ajar',
        'zh': '教导',
        'enabled': 1,
      },
      {
        'id': 'ajar',
        'word': 'ajar',
        'tier': 't1',
        'rank': 500,
        'word_class': 'v',
        'zh': '教；学',
        'enabled': 1,
      },
      {
        'id': 'pelajar',
        'word': 'pelajar',
        'tier': 't1',
        'rank': 400,
        'word_class': 'n',
        'base_word': 'ajar',
        'zh': '学生',
        'enabled': 1,
      },
    ]);

    final family = await db.wordFamily('ajar');
    expect(family.map((c) => c.id).toList(), ['ajar', 'mengajar', 'pelajar']);
    await db.close();
  });

  test('parseSentenceDiffJson parses raw, fenced JSON, and rejects invalid',
      () {
    const fenced = '''```json
{
  "score": 88,
  "corrected": "Saya belajar bahasa Indonesia setiap hari.",
  "diffs": [
    {"type": "keep", "text": "Saya"},
    {"type": "del", "text": "pelajari"},
    {"type": "add", "text": "belajar"},
    {"type": "keep", "text": "bahasa Indonesia setiap hari."}
  ],
  "notes": ["belajar 表示学习（不及物），pelajari 需接具体宾语"],
  "native_tip": "常用搭配就是 belajar bahasa Indonesia。"
}
```''';
    final parsed = parseSentenceDiffJson(fenced);
    expect(parsed, isNotNull);
    expect(parsed!.score, 88);
    expect(parsed.diffs.length, 4);
    expect(parsed.diffs[1].type, 'del');
    expect(parsed.diffs[2].type, 'add');
    expect(parsed.notes.length, 1);

    expect(parseSentenceDiffJson('not json at all'), isNull);
  });

  test('DeepSeek TTS & ASR protocol helpers work cleanly', () async {
    final dsTtsUri = Uri.parse('https://api.deepseek.com/v1/tools/tts');
    expect(isDeepSeekTtsUri(dsTtsUri), isTrue);
    final dsPayload = buildAiTtsPayload(
      const AiSpeechConfig(enabled: true, endpoint: '', model: 'tide'),
      'Selamat pagi',
      uri: dsTtsUri,
    );
    expect(dsPayload, {'text': 'Selamat pagi', 'voice_id': 'tide', 'format': 'wav'});

    final oaUri = Uri.parse('https://api.openai.com/v1/audio/speech');
    expect(isDeepSeekTtsUri(oaUri), isFalse);
    final oaPayload = buildAiTtsPayload(
      const AiSpeechConfig(enabled: true, endpoint: '', model: 'tts-1|nova'),
      'Selamat pagi',
      uri: oaUri,
    );
    expect(oaPayload['model'], 'tts-1');
    expect(oaPayload['voice'], 'nova');
    expect(oaPayload['response_format'], 'mp3');

    final asrUri = resolveAiAsrUri('https://api.deepseek.com/v1/tools/asr');
    expect(asrUri, isNotNull);
    expect(isDeepSeekAsrUri(asrUri!), isTrue);

    final tooBig = await transcribeAudioBytes(
      bytes: Uint8List(kMaxAsrBytes + 1),
      filename: 'test.wav',
      config: const AiSpeechConfig(
        enabled: true,
        endpoint: 'https://api.deepseek.com/v1/tools/asr',
      ),
    );
    expect(tooBig.error, contains('8 MiB'));
  });

  testWidgets('WordFamilyScreen and SentenceLabScreen render cleanly',
      (tester) async {
    final app = (await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        {
          'id': 'ajar',
          'word': 'ajar',
          'tier': 't1',
          'rank': 500,
          'word_class': 'v',
          'zh': '教',
          'enabled': 1,
        },
        {
          'id': 'belajar',
          'word': 'belajar',
          'tier': 't1',
          'rank': 120,
          'word_class': 'v',
          'base_word': 'ajar',
          'zh': '学习',
          'enabled': 1,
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
          home: const WordFamilyScreen(rootId: 'ajar', highlightWordId: 'belajar'),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.byKey(const Key('word_family.enrollAll')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.text('belajar'), findsOneWidget);
    expect(find.byKey(const Key('word_family.enrollAll')), findsOneWidget);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: ThemeData(
            splashFactory: InkRipple.splashFactory,
            extensions: const [KColors.light],
          ),
          home: const SentenceLabScreen(),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      if (find.byKey(const Key('sentence_lab.submit')).evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.byKey(const Key('sentence_lab.submit')), findsOneWidget);

    await tester.runAsync(() => app.db.close());
  });
}
