import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/text_reader_screen.dart';
import 'package:katamemo/text_reader.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('parseSubtitles', () {
    test('解析 SRT 字幕并剥离 HTML 标签', () {
      const srt = '''
1
00:00:02,100 --> 00:00:05,400
<i>Selamat pagi</i>, cuaca hari ini cerah.

2
01:02:15,000 --> 01:02:18,200
Saya mau pergi ke pasar.
''';
      final cues = parseSubtitles(srt);
      expect(cues, isNotNull);
      expect(cues!.length, 2);
      expect(cues[0].timestamp, '00:02');
      expect(cues[0].text, 'Selamat pagi, cuaca hari ini cerah.');
      expect(cues[1].timestamp, '1:02:15');
      expect(cues[1].text, 'Saya mau pergi ke pasar.');
    });

    test('解析 WebVTT 字幕并跳过 WEBVTT 头', () {
      const vtt = '''
WEBVTT

00:12.500 --> 00:15.000
Apa kabar semuanya?

00:16.000 --> 00:19.200
Kabar baik, terima kasih!
''';
      final cues = parseSubtitles(vtt);
      expect(cues, isNotNull);
      expect(cues!.length, 2);
      expect(cues[0].timestamp, '00:12');
      expect(cues[0].text, 'Apa kabar semuanya?');
      expect(cues[1].timestamp, '00:16');
      expect(cues[1].text, 'Kabar baik, terima kasih!');
    });

    test('解析 LRC 歌词并跳过元信息标签', () {
      const lrc = '''
[ti:Cinta Luar Biasa]
[ar:Andmesh]
[00:14.20]Waktu pertama kali
[00:18.50][01:20.00]Kulihat dirimu hadir
''';
      final cues = parseSubtitles(lrc);
      expect(cues, isNotNull);
      expect(cues!.length, 2);
      expect(cues[0].timestamp, '00:14');
      expect(cues[0].text, 'Waktu pertama kali');
      expect(cues[1].timestamp, '00:18');
      expect(cues[1].text, 'Kulihat dirimu hadir');
    });

    test('普通印尼语文章不被误判为字幕', () {
      const article = '''
Pagi ini cuaca sangat cerah di Jakarta.
Banyak orang berolahraga di taman kota.
''';
      expect(parseSubtitles(article), isNull);
    });
  });

  testWidgets('TextReaderScreen 粘贴 SRT 字幕后显示时间轴胶囊与覆盖率', (tester) async {
    final app = (await tester.runAsync(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      final db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        {
          'id': 'pagi',
          'word': 'pagi',
          'tier': 't1',
          'rank': 1,
          'frequency': 100,
          'word_class': 'n',
          'zh': '早晨',
          'enabled': 1,
          'favorite': 0,
          'senses': '[]',
          'examples': '[]',
        },
      ]);
      return AppState(db);
    }))!;

    const srt = '''
1
00:00:03,000 --> 00:00:06,000
Selamat pagi teman-teman!
''';

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(
            home: TextReaderScreen(initialText: srt),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();

    expect(find.textContaining('字幕 / 歌词精读 · 共 1 句'), findsOneWidget);
    expect(find.text('00:03'), findsOneWidget);
    expect(find.textContaining('词汇覆盖率'), findsOneWidget);
  });

  test('searchWordWithMorph 支持复合被动/派生+附着词与 se- 量词前缀还原', () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'menganggap',
        'word': 'menganggap',
        'tier': 't2',
        'rank': 10,
        'frequency': 50,
        'word_class': 'v',
        'zh': '认为；视为',
        'enabled': 1,
        'favorite': 0,
        'senses': '[]',
        'examples': '[]',
      },
      {
        'id': 'bangun',
        'word': 'bangun',
        'tier': 't1',
        'rank': 5,
        'frequency': 90,
        'word_class': 'v',
        'zh': '醒来；起身；建造',
        'enabled': 1,
        'favorite': 0,
        'senses': '[]',
        'examples': '[]',
      },
      {
        'id': 'butir',
        'word': 'butir',
        'tier': 't3',
        'rank': 20,
        'frequency': 40,
        'word_class': 'n',
        'zh': '粒；颗',
        'enabled': 1,
        'favorite': 0,
        'senses': '[]',
        'examples': '[]',
      },
    ]);

    final r1 = await db.searchWordWithMorph('dianggapnya');
    expect(r1.card?.id, 'menganggap');
    expect(r1.clitic?.clitic, '-nya');
    expect(r1.passive?.active, 'menganggap');

    final r2 = await db.searchWordWithMorph('bangunkanlah');
    expect(r2.card?.id, 'bangun');
    expect(r2.clitic?.clitic, '-lah');
    expect(r2.derived?.root, 'bangun');

    final r3 = await db.searchWordWithMorph('sebutir');
    expect(r3.card?.id, 'butir');
    expect(r3.derived?.root, 'butir');
  });
}
