// 同形词互指提示（-abbr / -alt / -prop）、挖空剥后缀与弹窗内栈式下钻测试。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/app_state.dart';
import 'package:katamemo/cloze.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/theme/k_colors.dart';
import 'package:katamemo/widgets/homograph_hint.dart';
import 'package:katamemo/widgets/word_sheet.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _settleDb(WidgetTester tester, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump();
  }
}

void main() {
  group('id 约定与多兄弟候选', () {
    test('宿主指向缩写卡，缩写/异读/专名卡指回宿主', () {
      expect(homographPartnerId('ini'), 'ini-abbr');
      expect(homographPartnerId('ini-abbr'), 'ini');
      expect(homographPartnerId('apel-alt'), 'apel');
      expect(homographPartnerId('mars-prop'), 'mars');
      expect(homographPartnerId(homographPartnerId('ham')), 'ham');
    });

    test('homographCandidateIds 返回宿主与其他全部兄弟卡', () {
      expect(homographCandidateIds('mars'),
          ['mars-abbr', 'mars-alt', 'mars-prop']);
      expect(homographCandidateIds('mars-prop'),
          ['mars', 'mars-abbr', 'mars-alt']);
      expect(homographCandidateIds('apel-alt'),
          ['apel', 'apel-abbr', 'apel-prop']);
    });
  });

  group('cloze 对 -abbr / -alt / -prop 与字母数字缩略语的支持', () {
    test('挖空段正确剥离后缀并按整词匹配字母数字缩略语', () {
      expect(
        clozeSpan('Pemerintah menerbitkan SUN untuk membiayai pembangunan.',
                'sun-abbr')
            ?.text,
        'SUN',
      );
      expect(
        clozeSpan('Kota Medan terkenal dengan kuliner khasnya.', 'medan-prop')
            ?.text,
        'Medan',
      );
      expect(
        clozeSpan('Seluruh siswa wajib mengikuti apel pagi setiap Senin.',
                'apel-alt')
            ?.text,
        'apel',
      );
      expect(clozeSpan('Penerapan K3 sangat penting di pabrik.', 'k3')?.text,
          'K3');
      expect(clozeSpan('Mereka rapat P5M sebelum mulai bekerja.', 'p5m')?.text,
          'P5M');
      expect(clozeSpan('Ia menerima surat SP1 dari kantor.', 'sp1')?.text,
          'SP1');
      // 纯数字不匹配（与 cloze.py fold() 为空返回 None 保持一致）
      expect(clozeSpan('Nomor 123 adalah kode ruang.', '123'), isNull);
    });

    test('clozeQuestions 对拆分卡优先排原形句而非附着词尾句', () {
      final exs = [
        const WordExample(text: 'Apelnya sangat manis dan segar.', zh: '它的苹果很甜。'),
        const WordExample(text: 'Kami ikut apel pagi di lapangan.', zh: '我们参加晨会点名。'),
      ];
      final qs = clozeQuestions(exs, 'apel-alt');
      expect(qs, hasLength(2));
      expect(qs.first.answer, 'apel');
    });

    test('clozeAnswerOk 认基础词形并拒绝带后缀的内部 id', () {
      expect(clozeAnswerOk('apel', cardId: 'apel-alt'), isTrue);
      expect(clozeAnswerOk('medan', cardId: 'medan-prop'), isTrue);
      expect(clozeAnswerOk('sun', cardId: 'sun-abbr'), isTrue);
      expect(clozeAnswerOk('apel-alt', cardId: 'apel-alt'), isFalse);
      expect(clozeAnswerOk('apelalt', cardId: 'apel-alt'), isFalse);
    });

    test('maskTargetWordInGloss 正确遮蔽拆分卡与 K3/P5M/SP1', () {
      expect(
        maskTargetWordInGloss('举行 K3 早会', cardId: 'k3', cardWord: 'K3'),
        '举行 ___ 早会',
      );
      expect(
        maskTargetWordInGloss('召开 P5M 安全会', cardId: 'p5m', cardWord: 'P5M'),
        '召开 ___ 安全会',
      );
      expect(
        maskTargetWordInGloss('收到 SP1 警告（参考 SP）',
            cardId: 'sp1', cardWord: 'SP1'),
        '收到 ___ 警告（参考 SP）',
      );
      expect(
        maskTargetWordInGloss('关于 apel 的用法',
            cardId: 'apel-alt', cardWord: 'apél'),
        '关于 ___ 的用法',
      );
    });
  });

  group('HomographHint 与 WordSheet 栈式下钻', () {
    late AppDb db;
    late AppState app;

    setUpAll(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        {
          'id': 'mars',
          'word': 'mars',
          'tier': 't4',
          'zh': '行军；进行曲',
          'enabled': 1,
        },
        {
          'id': 'mars-abbr',
          'word': 'M.A.R.S.',
          'tier': 't5',
          'zh': '医院管理硕士',
          'enabled': 1,
        },
        {
          'id': 'mars-prop',
          'word': 'Mars',
          'tier': 't5',
          'zh': '火星；罗马战神玛尔斯',
          'enabled': 1,
        },
        {
          'id': 'apel',
          'word': 'apel',
          'tier': 't2',
          'phonetic': '/apêl/',
          'zh': '苹果',
          'enabled': 1,
        },
        {
          'id': 'apel-alt',
          'word': 'apél',
          'tier': 't4',
          'phonetic': '/apél/',
          'zh': '点名；集合仪式',
          'enabled': 1,
        },
        {
          'id': 'kucing',
          'word': 'kucing',
          'tier': 't1',
          'zh': '猫',
          'enabled': 1,
        },
      ]);
      app = AppState(db);
      await app.init();
    });

    tearDown(() async {
      await db.close();
    });

    Widget wrap(Widget child) => ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: ThemeData(extensions: const [KColors.light]),
            home: Scaffold(body: child),
          ),
        );

    testWidgets('多兄弟渲染、音标切换、320px 零溢出与切卡无旧词闪现', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mars = (await tester.runAsync(() => db.getWord('mars')))!;
      final apel = (await tester.runAsync(() => db.getWord('apel')))!;
      final kucing = (await tester.runAsync(() => db.getWord('kucing')))!;

      final cardNotifier = ValueNotifier<WordCard>(mars);
      addTearDown(cardNotifier.dispose);

      await tester.pumpWidget(wrap(
        ValueListenableBuilder<WordCard>(
          valueListenable: cardNotifier,
          builder: (_, c, __) => Padding(
            padding: const EdgeInsets.all(16),
            child: HomographHint(card: c),
          ),
        ),
      ));
      await _settleDb(tester);

      expect(find.textContaining('缩写同形：'), findsOneWidget);
      expect(find.textContaining('专名同形：'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 切到 -alt 宿主应带出音标
      cardNotifier.value = apel;
      await tester.pump();
      // 异步未完成前不得残留 mars 的兄弟词
      expect(find.textContaining('M.A.R.S.'), findsNothing);
      await _settleDb(tester);
      expect(find.textContaining('同形异读：'), findsOneWidget);
      expect(find.textContaining('/apél/'), findsOneWidget);

      // 切到无兄弟词的卡不应闪烁上一张的提示
      cardNotifier.value = kucing;
      await tester.pump();
      expect(find.textContaining('同形异读：'), findsNothing);
      await _settleDb(tester);
      expect(find.textContaining('同形异读：'), findsNothing);
    });

    testWidgets('WordSheet 内点击同形兄弟卡在单弹窗内切换并支持返回', (tester) async {
      await tester.pumpWidget(wrap(
        Builder(
          builder: (ctx) => ElevatedButton(
            onPressed: () => showWordSheet(ctx, 'mars'),
            child: const Text('open'),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await _settleDb(tester);

      expect(find.textContaining('专名同形：'), findsOneWidget);
      await tester.tap(find.textContaining('专名同形：'));
      await tester.pump();
      await _settleDb(tester);

      // 已切换至火星卡片并出现返回 mars 按钮
      expect(find.text('返回 mars'), findsOneWidget);
      expect(find.textContaining('火星；罗马战神玛尔斯'), findsOneWidget);

      await tester.tap(find.text('返回 mars'));
      await tester.pump();
      await _settleDb(tester);
      expect(find.text('返回 mars'), findsNothing);
      expect(find.textContaining('行军；进行曲'), findsOneWidget);

      // 收起弹窗，确保全局锁正常复位
      Navigator.of(tester.element(find.byType(WordSheet))).pop();
      await tester.pumpAndSettle();
    });

    testWidgets('数据库关闭后 HomographHint._load 不抛未捕获异常', (tester) async {
      final mars = (await tester.runAsync(() => db.getWord('mars')))!;
      await tester.pumpWidget(wrap(HomographHint(card: mars)));
      await tester.runAsync(() => db.close());
      await _settleDb(tester, rounds: 4);
      expect(tester.takeException(), isNull);
    });
  });
}
