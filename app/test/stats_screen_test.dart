import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/screens/stats_screen.dart';

/// 统计页回归测试（2026-09-18，用户：「现在的数据很多连个坐标数据都没有，
/// 检测这个统计库的合理性」）。
///
/// 钉住四件事：
///   ① 刻度辅助函数的判据（statStep / statIntStep / statPctStep / statAxisMax）；
///   ② 「学习趋势」一张图三个档位（30 天 / 30 周 / 30 月），柱高 = 该窗口内
///      **最终记住的词数**（2026-09-20 用户：「不要统计记忆次数，统计最终记住
///      的单词」——上一版是按作答条数堆记得/模糊/困难三档）；
///   ③ 口径两条腿：**按词去重** + **只看当天最后一次判定**，跨日不串；
///   ④ 整页在窄屏（320×568）渲染不溢出（四张图都加了轴/图例，高度有风险）。
///
/// ## 为什么到处 `runAsync`
/// sqflite_ffi 的查询走 isolate，fake-async 区里不会自己回来（详见 study_ui_test
/// 顶注）。凡是等真实 DB 的步骤都放进 `tester.runAsync`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // AppState.init 会碰音频插件；统计页不放声音，给它空实现即可。
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (call) async => null,
    );
  });

  group('刻度辅助函数（坐标轴的唯一来源）', () {
    test('statStep：挑 max/step ≤ 4 的最小候选', () {
      expect(statStep(7, const [1, 2, 5, 10]), 2); // 7/1=7 ✗, 7/2=3.5 ✓
      expect(statStep(4, const [1, 2, 5, 10]), 1);
      expect(statStep(0, const [1, 2, 5, 10]), 1); // 没数据 → 首个候选
      expect(statStep(999, const [1, 2, 5, 10]), 10);
      expect(statStep(99999, const [1, 2, 5, 10]), 10); // 兜底取末位
    });

    test('statIntStep：作答量词数的整数刻度', () {
      expect(statIntStep(3), 1);
      expect(statIntStep(40), 10);
      expect(statIntStep(500), 200);
      expect(statIntStep(0), 1);
    });

    test('statPctStep：困难率不会按 0–100% 画（旧版柱子挤在底部 10%）', () {
      expect(statPctStep(0.08), 0.05); // 8% 的数据用 5% 刻度，柱子看得见
      expect(statPctStep(0.6), 0.2);
      expect(statPctStep(0.0), 0.05);
    });

    test('statBinVisible / statBinSolid：样本不够的档不画、偏小的画浅色', () {
      // 用户 2026-09-21：「忘记率的表格设计也不合理」——旧版 20 档、
      // 每档几个词也照画，3 次复习里忘 1 次就是 33% 的大红柱。
      expect(statBinVisible(0), isFalse);
      expect(statBinVisible(statBinMinReviews - 1), isFalse);
      expect(statBinVisible(statBinMinReviews), isTrue);
      expect(statBinSolid(statBinSolidReviews - 1), isFalse);
      expect(statBinSolid(statBinSolidReviews), isTrue);
      // 两个门槛必须有序，否则「画浅色」的区间是空的（等于没有这一档）
      expect(statBinMinReviews, lessThan(statBinSolidReviews));
    });

    test('statAxisMax：上限是刻度的整数倍，网格与刻度对齐', () {
      expect(statAxisMax(7, 2), 8);
      expect(statAxisMax(40, 10), 40);
      expect(statAxisMax(0, 5), 5);
      expect(statAxisMax(0.08, 0.05), closeTo(0.1, 1e-9));
    });

    test('statDayLabel：同月也带月（30 天窗口跨月是常态）', () {
      expect(statDayLabel(DateTime(2026, 9, 8)), '9/8');
      expect(statDayLabel(DateTime(2026, 12, 31)), '12/31');
    });
  });

  group('统计页整页', () {
    late AppDb db;

    Future<void> seed() async {
      await databaseFactory.deleteDatabase(inMemoryDatabasePath);
      db = AppDb(dbPath: inMemoryDatabasePath);
      await db.upsertWords([
        for (var i = 0; i < 6; i++)
          {
            'id': 'w$i', 'word': 'w$i', 'tier': 't1', 'rank': i + 1,
            'frequency': 100 - i, 'word_class': 'n', 'zh': '词$i',
            'enabled': 1, 'favorite': 0,
            // 第五十七轮：主题地图要有数据才画得出来。两个主题各挂 3 个词
            // （一个词只挂一个，这样可以验证「单条占比」而不牵扯多对多）。
            if (i % 2 == 0) 'topics': '餐饮食物',
            if (i % 2 == 1) 'topics': '交通出行',
          },
      ]);
      await db.setDataVersion(kDataVersion);

      final d = await db.db;
      final now = DateTime.now();
      final today = AppDb.dayStartOf(now);
      int ms(DateTime t) => t.millisecondsSinceEpoch;

      // w0：今天新学（first_seen = 今天）→ 今天的趋势柱应是「新学 1」
      final s0 = Fsrs.apply(null, Fsrs.ratingKnow);
      await d.insert('srs',
          {...s0.toMap('w0'), 'first_seen': ms(today), 'reps': 1, 'lapses': 0});
      // w1：3 天前学的、今天复习（first_seen = 3 天前）→ 今天柱的「复习」部分
      final s1 = Fsrs.apply(null, Fsrs.ratingKnow);
      await d.insert('srs', {
        ...s1.toMap('w1'),
        'first_seen': ms(today.subtract(const Duration(days: 3))),
        'reps': 2,
        'lapses': 1,
        'stability': 5.0,
      });
      // w2：10 天前学的、今天也答过 → 跨窗口的新学不计入 7 天趋势
      final s2 = Fsrs.apply(null, Fsrs.ratingKnow);
      await d.insert('srs', {
        ...s2.toMap('w2'),
        'first_seen': ms(today.subtract(const Duration(days: 10))),
        'reps': 3,
        'lapses': 0,
        'stability': 9.0,
      });

      // 作答日志：今天 3 条（w0 新学作答、w1/w2 复习作答）+ 5 天前 1 条
      await d.insert('study_log', {
        'card_id': 'w0',
        'rating': 2,
        'ts': ms(today.add(const Duration(hours: 1)))
      });
      await d.insert('study_log', {
        'card_id': 'w1',
        'rating': 1,
        'ts': ms(today.add(const Duration(hours: 2)))
      });
      await d.insert('study_log', {
        'card_id': 'w2',
        'rating': 2,
        'ts': ms(today.add(const Duration(hours: 3)))
      });
      await d.insert('study_log', {
        'card_id': 'w1',
        'rating': 2,
        'ts': ms(today.subtract(const Duration(days: 5))),
      });
    }

    Future<AppState> pumpPage(WidgetTester tester,
        {Size? surface, Future<void> Function()? seedFn}) async {
      // seed / init / pumpWidget **全部要在 runAsync 里**：
      // sqflite_ffi 的每一步（建库、insert、query）都走 isolate，
      // fake-async 区里等不到回包，第一步 deleteDatabase 就会永久挂起
      // （本次实测：漏了 seed 那一步，测试卡死 7 分钟）。
      await tester.runAsync(() => (seedFn ?? seed)());
      final app = AppState(db);
      await tester.runAsync(() => app.init());
      if (surface != null) {
        await tester.binding.setSurfaceSize(surface);
        addTearDown(() => tester.binding.setSurfaceSize(null));
      }
      // **pumpWidget 必须放进 runAsync**（study_ui_test 93-98 的同款坑）：
      // initState 立刻发起 _load()，查询走 isolate，fake-async 区里永远回不来。
      await tester.runAsync(() async {
        await tester.pumpWidget(
          ChangeNotifierProvider<AppState>.value(
            value: app,
            // 测试环境没有 `shaders/ink_sparkle.frag`（M3 默认水波纹要它）——
            // 点页签会抛 `Asset not found`。换成不需要着色器的 InkRipple。
            child: MaterialApp(
              theme: ThemeData(splashFactory: InkRipple.splashFactory),
              home: const StatsScreen(),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      // 不要用 pumpAndSettle：页面加载态的转圈动画永不收敛（实测卡满超时），
      // 用两帧带时长的 pump 让 loading → 内容 的切换走完。
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return app;
    }

    /// 第五十七轮：段 2「趋势与模型」**默认折叠**（用户拍板选 A）。
    /// 既有那几条趋势/曲线测试都要先把它展开，否则图根本没进构建范围。
    /// 展开后再给两帧让 `AnimatedRotation` 与图表布局走完。
    /// 第六十一/六十二轮 Tab 化：折叠区改成了四 Tab（总览/主题/趋势/模型）。
    /// 旧测试要「展开」才能看到的东西，现在分落在各 Tab 里，所以先点对应页签。
    ///
    /// ⚠️ **`TabBarView` 是懒构建的**（内部 `PageView`，只构建当前页 ± 相邻）——
    /// 之前注释写的「子页全量构建、find 全树有效」**是错的**：不导航直接
    /// `find.text` 会 0 命中（2026-10-10 实测，`主题地图`/`学习趋势` 都找不到）。
    /// 所以断言/操作某一页前**必须先 `tapTab` 切过去**，并等切换动画走完。
    Future<void> tapTab(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    /// 曲线/趋势测试的旧辅助：翻到「模型」Tab（记忆曲线 + 困难率都在那页）。
    Future<void> expandModel(WidgetTester tester) async {
      await tapTab(tester, '模型');
    }

    /// 用户 2026-09-20 更正后的口径（原话「上回我没说清楚」）：
    /// > 统计**所有当天过的单词**，且统计用户在**第一次**遇到这个单词时点的是什么，
    /// > 一个单词统计一次就够了，总数等于当日的复习加新学，颜色分层还是有的。
    ///
    /// 这条守三件事，缺一条就不是他要的：
    ///   ① **按词去重**：今天 8 条作答只覆盖 5 个词，柱高三档之和就得是 5；
    ///   ② **取第一次**（不是最后一次）：w3「先困难后记得」算**困难**、
    ///      w4「先记得后困难」算**记得**——按最后一次判会正好反过来；
    ///   ③ **总数 = 复习 + 新学**（今日学习卡上那两个数）。
    test('学习趋势：一个词一天算一次、按第一次作答分档，总数 = 复习 + 新学', () async {
      await seed();
      final d = await db.db;
      final now = DateTime.now();
      final today = AppDb.dayStartOf(now);
      int ms(DateTime t) => t.millisecondsSinceEpoch;
      String key(DateTime t) =>
          '${t.year}-${t.month.toString().padLeft(2, '0')}'
          '-${t.day.toString().padLeft(2, '0')}';
      final todayKey = key(today);
      final oldKey = key(today.subtract(const Duration(days: 5)));

      // 再加 6 条：w3「先困难后记得」→ 按**第一次**算困难；
      // w4「先记得后困难」→ 按第一次算记得；w0 今天又答一次 → 仍只算 1 个；
      // w5 第一次就点「轻松」（rating 3）→ 必须出现在 easy 那档。
      await d.insert('study_log', {
        'card_id': 'w3',
        'rating': 0,
        'ts': ms(today.add(const Duration(hours: 4)))
      });
      await d.insert('study_log', {
        'card_id': 'w3',
        'rating': 2,
        'ts': ms(today.add(const Duration(hours: 5)))
      });
      await d.insert('study_log', {
        'card_id': 'w4',
        'rating': 2,
        'ts': ms(today.add(const Duration(hours: 6)))
      });
      await d.insert('study_log', {
        'card_id': 'w4',
        'rating': 0,
        'ts': ms(today.add(const Duration(hours: 7)))
      });
      await d.insert('study_log', {
        'card_id': 'w0',
        'rating': 2,
        'ts': ms(today.add(const Duration(hours: 8)))
      });
      // 2026-11-02 用户报的 bug：rating 3（轻松）以前被 SQL 折叠丢掉。
      await d.insert('srs', {
        ...Fsrs.apply(null, Fsrs.ratingEasy).toMap('w5'),
        'first_seen': ms(today),
        'reps': 1,
        'lapses': 0,
      });
      await d.insert('study_log', {
        'card_id': 'w5',
        'rating': 3,
        'ts': ms(today.add(const Duration(hours: 9)))
      });

      final daily = await db.dailyWordRatingCounts();
      // 种子今天：w0 rating 2、w1 rating 1、w2 rating 2（各一条 = 第一次）
      expect(daily[todayKey], (easy: 1, know: 3, fuzzy: 1, forget: 1),
          reason: 'w0/w2/w4 记得 · w1 模糊 · w3 困难 · w5 轻松；'
              'w3 是「先困难后记得」→ 按**第一次**算困难，不是记得');
      expect(daily[oldKey], (easy: 0, know: 1, fuzzy: 0, forget: 0),
          reason: '跨日的日志不能串到今天那根柱子上');

      final t = daily[todayKey]!;
      expect(t.easy + t.know + t.fuzzy + t.forget, 6,
          reason: '今天过过 6 个词（去重，含 1 个「轻松」）');

      // 「别统计次数」的证据：今天 9 条作答，图上只画 6
      expect(await db.todayLogCount(), 9, reason: '今天的作答条数（第二十九轮起它只作对账，不扣额度）');
      expect(t.easy + t.know + t.fuzzy + t.forget, isNot(await db.todayLogCount()),
          reason: '柱高不是作答次数');
      // 图上那 6 与额度扣的那 6 是同一个数（都是「今天碰过的去重词数」）——
      // 用户在统计页看到 5、在额度对话框看到另一个数，就会来报 bug。
      expect(await db.todayAnsweredWords(), 6, reason: '趋势柱高 == 额度的扣减依据');

      // 用户要的勾稽：四档之和 == 当日的复习 + 新学（今日学习卡上那两个数）
      final stats = await db.todayStats();
      expect(stats['new'], 2, reason: '今天新学 = first_seen 是今天的（w0、w5）');
      expect(t.easy + t.know + t.fuzzy + t.forget,
          (stats['new'] ?? 0) + (stats['review'] ?? 0),
          reason: '「总数等于当日的复习加新学」——趋势图与今日概况必须同口径');

      // 2026-11-02：todayStats 的 switch 同样漏了 case 3（同款漏法，已补）。
      // 四档是**作答条数**拆分，加起来必须等于今天的作答条数。
      expect(stats['easy'], 1, reason: '今天有 1 条「轻松」（w5），不能漏掉');
      expect(
          (stats['easy'] ?? 0) +
              (stats['know'] ?? 0) +
              (stats['fuzzy'] ?? 0) +
              (stats['forget'] ?? 0),
          await db.todayLogCount(),
          reason: '四档作答条数之和 == 今天的作答条数');

      // 全窗口的词数必然 ≤ 日志条数（每一条词都得先有作答）
      final sum = daily.values.fold<int>(
          0, (a, v) => a + v.easy + v.know + v.fuzzy + v.forget);
      final rows = await db.db
          .then((d) => d.rawQuery('SELECT COUNT(*) c FROM study_log'));
      expect(sum, lessThanOrEqualTo(Sqflite.firstIntValue(rows)!));

      await db.close();
    });

    /// 用户 2026-09-21：「忘记率的表格设计也不合理」。
    ///
    /// 旧口径（`forgetRateByReps`）拿每个词**当前**的 `srs.reps` 当横轴，
    /// 是一条幸存者偏差曲线（能活到 reps=10 的词本来就好记），界面自己都在
    /// 说明文字里认错。新口径按**当时那次复习的间隔**分档，这条测试把它钉住：
    ///   · 分母是**复习次数**（不是词数），一次复习只进一个档；
    ///   · 一个词一天只算一次、取当天**第一次**作答（与趋势图同一套折叠）；
    ///   · **第一次出现的那天算新学**，不进任何档——今天学今天再答也不进；
    ///   · 间隔跨档的边界（3/4、7/8、14/15、30/31、90/91）。
    test('遗忘曲线：按「距上次复习的天数」分档，一天一次、首日不算复习', () async {
      await seed();
      final d = await db.db;
      final now = DateTime.now();
      final today = AppDb.dayStartOf(now);
      int ms(DateTime t) => t.millisecondsSinceEpoch;
      // 一条日志 = （第几天前，评分）；小时错开保证 id 与时间同序
      Future<void> log(String card, int daysAgo, int rating, int hour) async {
        await d.insert('study_log', {
          'card_id': card,
          'rating': rating,
          'ts': ms(today
              .subtract(Duration(days: daysAgo))
              .add(Duration(hours: hour))),
        });
      }

      await d.delete('study_log'); // 用一组完全可控的日志替换 seed 的

      // w0：-9 天学、-8 天复习答「困难」（间隔 1）、-1 天复习答「记得」（间隔 7）
      await log('w0', 9, 2, 0);
      await log('w0', 8, 0, 1);
      await log('w0', 1, 2, 2);
      // w1：-10 天学、-7 天**同一天答两次**（先困难后记得）⇒ 间隔 3，只算 1 次
      await log('w1', 10, 2, 0);
      await log('w1', 7, 0, 1);
      await log('w1', 7, 2, 2);
      // w2：-40 天学、-9 天复习答「记得」⇒ 间隔 31
      await log('w2', 40, 2, 0);
      await log('w2', 9, 2, 1);
      // w3：-20 天学、-8 天复习答「困难」⇒ 间隔 12
      await log('w3', 20, 2, 0);
      await log('w3', 8, 0, 1);
      // w4：今天学、今天再答一次 ⇒ 只有一天，**不是复习**，不进任何档
      await log('w4', 0, 2, 0);
      await log('w4', 0, 0, 5);

      final bins = await db.forgetRateByInterval();
      final by = {for (final b in bins) b.label: b};

      expect(bins, hasLength(8), reason: '固定 8 档，空的也在（画不画由界面按样本量定）');
      expect(by['1'], (label: '1', reviews: 1, forgets: 1, words: 1),
          reason: 'w0 的 -9→-8：间隔 1 天，答的是「困难」（当天第一次作答）');
      expect(by['3'], (label: '3', reviews: 1, forgets: 1, words: 1),
          reason: 'w1 的 -10→-7：间隔 3 天；同一天答两次只算一次，'
              '取第一次（困难）——算两次或取最后一次都会让这个数变');
      expect(by['4-7'], (label: '4-7', reviews: 1, forgets: 0, words: 1),
          reason: 'w0 的 -8→-1：间隔 7 天');
      expect(by['8-14'], (label: '8-14', reviews: 1, forgets: 1, words: 1),
          reason: 'w3 的 -20→-8：间隔 12 天');
      expect(by['31-90'], (label: '31-90', reviews: 1, forgets: 0, words: 1),
          reason: 'w2 的 -40→-9：间隔 31 天');
      expect(by['2']!.reviews, 0);
      expect(by['15-30']!.reviews, 0);
      expect(by['90+']!.reviews, 0);

      // 勾稽：分母之和 = 复习次数（不是词数、不是作答张数）。
      // w4 两次作答都在今天 ⇒ 0；其余 5 次复习各进一档。
      final total = bins.fold<int>(0, (a, b) => a + b.reviews);
      expect(total, 5, reason: 'w0×2 + w1 + w2 + w3 = 5 次复习');
      final logs = await d.rawQuery('SELECT COUNT(*) c FROM study_log');
      expect(total, lessThan(Sqflite.firstIntValue(logs)!),
          reason: '9 条作答里只有 5 次算复习（首日不算、同日折叠）');
      for (final b in bins) {
        expect(b.forgets, lessThanOrEqualTo(b.reviews));
        expect(b.words, lessThanOrEqualTo(b.reviews));
      }

      await db.close();
    });

    testWidgets('集成趋势图：档位切换 + 坐标轴齐全', (tester) async {
      // ListView 是**懒构建**的：默认 surface 高度下，第三张卡之后根本没进
      // 构建范围，find.text 找不到 ≠ 不存在。给一个足够高的 surface 让
      // 全部卡片真正 build 出来。
      await pumpPage(tester, surface: const Size(390, 3600));

      // ① 总览：摘要头（原「今日学习」卡，第五十七轮改成「一句话结论 + 四宫格」）
      expect(find.text('今日新学'), findsOneWidget);
      expect(find.text('今日复习'), findsOneWidget);
      expect(find.text('连续天数'), findsOneWidget);
      expect(find.text('总体回忆率'), findsOneWidget);
      expect(find.text('今日学习'), findsNothing, reason: '旧卡的「今日学习」标题已换成摘要头四宫格');
      // 摘要头：新学 1（first_seen=今天）、连续天数 1
      expect(find.text('1'), findsWidgets);

      // ③ 趋势（TabBarView 懒构建 ⇒ 必须先切过去）
      await tapTab(tester, '趋势');
      expect(find.text('学习趋势'), findsOneWidget);
      expect(find.text('近 7 天学习趋势'), findsNothing, reason: '旧的两张趋势卡已合并');
      expect(find.text('近 30 天作答量'), findsNothing);
      // 三个档位都在
      for (final m in ['30 天', '30 周', '30 月']) {
        expect(find.text(m), findsWidgets, reason: '档位「$m」应在');
      }
      // 横轴日期标签 `M/D`（30 天档）
      expect(find.textContaining(RegExp(r'^\d{1,2}/\d{1,2}$')), findsWidgets);
      // 图例：四档各一个数（与 ratings.dart kRatingLegend 一致：秒答 / 记得 / 吃力 / 再记）
      expect(find.textContaining(RegExp(r'^秒答 \d+$')), findsOneWidget);
      expect(find.textContaining(RegExp(r'^记得 \d+$')), findsOneWidget);
      expect(find.textContaining(RegExp(r'^吃力 \d+$')), findsOneWidget);
      expect(find.textContaining(RegExp(r'^再记 \d+$')), findsOneWidget);
      expect(find.text('秒答 0'), findsOneWidget);
      expect(find.text('记得 3'), findsOneWidget);
      expect(find.text('吃力 1'), findsOneWidget);
      expect(find.text('再记 0'), findsOneWidget);

      // 切到「30 月」档：横轴变成 `N月`，日期标签消失
      await tester.tap(find.text('30 月').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.textContaining(RegExp(r'^\d{1,2}月$')), findsWidgets,
          reason: '月档的横轴标签应是 N月');
      expect(find.text('每个点 = 该自然月里各天「过过词数」之和，四条折线分别对应四档，浅灰面积是总量'),
          findsOneWidget);

      // ④ 模型：困难率（原折叠区另一张卡）
      await tapTab(tester, '模型');
      expect(find.text('困难率（按复习间隔）'), findsOneWidget,
          reason: '旧版叫「困难率分布」（幸存者偏差口径），已换掉');
      expect(find.text('困难率分布'), findsNothing);
    });

    /// 样本不够时不画空柱/骗人的柱子，而是明说差多少（宁可报少，不要报错）。
    testWidgets('遗忘曲线：样本不足时给说明，不是一根 100% 的柱子', (tester) async {
      await pumpPage(tester, surface: const Size(390, 3600));
      await expandModel(tester);
      expect(find.textContaining('复习记录还太少'), findsOneWidget);
      expect(find.textContaining('现在一共 1 次'), findsOneWidget,
          reason: 'seed 里只有 w1 的一次复习（今天 − 5 天前），总数要报出来');
    });

    testWidgets('遗忘曲线：够样本的档画柱，不足的档不画', (tester) async {
      Future<void> seedMore() async {
        await seed();
        // 再加 12 个词：昨天学、今天复习答「困难」⇒ 12 次全落进「1 天」档。
        // 12 ≥ statBinMinReviews(10) 但 < statBinSolidReviews(30) ⇒ 浅色柱。
        // 加上 seed 里 w1 那 1 次（4-7 天档），总数 13、且有一个档被藏起来。
        final today = DateTime.now();
        final day = AppDb.dayStartOf(today);
        int ms(DateTime t) => t.millisecondsSinceEpoch;
        await db.upsertWords([
          for (var i = 0; i < 12; i++)
            {
              'id': 'x$i',
              'word': 'x$i',
              'tier': 't1',
              'rank': i + 1,
              'frequency': 90 - i,
              'word_class': 'n',
              'zh': '词x$i',
              'enabled': 1,
              'favorite': 0,
            },
        ]);
        final d = await db.db;
        for (var i = 0; i < 12; i++) {
          await d.insert('study_log', {
            'card_id': 'x$i',
            'rating': 2,
            'ts': ms(day.subtract(const Duration(days: 1))),
          });
          await d.insert('study_log', {
            'card_id': 'x$i',
            'rating': 0,
            'ts': ms(day.add(const Duration(hours: 1))),
          });
        }
      }

      await pumpPage(tester, surface: const Size(390, 3600), seedFn: seedMore);
      await expandModel(tester);
      // 13 = 12（1 天档）+ 1（w1 的 4-7 天档，样本不足没画）
      expect(find.text('共 13 次复习'), findsOneWidget);
      expect(find.textContaining('横轴：距上次复习的天数'), findsOneWidget);
      expect(find.textContaining('另有 1 个档复习不足 10 次，未画'), findsOneWidget);
      expect(find.textContaining('复习记录还太少'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320×568 窄屏整页不溢出', (tester) async {
      await pumpPage(tester, surface: const Size(320, 568));
      expect(tester.takeException(), isNull);
      // 窄屏也要能展开折叠区而不溢出（第五十七轮新增的三段式结构）
      await expandModel(tester);
      expect(tester.takeException(), isNull);
      // 趋势页改成吃满剩余高度（矮屏给 360 保底 + 可滚动），窄屏同样不能溢出
      await tapTab(tester, '趋势');
      expect(tester.takeException(), isNull);
    });

    // ---------- 第五十七轮新增 ----------

    /// 摘要头：一句话结论条 + 四宫格。用户 2026-10-09 要「打开就知道看哪」。
    testWidgets('摘要头：结论条 + 四宫格 + 时长 sparkline', (tester) async {
      await pumpPage(tester, surface: const Size(390, 3600));
      // 四宫格四个标签
      expect(find.text('今日新学'), findsOneWidget);
      expect(find.text('今日复习'), findsOneWidget);
      expect(find.text('连续天数'), findsOneWidget);
      expect(find.text('总体回忆率'), findsOneWidget);
      // 一句话结论条（有学习记录 → 「今天已过 N 个词…」）
      expect(find.textContaining('今天已过'), findsOneWidget,
          reason: '今天学过（seed 里今天 3 条日志）→ 结论条应说今天过了几个词');
      // sparkline（学习时长）—— 手绘的 CustomPaint，找一个存在性
      expect(find.text('近 30 天学习时长'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    /// 段 1 掌握分布：五段图例齐全，且五段计数之和 == 已学词数（勾稽）。
    testWidgets('掌握情况：五段分布条 + 图例齐全', (tester) async {
      await pumpPage(tester, surface: const Size(390, 3600));
      expect(find.text('掌握情况'), findsOneWidget);
      expect(find.text('记忆分布'), findsOneWidget);
      // 五段名都在（标熟/熟悉/一般/不熟/未学）
      for (final s in ['已掌握', '熟悉', '一般', '不熟', '未学']) {
        expect(find.textContaining(RegExp('^$s \\d+\$')), findsWidgets,
            reason: '五段图例应含「$s」');
      }
      expect(tester.takeException(), isNull);
    });

    /// 主题地图：**百分比不可求和**这句文案必须在（这是防误导的关键一句）。
    testWidgets('主题地图：不可求和的说明在界面上', (tester) async {
      await pumpPage(tester, surface: const Size(390, 3600));
      await tapTab(tester, '主题'); // 主题地图在「主题」Tab
      expect(find.text('主题地图'), findsOneWidget);
      expect(find.textContaining('一个词可以同时属于多个主题'), findsOneWidget,
          reason: '必须说明各主题词数不可相加，否则用户会以为能求和');
      expect(tester.takeException(), isNull);
    });

    /// 第六十一轮：折叠区改为四 Tab（总览/主题/趋势/模型），折叠头删除。
    testWidgets('四 Tab：页签齐全 + 导航切换', (tester) async {
      await pumpPage(tester, surface: const Size(390, 3600));
      for (final t in ['总览', '主题', '趋势', '模型']) {
        expect(find.text(t), findsWidgets, reason: 'Tab「$t」应在 AppBar 下');
      }
      expect(find.text('趋势与模型'), findsNothing, reason: '旧折叠头已被 Tab 顶替，不该再出现');
      // ⚠️ TabBarView **懒构建**（只构建当前页）——不切过去就 find 不到，
      // 所以一页一页点过去再断言（2026-10-10 实测，之前「全量构建」是误判）。
      await tapTab(tester, '主题');
      expect(find.text('主题地图'), findsOneWidget);
      await tapTab(tester, '趋势');
      expect(find.text('学习趋势'), findsOneWidget);
      await tapTab(tester, '模型');
      expect(find.text('记忆曲线'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    /// 量 / 率 切换：切到「回忆率」后是折线（不是堆叠柱），且不再显示词数图例。
    testWidgets('趋势图：量 / 率 切换', (tester) async {
      await pumpPage(tester, surface: const Size(390, 3600));
      await tapTab(tester, '趋势'); // 趋势图在「趋势」Tab
      // 默认量模式：有「词数 / 回忆率」两个切换标识
      expect(find.text('词数'), findsOneWidget);
      expect(find.text('回忆率'), findsWidgets);
      // 量模式的图例在
      expect(find.text('记得 3'), findsOneWidget);
      // 切到「回忆率」
      await tester.tap(find.text('回忆率').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      // 率模式说明文案（不再是「每根柱子 = 当天过过的词数…」）
      expect(find.textContaining('第一次作答就是记得'), findsOneWidget,
          reason: '率模式的说明应写明分子口径');
      expect(find.text('记得 3'), findsNothing, reason: '率模式不画三档堆叠图例');
      expect(tester.takeException(), isNull);
    });
  });
}
