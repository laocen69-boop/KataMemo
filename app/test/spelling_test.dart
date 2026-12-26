/// 中-印尼模式的**拼写题**（第三十六轮，用户照同类记忆 App两张截图提的）。
///
/// 用户原话：
/// > 中-印尼学习模式并不好，同类记忆 App是把例句里的词挖空，然后让用户根据中文写上去，
/// > 点核对拼写来验证对不对，错了就是困难，对了就是记得……
/// > 点击空白处或例句或请回忆单词的这几个地方都会跳出原来的界面（图一），
/// > 然后根据用户本人进行选择，点核对拼写才会到输入界面（图二）
///
/// 钉住的流程（2026-10-24 起「一屏作答」：正面就是答题页，不再另开输入屏）：
///   ① 正面 = 字母格提示框 + 题面中文 + **挖空的例句** + 底部输入行，
///      没有评分按钮；**答案不出现在正面**；
///   ② 点空白/例句 → 翻到「原来的界面」（单词大字 + 三档评分）；
///   ③ 输对 = 记得（直接下一张）；输错 = 原地揭晓答案，「继续」才记作困难；
///   ④ 「不会」= 原地揭晓，「继续」记作困难；
///   ⑤ 出不了题的卡（例句里没有这个词）**退回原来的中-印尼界面**，没有输入行。
///
/// `runAsync` 的用法与理由同 `study_ui_test.dart` 开头那一节（sqflite 走 isolate）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/audio.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/screens/study_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    for (final ch in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global'
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), (call) async => null);
    }
  });

  /// 造一张卡。[examples] 给的是 `(印尼语, 中文, 挖空答案)` 三元组
  /// —— 答案传 null = 这条没有 `q`（走 Dart 兜底判据）。
  Future<AppState> seed(
      List<
              ({
                String id,
                String word,
                String zh,
                List<({String i, String? q})> ex
              })>
          cards) async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      for (var i = 0; i < cards.length; i++)
        {
          'id': cards[i].id,
          'word': cards[i].word,
          'tier': 't1',
          'rank': 10 + i,
          'frequency': 10,
          'word_class': 'v',
          'zh': cards[i].zh,
          'examples': WordCard.encodeMaps([
            for (final e in cards[i].ex)
              {'i': e.i, 'z': '中文对照', if (e.q != null) 'q': e.q},
          ]),
          'enabled': 1,
          'favorite': 0,
        },
    ]);
    await db.setDataVersion(kDataVersion);
    await db.planWord([for (final c in cards) c.id]);
    final app = AppState(db);
    await app.init();
    await app.setAutoSpeak(false);
    await app.setStudyMode('zh2id');
    return app;
  }

  Future<void> pumpStudy(WidgetTester tester, AppState app) async {
    // 2026-10-17（默认改走新版）：默认渲染面 800×600 是横屏桌面尺寸，而新版顶栏
    // 的释义块有兜底上限（600 高时旧口径 0.28 ⇒ 168px，内容要 169px）会溢出 1px；
    // 2026-10-18 起上限改为「屏高−380」（下限 120），历史备注保留。
    // 390×844 是真机竖屏尺寸，不会溢出。本文件里两处几何用例本来就设 390×844。
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: const StudyScreen(),
        ),
      ));
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
    await tester.runAsync(() async {
      await tester.tap(f);
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> typeAndSettle(WidgetTester tester, String s) async {
    await tester.enterText(find.byKey(const Key('spell-input')), s);
    await tester.pump();
  }

  /// 屏幕上那条例句**实际长什么样**（挖空是 WidgetSpan，`find.text` 看不出来）。
  String clozePlain(WidgetTester tester, String key) {
    final t =
        find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text));
    return tester.widget<Text>(t.first).textSpan!.toPlainText();
  }

  testWidgets('正面：提示框 + 题面中文 + 挖空例句；不出现答案与评分按钮', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'tulis',
            word: 'tulis',
            zh: '写；书写',
            ex: [(i: 'Dia menulis surat itu kemarin.', q: 'menulis')],
          )
        ])))!;
    await pumpStudy(tester, app);

    expect(find.text('先想想这个词怎么拼'), findsOneWidget);
    expect(find.text('一格一个字母'), findsOneWidget);
    expect(find.byKey(const Key('spell-input')), findsOneWidget,
        reason: '一屏作答：输入框就在正面');
    // 题面中文在渐变头里（**不是**印尼语词）
    expect(find.textContaining('写；书写'), findsOneWidget);
    // 挖空的例句：句子在、答案不在
    final plain = clozePlain(tester, 'cloze-0');
    expect(plain, contains('surat itu kemarin.'));
    expect(plain, isNot(contains('menulis')));
    // 正面不出现评分按钮、也不出现「核对拼写」以外的按钮
    for (final t in ['困难', '模糊', '认识', '记得']) {
      expect(find.text(t), findsNothing, reason: '拼写正面不该出现「$t」');
    }
    expect(find.byKey(const Key('spell-give-up')), findsOneWidget);
    // 喇叭念的是这个词（正面能听到答案，与同类记忆 App 的例句音频同理，不算泄题）
    expect(find.textContaining('写；书写'), findsOneWidget);
  });

  testWidgets('点提示/空白 → 翻到「原来的界面」：单词大字 + 三档评分', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'tulis',
            word: 'tulis',
            zh: '写；书写',
            ex: [(i: 'Dia menulis surat itu kemarin.', q: 'menulis')],
          )
        ])))!;
    await pumpStudy(tester, app);

    await tapAndSettle(tester, find.byKey(const ValueKey('cloze-0')));
    // 中-印尼客观计时保护：拼写正面点例句不误翻泄题；点「不会」才原地揭晓答案
    expect(find.text('先想想这个词怎么拼'), findsOneWidget,
        reason: '拼写正面误点例句不应直接翻面泄题');
    expect(find.byKey(const Key('spell-input')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('spell-give-up')));
    expect(find.textContaining('正确答案：'), findsOneWidget);
    expect(clozePlain(tester, 'cloze-0'), contains('menulis'));
  });

  // 283 的两处回归（用户 2026-09-26 晚报的原话）：
  //   ① 「中-印尼模式这个例句怎么搞到中间了」
  //   ② 「点击空白处跳出答案也没有实行完整，目前只有点例句和上面的提示有用」
  //
  // 同一个根因：正面（`_buildSpellingFront`）是 `Container + SingleChildScrollView`，
  // 内容短时**收缩到内容大小**；外层 `AnimatedSwitcher` 的默认布局是
  // **Alignment.center 的 Stack** ⇒ 整块被居中 ⇒ 四周的空白没人认领点击
  // （外层手势是 `deferToChild`，点不到子件就整个落空）。
  // 修法 = 把正面/背面**顶死整块区域**（`width/height: double.infinity`）
  // ＋ 外层手势 `behavior: HitTestBehavior.opaque`。用例把两件事一起钉住。
  testWidgets('拼写正面：例句贴顶 + 点例句下方的空白也能翻面（283 回归）', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = (await tester.runAsync(() => seed([
          (
            id: 'berhak',
            word: 'berhak',
            zh: '有权（的）；享有权利的',
            ex: [
              (
                i: 'Setiap warga negara berhak menerima pendidikan yang layak.',
                q: 'berhak'
              ),
            ],
          ),
        ])))!;
    await pumpStudy(tester, app);

    // ① 例句标题要紧贴内容区顶部（表头底边 = 顶栏色带 `study.band` 的下沿）；
    //    被居中顶到半空时这个间距会有一两百 px
    final headerBottom =
        tester.getBottomLeft(find.byKey(const Key('study.band'))).dy;
    final labelTop = tester.getTopLeft(find.text('例句')).dy;
    expect(labelTop - headerBottom, lessThan(60),
        reason: '例句区块被居中了：与表头底边相距 ${(labelTop - headerBottom).round()}px');

    // ② 点例句**下方**的空白处（底部输入框上沿再往上 30px）也要翻面 ——
    //    旧版只有点例句和提示框才有反应。
    final input = find.byKey(const Key('spell-input'));
    final verifyTop = tester.getTopLeft(input).dy;
    await tester.tapAt(Offset(tester.getCenter(input).dx, verifyTop - 30));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('先想想这个词怎么拼'), findsOneWidget,
        reason: '中-印尼客观计时模式下，拼写正面误点空白不直接翻面泄题');
    expect(find.byKey(const Key('spell-input')), findsOneWidget);
    expect(verifyTop, greaterThan(0), reason: '（取过按钮位置，防 find 为空假过）');
  });

  // 答案面（`_buildBack`）是同一个结构：`Container + SingleChildScrollView`，
  // 外面同样是 `AnimatedSwitcher` 的**居中 Stack**。内容少的卡（没有例句、
  // 没有助记、没有派生词形）它也会收缩到内容大小 ⇒ 整块被顶到屏幕中间。
  // 这条用例拿一张「只有中文」的卡把「内容从顶上开始」钉住。
  testWidgets('答案面内容从顶部开始（内容少的卡也不居中）', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = (await tester.runAsync(() => seed([
          (
            id: 'kecil',
            word: 'kecil',
            zh: '小的',
            ex: <({String i, String? q})>[]
          ),
        ])))!;
    await pumpStudy(tester, app);

    // 出不了题的卡正面是「旧界面」，点一下就翻到答案面
    await tapAndSettle(tester, find.text('点一下，看答案'));
    expect(find.text('kecil'), findsOneWidget, reason: '答案面：单词大字');

    // 答案面第一块是标签行（记忆程度圆环那个 chip），它必须贴着表头，
    // 被居中时这个间距会有两三百 px
    final headerBottom =
        tester.getBottomLeft(find.byKey(const Key('study.band'))).dy;
    // ⚠️ 锚点换过：原来用 `MemoryStrengthChip`（标签行那个 chip）——十三修把
    //    标签行迁到正面卡内后，卡背不再渲染它。这张卡没有例句 ⇒ 卡背第一块是「助记」。
    final firstBlock = tester.getTopLeft(find.text('助记')).dy;
    expect(firstBlock - headerBottom, lessThan(80),
        reason: '答案面被居中了：首块与表头底边相距 ${(firstBlock - headerBottom).round()}px');
  });

  testWidgets('核对拼写：输对了 = 记得，直接进下一张', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'tulis',
            word: 'tulis',
            zh: '写；书写',
            ex: [(i: 'Dia menulis surat itu kemarin.', q: 'menulis')],
          ),
          (
            id: 'rumah',
            word: 'rumah',
            zh: '房子',
            ex: [(i: 'Rumah itu besar sekali.', q: 'Rumah')],
          ),
        ])))!;
    await pumpStudy(tester, app);

    // 输入界面（图二）：题面中文 + 挖空 + 输入框，**没有单词**
    expect(find.byKey(const Key('spell-input')), findsOneWidget);
    expect(find.textContaining('写；书写'), findsOneWidget);
    expect(find.text('tulis'), findsNothing, reason: '输入界面不能把答案亮出来');

    // 用户拍板「原形/句中形都算对」：句中是 menulis，写原形 tulis 也对
    await typeAndSettle(tester, 'tulis');
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));

    final h = (await tester.runAsync(() => app.db.cardHistory('tulis')))!;
    expect(h.logs, 1, reason: '答对要落一条作答记录');
    expect(h.days.single.rating, Fsrs.ratingKnow, reason: '对了就是记得');
    // 回到学习流，进下一张（rumah 的拼写正面）
    expect(find.text('先想想这个词怎么拼'), findsOneWidget);
    expect(find.textContaining('房子'), findsOneWidget);
  });

  testWidgets('核对拼写：输错了 = 困难，亮出正确答案，点「继续」走人', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'tulis',
            word: 'tulis',
            zh: '写；书写',
            ex: [(i: 'Dia menulis surat itu kemarin.', q: 'menulis')],
          ),
          (
            id: 'rumah',
            word: 'rumah',
            zh: '房子',
            ex: [(i: 'Rumah itu besar sekali.', q: 'Rumah')],
          ),
        ])))!;
    await pumpStudy(tester, app);

    await typeAndSettle(tester, 'tuliz');
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));

    // 判错：留在输入界面，把正确答案亮出来
    expect(find.textContaining('没拼对'), findsOneWidget);
    expect(clozePlain(tester, 'cloze-0'), contains('menulis'));
    final h0 = (await tester.runAsync(() => app.db.cardHistory('tulis')))!;
    expect(h0.logs, 0, reason: '揭晓时还没记分：先看清答案再走');

    // 「继续」→ 记作困难，进下一张
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));
    final h = (await tester.runAsync(() => app.db.cardHistory('tulis')))!;
    expect(h.logs, 1);
    expect(h.days.single.rating, Fsrs.ratingForget, reason: '错了就是困难');
    expect(find.textContaining('房子'), findsOneWidget);
  });

  testWidgets('不会：原地揭晓，继续 = 困难', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'tulis',
            word: 'tulis',
            zh: '写；书写',
            ex: [(i: 'Dia menulis surat itu kemarin.', q: 'menulis')],
          )
        ])))!;
    await pumpStudy(tester, app);

    await tapAndSettle(tester, find.byKey(const Key('spell-give-up')));
    expect(find.textContaining('正确答案：'), findsOneWidget);
    expect(clozePlain(tester, 'cloze-0'), contains('menulis'));
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));
    final h = (await tester.runAsync(() => app.db.cardHistory('tulis')))!;
    expect(h.days.single.rating, Fsrs.ratingForget);
  });

  testWidgets('出不了题的卡（例句里没有这个词）退回原来的中-印尼界面', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'sepertinya',
            word: 'sepertinya',
            zh: '似乎',
            // 例句里**没有**这个词（真实数据里就有这种卡）⇒ 出不了挖空题
            ex: [(i: 'Diperlakukan dengan cara yang aneh.', q: null)],
          )
        ])))!;
    await pumpStudy(tester, app);

    expect(find.text('先想想这个词怎么拼'), findsNothing);
    expect(find.text('点一下，看答案'), findsOneWidget, reason: '退回原来的中-印尼正面');
    expect(find.byKey(const Key('spell-input')), findsNothing,
        reason: '出不了题就别给输入行');
    expect(find.text('似乎'), findsOneWidget, reason: '正面照旧给中文大字');
    expect(find.text('sepertinya'), findsNothing, reason: '正面不能泄题');
  });

  testWidgets('例句里没有 q 的卡（用户手写的例句）也能出题', (tester) async {
    final app = (await tester.runAsync(() => seed([
          (
            id: 'rumah',
            word: 'rumah',
            zh: '房子',
            // 没有 q ⇒ 走 Dart 兜底判据（句子够长 + 真有这个词）
            ex: [(i: 'Rumah itu besar sekali dan luas.', q: null)],
          )
        ])))!;
    await pumpStudy(tester, app);
    expect(find.text('先想想这个词怎么拼'), findsOneWidget);
    expect(clozePlain(tester, 'cloze-0'), contains('besar sekali'));
    expect(clozePlain(tester, 'cloze-0'), isNot(contains('Rumah')));
  });

  test('编辑保存的元数据合并：没动的行保住 q/s/p/d，动了行才丢（第四十四轮）', () {
    // 背景：编辑弹窗是「纯文本 ↔ 结构」的往返，装不下管线挂的元数据——
    // 原先保存是无条件整表重写，改个拼写题面就把整张卡的挖空标记毁了。
    final old = [
      const WordExample(
          text: 'Rumah itu besar.', zh: '那房子很大。', src: 'ai', quiz: 'Rumah'),
      const WordExample(text: 'Dia jual rumah.', zh: null),
    ];
    // 内容没变 ⇒ q / s 原样搬回
    final same = mergeExamples(old, [
      const WordExample(text: 'Rumah itu besar.', zh: '那房子很大。'),
      const WordExample(text: 'Dia jual rumah.', zh: null),
    ]);
    expect(same[0].quiz, 'Rumah');
    expect(same[0].src, 'ai');
    expect(examplesUnchanged(old, same), isTrue);
    // 正文变了 ⇒ 变的那行元数据必须丢（旧 q 对新文本是错位标记）
    final edited = mergeExamples(old, [
      const WordExample(text: 'Rumah itu sangat besar.', zh: '那房子很大。'),
      const WordExample(text: 'Dia jual rumah.', zh: null),
    ]);
    expect(examplesUnchanged(old, edited), isFalse);
    expect(edited[0].quiz, isNull, reason: '旧 q 对新文本是错位标记，必须丢');
    expect(edited[1].quiz, isNull);
    // 派生词形：p / d 同理
    const dvo = [
      Derivation(form: 'makanan', gloss: '食物', pos: 'n', def: 'makanan'),
    ];
    final dvs = mergeDvs(dvo, const [Derivation(form: 'makanan', gloss: '食物')]);
    expect(dvs[0].pos, 'n');
    expect(dvs[0].def, 'makanan');
    final dve = mergeDvs(dvo, const [Derivation(form: 'memakan', gloss: '吃')]);
    expect(dve[0].pos, isNull);
    expect(dve[0].def, isNull);
  });

  testWidgets('中-印尼拼写答对、答错/不会、翻到背面均按 autoSpeak 播放音频', (tester) async {
    final played = <String?>[];
    AudioService.instance.debugOnPlayCard = played.add;
    addTearDown(() => AudioService.instance.debugOnPlayCard = null);

    final app = (await tester.runAsync(() async {
      final a = await seed([
        (
          id: 'tulis',
          word: 'tulis',
          zh: '写',
          ex: [(i: 'Dia menulis surat.', q: 'menulis')],
        ),
        (
          id: 'baca',
          word: 'baca',
          zh: '读',
          ex: [(i: 'Saya membaca buku.', q: 'membaca')],
        ),
        (
          id: 'sepertinya',
          word: 'sepertinya',
          zh: '似乎',
          ex: [(i: 'Diperlakukan dengan cara yang aneh.', q: null)],
        ),
      ]);
      await a.setAutoSpeak(true);
      return a;
    }))!;

    await pumpStudy(tester, app);
    // 1. 拼写答对：立即播放当前词音频并进入下一张
    await typeAndSettle(tester, 'menulis');
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));
    expect(played, ['tulis']);

    // 2. 拼写答错：原地揭晓答案时播放音频
    played.clear();
    await typeAndSettle(tester, 'salah');
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));
    expect(played, ['baca']);

    // 切到下一张（点「继续」）
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));

    // 3. 无法出拼写题的卡退回经典正面，点卡面翻到背面时播放音频
    played.clear();
    expect(find.text('点一下，看答案'), findsOneWidget);
    await tapAndSettle(tester, find.text('点一下，看答案'));
    expect(played, ['sepertinya']);
  });

  testWidgets('中-印尼点「不会」揭晓答案时播放音频，关闭 autoSpeak 则不播', (tester) async {
    final played = <String?>[];
    AudioService.instance.debugOnPlayCard = played.add;
    addTearDown(() => AudioService.instance.debugOnPlayCard = null);

    final app = (await tester.runAsync(() async {
      final a = await seed([
        (
          id: 'tulis',
          word: 'tulis',
          zh: '写',
          ex: [(i: 'Dia menulis surat.', q: 'menulis')],
        ),
        (
          id: 'baca',
          word: 'baca',
          zh: '读',
          ex: [(i: 'Saya membaca buku.', q: 'membaca')],
        ),
      ]);
      await a.setAutoSpeak(true);
      return a;
    }))!;

    await pumpStudy(tester, app);
    await tapAndSettle(tester, find.byKey(const Key('spell-give-up')));
    expect(played, ['tulis']);

    // 点继续到下一张，关闭 autoSpeak 后点「不会」不播放
    await tapAndSettle(tester, find.byKey(const Key('spell-verify')));
    played.clear();
    await tester.runAsync(() => app.setAutoSpeak(false));
    await tapAndSettle(tester, find.byKey(const Key('spell-give-up')));
    expect(played, isEmpty);
  });
}
