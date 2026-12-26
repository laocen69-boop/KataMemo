import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:katamemo/app_state.dart';
import 'package:katamemo/audio.dart';
import 'package:katamemo/db.dart';
import 'package:katamemo/fsrs.dart';
import 'package:katamemo/models.dart';
import 'package:katamemo/screens/study_screen.dart';

/// 每日额度闸门的回归测试。
///
/// 用户报的原始问题是「学习额度机制完全无法使用，修改额度后不能正常学习」。
/// 这里是它对应的守卫。
///
/// **这些用例调的是 `AppDb.buildSessionQueue()`——生产代码本身**，
/// 不是抄一份表达式。早先 `quota_test.dart` 的额度用例在调用处写了
/// `(quota - learned).clamp(...)`，而 `StudyScreen` 从不 clamp，靠
/// `newWords` 的 `limit <= 0` 兜底；两份代码不一样，测试等于没覆盖到。
/// 现在那两行已经移进 `buildSessionQueue`，界面和测试调同一个函数。
///
/// 具体守的坑：额度下调到「今天已学数」以下时 `allow` 为负，而
/// **SQLite 的 `LIMIT -1` 是不限量**——没有兜底的话会把整个生词库倒进队列。
///
/// 为什么不用 `testWidgets` 直接驱动界面：`testWidgets` 跑在 FakeAsync 里，
/// sqflite 内部有 Timer，真实 I/O 不会随 `pump()` 推进（实测会挂死，
/// 连 `databaseFactoryFfiNoIsolate` 也救不了）。所以把逻辑抽到数据层来测。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Map<String, Object?> row(int i) => {
        'id': 'w$i',
        'word': 'w$i',
        'tier': 'core',
        'rank': i,
        'zh': '释义$i',
        'enabled': 1,
        'favorite': 0,
      };

  /// 造一个有 n 个词的库，**默认替用户把它们全部「加入记忆」**。
  ///
  /// 3.0 起「没加入记忆的卡片根本不进队列」（用户：「每次加入记忆的卡片都得
  /// 用户手动加，那 3 万个加入记忆完全不是用户操作的」）——`newWords` 是
  /// `JOIN plan`，所以老用例若不铺 plan 行，队列永远是空的、测不到额度逻辑。
  /// 要测这道闸本身传 `enroll: false`，再自己调 `planWord`。
  Future<AppDb> seed(int n, {bool enroll = true}) async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([for (var i = 1; i <= n; i++) row(i)]);
    await db.setDataVersion(kDataVersion);
    if (enroll) await db.planWord([for (var i = 1; i <= n; i++) 'w$i']);
    return db;
  }

  /// 学掉一个生词（首见 -> 认识）。
  Future<void> learn(AppDb db, String id) async {
    await db.saveSrs(id, Fsrs.apply(null, Fsrs.ratingKnow));
    await db.logRating(id, Fsrs.ratingKnow);
  }

  /// 3.0 的额度口径（用户 2026-09-19 拍板）：**额度 = 今天作答过的卡的总数**，
  /// 复习和新学抢同一份预算。这**推翻了** v2.5.23 的「当天到期复习全量进队、
  /// 复习不受额度限制」——用户当时就知道并接受「复习积压多时当天清不完」。
  /// 第二十九轮（2026-09-22）再补一刀：**按张去重**，同一张卡今天答几遍只扣一张
  /// （旧口径下组内「困难→当场回队」能把一张卡吃成 4 张额度）。
  test('额度闸门：复习和新学共用同一份额度', () async {
    final db = await seed(6);

    final s1 = await db.buildSessionQueue(dailyQuota: 3);
    expect(s1.fresh.length, 3);
    expect(s1.learnedNew, 0);
    expect(s1.pool, 6);

    for (final w in s1.fresh) {
      await learn(db, w.id);
    }

    final s2 = await db.buildSessionQueue(dailyQuota: 3);
    expect(s2.done, 3, reason: '三张卡各答一次 = 三张额度');
    expect(s2.remaining, 0);
    expect(s2.fresh, isEmpty, reason: '额度用完了');
    expect(s2.pool, 3, reason: '库里还有 3 个生词，为的是区分「学完」和「额度用完」');

    // 把已学的词弄成「已到期」。注意别用 `Fsrs.apply(..., elapsedDays: 999)`
    // ——那是把下次间隔推得更远，结果反而更不到期。要的是把 due 挪到过去。
    final overdue = (await db.getSrs('w1'))!;
    overdue.due = DateTime.now().subtract(const Duration(hours: 1));
    await db.saveSrs('w1', overdue);
    // 这张卡是**今天刚学**的，所以它落在 `newPending`（今天开学的还没彻底过），
    // 不是 `reviewBacklog` —— `todayPlan` 的五个桶把「今天开学的」排在复习那一侧之前
    // （判据见 `AppDb.todayPlan` 的 CASE）。要紧的是**它被算成今天欠着的一张**：
    final plan = await db.todayPlan(dailyQuota: 3);
    expect(plan.newPending, 1, reason: '确实到期了（今天欠着一次作答），不是没排上');

    final s3 = await db.buildSessionQueue(dailyQuota: 3);
    expect(s3.fresh, isEmpty);
    expect(s3.due, isEmpty, reason: '额度已满时到期复习也不给——这就是「复习也占额度」的另一面');

    // 额度抬到 4：只剩 1 张的预算，先给到期复习，新词就没份了
    final s4 = await db.buildSessionQueue(dailyQuota: 4);
    expect(s4.remaining, 1);
    expect(s4.due.map((w) => w.id), ['w1'], reason: '复习优先占额度');
    expect(s4.fresh, isEmpty, reason: 'freshCap = 1 - 1 = 0');

    await db.close();
  });

  /// 用户 2026-09-18：「复习卡就不用 500 一组地来了，直接根据当天的量来吧」。
  /// 3.0 起这句话只剩**一半**成立：一次会话的组上限仍是 500，
  /// 但组内数量先被**剩余额度**夹一道（`remaining`），额度 0 就一张都不排。
  /// 这条同时守住两件事：`dueCards()` 本身不再截断（分批是队列的事，
  /// 不是查询的事），以及复习不再越过额度。
  test('到期复习：受剩余额度夹，但 dueCards 本身不再截 500', () async {
    final db = await seed(600);
    final past = DateTime.now().subtract(const Duration(hours: 1));
    for (var i = 1; i <= 600; i++) {
      await learn(db, 'w$i');
      final s = (await db.getSrs('w$i'))!..due = past; // 全部弄成已到期
      await db.saveSrs('w$i', s);
    }

    // 额度 0 = 今天一张都不排（复习也不行）
    final q0 = await db.buildSessionQueue(dailyQuota: 0);
    expect(q0.fresh, isEmpty);
    expect(q0.due, isEmpty);

    // 额度极大时整组全量进队（实施单 B：单组 500 的保护闸已删，额度是唯一闸门）
    final q = await db.buildSessionQueue(dailyQuota: 9999);
    expect(q.due, hasLength(600), reason: '额度够大就全进队，不再 500 一批');
    expect(q.fresh, isEmpty, reason: 'freshCap = 9999 - 500 但库里没生词了');
    // 600 张都是今天学的（`learn()` 写的 first_seen 是今天），所以它们算在
    // `newPending`（今天开学、今天还欠）而不是 `reviewBacklog` —— 但无论落在哪个桶，
    // 「今天还欠 600 张」这个事实必须由 `TodayPlan` 一个数说得清：
    final plan = await db.todayPlan(dailyQuota: 9999);
    expect(plan.newPending + plan.reviewPending + plan.reviewBacklog, 600,
        reason: '「还有 100 张没排上」靠这几个数（旧 dueCount() 已删）');

    // `limit` 仍然可传（接口留着给需要分批的调用方），默认不截断
    expect(await db.dueCards(limit: 500), hasLength(500));
    expect(await db.dueCards(), hasLength(600));

    // id 版与整行版同一口径（学习页用 id 版，窗口化取卡）
    final qi = await db.buildSessionQueueIds(dailyQuota: 9999);
    expect(qi.due, hasLength(600));
    expect(qi.due, q.due.map((c) => c.id).toList(),
        reason: 'id 版与整行版顺序必须一致（共用同一份 SQL）');

    // 评过分就不再是「到期」——队列里的数才是今天的真实待办
    final s1 = (await db.getSrs('w1'))!;
    await db.saveSrs('w1', Fsrs.apply(s1, Fsrs.ratingKnow));
    expect(await db.dueCards(), hasLength(599));

    await db.close();
  });

  test('把额度下调到今日已学数以下：不能把整库倒进队列', () async {
    final db = await seed(6);
    for (final w in (await db.buildSessionQueue(dailyQuota: 3)).fresh) {
      await learn(db, w.id);
    }
    expect(await db.todayNewCount(), 3);

    // 关键回归：今天已作答 3 张，额度调成 1 -> remaining = 1 - 3 = -2。
    // SQLite 里 LIMIT -1 表示不限量，若 newWords 没有兜底，
    // 这里会把剩下 3 个（真实库里是一万多个）全放出来。
    final s = await db.buildSessionQueue(dailyQuota: 1);
    expect(s.remaining, -2);
    expect(s.fresh, isEmpty, reason: '负额度不能放行任何新词');
    expect(s.due, isEmpty, reason: '负额度同样不能放行复习');
    expect(s.pool, 3);

    // 额度恰好等于已作答数（remaining = 0）也是同一个结论
    final s0 = await db.buildSessionQueue(dailyQuota: 3);
    expect(s0.fresh, isEmpty);

    // 直接盯住下限：0 与负数都必须返回空
    expect(await db.newWords(limit: 0), isEmpty);
    expect(await db.newWords(limit: -1), isEmpty);
    expect(await db.newWords(limit: -999), isEmpty);

    await db.close();
  });

  /// 用户实测报回来的两个场景，原样复现：
  ///   · 2026-09-19：「原本设置的是 500，学习了 45，额度改为 45 后依然有 22 的剩余」
  ///     → 用户点名「额度改为复习＋新学的总额」，那 22 个新词名额的差额没了。
  ///   · 2026-09-21：「额度 570，只复习了 100 多张卡加 4 张新学卡就达到额度了，
  ///     一看额度那里说作答了 588 次，还有一堆复习卡被压着」
  ///     → 第二十九轮：闸门改按**张去重**，同一张卡今天答几遍只扣一张。
  /// 这条同时守住三个数各是什么：作答**次数**（对账）≠ 碰过的**张数**（扣额度）
  /// ≠ 今日**新学词数**（界面显示）。
  test('【用户实测复现】答了 52 次但只碰过 30 张：额度按 30 扣', () async {
    final db = await seed(30);

    // 第一段：早先学过 22 个词（在同一个「今天」里）
    final first = await db.buildSessionQueue(dailyQuota: 22);
    expect(first.fresh.length, 22);
    for (final w in first.fresh) {
      await learn(db, w.id);
    }
    expect(await db.todayNewCount(), 22);
    expect(await db.todayLogCount(), 22);

    // 第二段：额度拉到 500，把剩下的 8 个生词也学了
    final second = await db.buildSessionQueue(dailyQuota: 500);
    expect(second.fresh.length, 8, reason: '库里只剩 8 个生词了');
    for (final w in second.fresh) {
      await learn(db, w.id);
    }
    expect(await db.todayNewCount(), 30);

    // 再回头把之前那 22 个「复习」一遍 —— 走的是复习路径，不增加新词数。
    // 只写 study_log、不 apply FSRS，所以它们**仍然是到期状态**。
    for (final w in first.fresh) {
      final s = (await db.getSrs(w.id))!;
      s.due = DateTime.now().subtract(const Duration(hours: 1));
      await db.saveSrs(w.id, s);
      await db.logRating(w.id, Fsrs.ratingKnow);
    }

    // 三个数天然不同
    expect(await db.todayLogCount(), 52, reason: '作答次数 52（只作对账）');
    expect(await db.todayAnsweredWords(), 30, reason: '碰过的张数 30（扣额度）');
    expect(await db.todayNewCount(), 30, reason: '复习不能算成今天新学的词');
    // 旧闸门多扣的就是这 22 张 —— 用户那 588 次 / 一百多个词 的差就是这个倍数。
    expect(await db.todayLogCount() - await db.todayAnsweredWords(), 22,
        reason: '重复作答被多吃掉的额度张数');

    // 新口径：额度 45 还剩 15 张预算，先给到期复习，生词池子已经空了
    final s = await db.buildSessionQueue(dailyQuota: 45);
    expect(s.done, 30);
    expect(s.remaining, 15, reason: '45 - 30：旧闸门这里是 45 - 52 = -7，一张都不排');
    expect(s.due, hasLength(15), reason: '复习优先占额度');
    expect(s.fresh, isEmpty);
    expect(s.learnedNew, 30);
    expect(s.pool, 0, reason: '这 30 个词库里已经学完了');

    // 额度抬到刚好等于碰过的张数：remaining = 0，才是新口径的「今天用完了」
    final s2 = await db.buildSessionQueue(dailyQuota: 30);
    expect(s2.remaining, 0);
    expect(s2.due, isEmpty);
    expect(s2.fresh, isEmpty);

    // 再抬 1 张，那 1 张给的是到期复习（复习优先）
    final s3 = await db.buildSessionQueue(dailyQuota: 31);
    expect(s3.due, hasLength(1));
    expect(s3.fresh, isEmpty, reason: 'freshCap = 1 - 1 = 0');

    await db.close();
  });

  /// 库里还有生词、**每张卡今天只答一次**时，去重口径与旧的次数口径算出的数恰好
  /// 相同（碰过的张数 == 新词数），所以「额度 45、已作答 23 -> 还能排 22 张」
  /// 这条用户看到的数字没变。变的是上面那条：一旦掺进复习/回队重答就分叉。
  test('额度 45 已作答 23 -> 还剩 22 张名额', () async {
    final db = await seed(200);

    final a = await db.buildSessionQueue(dailyQuota: 500);
    expect(a.fresh.length, 200, reason: '额度 500 时把库里 200 个生词都排进来');
    for (final w in a.fresh.take(23)) {
      await learn(db, w.id);
    }
    expect(await db.todayNewCount(), 23);

    // 用户此时把额度改成 45
    final b = await db.buildSessionQueue(dailyQuota: 45);
    expect(b.learnedNew, 23);
    expect(b.fresh.length, 22, reason: '45 - 23 = 22，正是用户看到的那个数');
    expect(b.pool, 177);

    // 额度设成 23（正好等于已作答）-> 一个都不放
    final c = await db.buildSessionQueue(dailyQuota: 23);
    expect(c.fresh, isEmpty, reason: '额度扣的是碰过的张数，等于已学就正好卡住');

    // 额度设成 0 -> 今天一张都不排（不再是「只复习」）
    final d = await db.buildSessionQueue(dailyQuota: 0);
    expect(d.fresh, isEmpty);
    expect(d.due, isEmpty);

    await db.close();
  });

  test('调高额度立刻能继续学，且只放出差额', () async {
    final db = await seed(6);
    for (final w in (await db.buildSessionQueue(dailyQuota: 3)).fresh) {
      await learn(db, w.id);
    }

    // 用户看到「调高额度」的提示后真去调了 —— 必须马上能用
    final s = await db.buildSessionQueue(dailyQuota: 5);
    expect(s.fresh.length, 2, reason: '5 - 3 = 2，不多给也不少给');
    for (final w in s.fresh) {
      await learn(db, w.id);
    }

    final s2 = await db.buildSessionQueue(dailyQuota: 5);
    expect(s2.learnedNew, 5);
    expect(s2.fresh, isEmpty);
    expect(s2.pool, 1);

    // 调到上限 500 也只会把剩下的 1 个放出来，不会凭空造词
    final s3 = await db.buildSessionQueue(dailyQuota: 500);
    expect(s3.fresh.length, 1);

    await db.close();
  });

  /// 撤销 × 闸门（第二十九轮的推论）：既然**重复作答不重复扣**，那「撤掉一次重复
  /// 作答」就不该退额度——只有把这张卡今天最后一次作答撤掉，它才从「碰过」里消失。
  /// 旧口径每答一次扣一张、撤一次退一张，那个数一天里反复上下跳；新口径下它
  /// 只随「碰过几张卡」单调增长（撤销唯一那次才回退），这条把语义钉住。
  test('撤销：撤掉重复作答不退额度，撤掉唯一那次才退', () async {
    final db = await seed(6);
    final s1 = await db.buildSessionQueue(dailyQuota: 4);
    final first = s1.fresh.first.id;

    await db.saveSrs(first, Fsrs.apply(null, Fsrs.ratingFuzzy));
    await db.logRating(first, Fsrs.ratingFuzzy);
    // 经典式「模糊 -> 当天再来一遍」：同一个词今天再答两次
    await db.saveSrs(
        first, Fsrs.apply(await db.getSrs(first), Fsrs.ratingKnow));
    await db.logRating(first, Fsrs.ratingKnow);
    await db.saveSrs(
        first, Fsrs.apply(await db.getSrs(first), Fsrs.ratingKnow));
    await db.logRating(first, Fsrs.ratingKnow);

    expect(await db.todayNewCount(), 1, reason: '今日新学词数只有 1（显示用）');
    expect(await db.todayLogCount(), 3, reason: '作答 3 次（只作对账）');
    expect(await db.todayAnsweredWords(), 1, reason: '额度只扣 1 张');

    final rows = await db.db.then((d) => d.query('study_log',
        columns: ['id'],
        where: 'card_id = ?',
        whereArgs: [first],
        orderBy: 'id ASC'));
    final logIds = [for (final r in rows) r['id'] as int];
    expect(logIds, hasLength(3));

    // 撤掉后两次（还剩一次）：这张卡仍然「碰过」，额度一分不退
    await db.deleteLog(logIds.last);
    await db.deleteLog(logIds[1]);
    expect(await db.todayLogCount(), 1);
    expect(await db.todayAnsweredWords(), 1, reason: '撤重复作答不退额度');
    final s2 = await db.buildSessionQueue(dailyQuota: 4);
    expect(s2.remaining, 3, reason: '4 - 1 = 3；旧口径这里只会剩 1 张');
    expect(s2.fresh.length, 3);

    // 撤掉最后一次（学习页撤销首答时连 srs 一起删，见 `_undoLast`）：整张退回来
    await db.deleteLog(logIds.first);
    await db.deleteSrs(first);
    expect(await db.todayAnsweredWords(), 0);
    expect(await db.todayNewCount(), 0);
    expect((await db.buildSessionQueue(dailyQuota: 4)).remaining, 4);

    await db.close();
  });

  test('统计页「今日新学」与学习页「新词」同口径（都按 first_seen）', () async {
    final db = await seed(3);

    // 今天学一个词，再按经典式「当天再来一遍」答一次 —— reps 变成 2
    await learn(db, 'w1');
    final s = (await db.getSrs('w1'))!;
    await db.saveSrs('w1', Fsrs.apply(s, Fsrs.ratingFuzzy));
    await db.logRating('w1', Fsrs.ratingFuzzy);
    expect((await db.getSrs('w1'))!.reps, 2);

    // 旧判据是 `card_id IN (SELECT card_id FROM srs WHERE reps <= 1)`，
    // reps 变成 2 之后这个词就漏掉了，统计页会显示「今日新学 0」而学习页
    // 显示「新词 1/20」——两个数对不上。新判据走 first_seen，不受 reps 影响。
    expect(await db.todayNewCount(), 1);
    expect((await db.todayStats())['new'], 1, reason: '统计页与学习页必须是同一个数');

    // ⚠️ 2026-09-20 起 `review` 是**词数**（当天过过的去重词数 − 新学），
    // 不再是作答条数：今天只过过 w1 这一个词，而它正是今天新学的，
    // 所以 复习 = 1 − 1 = 0。这个「去重词数」同时就是额度的扣减依据。
    expect((await db.todayStats())['review'], 0,
        reason: '复习 = 当天过过的词数(1) − 新学(1)');
    expect(await db.todayLogCount(), 2, reason: '作答 2 次（只作对账，不扣额度）');
    expect(await db.todayAnsweredWords(), 1, reason: '扣额度的是这 1 张');

    await db.close();
  });

  test('附着词并入宿主卡：复习进度搬到宿主，不凭空消失', () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'aku',
        'word': 'aku',
        'tier': 'core',
        'rank': 1,
        'zh': '我',
        'enabled': 1,
        'favorite': 0
      },
      {
        'id': 'kamu',
        'word': 'kamu',
        'tier': 'core',
        'rank': 2,
        'zh': '你',
        'enabled': 1,
        'favorite': 0
      },
    ]);
    await db.setDataVersion(kDataVersion);

    // 老库里 ku 学过、aku 没学过（词表里已经没有 ku 这一行了，
    // 但 srs 行还在 —— 这正是需要搬的场景）
    final s = Fsrs.apply(null, Fsrs.ratingKnow)..stability = 12.0;
    await db.saveSrs('ku', s);
    await db.logRating('ku', Fsrs.ratingKnow);
    await db.planWord(['ku']);

    final moved = await db.remapMergedCards();
    expect(moved, 1);
    expect(await db.getSrs('ku'), isNull, reason: '旧卡的 srs 行要删掉');
    final host = await db.getSrs('aku');
    expect(host, isNotNull, reason: '进度必须搬到宿主卡');
    expect(host!.stability, 12.0);
    expect(await db.isPlanned('aku'), isTrue, reason: '置顶标记也要搬');
    expect(await db.isPlanned('ku'), isFalse);

    // 两边都有进度时保留**更保守**的一条：合并是数据整理，
    // 不该让用户「被动变熟练」。
    final newer = Fsrs.apply(null, Fsrs.ratingKnow)..stability = 40.0;
    await db.saveSrs('kamu', newer);
    final older = Fsrs.apply(null, Fsrs.ratingKnow)..stability = 3.0;
    await db.saveSrs('mu', older);
    await db.remapMergedCards();
    expect((await db.getSrs('kamu'))!.stability, 3.0,
        reason: '取 stability 更小（更保守）的那条');

    // 2026-09-18 新增的两条「KBBI 坏字形重复条目」（`blocklist.json` 剔除 + 这里搬进度）：
    // `pasaгan`（г 是西里尔字母 U+0433）/ `pengᥙndian`（ᥙ 是傣文字母 U+1959）——
    // 坏字形**看不见**，抄错一个码位就静默失效，所以逐字钉在这里。
    await db.upsertWords([
      {
        'id': 'pasaran',
        'word': 'pasaran',
        'tier': 't4',
        'rank': 9,
        'zh': '市场；市面',
        'enabled': 1,
        'favorite': 0
      },
    ]);
    final bad = Fsrs.apply(null, Fsrs.ratingKnow)..stability = 7.0;
    await db.saveSrs('pasa\u0433an', bad);
    await db.remapMergedCards();
    expect((await db.getSrs('pasaran'))?.stability, 7.0,
        reason: '坏字形条目 pasaгan 的进度要搬到正确拼写的 pasaran 上');
    expect(await db.getSrs('pasa\u0433an'), isNull);

    // 幂等：再跑一次没有旧卡可搬
    expect(await db.remapMergedCards(), 0);

    await db.close();
  });

  test('用户操作路径：额度设成 0 后一张都不排', () async {
    // 用户报「b4 在设置今日仅复习时还是会和原来一样」。
    // 真实原因是组队列抛了异常（clitics 那个 bug）→ 学习页保留旧队列不变，
    // 于是改额度看起来没生效。这里按真实调用顺序走一遍：
    // AppState.setQuota(0) → 用 app.dailyQuota 组队列。
    // ⚠️ 3.0 起「额度 0」的含义变了：不再是「只复习不学新词」，而是
    // **今天一张都不排**（复习也占额度）。界面上的文案也跟着改成「今天不学」。
    final db = await seed(30);
    final app = AppState(db);
    await app.init();

    await app.setQuota(20);
    final before = await db.buildSessionQueue(dailyQuota: app.dailyQuota);
    expect(before.fresh.length, 20, reason: '额度 20 应放出 20 个新词');

    await app.setQuota(0);
    final after = await db.buildSessionQueue(dailyQuota: app.dailyQuota);
    expect(after.fresh, isEmpty, reason: '额度 0 不放新词');
    expect(after.due, isEmpty, reason: '额度 0 也不放复习');
    expect(after.pool, 30, reason: '库里确实还有生词，只是额度不放');

    // 设成 0 之后 queueRevision 必须动过，否则学习页不会重排队列
    expect(app.queueRevision, greaterThan(0));

    await db.close();
  });

  test('学习步骤（方案A）：仅再记(Again)回队，吃力(Hard)与认识(Good)直接毕业不回队', () {
    final fresh = Fsrs.apply(null, Fsrs.ratingKnow); // 先建一张新卡的状态

    // 新卡点再记 -> learning，要回队
    final forgetNew = Fsrs.apply(null, Fsrs.ratingForget);
    expect(forgetNew.state, FsrsState.learning);
    expect(StudyScreen.needsRequeue(forgetNew), isTrue,
        reason: '再记的卡必须回来，否则「再记」没有任何效果');

    // 新卡点吃力 -> 方案A直接毕业进复习（S0(Hard)=1.29d），避免回队二次吹大 S
    final fuzzyNew = Fsrs.apply(null, Fsrs.ratingFuzzy);
    expect(fuzzyNew.state, FsrsState.review);
    expect(StudyScreen.needsRequeue(fuzzyNew), isFalse);

    // 新卡点认识 -> 直接毕业进复习，本次会话不再出现
    expect(fresh.state, FsrsState.review);
    expect(StudyScreen.needsRequeue(fresh), isFalse, reason: '认识的卡本次会话就该过关');

    // 复习中的卡点困难 -> relearning，也要回队
    final lapsed = Fsrs.apply(fresh, Fsrs.ratingForget);
    expect(lapsed.state, FsrsState.relearning);
    expect(StudyScreen.needsRequeue(lapsed), isTrue);

    // 复习中的卡点认识 -> 留在 review，不回队
    final ok = Fsrs.apply(fresh, Fsrs.ratingKnow);
    expect(ok.state, FsrsState.review);
    expect(StudyScreen.needsRequeue(ok), isFalse);
  });

  test('音频扩展名互转：格式迁移后老版本还有声音', () {
    // v2.5.0 把全库音频 mp3 -> Ogg-Opus。老用户的库里存的是 `.mp3` 路径，
    // 数据版本升级会重导修正；重导没触发时靠这条兜底，
    // 否则现象是「整库点了没声音」——很难从用户描述里定位。
    expect(AudioService.swapAudioExt('edge/ardi/id-makan.mp3'),
        'edge/ardi/id-makan.ogg');
    expect(AudioService.swapAudioExt('edge/ardi/id-makan.ogg'),
        'edge/ardi/id-makan.mp3');
    expect(AudioService.swapAudioExt('edge/ardi/id-makan.MP3'),
        'edge/ardi/id-makan.ogg',
        reason: '大小写不敏感');
    // 真人录音是 wav，没有对应的替代格式 -> 不瞎猜
    expect(AudioService.swapAudioExt('wiktionary/LL-x.wav'), isNull);
    expect(AudioService.swapAudioExt(''), isNull);
  });

  test('记忆强度：按 FSRS 稳定天数推，不发明新评分', () async {
    // 没有 srs 行 -> 未学（0 天，画灰圈）
    expect(MemoryStrength.of(stability: null, reps: null).days, 0);
    expect(
        MemoryStrength.of(stability: null, reps: null).band, MemoryBand.none);
    expect(MemoryStrength.of(stability: 0, reps: 0).band, MemoryBand.none);
    // 当天刚学：不到 1 天
    expect(MemoryStrength.of(stability: 0.4, reps: 1).band, MemoryBand.fresh);
    // 档位就是同类记忆 App统计用的那几档天数
    expect(MemoryStrength.of(stability: 5, reps: 2).band, MemoryBand.fair);
    expect(MemoryStrength.of(stability: 7, reps: 4).band, MemoryBand.good);
    expect(MemoryStrength.of(stability: 150, reps: 8).band, MemoryBand.solid);
    expect(
        MemoryStrength.of(stability: 400, reps: 20).band, MemoryBand.mastered);

    // 批量查询：一次取回，且覆盖不同稳定天数
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'a',
        'word': 'a',
        'tier': 'core',
        'rank': 1,
        'zh': '甲',
        'enabled': 1,
        'favorite': 0
      },
      {
        'id': 'b',
        'word': 'b',
        'tier': 'core',
        'rank': 2,
        'zh': '乙',
        'enabled': 1,
        'favorite': 0
      },
      {
        'id': 'c',
        'word': 'c',
        'tier': 'core',
        'rank': 3,
        'zh': '丙',
        'enabled': 1,
        'favorite': 0
      },
    ]);
    await db.setDataVersion(kDataVersion);
    // 新卡点「认识」直接毕业进复习；S=400 天 -> 深绿满圈
    await db.saveSrs('a', Fsrs.apply(null, Fsrs.ratingKnow)..stability = 400);
    // 新卡点「模糊」按 FSRS 会留在**学习步骤**，稳定性很低 -> 红圈
    await db.saveSrs('b', Fsrs.apply(null, Fsrs.ratingFuzzy)..stability = 0.5);

    final lv = await db.srsLevels(['a', 'b', 'c']);
    expect(lv.length, 2, reason: 'c 没学过，不该出现在结果里');
    expect(
        MemoryStrength.of(stability: lv['a']!.stability, reps: lv['a']!.reps)
            .band,
        MemoryBand.mastered);
    expect(
        MemoryStrength.of(stability: lv['b']!.stability, reps: lv['b']!.reps)
            .band,
        MemoryBand.fresh);

    // 空入参不炸
    expect(await db.srsLevels([]), isEmpty);

    await db.close();
  });

  test('双向搜索：印尼语词形 / 中文 / 例句，且通配符被转义', () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'tembok',
        'word': 'témbok',
        'tier': 'core',
        'rank': 1,
        'zh': '墙壁',
        'enabled': 1,
        'favorite': 0
      },
      {
        'id': 'makan',
        'word': 'makan',
        'tier': 'core',
        'rank': 2,
        'zh': '吃',
        'enabled': 1,
        'favorite': 0,
        'examples': 'i=Aku makan nasi.=我吃米饭。'
      },
      {
        'id': 'makanan',
        'word': 'makanan',
        'tier': 'core',
        'rank': 3,
        'zh': '食物',
        'enabled': 1,
        'favorite': 0
      },
      {
        'id': 'mati',
        'word': 'mati',
        'tier': 'core',
        'rank': 4,
        'zh': '死；熄灭',
        'enabled': 0,
        'favorite': 0
      }, // 已移出，不该被搜到
    ]);
    await db.setDataVersion(kDataVersion);

    // 1. 印尼语：ASCII 输入命中带 é 的词，大写也命中
    expect((await db.searchAll('tembok')).map((w) => w.id), contains('tembok'));
    expect((await db.searchAll('Témbok')).map((w) => w.id), contains('tembok'));

    // 2. 相关度：精确匹配排在前面（makan 要排在 makanan 之前）
    final r = await db.searchAll('makan');
    expect(r.first.id, 'makan', reason: '主键精确匹配必须排第一');
    expect(r.map((w) => w.id), containsAll(['makan', 'makanan']));

    // 3. 中文释义
    expect((await db.searchAll('墙壁')).map((w) => w.id), ['tembok']);
    expect((await db.searchAll('食物')).map((w) => w.id), ['makanan']);

    // 4. 例句
    expect((await db.searchAll('nasi')).map((w) => w.id), ['makan']);

    // 5. 多关键词取交集：只沾一个的不算
    expect((await db.searchAll('makan nasi')).map((w) => w.id), ['makan']);

    // 6. 已移出的词不出现
    expect(await db.searchAll('mati'), isEmpty);

    // 7. LIKE 通配符必须被转义：搜 % 不能命中全库，搜 _ 不能命中任意单字
    expect(await db.searchAll('%'), isEmpty, reason: '% 是 LIKE 通配符，不转义会命中全库');
    expect(await db.searchAll('_'), isEmpty, reason: '_ 匹配任意单字');
    expect(await db.searchAll('a%b'), isEmpty);

    // 8. 空查询返回空，不返回全库
    expect(await db.searchAll('   '), isEmpty);

    await db.close();
  });

  test('总体回忆率 / 中位稳定性：没数据时返回 null，不假装成满分', () async {
    final db = await seed(2);

    // 一次都没学过：老的 overallRecallRate() 返回 1.0，统计页会画出
    // 「实际回忆率 100%」的假横线，还会在概况里显示 100%
    expect(await db.overallRecallRate(), isNull);
    expect(await db.medianStability(), isNull);

    // 只建 FSRS 状态（供中位稳定性用），不记日志——记了就会多算一次作答
    await db.saveSrs('w1', Fsrs.apply(null, Fsrs.ratingKnow));
    await db.logRating('w1', Fsrs.ratingForget); // 唯一一条作答，且答错
    expect(await db.overallRecallRate(), 0.0);
    expect(await db.medianStability(), isNotNull);
    expect(await db.medianStability(), greaterThan(0));

    await db.close();
  });

  test('学习目标是**优先**不是排他：本卡组打头，额度还有剩就带其它卡组', () async {
    await databaseFactory.deleteDatabase(inMemoryDatabasePath);
    final db = AppDb(dbPath: inMemoryDatabasePath);
    await db.upsertWords([
      {
        'id': 'c1',
        'word': 'c1',
        'tier': 'core',
        'rank': 1,
        'zh': '甲',
        'enabled': 1,
        'favorite': 0,
        'topics': '餐饮食物'
      },
      {
        'id': 'c2',
        'word': 'c2',
        'tier': 'core',
        'rank': 2,
        'zh': '乙',
        'enabled': 1,
        'favorite': 0,
        'topics': '餐饮食物'
      },
      {
        'id': 't1',
        'word': 't1',
        'tier': 'core',
        'rank': 3,
        'zh': '丙',
        'enabled': 1,
        'favorite': 0,
        'topics': '交通出行'
      },
    ]);
    await db.setDataVersion(kDataVersion);
    // 只把餐饮食物的两个词「加入记忆」；t1 属于另一个卡组、也没加入
    await db.planWord(['c1', 'c2']);

    const food = {
      'topicsAny': ['餐饮食物']
    };
    final s = await db.buildSessionQueue(dailyQuota: 5, filter: food);
    expect(s.fresh.map((w) => w.id).toSet(), {'c1', 'c2'},
        reason: 't1 没加入记忆 → 任何范围的队列都取不到它（成员闸与卡组无关）');
    expect(s.pool, 2);

    // 全库范围下池子也只有 2：口径是**全库**，但没加入的词不算
    expect((await db.buildSessionQueue(dailyQuota: 5)).pool, 2,
        reason: '「已加入记忆」这道闸与词库范围是**且**的关系');

    // 把另一个卡组的 t1 也加入记忆 —— 用户 2026-09-20：「学习目标指的是出现
    // 多余额度时**优先**添加该卡组的词，不是说除了这个卡组以外不能学其它的，
    // 如果这个卡组没词可选了再跳转学其它卡组的词」。
    await db.planWord(['t1']);
    final s2 = await db.buildSessionQueue(dailyQuota: 5, filter: food);
    expect(s2.fresh.map((w) => w.id).toList(), ['c1', 'c2', 't1'],
        reason: '本卡组的 c1/c2 打头，剩下的额度接着发其它卡组的 t1');
    expect(s2.pool, 3, reason: '池子按**全库**算：它决定完成页说「全清完了」还是「还有生词没排上」');

    // 额度只够 2 张时，两张都给本卡组（t1 排不进来 → 明天再学）
    final s3 = await db.buildSessionQueue(dailyQuota: 2, filter: food);
    expect(s3.fresh.map((w) => w.id).toList(), ['c1', 'c2'],
        reason: '优先 = 本卡组先占额度');

    await db.close();
  });

  /// 用户 2026-09-19：「每次加入记忆的卡片都得用户手动加……现在的那 3 万加入
  /// 记忆完全不是用户操作的」。`plan` 从「置顶表」升格成**成员表**：
  /// 队列只取有 plan 行（或已有 srs 行 = 早就学过）的词。
  test('没加入记忆的卡不进队列；加入后出现；移出后消失', () async {
    final db = await seed(4, enroll: false);

    final empty = await db.buildSessionQueue(dailyQuota: 10);
    expect(empty.fresh, isEmpty, reason: '一个都没加入，队列必须是空的');
    expect(empty.pool, 0, reason: '池子也不能算上没加入的');
    expect(empty.due, isEmpty);

    await db.planWord(['w2', 'w3']);
    final q = await db.buildSessionQueue(dailyQuota: 10);
    expect(q.fresh.map((w) => w.id).toSet(), {'w2', 'w3'});
    expect(q.pool, 2);

    // 移出记忆：plan 删掉，且词本身置 enabled=0（unenroll 的两步）
    await db.unenroll(['w2']);
    final q2 = await db.buildSessionQueue(dailyQuota: 10);
    expect(q2.fresh.map((w) => w.id).toSet(), {'w3'});
    expect(q2.pool, 1);

    // 只有 srs 行、没有 plan 行的词算「已在记忆里」（老用户升级的兼容路径：
    // 他们学过的词当年是被系统自动排进来的，不该因为没 plan 就消失）
    await db.planWord(['w1']);
    await learn(db, 'w1');
    await db.unplanWords(['w1']);
    expect(await db.getSrs('w1'), isNotNull);
    expect(await db.isPlanned('w1'), isFalse);
    expect(await db.bookProgress(null).then((p) => p.total), 2,
        reason: 'w1（有 srs）+ w3（有 plan）都算在记忆里，w2/w4 不算');

    await db.close();
  });

  /// done 页的四态判定走的是 `studyStopOf`——**生产代码本身**，不是抄一份表达式
  /// （那个函数自己的文档写了为什么）。四态对应界面上的四句标题 + 三种按钮。
  ///
  /// 2026-09-22 起它收的是 `TodayPlan`（`todayPlanOf` 是同一份算式的纯函数版）：
  /// 判据从「此刻到期 + 池子」改成「今天这笔账还欠不欠」，所以下面每个场景都用
  /// `todayPlanOf` 构造——测试与界面走同一条算术。
  test('额度用尽 / 再学一组 / 全部完成：三种停止态', () async {
    final db = await seed(4);
    for (final w in (await db.buildSessionQueue(dailyQuota: 2)).fresh) {
      await learn(db, w.id);
    }

    var plan = await db.todayPlan(dailyQuota: 2);
    expect(plan.finished, 2);
    expect(plan.poolLeft, 2, reason: '还有 2 个已加入未学的词，只是额度不给');
    expect(studyStopOf(plan), StudyStop.quotaOut,
        reason: '该显示「今日卡量已用完」，按钮是「修改卡量」');

    // 库里没有生词、也没有到期 -> 是「今日任务已全部完成！」，不是「额度用完」
    for (final w in (await db.buildSessionQueue(dailyQuota: 99)).fresh) {
      await learn(db, w.id);
    }
    plan = await db.todayPlan(dailyQuota: 2);
    expect(plan.poolLeft, 0);
    expect(studyStopOf(plan), StudyStop.nothingToLearn,
        reason: '该显示「今日任务已全部完成！」，按钮是「去词库选词」');

    // 把 w1 弄成到期：额度还剩余额 -> 「这一组学完了」+「再学一组」
    final past = DateTime.now().subtract(const Duration(hours: 1));
    final w1 = (await db.getSrs('w1'))!..due = past;
    await db.saveSrs('w1', w1);
    final s = await db.buildSessionQueue(dailyQuota: 99);
    expect(s.due, hasLength(1), reason: '额度有余额时到期复习排得进来');
    plan = await db.todayPlan(dailyQuota: 99);
    // w1 也是今天学的（`learn()`），所以它今天欠的那一次落在 `newPending`：
    expect(plan.newPending, 1, reason: '今天欠着一张（今天学过、又被弄成到期）');
    expect(studyStopOf(plan), StudyStop.moreGroup);

    await db.close();
  });

  /// 纯函数边界：额度 0 压过一切；被单组上限（500）夹住时是「再学一组」而不是
  /// 「额度用完」——这两条分不清，done 页就会把「你还有 600 张没清」说成
  /// 「今天到此为止」。
  test('studyStopOf 的边界：额度 0 与单组上限', () {
    /// 今天这笔账的一个场景（只写关心的字段，其余按「什么都没发生」）。
    TodayPlan p({
      int quota = 20,
      int newDone = 0,
      int reviewDone = 0,
      int newPending = 0,
      int reviewPending = 0,
      int reviewBacklog = 0,
      int poolLeft = 0,
    }) =>
        todayPlanOf(
            quota: quota,
            newDone: newDone,
            reviewDone: reviewDone,
            newPending: newPending,
            reviewPending: reviewPending,
            reviewBacklog: reviewBacklog,
            poolLeft: poolLeft);

    expect(studyStopOf(p(quota: 0, reviewBacklog: 99, poolLeft: 99)),
        StudyStop.zero);
    expect(studyStopOf(p(quota: 0, reviewDone: 30, reviewPending: 0)),
        StudyStop.zero,
        reason: '设 0 之后哪怕今天已经学过，也还是「今天不排卡」');
    expect(studyStopOf(p(quota: 9999, reviewBacklog: 600)), StudyStop.moreGroup,
        reason: '额度还剩 9499，只是这一组被 500 张夹住了');
    expect(studyStopOf(p(quota: 500, reviewDone: 500, reviewBacklog: 600)),
        StudyStop.quotaOut,
        reason: '额度真用完了才是 quotaOut');
    expect(studyStopOf(p(quota: 20, reviewDone: 20, newDone: 0)),
        StudyStop.nothingToLearn,
        reason: '额度用完但**没东西可排**：不该再催用户改额度');

    // ---- 2026-09-22 新增：这次报的 bug 的钉子 ----
    //
    // 用户报「复习着复习着就说没有到期复习了」。旧判据 `dueAll + poolLeft == 0`
    // 里的 `dueAll` 是**此刻到期**，于是「答了困难、卡被排到 +10 分钟」
    // （= reviewPending）和「今天晚些才到点的卡」都不在其中 ⇒ 明明还欠着，
    // 却落进 nothingToLearn，完成页写「今天没有到期复习」。
    expect(studyStopOf(p(reviewPending: 5)), StudyStop.moreGroup,
        reason: '答了「困难」的卡还在 10 分钟步长里 —— 还欠着，不许说「过完了」');
    expect(studyStopOf(p(newPending: 3, newDone: 0)), StudyStop.moreGroup,
        reason: '今天新学、点了困难回队的卡同理（newPending）');
    expect(studyStopOf(p(reviewBacklog: 1)), StudyStop.moreGroup,
        reason: '今天之内到期的卡（哪怕此刻还没到点）也算欠账');
    expect(studyStopOf(p(poolLeft: 1, newDone: 0)), StudyStop.moreGroup,
        reason: '池子里还有已加入未学的词 —— 不是 nothingToLearn');
  });

  /// 实施单 B-7：3000 张到期卡——队列只存 id，不一次性读整行；窗口取卡可分批。
  test('3000 张到期卡：id 队列顺序正确，分批取卡不炸 IN 参数上限', () async {
    final db = await seed(3000);
    final base = DateTime.now().subtract(const Duration(days: 2));
    for (var i = 1; i <= 3000; i++) {
      await learn(db, 'w$i');
      // due 严格递增：w1 欠得最久，应排最前
      final s = (await db.getSrs('w$i'))!..due = base.add(Duration(seconds: i));
      await db.saveSrs('w$i', s);
    }
    // ⚠️ `learn()` 会写一条**今天**的 study_log，而额度闸门是
    //    `todayAnsweredWords()`（今天碰过的**张数**）⇒ 3000 张全算「今天碰过」，
    //    `dailyQuota: 50` 时 remaining = 50−3000 < 0，队列**必然空**。
    //    这不是 B 块的 bug（id 队列本身没问题），是把作答记录挪到两天前，
    //    让「今天」是一张都没碰过的干净一天，才测得到「额度夹得住」。
    final d = await db.db;
    await d.rawUpdate('UPDATE study_log SET ts = ?',
        [base.millisecondsSinceEpoch]);
    final q = await db.buildSessionQueueIds(dailyQuota: 9999);
    expect(q.due, hasLength(3000));
    expect(q.due.first, 'w1');
    expect(q.due.last, 'w3000');
    expect(q.fresh, isEmpty);

    // 额度夹得住
    final q50 = await db.buildSessionQueueIds(dailyQuota: 50);
    expect(q50.due, hasLength(50));
    expect(q50.due.first, 'w1');

    // 窗口取卡：30 张一批，保持传入顺序
    final win = await db.wordsByIds(q.due.sublist(100, 130));
    expect(win.map((c) => c.id).toList(), q.due.sublist(100, 130));
    // 分批版取全量不炸
    expect(await db.wordsByIdsChunked(q.due), hasLength(3000));

    await db.close();
  });
}
