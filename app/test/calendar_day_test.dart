import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/screens/profile_screen.dart';

/// 打卡日历点某一天看**那天的学习数据**（用户 2026-09-24：
/// 「我的，打卡日历点击具体日期可以看每天的学习数据」）。
///
/// 两件事分两层钉：
///  ① **数据层** [AppDb.dayStatsAt]：同一天里「碰过的**词数**」与「作答**次数**」
///     必须分开（一张卡答三次 = 1 词 / 3 次），三档按**当天第一次**作答分档
///     （第二次点「困难」不改档 —— 与统计页趋势同口径），
///     且 `新学 + 复习 == 碰过的词数`（恒等式，靠 `reviewWords` 算出来保证）。
///  ② **界面层**：日历每一天可点、点开弹窗里能看到那几个数（这是用户要的那个入口）。
///
/// ⚠️ 历史某天的数据是**直接往 `study_log` 里塞带旧 `ts` 的行**造的
/// （`logRating()` 只会写「现在」）；`ts` 是毫秒时间戳，
/// `dayStatsAt` 的边界走 `dayStartMs/dayEndMs`（第九轮收成一份的那对）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  DateTime dayStart(DateTime d) => AppDb.dayStartOf(d);

  Future<AppDb> seed() async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      for (final id in ['w0', 'w1', 'w2'])
        {
          'id': id,
          'word': id,
          'tier': 't1',
          'rank': 1,
          'frequency': 100,
          'word_class': 'n',
          'zh': '词$id',
          'senses': 'def=x',
          'enabled': 1,
          'favorite': 0,
          'user_word': 0,
        },
    ]);
    await db.setDataVersion(kDataVersion);
    return db;
  }

  test('某天数据：词数 ≠ 次数，三档按当天第一次作答，新学＋复习 == 碰过的词数', () async {
    final db = await seed();
    final raw = await db.db;
    final today0 = dayStart(DateTime.now()).millisecondsSinceEpoch;
    final yStart = dayStart(DateTime.now().subtract(const Duration(days: 1)))
        .millisecondsSinceEpoch;

    // 昨天：w0 第一次（困难）
    await raw.insert(
        'study_log', {'card_id': 'w0', 'rating': 0, 'ts': yStart + 3600000});
    // 今天：w0 复习（记得）；w1 新学（模糊）后又答一次（困难 —— **不改档**）
    await raw.insert(
        'study_log', {'card_id': 'w0', 'rating': 2, 'ts': today0 + 1000});
    await raw.insert(
        'study_log', {'card_id': 'w1', 'rating': 1, 'ts': today0 + 2000});
    await raw.insert(
        'study_log', {'card_id': 'w1', 'rating': 0, 'ts': today0 + 3000});
    // 2026-10-31 第四档：w2 新学点「轻松」（rating=3）。
    // 改之前 dayStatsAt 的 switch 没有 case 3，这一条会**被整个丢掉**，
    // 三档之和小于「词」数（用户报的「弹窗少一档」就是这个）。
    await raw.insert(
        'study_log', {'card_id': 'w2', 'rating': 3, 'ts': today0 + 4000});

    final t = await db.dayStatsAt(DateTime.now());
    expect(t.words, 3, reason: 'w0 + w1 + w2 三张词');
    expect(t.answers, 4, reason: '今天一共答了 4 次（w1 答了两遍）');
    expect(t.newWords, 2, reason: 'w1、w2 的「全库首次作答」都落在今天');
    expect(t.reviewWords, 1, reason: 'w0 是复习');
    expect(t.easy, 1, reason: 'w2 当天第一次是「轻松」——第四档不能被丢');
    expect(t.know, 1);
    expect(t.fuzzy, 1, reason: 'w1 当天第一次是「模糊」');
    expect(t.forget, 0, reason: 'w1 第二次点困难不该改档');
    expect(t.easy + t.know + t.fuzzy + t.forget, t.words,
        reason: '四档之和 == 碰过的词数');

    final y =
        await db.dayStatsAt(DateTime.now().subtract(const Duration(days: 1)));
    expect(y.words, 1);
    expect(y.answers, 1);
    expect(y.newWords, 1, reason: 'w0 的首次作答在昨天 ⇒ 那天算新学');
    expect(y.forget, 1);

    final none =
        await db.dayStatsAt(DateTime.now().subtract(const Duration(days: 5)));
    expect(none.isEmpty, isTrue);
    expect(none.words, 0);
    expect(none.reviewWords, 0);
    await db.close();
  });

  testWidgets('点日历上的某一天 → 弹出那天的学习数据', (tester) async {
    // ⚠️ **DB 的真实 I/O 必须整段放进 `tester.runAsync`**：`sqflite_common_ffi`
    //    的查询走 isolate 回包，在 fake-async 区里永远不返回 —— 连 `seed()`
    //    写在 `testWidgets` 里都会**挂死**（实测：`did not complete`，
    //    一次 5 分钟、一次 10 分钟）。同理不能用 `pumpAndSettle()`。
    //    这套写法照抄 `home_shell_test.pumpShell`（那里也是整段 runAsync + pump）。
    final today0 = dayStart(DateTime.now()).millisecondsSinceEpoch;
    final built = (await tester.runAsync(() async {
      final db = await seed();
      final raw = await db.db;
      // 今天碰过 2 个词、答了 3 次（其中 1 个是新学）
      await raw.insert(
          'study_log', {'card_id': 'w0', 'rating': 2, 'ts': today0 + 1000});
      await raw.insert(
          'study_log', {'card_id': 'w1', 'rating': 1, 'ts': today0 + 2000});
      await raw.insert(
          'study_log', {'card_id': 'w1', 'rating': 0, 'ts': today0 + 3000});
      final app = AppState(db);
      await app.init();
      return (app: app, db: db);
    }))!;

    // ⚠️ surface 要给够高（第三十三轮起打卡卡多了「月份导航」一行、说明变长）：
    //    默认 600 高时第 26 格已经**在可视区外**，`tester.tap` 打空、弹窗根本
    //    不出来 —— 失败样子是「找不到『词』」，很有迷惑性（实测踩过）。
    await tester.binding.setSurfaceSize(const Size(390, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: built.app,
      child: const MaterialApp(home: ProfileScreen()),
    ));
    // ⚠️ 只给两轮的话 `ProfileScreen._load()`（6 个串行查询）跑不完，页头那几个数
    //    会停在 0 —— 本用例只点日历、不读页头，所以照样过；要断言页头的数
    //    （如「学习总时长」）就得多轮（见 `study_time_test.dart` 的 `settleDb`，12 轮）。
    await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 250)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 日历在卡片里，点「今天」那个格子
    final d = AppDb.dayStartOf(DateTime.now()).day;
    // 连点两次同一天（2026-10-31 用户：「点多次会叠加」）：
    // 两次 tap 之间不 pump，模拟快速连点 —— 第二次必须被 showDayStatsSheet
    // 的开关挡掉，否则会叠出两个 sheet（下面的 findsOneWidget 就是判据）。
    await tester.tap(find.text('$d').first);
    await tester.tap(find.text('$d').first);
    // 弹窗链现在有**两次**串行查询（dayStatsAt + isSignedDay，第三十三轮加的
    // 签到行）—— 一轮 runAsync 只推进一层 await，250ms 不够 ⇒ 再补几轮，
    // 否则 sheet 根本不弹（实测踩过：失败样子是「找不到『词』」）。
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('词'), findsOneWidget,
        reason: '连点两次只能有一个弹窗（叠加的话这里会命中 2 个）');
    expect(find.text('作答 3 次'), findsOneWidget);
    expect(find.text('新学'), findsOneWidget);
    expect(find.text('复习'), findsOneWidget);
    expect(find.text('记得'), findsOneWidget);
    expect(find.text('吃力'), findsOneWidget);
    expect(find.text('再记'), findsOneWidget);
    expect(find.text('轻松'), findsOneWidget, reason: '第四档「轻松」要显示出来');
    // ⚠️ 这里**不关库**：`_load()` 里可能还有在飞的查询，关早了会在测试结束后
    // 抛 `database_closed`（实测踩过）。内存库随进程消失，下个用例开头有
    // `deleteDatabase` 兜着。
  });
}
