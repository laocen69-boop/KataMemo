/// 词库（经典式「选词」+ 卡组长期记忆目标）
///
/// 结构像文件夹：大类 → 子类 → 单词列表。
///
/// 与 v3 的差别：
///   1. 每个词库显示**学习进度**（在记忆 X/全部、已学 Y、待复习 Z、按当前额度
///      预计还要几天），可以直接「设为学习目标」——一个词库就是一个卡组，
///      一个长期记忆目标。
///   2. 单词列表支持**选词**：长按进入多选 → 加入记忆 / 移出记忆，
///      另有「全选本库 / 清空本库」（作用在全量筛选结果上，不只是已加载的那一页）。
///   3. 发音图标统一成绿色喇叭，**点击即发音**（旧版按音频来源分成紫色人声
///      和灰色喇叭两种图标，同一列里并存，看着像两种功能）。
///
/// 一个词可以同时属于多个词库（词类库 + 领域库 + 主题库），但学习进度
/// 始终按**词**记——`srs.card_id` 是 `words.id`，换库不会产生第二份进度。
library;

import 'dart:async'; // 页内提示条的自动消失 Timer（第三十四轮）
import 'dart:math' as m; // 卡组行的圆环要 pi（手画弧，见 _BookRingPainter）

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/k_colors.dart';
import '../app_state.dart';
import '../atlas/scene_atlas.dart';
import '../db.dart'; // 顶部状态条的 `TodayPlan`（与学习页、底部角标同一份算式）
import '../models.dart';
import '../widgets/memory_ring.dart';
import '../widgets/scene_atlas_view.dart';
import '../widgets/unified_indonesia_map.dart';
import '../widgets/kata_coach_tour.dart';
import '../widgets/quota_dialog.dart';
import '../widgets/speak_button.dart';
import '../widgets/swipe_reveal_row.dart';
import '../widgets/target_actions.dart';
import '../widgets/word_list_actions.dart';
import '../widgets/word_search.dart';
import '../widgets/word_tile.dart';
import 'dict_screen.dart';
import 'scan_screen.dart'; // 左上角相机：拍照抓词（2026-10-27，与搜索页同一入口）
import 'search_screen.dart'; // 顶部搜索卡点击进入的独立搜索页（第十二轮）
import 'study_screen.dart' show studyStopOf, StudyStop; // 按钮状态与完成页同一判据
import 'my_words_screen.dart'; // 右上角「我的」——自建词 ＋ 词单（第四十五轮合并为双 Tab）
import 'text_reader_screen.dart';
import 'today_words_screen.dart'; // 状态条三格点开的查看页（第二十一轮）
import 'word_detail_screen.dart';
import 'word_pick_screen.dart'; // 词单「添加单词」（2026-10-19）

part 'select_book_children.dart';
part 'select_word_list_detail.dart';
part 'select_book_row.dart';
part 'select_memory_band.dart';
part 'select_word_list.dart';
part 'select_paging.dart';

/// 一个词库的进度。`bands` = 在记忆的词按**五档**（标熟/熟悉/一般/不熟/未学）
/// 的分布，分段进度条用；五档之和恒等于 `total`。
///
/// ⚠️ 词组卡片那条六段进度条的第六段（**未选** = 可学但没加入记忆）**不在**
/// `bands` 里——它是 `all - total` 这个差额，由 `progressBarCounts` 补上。
typedef BookProgress = ({
  int all,
  int total,
  int started,
  int due,
  MemoryBands bands,
});

/// 还没加载出来 / 这个卡组一个词都没有。和 `kEmptyBands` 同一个道理：
/// 字面量只写一份，加字段时漏一处就是编译错误。
const BookProgress kEmptyTarget = (
  all: 0,
  total: 0,
  started: 0,
  due: 0,
  bands: kEmptyBands,
);

/// 取一批词库的进度。
///
/// 用 `bookProgressBatch` 合成**一条** UNION ALL，而不是逐个 await：
/// 子类页最多 19 个类目，逐个查就是 38 条聚合 SQL（每条都在 16,578 行上
/// LEFT JOIN + COUNT，domainsAny / topicsAny 那两类还用不上索引）——
/// 切进「按词类 / 主题词库」时的掉帧主要来自这里。
Future<Map<String, BookProgress>> loadBookProgress(
    AppState app, List<BookNode> nodes) async {
  final items = [
    for (final b in nodes)
      if (b.clickable) (id: b.id, filter: b.filter), // 容器节点不参与计数
  ];
  return app.db.bookProgressBatch(items);
}

/// 新版词库页白卡的投影（U3，2026-10-17，取值照设计稿 `Main` 的 `--shadow`）。
///
/// 浅色：`0 1px 3px rgba(21,60,45,.08)`；夜间：`0 1px 2px rgba(0,0,0,.45)`。
/// ⚠️ 夜间给的是**压得更紧**的阴影（`shadowOn == false` 时用），不是直接关掉：
///    深色卡片在白底没了阴影就分不出层次，而大 blur 在深底上会糊成一片。
/// 只给词库页的卡片用。
List<BoxShadow> kCardShadow(BuildContext context) => context.k.shadowOn
    ? const [
        BoxShadow(
            color: Color(0x14153C2D), blurRadius: 3, offset: Offset(0, 1)),
      ]
    : const [
        BoxShadow(
            color: Color(0x73000000), blurRadius: 2, offset: Offset(0, 1)),
      ];

/// 分段小标题（第四十一轮）：灰色小字，不抢注意力。
///
/// 提到**顶层**是因为两个页面都要用：词库首页（那 4 段）与子层页（主题词库那 7 组）。
/// 原来它只是 `SelectScreen` 的私有方法，子层页拿不到。
Widget segmentLabel(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 5),
      child: Text(text,
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: context.k.nT2)),
    );

/// 把一列节点按 `group` 分段（第四十一轮）。
///
/// **组序 = 节点在列表里首次出现的顺序**，不写死组名 ——
/// 首页那 4 段（按词频 / 按分类浏览 / …）与主题词库那 7 组（生活起居 / 时间与数量 / …）
/// 是两套完全不同的分组，写死就得维护两张表，且数据侧一改就漂移。
/// 数据侧（`60_books.py`）已经按目标顺序把节点排好了，这里只需按出现顺序归拢。
///
/// ⚠️ `group` 为空串的节点**不丢**：它们自成一段、且**不带标题**（`key == ''`）——
/// 即使数据侧漏归类，最坏也只是「这一段没标题」，绝不会少一行。
List<MapEntry<String, List<BookNode>>> groupBySegment(List<BookNode> nodes) {
  final order = <String>[];
  for (final n in nodes) {
    if (!order.contains(n.group)) order.add(n.group);
  }
  final out = <MapEntry<String, List<BookNode>>>[];
  for (final g in order) {
    final items = nodes.where((b) => b.group == g).toList();
    if (items.isNotEmpty) out.add(MapEntry(g, items));
  }
  return out;
}

/// **整本学完**了吗（第四十一轮，用户提议「给全部学完的词书出一个专门的底色」）。
///
/// 判据两条缺一不可：
///  ① `total >= all` —— 这本**看得见的词**全都加入记忆了（`all` = 列表里可见词数，
///     `total` = 在记忆里的词数，见 [BookProgress]）；
///  ② `bands.newSel == 0` —— 加入记忆的词**都答过题**了（`newSel` = 已加入但
///     `reps` 仍为 0 的那批，见 `MemoryBands` 的定义）。
///
/// ⚠️ 用 `>=` 而不是 `==`：`all` 是「看得见的词数」，正常不会小于 `total`；
///    万一某天 `all` 因筛选口径偏小，`>=` 不会把已学完的判成没学完。
/// ⚠️ `all <= 0`（空卡组 / 容器节点）一律 false —— 空的不算「学完」。
bool isBookFinished(BookProgress? p) {
  if (p == null || p.all <= 0) return false;
  return p.total >= p.all && p.bands.newSel == 0;
}

/// **是否在记忆里**（与 `AppDb.inMemorySql` 逐字同判据）：
/// 条目可学 **且**（有 plan 行 **或** 有 srs 行）。
///
/// `levels` 里有行 = 有 srs（打过卡）；`planned` = 有 plan 行（用户点过 ＋）。
/// 两个条件缺一不可地叠在 `enabled` 上：被「移出记忆」会同时删 plan
/// 并把 enabled 置 0，只判 plan∪srs 的话它看起来仍像还在学。
/// `dropped` 是调用方页面的「刚被移出」名单：行数据里的 `enabled` 是取数
/// 那一刻的旧值，光删 `planned` 判不出移出，列表就会继续给它上颜色。
///
/// ⚠️ 这一判据在本文件曾被三个列表类各抄一份（`_enrolledOf`×3）——
/// 「在记忆里」是全项目最要命的口径，改判据漏一处就整页对不上，所以收敛到这里。
bool wordEnrolled(String id, bool enabled,
        {Set<String> dropped = const {},
        required Set<String> planned,
        required SrsLevelMap levels}) =>
    !dropped.contains(id) &&
    enabled &&
    (planned.contains(id) || levels.containsKey(id));

/// 今日进度条三段权重：`[复习完成, 新学完成, 剩余]`，**三者之和恒为 1000**。
///
/// ⚠️ 2026-10-18 的 bug 就出在这儿：剩余段原来写死 `flex: 1000`，
/// 整条权重变成「已完成 + 1000」⇒ **全部学完也只填到 2/3**，用户报
/// 「就算学完了也填不满」。抽成纯函数，测试直接钉「和 = 1000」这条不变式。
///
/// `total` = `reviewShown + newPlan`（今日排课总量）；超额完成时各自夹到 1.0，
/// 剩余夹到 0（不画负宽度）。
List<int> todayProgressFlex({
  required int reviewDone,
  required int newDone,
  required int total,
}) {
  if (total <= 0) return const [0, 0, 1000];
  final r = (reviewDone / total).clamp(0.0, 1.0);
  final n = (newDone / total).clamp(0.0, 1.0);
  final rf = (r * 1000).round();
  final nf = (n * 1000).round();
  final done = (rf + nf).clamp(0, 1000);
  return [rf, nf, 1000 - done];
}

/// 四格统计条「已选」那一格的百分比文本（**唯一一份算式**，测试直接调它）。
///
/// 整数就不带小数（`100%` / `50%`），带小数才留一位（`42.9%`）；选了词但
/// 比例小到 0.1% 以下时给 `<0.1%`（不装成 0）。
///
/// 为什么不是 `toStringAsFixed(2)`：一格只有屏宽的四分之一（390dp 上约 81dp），
/// 19px 粗体的 `100.00%` 七个字符正好卡在折行边缘，窄一点的屏就折成两行
/// ——用户 2026-09-26 原话「100.00% 会占两行，ui 不行」。同类记忆 App 那边也是整数
/// （`已选 67%`），两位小数本来就没有信息量。
///
/// ⚠️ `total` 可能被 `clamp` 过（词库删词后 plan 里留着旧 id），所以这里
/// 仍然自己夹一次上下界，不假设调用方已经夹好。
String pctLabel(int total, int all) {
  if (all <= 0) return '0%';
  final part = total.clamp(0, all);
  if (part == 0) return '0%';
  // 先四舍五入到「角」，再决定要不要小数点——否则 99.96% 会印成 `100.0%`。
  final tenth = (part / all * 1000).round() / 10;
  if (tenth <= 0) return '<0.1%';
  return tenth == tenth.roundToDouble()
      ? '${tenth.toStringAsFixed(0)}%'
      : '${tenth.toStringAsFixed(1)}%';
}

class SelectScreen extends StatefulWidget {
  /// 切回「词库」Tab 时递增，用来刷新进度（IndexedStack 不会重建页面）
  final ValueNotifier<int>? focusTick;

  /// 「去学习」通道（第六十二轮二修）：HomeShell 传入「切学习 Tab + 刷新队列」。
  /// null（独立使用/测试）时按钮回退到查看页。
  final VoidCallback? onGoStudy;

  /// 是否嵌入「知识库」容器（为 true 时不包外层 Scaffold / AppBar）。
  final bool embedded;

  const SelectScreen({
    super.key,
    this.focusTick,
    this.onGoStudy,
    this.embedded = false,
  });

  @override
  State<SelectScreen> createState() => _SelectScreenState();
}

class _SelectScreenState extends State<SelectScreen> {
  List<BookNode> _books = [];
  Map<String, BookProgress> _prog = {};

  /// 筛选条件（第四十二轮）。
  ///
  /// ⚠️ 键名**必须**与 `AppDb.buildFilter` 里的判断**逐字一致**（`tier` / `wordClass` /
  /// `topicsAny`）—— 发明新键名（比如把主题写成 `topic`）**不会报错**，
  /// 只会静默返回 0 词，是最难查的一类 bug。
  ///
  /// 本版**只用这三轴**（都有现成 SQL 支持）。「学习状态」（没学过/学过/已加入）
  /// **这一版不做** —— 它要 JOIN `srs`/`plan`，而 `wordsByFilter` 只查 `words` 表，
  /// 动它就得改 SQL 并与 `60_books.match` 同步，风险与收益不成比例。
  /// 本页当前生效的筛选条件（第四十二轮）：轴名 → 选中值集合。
  /// 面板里改的是副本 `draft`，点「查看」才写回这里（写回后入口按钮
  /// 变绿并显示「筛选 N」、重开面板从这份条件起步）。
  /// ⚠️ 第四十四轮全量检测修的 P1：原先**没有任何地方写回**——字段、
  /// 绿态按钮、重开种子三条全是死代码，按钮永远是灰的「筛选」。
  final Map<String, Set<String>> _filters = {};

  /// 已选条件总数（入口按钮显示「筛选 3」）。
  int _filterCount() => _filters.values.fold(0, (a, s) => a + s.length);

  // `_wordLists` 状态**已移除**（第四十五轮方案 A）：词单列表现在由
  // `my_words_screen.dart` 的 `WordListsTab` 自己加载（它有自己的刷新时机），
  // 本页不再需要。留着会变成「赋了值但没人读」的未使用字段。

  /// 面板里的选中状态 → `buildFilter` 认识的查询 Map。
  /// 空集合**不写进结果**（等价于「不筛这个轴」，少一段无意义的 WHERE）。
  Map<String, dynamic>? filtersToQuery(Map<String, Set<String>> f) {
    final out = <String, dynamic>{};
    for (final e in f.entries) {
      if (e.value.isNotEmpty) out[e.key] = e.value.toList();
    }
    return out.isEmpty ? null : out;
  }

  bool _loading = true;

  /// 顶部任务状态条要的那组数 —— **与学习页顶栏、底部红色角标同一份算式**
  /// （`AppDb.todayPlan`，见 `db.dart` 的 `TodayPlan`）。
  ///
  /// v3.0.1 之前这里各写一半：`复习 = dueCount()`（此刻到期）、
  /// `新学 = todayNewCount()`（今天开学），于是词库页说「复习 12」而学习页角标说 5、
  /// 顶栏说 3/12 —— 同一个「今天」在三个地方三个数。用户 2026-09-20 那句
  /// 「数字一直变来变去」里就包括这一处。
  TodayPlan _plan = todayPlanOf(
      quota: 0,
      newDone: 0,
      reviewDone: 0,
      newPending: 0,
      reviewPending: 0,
      reviewBacklog: 0,
      poolLeft: 0);

  /// 「额度比今日已学还小」时，绿色段要按**先学的那几张**上色（用户 2026-10-18：
  /// 「颜色就取先学的那几个单词的数据」）。这里存那几张里复习 / 新学各多少张。
  /// `_firstCompFor` 记它是按哪个额度算的——额度变了要重查（`_load()` 里做）。
  ({int review, int newCount}) _firstComp = (review: 0, newCount: 0);
  int _firstCompFor = -1;

  /// **学习目标卡组**的进度（「已选单词」卡的分段条 + 图例）。
  ///
  /// ⚠️ 存的是整个 `BookProgress` 而不是只有 `bands`：条子必须和下面那本卡组
  /// 那条**同分母**（六段 = 五段记忆状态 ＋ 「未选」= `all - total`）。
  /// 以前只存 `bands` ⇒ 卡上画五段（分母 = 已选词数）、卡组画六段（分母 = 整本
  /// 词数），同一个卡组在两处给出两根长短完全不同的条子（用户 2026-09-21 报的
  /// 「上方选中目标的记忆进度条与下方的具体卡组进度条不一致」就是这个）。
  BookProgress _target = kEmptyTarget;

  // ---------------- U3（2026-10-17）新版词库页：滚动与吸顶条 ----------------

  /// 首页列表的滚动控制器。
  /// ⚠️ 别和文件后半段 `_MemoryBandScreenState._scroll` 混——那是另一页的分页控制器。
  final ScrollController _homeScroll = ScrollController();

  /// 当前被左滑展开的行（页面级唯一，2026-10-18）。
  String? _swipeOpenId;
  void _closeSwipe() {
    if (_swipeOpenId != null) setState(() => _swipeOpenId = null);
  }

  /// 吸顶条当前该不该显示。用 `ValueNotifier` 而不是 `setState`：滚动时每帧都会
  /// 回调 listener，setState 会把 3 万词的首页整棵重建；这里只有布尔值变化才重建
  /// 那一小条（`ValueListenableBuilder`）。
  final ValueNotifier<bool> _stickyOn = ValueNotifier<bool>(false);

  /// 合成卡与列表视口的定位锚点。
  final GlobalKey _syntheticCardKey = GlobalKey();
  final GlobalKey _homeListKey = GlobalKey();

  /// 合成卡底边相对列表顶部的偏移（= 列表滚到这里吸顶条出现）。
  /// 初始给 `infinity`：量到之前永不显示，避免首帧闪一下。
  double _stickyThreshold = double.infinity;
  bool _measureQueued = false;

  /// 排版后量一次「合成卡底边距列表顶部多远」。
  ///
  /// 为什么不直接比全局坐标：滚动后卡片会跑出视口，`localToGlobal` 里已经含了滚动量，
  /// 量出来的值每帧都变。加上当前 offset 换算回「列表坐标系」后它是一个不变量，
  /// 于是滚动回调里只做一次比较即可，不用每帧再取 RenderBox。
  void _scheduleStickyMeasure() {
    if (_measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      _measureStickyThreshold();
    });
  }

  void _measureStickyThreshold() {
    if (!mounted) return;
    final card = _syntheticCardKey.currentContext?.findRenderObject();
    final list = _homeListKey.currentContext?.findRenderObject();
    if (card is! RenderBox || list is! RenderBox) return;
    if (!card.hasSize || !list.hasSize) return;
    final cardBottom = card.localToGlobal(Offset(0, card.size.height)).dy;
    final listTop = list.localToGlobal(Offset.zero).dy;
    final offset = _homeScroll.hasClients ? _homeScroll.offset : 0.0;
    _stickyThreshold = cardBottom - listTop + offset;
    _onHomeScroll(); // 量完立刻按当前 offset 校正一次（横竖屏切换时条子要能立刻消失）
  }

  void _onHomeScroll() {
    if (!_homeScroll.hasClients) return;
    final on = _homeScroll.offset > _stickyThreshold;
    if (on != _stickyOn.value) _stickyOn.value = on;
  }

  @override
  void initState() {
    super.initState();
    widget.focusTick?.addListener(_load);
    _homeScroll.addListener(_onHomeScroll);
    _load();
  }

  @override
  void dispose() {
    widget.focusTick?.removeListener(_load);
    _homeScroll.removeListener(_onHomeScroll);
    _homeScroll.dispose();
    _stickyOn.dispose();
    super.dispose();
  }

  /// 额度在本页**之外**被改过时补一次重算（2026-10-18）。
  ///
  /// 本页的数字（`_plan`）是 `_load()` 那一刻的快照；额度可以在设置页、
  /// 学习页完成页、或本页的额度弹窗里改。只靠 `context.select` 订阅额度
  /// 只会「重建」不会「重查」，条子和数字就停在旧额度上——用户报的
  /// 「进度条不跟着我自己设的额度变」就是它。
  ///
  /// 判据用 `_plan.quota`（快照时用的额度）和当前 `_quota` 比。
  /// `_reloadQueued` 防重入：一帧只排一次，避免 `setState → build → 再排` 死循环。
  bool _reloadQueued = false;
  void _syncQuota() {
    if (_loading || _reloadQueued || _plan.quota == _quota) return;
    _reloadQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reloadQueued = false;
      if (mounted) _load();
    });
  }

  /// 换学习范围（= 取消学习目标）之后**必须**重查：本页 build 出来的那些数
  /// （`_target` / `_plan` / `_prog`）都是 `_load()` 时缓存的，`setBook` 只换状态、
  /// 不触发查询。少这一步就是「卡头写着全部词汇、条子还是上一个卡组的」。
  Future<void> _cancelTarget() async {
    final app = context.read<AppState>();
    // 2026-10-18：取消目标必须二次确认（行内左滑、首页菜单、横幅共用这一条）。
    final changed = await requestClearTarget(context, app);
    if (changed && mounted) await _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final books = await app.repo.loadBooks();
    final roots = books.where((b) => b.parent == null).toList();
    // 顶栏状态条的 `_load` 可能由 `_syncQuota` 的 post-frame 续跑触发；
    // 测试 teardown 会先关库，此时再查就是 `database_closed`。
    if (!mounted || app.db.isClosed) return;
    // 顶部状态条：与学习页顶栏/底部角标同一个 `todayPlan`（一份算式，别在这里
    // 各取一半）。
    final quotaNow = app.dailyQuota;
    final Map<String, BookProgress> prog;
    final TodayPlan plan;
    final ({int review, int newCount}) firstComp;
    final ({
      int all,
      int total,
      int started,
      int due,
      MemoryBands bands
    }) target;
    final bool hasEnrolled;
    try {
      prog = await loadBookProgress(app, roots);
      if (!mounted || app.db.isClosed) return;
      plan = await app.db.todayPlan(dailyQuota: app.dailyQuota);
      // 额度被调得比「今天已学」还小时，条子的绿色段要按**先学的那几张**的构成
      // 上色（用户 2026-10-18：「颜色就取先学的那几个单词的数据」）。
      // 只在超额时才多查这一条 SQL；正常情况直接给 0、用 plan 里的计数。
      firstComp = plan.finished > quotaNow
          ? await app.db.todayFirstComposition(quotaNow)
          : (review: 0, newCount: 0);
      // 「已选单词」卡的进度。⚠️ 带**学习目标卡组**的 filter（用户 2026-09-19：
      // 「词库已选单词显示的是选择作为学习目标的卡组的数据」）——以前写死全库，
      // 所以无论选哪个卡组，卡上都挂着三万多词、整条红。
      // 五档数只有 `bookProgress` / `bookProgressBatch` 一个出口（第二十七轮删掉了
      // 重复的 `memoryBands`）；它还多给一个 `all`（整本卡组在列表里看得见的词数），
      // 条子的第六段「未选」= `all - total` 要靠它，才能和下面那本卡组的六段条
      // 同分母、逐段等长。
      target = await app.db.bookProgress(app.bookFilter);
      hasEnrolled = await app.db.hasEnrolledCards();
    } on Exception {
      // `_syncQuota` 的 post-frame 续跑可能在测试 teardown 关库之后才落到查询上，
      // 这时直接放弃这次刷新；库没关的错误照旧抛。
      if (app.db.isClosed) return;
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      _books = books;
      _prog = prog;
      _plan = plan;
      _firstComp = firstComp;
      _firstCompFor = quotaNow;
      _target = target;
      _hasEnrolled = hasEnrolled;
      _loading = false;
    });
  }

  /// 全库有没有「在记忆里」的卡（不受学习目标卡组限制，`_target` 是按目标算的）。
  bool _hasEnrolled = true;

  /// 今日待作答为 0 时那句话（2026-10-23 模拟器复查：新用户第一次打开，
  /// 合成卡上写着「今日已完成」——和学习页同一个毛病）。
  /// 今天真学过才叫「已完成」；一张都没加入过 =「还没选词」；
  /// 有词但今天没排上 =「今天没有任务」。
  String get _noTaskLabel =>
      _plan.finished > 0 ? '今日已完成' : (_hasEnrolled ? '今天没有任务' : '还没选词');

  /// 订阅收窄：本页只依赖「当前词库」「每日额度」「记忆模式」三个值。
  ///
  /// 原先是 `context.watch<AppState>()`，于是任何一次 notifyListeners
  /// （背词时点「加入记忆」也会）都从这里一路重建到列表整树。
  /// 用 getter 而不是 build 里的局部变量：`_bookList` / `_progressStrip`
  /// 这些辅助方法也要用这两个值。
  String? get _bookId => context.select<AppState, String?>((a) => a.book?.id);
  int get _quota => context.select<AppState, int>((a) => a.dailyQuota);

  /// 记忆模式**也必须订阅**。用户 2026-09-20：「点击能切换了但是 gui 没切换」
  /// —— 原因是这里只订阅了上面两个值，点卡片切 `studyMode` 时本页不重建；
  /// 状态确实变了（SnackBar 也提示了），但卡片上的「印中 / 中印」和说明文字
  /// 全停在旧值。`context.read` 不会建立订阅，所以必须走 `select`。
  String get _studyMode => context.select<AppState, String>((a) => a.studyMode);

  /// 引导条**也必须订阅**（第四十四轮全量检测修的 P2）：`markOnboardSeen()`
  /// 是 `notifyListeners` 的，但本页只 `context.read` 它 ⇒ 点 ✕ /「去看看」
  /// 当场毫无反应，要等下一次无关重建（切 Tab / 下拉刷新）条子才消失。
  bool get _onboardSeen => context.select<AppState, bool>((a) => a.onboardSeen);
  bool get _swipeTipOff =>
      context.select<AppState, bool>((a) => a.swipeTipDismissed);

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>(); // 动作用，不订阅
    // 额度变了 → 本页的 `_plan` 快照过期，补一次重算（见 `_syncQuota`）。
    _syncQuota();
    // 吸顶条量位置：每次 build 后排一次帧回调（量的是 RenderBox，很轻）；
    // 字体缩放 / 横竖屏变化都会触发重建 ⇒ 自动重量，不用另挂监听。
    _scheduleStickyMeasure();
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              // 搜索卡与合成卡在列表里，跟着内容一起滚走；滚远了出现吸顶紧凑条。
              Expanded(
                child: Stack(
                  children: [
                    RefreshIndicator(
                      backgroundColor: context.k.surface,
                      onRefresh: _load,
                      child: _bookList(app),
                    ),
                    // 吸顶紧凑条（U3 A5）：叠在列表上，不占列表布局。
                    // ⚠️ 隐藏时**不进 widget 树**（不是 Opacity(0)）——否则
                    //    「去学习」「印尼-中」这些文本会多出一份，
                    //    `findsOneWidget` 的旧断言当场红。
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _stickyOn,
                        builder: (_, on, __) =>
                            on ? _stickyBar(app) : const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
    if (widget.embedded) {
      return ColoredBox(color: context.k.bg, child: body);
    }
    return Scaffold(
      // 底色：带绿调浅灰（衬托白卡）。
      backgroundColor: context.k.bg,
      appBar: AppBar(
        // 2026-10-18 统一：底色 / 发丝底边 / 56 行高 / 关滚动染色全部由
        // main.dart 的 AppBarTheme 提供，四个主页面（词库/语法/统计/我的）共用。
        // 2026-10-27 用户：「词库左上角也加一个相机」——与搜索页顶栏同一个入口，
        // 复用 ScanScreen（拍照 → OCR → 勾选加入记忆 / 未收录建卡）。
        leading: IconButton(
          icon: Icon(
              kIsWeb ? Icons.text_snippet_outlined : Icons.photo_camera_outlined,
              size: 22,
              color: context.k.t2),
          tooltip: kIsWeb ? '粘贴文本抓词' : '拍照抓词',
          // 拍照抓词里可能直接「加入记忆」；本页不订阅 AppState（避免整树重建），
          // 所以返回时主动重取一次，进度/已选数字才不会停在旧值。
          onPressed: () async {
            await Navigator.push(
                context, MaterialPageRoute(builder: (_) => const ScanScreen()));
            if (mounted) await _load();
          },
        ),
        title: const Text('词库'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          // 「我的收藏」（原「我的词库」，2026-09-23 用户点名：**代替右上角那三个点**）——
          // 自己建单词/词组、加进记忆、占额度。原来 ⋮ 里的「刷新」并入这一页
          // 自己的 RefreshIndicator（列表下拉即刷新）。
          //
          // ⚠️ 第五十六轮换了图标与语义（用户：「这个设计又丑又不好用」）：
          //    原来书堆图标 + tooltip「我的词库」——「我的」这个信息既没在图标上
          //    也没在可见文字上，用户点之前根本不知道这是自己存的东西。
          //    现在换 `bookmark_border`（收藏语义，与「收藏」直觉对齐），
          //    tooltip 叫「我的收藏」，点进去那页标题也是「我的收藏」——
          //    三处对齐，不再各叫各的。
          // 第六十二轮七修（用户）：图标 → 「自建卡片」四字——快速知道功能。
          IconButton(
            key: const ValueKey('library-dict'),
            icon: Icon(Icons.menu_book_outlined,
                size: 21, color: context.k.t2),
            tooltip: '本地词典',
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const DictScreen())),
          ),
          TextButton(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const MyScreen())),
            child: Text('自建卡片',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: context.k.deep)),
          ),
        ],
      ),
      body: body,
    );
  }

  /// 搜索白卡（U3 A3，照设计稿 `Main`）：48px、圆角 16、白底轻投影 —— 搜索是这页的主角入口。
  /// 筛选收成**卡内右侧**小胶囊（不再独立灰块，与设计稿一致）。
  /// ⚠️ 测试环境缺 ink_sparkle 着色器 ⇒ 全部 `GestureDetector`，不用 InkWell。
  /// [padded]：放进 `_bookList` 的 ListView 时传 false —— 列表自己已有左右 12，
  /// 这里再写一遍会变成 24（与卡片对不齐）。
  Widget _searchRow({bool padded = true}) => Padding(
        padding: padded
            ? const EdgeInsets.fromLTRB(12, 8, 12, 8)
            : const EdgeInsets.only(top: 8, bottom: 8),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: context.k.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: kCardShadow(context),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const SearchScreen()))
                      .then((_) {
                    if (mounted) _load();
                  }),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 14, right: 8),
                    child: Row(
                      children: [
                        Icon(Icons.search, size: 20, color: context.k.t3),
                        const SizedBox(width: 10),
                        Text('搜单词 / 词库',
                            style:
                                TextStyle(fontSize: 15, color: context.k.t3)),
                      ],
                    ),
                  ),
                ),
              ),
              _filterButton(),
            ],
          ),
        ),
      );

  /// 筛选胶囊（U3 A3：32 高、圆角 12、底 `alt`、13/w500 `t2`）。无筛选 = 灰 chip；
  /// 有筛选 = 绿底 + 条数（沿用旧的可辨识约定——否则用户看不出筛选还生效着）。
  /// ⚠️ `GestureDetector` 不用 `InkWell` —— 测试环境缺 `ink_sparkle.frag`。
  Widget _filterButton() {
    final n = _filterCount();
    final on = n > 0;
    return GestureDetector(
      onTap: _openFilterSheet,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 32,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? context.k.catTint : context.k.alt,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(on ? '筛选 $n' : '筛选',
            style: TextStyle(
                fontSize: 13,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                color: on ? context.k.catDeep : context.k.t2)),
      ),
    );
  }

  /// 面板里的一枚 chip（第四十二轮）。与第 39 轮排序面板同一套视觉。
  ///
  /// ⚠️ `GestureDetector` 不用 `InkWell`（测试环境缺 `ink_sparkle.frag`）。
  Widget _filterChip(String label, bool on, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: on ? context.k.catTint : null,
          border: Border.all(
            color: on ? context.k.catMid : context.k.g300,
            width: 0.5,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12.5,
                color: on ? context.k.catDeep : context.k.g700)),
      ),
    );
  }

  /// 筛选面板（第四十二轮）：底部弹出、多轴 chip 可叠加，**实时报命中数**。
  ///
  /// 四条纪律：
  ///  ① 选中态与第 39 轮排序面板**同一套视觉**（绿底 `#EAF3DE` + `#3B6D11` 边），
  ///     不让用户学第二套交互；
  ///  ② 结果页**直接复用 `WordListScreen`**（选词 / 加入记忆 / 排序 / 分页全都现成）；
  ///  ③ 面板里改的是**副本 `draft`**，点「查看」才写回 `_filters` —— 中途划走不影响页面；
  ///  ④ 命中数用 `countByFilter`（与列表**同一套口径**，见那边的注释）。
  ///
  /// ⚠️ 本版不做防抖：每次点 chip 立即查一次 COUNT。表 32,637 行、条件走索引，
  ///    单次毫秒级；若实测连点有卡顿，再补 `Timer` 防抖（已在 `docs/16` 记一笔）。
  Future<void> _openFilterSheet() async {
    final app = context.read<AppState>();
    final draft = <String, Set<String>>{
      for (final e in _filters.entries) e.key: {...e.value},
    };
    var hits = await app.db.countByFilter(filtersToQuery(draft));
    if (!mounted) return;

    // 主题轴从词库树现取（57 个场景，顺序 = 第 41 轮排好的 7 组顺序）
    final topics = [
      for (final b in _books)
        if (b.parent == 'top') MapEntry(b.name, b.name),
    ];

    const tierItems = [
      MapEntry('t1', '最高频'),
      MapEntry('t2', '高频'),
      MapEntry('t3', '中高频'),
      MapEntry('t4', '中频'),
      MapEntry('t5', '常用'),
      MapEntry('t6', '较少用'),
      MapEntry('t7', '低频'),
    ];
    const classItems = [
      MapEntry('n', '名词'),
      MapEntry('v', '动词'),
      MapEntry('a', '形容词'),
      MapEntry('adv', '副词'),
      MapEntry('num', '数词'),
      MapEntry('pron', '代词'),
      MapEntry('prep', '介词'),
      MapEntry('conj', '连词'),
      MapEntry('interj', '感叹词'),
      MapEntry('part', '助词'),
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.k.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (ctx) {
        Widget section(
            String title, String key, List<MapEntry<String, String>> items) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 7),
                child: Text(title,
                    style: TextStyle(fontSize: 11.5, color: context.k.nT2)),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final it in items)
                    _filterChip(
                      it.value,
                      draft[key]?.contains(it.key) ?? false,
                      () async {
                        final sel = draft.putIfAbsent(key, () => <String>{});
                        if (!sel.remove(it.key)) sel.add(it.key);
                        if (draft[key]!.isEmpty) draft.remove(key);
                        // 先同步刷新选中态（不能等查询回来才变绿，会有延迟感）；
                        // 空回调 = 只触发重建，`setState` 本身就会 markNeedsBuild。
                        _safeSheetSet(() {});
                        final n =
                            await app.db.countByFilter(filtersToQuery(draft));
                        _safeSheetSet(() => hits = n);
                      },
                    ),
                ],
              ),
            ],
          );
        }

        return StatefulBuilder(
          builder: (ctx, setSheet) {
            _sheetSet = setSheet;
            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.78),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 9, 14, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 30,
                          height: 3,
                          decoration: BoxDecoration(
                              color: context.k.g300,
                              borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      section('词频', 'tier', tierItems),
                      section('词性', 'wordClass', classItems),
                      if (topics.isNotEmpty)
                        section('主题（可多选）', 'topicsAny', topics),
                      const Divider(height: 20, thickness: 0.5),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$hits 词',
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500)),
                                Text(
                                  _filterSummary(draft) ?? '未选条件（等于全部词汇）',
                                  style: TextStyle(
                                      fontSize: 11, color: context.k.nFaint2),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () async {
                              draft.clear();
                              _safeSheetSet(() {});
                              final n = await app.db
                                  .countByFilter(filtersToQuery(draft));
                              _safeSheetSet(() => hits = n);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 9),
                              decoration: BoxDecoration(
                                  border: Border.all(
                                      color: context.k.g300, width: 0.5),
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Text('重置',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          // 「存为词单」（第四十三轮）：把当前筛选结果存成一个
                          // 待学清单，以后可以反复打开、不用每次重勾条件。
                          GestureDetector(
                            onTap: () async {
                              final q = filtersToQuery(draft);
                              if (q == null) return;
                              final name = await _askWordListName(
                                  _filterSummary(draft) ?? '我的词单');
                              if (name == null || name.trim().isEmpty) return;
                              // ⚠️ `ctx`（面板的 BuildContext）跨了问名弹窗的
                              //    async gap ⇒ 用它自己的 `mounted` 守卫
                              //    （`BuildContext.mounted` 是 Flutter 3.7+ 的
                              //    框架 API，与 Dart SDK 版本无关——第四十四轮
                              //    验证第四十~四十三轮时抓到的 error 级 lint）。
                              //    面板已关就什么都不做。
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              // 上限 5000：词单是"待学清单"，超大词单没意义；
                              // 也避免一次塞进几万 id 让 ids_json 过大。
                              final ws =
                                  await app.db.wordsByFilter(q, limit: 5000);
                              await app.db.saveWordList(
                                  name.trim(), [for (final w in ws) w.id]);
                              if (!mounted) return;
                              // 截断/覆盖都不再静默（第四十四轮全量检测修的 P2）：
                              // 面板上写着「查看这 16,000 词」、存完显示 5,000，
                              // 用户会以为丢了一半；同名覆盖也一样要说明白。
                              //（根页的反馈走 SnackBar——与本类其它提示一致；
                              //  WordListScreen 里才是页内提示条。）
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(
                                      duration: const Duration(seconds: 3),
                                      content: Text(hits > ws.length
                                          ? '已存为词单「${name.trim()}」（命中 $hits 词，'
                                              '词单最多存 5000，已按当前顺序取前 5000）'
                                          : '已存为词单「${name.trim()}」'
                                              '（同名词单会被覆盖）')));
                              await _load();
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                  border: Border.all(
                                      color: context.k.g300, width: 0.5),
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Text('存为词单',
                                  style: TextStyle(fontSize: 12.5)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              final q = filtersToQuery(draft);
                              // 写回页面级筛选状态（纪律 ③ 的后半句——
                              // 第四十四轮补上的缺失实现）：无论选没选条件
                              // 都以面板当前状态为准（重置后查看 = 清空页面筛选）。
                              // 写回后按钮变绿显示「筛选 N」、重开面板以此为种子。
                              setState(() {
                                _filters
                                  ..clear()
                                  ..addEntries([
                                    for (final e in draft.entries)
                                      MapEntry(e.key, {...e.value}),
                                  ]);
                              });
                              Navigator.pop(ctx);
                              if (q == null) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => WordListScreen(
                                    book: BookNode(
                                      id: 'filter',
                                      name: '筛选结果',
                                      count: hits,
                                      filter: q,
                                      desc: '组合筛选',
                                    ),
                                  ),
                                ),
                              );
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 9),
                              decoration: BoxDecoration(
                                  color: context.k.catMid,
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text('查看这 $hits 词',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.white,
                                      fontWeight: FontWeight.w500)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// 把已选条件回读成人话（底部那行小字），让用户不用回忆自己勾了什么。
  String? _filterSummary(Map<String, Set<String>> f) {
    if (f.isEmpty) return null;
    const labelOf = {
      't1': '最高频',
      't2': '高频',
      't3': '中高频',
      't4': '中频',
      't5': '常用',
      't6': '较少用',
      't7': '低频',
      'n': '名词',
      'v': '动词',
      'a': '形容词',
      'adv': '副词',
      'num': '数词',
      'pron': '代词',
      'prep': '介词',
      'conj': '连词',
      'interj': '感叹词',
      'part': '助词',
    };
    final parts = <String>[];
    for (final e in f.entries) {
      parts.add(e.value.map((v) => labelOf[v] ?? v).join('/'));
    }
    return parts.join(' · ');
  }

  /// 筛选面板用：`StatefulBuilder` 的 setter 只在 builder 里拿得到，先存字段。
  void Function(VoidCallback)? _sheetSet;

  /// 安全触发面板重建。
  ///
  /// 面板已关闭时 `StatefulBuilder` 的 setState 会抛异常（用户快速划走面板时很常见），
  /// 这里吞掉 —— 不该因为「用户手快」就红屏。
  ///
  /// ⚠️ 用 try/catch 而**不是** `ctx.mounted`：后者要 Dart 3.7+，
  ///    而本项目 `environment: sdk: ^3.5.0`。
  void _safeSheetSet(VoidCallback fn) {
    try {
      _sheetSet?.call(fn);
    } catch (_) {
      // 面板已销毁 —— 忽略
    }
  }

  /// ① 搜索卡：**点击进入独立搜索页**（照同类记忆 App：白底圆角 + 放大镜 + 灰字提示）。
  ///
  /// 用户 2026-09-23：「把单词和卡组词书分开，制作一个专门的搜索界面
  /// （词库点最上方的主搜索栏自动进入）」⇒ 这张卡从「就地输入」改成**入口**，
  /// 搜索逻辑整页搬去 `screens/search_screen.dart`（本页那份随之删掉，
  /// 留着就是死代码，而项目要求 `analyze` 0 issue）。
  /// 今日进度合成卡（U3 A4，2026-10-17，照设计稿 `Main` 重做）：
  ///   · 左上：**待作答张数**大数字 34px（Key `status-left`，点 → 待作答查看页）
  ///   · 右上：记忆方向胶囊（Key `mode-card`，点 → 切换方向）
  ///   · 中：8px 双色进度（复习完成 `brand` / 新学完成 `catEdge` / 剩余 `ring`）
  ///   · 下：「待复习 N · 待新学 N · 额度 Q ›」12.5px（`status-due`/`status-new`
  ///     照旧进查看页；**「额度 ›」挂 `quota-card`**，点 → 额度对话框）
  ///   · 右：64px 竖按钮「去学习」（同一回调，切学习 Tab）
  ///
  /// ⚠️ 数字一个都不在这里算：`left` / 各待办数 / 进度比例全部来自 `_plan`
  ///    （`AppDb.todayPlan`，项目红线）。
  /// ⚠️ 与旧版的差别是**数据语义对调**：额度数字从左上大数字退回底行小字，
  ///    大数字让给「待作答张数」；`quota-card` 这枚 Key 跟着**行为**走
  ///    （点它仍然是弹额度对话框，测试不用改）。
  /// ⚠️ 全页零暖色；可点元素一律 `GestureDetector`（测试环境缺 ink_sparkle）。
  ///
  /// [padded]：放进 `_bookList` 的 ListView 时传 false（左右 12 由列表统一给）。
  Widget _todayProgressCard(AppState app, {bool padded = true}) {
    final left = _plan.taskLeft;
    final dueLeft = _plan.reviewShown - _plan.reviewDone;
    final newLeft = _plan.newPlan - _plan.newDone;
    // 🎯 分母 = **今日额度**（用户 2026-10-18 拍板：「额度就是用户的任务量」）。
    // 额度 1000 只发 958 张，是**发卡机制**没把额度用满（新词池见底），
    // 不该靠改分母把问题盖住 —— 先把口径钉在额度上，机制另议。
    final quotaNow = app.dailyQuota;
    final over = _plan.finished > quotaNow;
    final total = quotaNow;
    // 今日**实际可发**的张数（= 条子的任务量）。比**额度**少时说明今天没那么多卡，
    // 底下那行会写成「额度 1000 · 今日可学 958」，把差值解释掉。
    final planTotal = _plan.reviewShown + _plan.newPlan;
    // 额度被调得比「今天已学」还小：条子照样按额度铺满，但绿色段的构成
    // 取**先学的那几张**（用户 2026-10-18）。`_firstCompFor` 不是当前额度时
    // （刚改完额度、重查还没回来的那一帧）先退回 plan 的计数，下一帧就对了。
    final compReady = _firstCompFor == quotaNow;
    final rDone = (over && compReady) ? _firstComp.review : _plan.reviewDone;
    final nDone = (over && compReady) ? _firstComp.newCount : _plan.newDone;
    // 双色进度：复习完成段（品牌绿）+ 新学完成段（浅绿），剩余留轨道。
    // 三段权重由 `todayProgressFlex` 统一算（和恒为 1000）——
    // 2026-10-18 修过一次「剩余段写死 flex:1000 ⇒ 全做完只填 2/3」的 bug。
    final flex =
        todayProgressFlex(reviewDone: rDone, newDone: nDone, total: total);
    final rFlex = flex[0];
    final nFlex = flex[1];
    final restFlex = flex[2];

    Widget sep() => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child:
              Text('·', style: TextStyle(fontSize: 12.5, color: context.k.t3)),
        );

    return Padding(
      padding: padded
          ? const EdgeInsets.fromLTRB(12, 2, 12, 8)
          : const EdgeInsets.only(top: 2, bottom: 8),
      child: Container(
        // 吸顶条要量它的底边（见 _measureStickyThreshold）。
        key: _syntheticCardKey,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
        decoration: BoxDecoration(
          color: context.k.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: kCardShadow(context),
        ),
        // IntrinsicHeight：让右侧「去学习」按钮与左侧内容**等高**（Row 的
        // crossAxisAlignment.stretch 在无界高度下会抛错，同 `_statCards`）。
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // 行1：待作答大数字（点 → 查看页）+ 记忆方向胶囊（点 → 切换）
                    Row(
                      children: [
                        GestureDetector(
                          key: const Key('status-left'),
                          onTap: () => _openToday('left'),
                          behavior: HitTestBehavior.opaque,
                          child: left == 0
                              // 全做完时大数字换成「今日已完成」；
                              // 没学过不能说完成（见 [_noTaskLabel]）
                              ? Text(_noTaskLabel,
                                  style: TextStyle(
                                      fontSize: 20,
                                      height: 1.0,
                                      fontWeight: FontWeight.w700,
                                      color: context.k.deep))
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text('$left',
                                        style: TextStyle(
                                            fontSize: 34,
                                            height: 1.0,
                                            fontWeight: FontWeight.w700,
                                            color: context.k.deep,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures()
                                            ])),
                                    const SizedBox(width: 6),
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Text('张待作答',
                                          style: TextStyle(
                                              fontSize: 14,
                                              color: context.k.t2)),
                                    ),
                                  ],
                                ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          key: const Key('mode-card'),
                          onTap: () async {
                            final to =
                                app.studyMode == 'zh2id' ? 'id2zh' : 'zh2id';
                            await app.setStudyMode(to);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                duration: const Duration(milliseconds: 1400),
                                content: Text(to == 'zh2id'
                                    ? '已切到「中印」：看中文想印尼语'
                                    : '已切到「印中」：看印尼语想中文')));
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            height: 26,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: context.k.tint,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Text(_studyMode == 'zh2id' ? '中-印尼' : '印尼-中',
                                style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: context.k.deep)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // 行2：双色进度（复习品牌绿 + 新学浅绿，剩余轨道色）
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        height: 8,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (rFlex > 0)
                              Expanded(
                                  flex: rFlex,
                                  child: ColoredBox(color: context.k.brand)),
                            if (nFlex > 0)
                              Expanded(
                                  flex: nFlex,
                                  child: ColoredBox(color: context.k.catEdge)),
                            if (restFlex > 0)
                              Expanded(
                                  flex: restFlex,
                                  child: ColoredBox(color: context.k.ring)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // 行3：待复习 · 待新学 · 额度 ›
                    // FittedBox：四位数额度 + 三位数待办在窄屏上自动缩字，
                    // 不折行、不吞尾。
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            key: const Key('status-due'),
                            onTap: () => _openToday('due'),
                            behavior: HitTestBehavior.opaque,
                            child: Text('待复习 ${dueLeft < 0 ? 0 : dueLeft}',
                                style: TextStyle(
                                    fontSize: 12.5, color: context.k.t2)),
                          ),
                          sep(),
                          GestureDetector(
                            key: const Key('status-new'),
                            onTap: () => _openToday('new'),
                            behavior: HitTestBehavior.opaque,
                            child: Text('待新学 ${newLeft < 0 ? 0 : newLeft}',
                                style: TextStyle(
                                    fontSize: 12.5, color: context.k.t2)),
                          ),
                          sep(),
                          GestureDetector(
                            key: const Key('quota-card'),
                            onTap: () => showQuotaDialog(context, app),
                            behavior: HitTestBehavior.opaque,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 卡量永远写用户设的那个数；今天真能发的卡比卡量少时
                                // 追加「今日可学 N」——解释为什么条子分母比卡量小。
                                Text(
                                    planTotal < quotaNow
                                        ? '今日卡量 ${app.dailyQuota} · 今日可学 $planTotal'
                                        : '今日卡量 ${app.dailyQuota}',
                                    style: TextStyle(
                                        fontSize: 12.5, color: context.k.t2)),
                                Icon(Icons.chevron_right,
                                    size: 14, color: context.k.t3),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              // 右侧竖按钮：按今天的状态切换「去学习 / 去选词 / 加额度 / 改额度」
              // （见 [_goAction]）。
              Builder(builder: (context) {
                final a = _goAction(app);
                return GestureDetector(
                  key: const Key('status-go'),
                  onTap: a.onTap,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: context.k.brand,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(a.icon, size: 22, color: context.k.onbrand),
                        const SizedBox(height: 4),
                        Text(a.label,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: context.k.onbrand)),
                        if (a.sub != null) ...[
                          const SizedBox(height: 2),
                          Text(a.sub!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 10,
                                  color: context.k.onbrand
                                      .withValues(alpha: 0.85))),
                        ],
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  /// 「去学习」的唯一回调：合成卡与吸顶条共用（HomeShell 传进来时切 Tab，
  /// 独立使用/测试时回退到查看页）。
  VoidCallback get _goStudy => widget.onGoStudy ?? () => _openToday('left');

  /// 合成卡右侧按钮 / 吸顶条按钮**按今天的学习状态切换**（2026-10-23 用户：
  /// 「新用户词库那个去学习有点没有用，能改成去选词吗，然后后续学习中也会随着
  /// 额度和学习情况自动切换」）。判据全部来自 `_plan`（TodayPlan，项目红线）
  /// 和学习页完成页同一个 [studyStopOf]，两页对「今天卡在哪」说的是同一句话：
  ///
  ///   · 还有要作答的（`taskLeft > 0`）或额度有余还能再排（moreGroup）→ **去学习**；
  ///   · 没词可学（新用户 / 加入的词学完了）→ **去选词**，直接打开一个还有词
  ///     没加入的卡组（见 [_pickWordsTarget]），按钮下方小字写卡组名；
  ///   · 额度用完、还有词在等 → **加额度**（小字「还有 N 张」）；
  ///   · 额度是 0 → **改额度**。
  /// ⚠️ 「去选词」只打开卡组，不替用户加词（2026-10-18 红线：新学卡片都得用户自己加）。
  ({IconData icon, String label, String? sub, VoidCallback onTap}) _goAction(
      AppState app) {
    final study = (
      icon: Icons.play_arrow_rounded,
      label: '去学习',
      sub: null as String?,
      onTap: _goStudy,
    );
    if (_plan.taskLeft > 0) return study;
    switch (studyStopOf(_plan)) {
      case StudyStop.moreGroup:
        return study;
      case StudyStop.zero:
        return (
          icon: Icons.tune,
          label: '改卡量',
          sub: '今日为 0',
          onTap: () => showQuotaDialog(context, app),
        );
      case StudyStop.quotaOut:
        final waiting =
            (_plan.reviewPlan - _plan.reviewDone).clamp(0, 1 << 30) +
                _plan.poolLeft;
        return (
          icon: Icons.add_circle_outline,
          label: '加卡量',
          sub: waiting > 0 ? '还有 $waiting 张' : null,
          onTap: () => showQuotaDialog(context, app),
        );
      case StudyStop.nothingToLearn:
        final b = _pickWordsTarget(app);
        return (
          icon: Icons.playlist_add,
          label: '去选词',
          sub: b?.name,
          onTap: b == null ? _goStudy : () => _open(b),
        );
    }
  }

  /// 「去选词」打开哪个卡组：
  ///   ① 设了学习目标、且目标里还有没加入的词 → 学习目标；
  ///   ② 否则「按词频」里**第一个还没全加入**的（最高频 → 高频 → 中高频…，
  ///      和起步引导条「建议先学最高频」同一个顺序）；
  ///   ③ 都加满了 → null（按钮退回「去学习」的行为）。
  BookNode? _pickWordsTarget(AppState app) {
    final target = app.book;
    if (target != null && _target.total < _target.all) return target;
    for (final b in _books) {
      if (b.parent != null || b.group != '按词频' || b.id == 'nofreq') continue;
      final p = _prog[b.id];
      if (p == null || p.total < p.all) return b;
    }
    return null;
  }

  /// 吸顶紧凑条（U3 A5，照设计稿 `Scrolled`）：合成卡滚出屏幕后出现。
  /// 高 48、左右 16、白卡圆角 16、阴影同搜索卡。
  /// ⚠️ 只在 `_stickyOn == true` 时才进 widget 树（见 build 里的 ValueListenableBuilder）。
  Widget _stickyBar(AppState app) {
    final left = _plan.taskLeft;
    final dueLeft = _plan.reviewShown - _plan.reviewDone;
    final newLeft = _plan.newPlan - _plan.newDone;
    return Padding(
      // 顶边不留缝：设计稿 Scrolled 的吸顶条是**贴着标题栏**的；留 6px 时
      // 下面滚动内容的半行字会从缝里露出来（截图发现）。
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Container(
        height: 48,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
        decoration: BoxDecoration(
          color: context.k.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: kCardShadow(context),
        ),
        child: Row(
          children: [
            Text('$left',
                style: TextStyle(
                    fontSize: 20,
                    height: 1.0,
                    fontWeight: FontWeight.w700,
                    color: context.k.deep,
                    fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 6),
            Text('张待作答', style: TextStyle(fontSize: 13, color: context.k.t2)),
            const SizedBox(width: 6),
            // 复习/新学那截用 Expanded + 省略号：四位数时宁可截尾也不能把按钮挤出去
            Expanded(
              child: Text(
                  '· 复习 ${dueLeft < 0 ? 0 : dueLeft} / 新学 ${newLeft < 0 ? 0 : newLeft}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: context.k.t3)),
            ),
            // 与合成卡同一个按钮状态（见 [_goAction]）；吸顶条窄，不放小字
            Builder(builder: (context) {
              final a = _goAction(app);
              return GestureDetector(
                key: const Key('sticky-go'),
                onTap: a.onTap,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: context.k.brand,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(a.icon, size: 13, color: context.k.onbrand),
                      const SizedBox(width: 5),
                      Text(a.label,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.k.onbrand)),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  /// 状态条三格点开的**查看页**（第 21 轮「可以点击进入查看」）。
  ///
  /// 列表与格子上的数**同一份来源**，不在这边另算：
  ///   · 待复习 = [`AppDb.dueCards`]（今天之内到期；切线 `dayEndMs` 与
  ///     `TodayPlan` 同一条）；
  ///   · 待新学 = [`AppDb.newWords`] 取 `newLeft` 个 —— 正是学习页接下来
  ///     要发给你的那些新词（JOIN plan、无 srs、按学习目标优先）；
  ///   · 今日待作答 = 上面两拨合起来（`taskLeft` 的构成）。
  ///
  /// 「计划数」与列表长度不等时（复习被额度夹过、生词池见底）由
  /// [TodayWordsScreen] 底部那行注释说清，不在这边改数、不硬凑。
  Future<void> _openToday(String which) async {
    final app = context.read<AppState>();
    final dueLeft = _plan.reviewShown - _plan.reviewDone;
    final newLeft = _plan.newPlan - _plan.newDone;
    final String title;
    final List<WordCard> rows;
    final int expected;
    switch (which) {
      case 'due':
        title = '待复习';
        rows = await app.db.dueCards();
        expected = dueLeft < 0 ? 0 : dueLeft;
      case 'new':
        title = '待新学';
        expected = newLeft < 0 ? 0 : newLeft;
        rows =
            expected == 0 ? const [] : await app.db.newWords(limit: expected);
      default: // 'left'
        title = '今日待作答';
        final due = await app.db.dueCards();
        final nl = newLeft < 0 ? 0 : newLeft;
        final fresh = nl == 0 ? const [] : await app.db.newWords(limit: nl);
        rows = [...due, ...fresh];
        expected = _plan.taskLeft;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TodayWordsScreen(title: title, rows: rows, expected: expected),
      ),
    );
  }

  Widget _quickToolsStrip() {
    final k = context.k;
    Widget item({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
    }) =>
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: k.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: k.border, width: 0.8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: k.deep),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: k.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    return Row(
      children: [
        item(
          icon: Icons.auto_stories_outlined,
          label: '文章阅读',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TextReaderScreen()),
          ).then((_) {
            if (mounted) _load();
          }),
        ),
        const SizedBox(width: 8),
        item(
          icon: Icons.document_scanner_outlined,
          label: '抓词加卡',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ScanScreen()),
          ).then((_) {
            if (mounted) _load();
          }),
        ),
        const SizedBox(width: 8),
        item(
          icon: Icons.bookmark_border_rounded,
          label: '我的词库',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MyScreen()),
          ).then((_) {
            if (mounted) _load();
          }),
        ),
      ],
    );
  }

  Widget _bookList(AppState app) {
    final roots = _books.where((b) => b.parent == null).toList();
    final segs = _groupRoots(roots);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollStartNotification || n is UserScrollNotification) {
          _closeSwipe();
        }
        return false;
      },
      child: ListView(
        // 挂 controller / GlobalKey：吸顶条要量位置。
        key: _homeListKey,
        controller: _homeScroll,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 84),
        children: [
          // 搜索卡与今日进度卡放进列表最前面，随列表一起滚走
          //（滚下去后只剩吸顶条）。
          CoachAnchor(id: 'core.search', child: _searchRow(padded: false)),
          CoachAnchor(
              id: 'core.today', child: _todayProgressCard(app, padded: false)),
          // 引导条只在「没看过」时渲染；`_onboardSeen` 是 select 订阅，
          // 点 ✕ /「去看看」后本页立刻重建、条子当场消失（不用等别的重建）。
          if (!_onboardSeen) _onboardBar(app),
          // 「当前学习目标」的说明并进「已选单词」卡的胶囊与「取消目标」，
          // 不单占一条横幅。
          const SizedBox(height: 4),
          _memoryCardNew(app),
          const SizedBox(height: 6),
          _quickToolsStrip(),
          const SizedBox(height: 2),
          // 「3×16 绿色竖条 + 16/w600 标题」。
          CoachAnchor(
            id: 'core.books',
            child: Padding(
              padding: const EdgeInsets.only(top: 18, left: 2, right: 2),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 16,
                    decoration: BoxDecoration(
                        color: context.k.brand,
                        borderRadius: BorderRadius.circular(2)),
                  ),
                  const SizedBox(width: 8),
                  Text('全部词库',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: context.k.text)),
                  if (!_swipeTipOff) ...[
                    const Spacer(),
                    // 2026-10-18 用户：提示放在「词库与卡组」右侧，轻量、不占整行。
                    SwipeTargetHint(
                        compact: true, onDismiss: app.dismissSwipeTargetTip),
                  ],
                ],
              ),
            ),
          ),
          // 根节点**按 group 分段**（第四十轮）：用户反馈「文件集和词书混着」——
          // 原来根节点按生成顺序排，文件夹（按词性/主题词库…）与词书
          // （最高频/派生词…）交错出现。现在同类聚成一段 + 一行灰色小标题。
          // U3 B3：新版的同一段放进**同一张圆角卡**（行间 1px 分隔），
          // 组序与数据侧 `60_books.py` 的排法一致，这里不改排序逻辑。
          for (var si = 0; si < segs.length; si++) ...[
            if (segs[si].key.isNotEmpty)
              _segmentLabelNew(segs[si].key, first: si == 0),
            _bookGroupCard(segs[si].value),
          ],
          // 我的词单（第四十三轮）：排在词书列表**末尾** ——
          // 它是用户自己攒的资产、不是内置内容，放内置词书之后层级更清楚。
          // 「我的词单」段**已移除**（第四十五轮方案 A）：它与右上角的「我的词库」
          // 在用户视角功能重叠、入口还不在一个地方 ⇒ 合并成 `MyScreen` 的一个 Tab。
          // 那段代码搬去了 `my_words_screen.dart` 的 `WordListsTab`。
          const SizedBox(height: 12),
          // 页脚只留一行短句，原来的长解释挪进点开的说明里
          // （长句是用户看得懂口径的关键，不能丢）。
          GestureDetector(
            onTap: _showLibraryHelp,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.only(top: 18, left: 2, right: 2),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: context.k.t3),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('词库怎么分？一个词可属于多个库，进度只有一份',
                        style: TextStyle(fontSize: 12.5, color: context.k.t2)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== U3 B（2026-10-17）新版词库页的列表与页脚 ====================

  /// 新版分段小标题：12px `t3`（设计稿 Scrolled 的组标题）。
  /// [first] = 第一段「按词频」：它紧贴「词库与卡组」标题，上边距压到 10；
  /// 其余段上边距 16（B6：各组标题的上边距是 16、下 6）。
  Widget _segmentLabelNew(String text, {bool first = false}) => Padding(
        padding: EdgeInsets.fromLTRB(2, first ? 10 : 16, 2, first ? 4 : 6),
        child: Text(text, style: TextStyle(fontSize: 12, color: context.k.t3)),
      );

  /// 新版的「一段 = 一张圆角卡」：同一组（同一条 group 标题）的所有行放一起，
  /// 行间 1px 发丝线，最后一行没有。
  ///
  /// ⚠️ 外层必须是 `Card`：`select_screen_test.dart` 的 `bookBar()` 用
  ///    `find.ancestor(of: 文本, matching: find.byType(Card))` 找条子所在的卡，
  ///    整组一张 Card 时那个 Card 里只有当前行画条 ⇒ `findsOneWidget` 仍成立。
  Widget _bookGroupCard(List<BookNode> items) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: kCardShadow(context),
      ),
      child: Card(
        margin: EdgeInsets.zero,
        color: context.k.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          // ⚠️ `stretch` 不能省：默认 `center` 给子项**松约束** ⇒ 每一行会缩成内容宽、
          // 再被居中，`Spacer` 吃不到剩余宽度，数量列就跟着名字长短左右漂
          //（2026-10-17 用户报「卡组数字没对齐」的根因）。
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Container(height: 1, color: context.k.line),
              _bookRow(items[i], newStyle: true),
            ],
          ],
        ),
      ),
    );
  }

  /// 一行卡组。新版与经典**共用同一个 `BookRow` 类**（`newStyle` 门住），
  /// 这里只负责把首页需要的数据装配好。
  ///
  /// ⚠️ 新版每行都要进度（36px 圆环画占比）；经典仍只给当前那行 —— 那是
  ///    「上下两根条子同分母」那条回归断言的对象，别顺手统一。
  List<String> _rowBadges(BookNode b) {
    if (b.id == 'top') {
      final kids = _books.where((c) => c.parent == 'top').toList();
      final groups = {
        for (final c in kids)
          if (c.group.isNotEmpty) c.group,
      };
      if (kids.isNotEmpty) {
        return [
          groups.isNotEmpty ? '${groups.length}类·${kids.length}主题' : '${kids.length}主题',
          if (SceneAtlasRegistry.hasAnyTopicAtlas()) '含图解' else '场景分类',
        ];
      }
    }
    if (b.id == 'work_id') return const ['职场精选'];
    if (b.id == 'prop') {
      return SceneAtlasRegistry.hasAtlasForBook(b.id)
          ? const ['含图解']
          : const ['含国情地名'];
    }
    return const [];
  }

  Widget _bookRow(BookNode b, {required bool newStyle}) {
    final row = BookRow(
      book: b,
      isCurrent: _bookId == b.id,
      hasChildren: _books.any((c) => c.parent == b.id),
      progress: newStyle ? _prog[b.id] : (_bookId == b.id ? _prog[b.id] : null),
      // 整本学完 ⇒ 「已学完」小标（第四十一轮）
      finished: isBookFinished(_prog[b.id]),
      onTap: () => _open(b),
      newStyle: newStyle,
      badges: newStyle ? _rowBadges(b) : const [],
    );
    // 2026-10-18：只有具体卡组（filter != null）才支持左滑设目标；
    // 文件夹/卡组集原样返回，不出现动作。
    if (!newStyle || !b.clickable) return row;
    final isTarget = _bookId == b.id;
    return SwipeRevealRow(
      enabled: true,
      open: _swipeOpenId == b.id,
      actionLabel: isTarget ? '取消目标' : '设为学习目标',
      destructive: isTarget,
      actionKey: Key('swipe.action-${b.id}'),
      onOpenChanged: (open) =>
          setState(() => _swipeOpenId = open ? b.id : null),
      onAction: () async {
        _closeSwipe();
        final app = context.read<AppState>();
        if (isTarget) {
          await requestClearTarget(context, app);
        } else {
          await requestSetTarget(context, app, b);
        }
        if (mounted) await _load();
      },
      child: row,
    );
  }

  /// 页脚那句**长解释**（原样保留：它是「一个词可属多库、进度只有一份」
  /// 这个口径的完整说法，新版只是把它收进了点开的说明里）。
  static const String _libHelpLong = '词库分两条轴：按词类/领域/语域/方言/词源的词典式分类，'
      '以及按使用场景编排的「主题词库」。一个词可以同时属于多个词库，'
      '但每个词的记忆进度只有一份——换库学习不会重复计数。';

  /// 新版页脚点开的说明（B5）。
  Future<void> _showLibraryHelp() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('词库怎么分？'),
          content: const Text(_libHelpLong),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
          ],
        ),
      );

  /// 「已选单词」卡的新版（U3 B1，照设计稿 `Main`）。
  ///
  /// **口径一个字没改**：`inMemory` / `all` / `bands` 全部来自 `_target`
  /// （= `bookProgress(app.bookFilter)`），分段条与下面那本卡组同一个分母
  /// （`progressBarCounts`）。变的只是排版：42px 比例环 → 右侧百分比胶囊、
  /// 四组彩字 → 六项圆点图例、辅助行 → 一行「预计还需」。
  ///
  /// ⚠️ 保留的可点入口（旧行为，用户没要求删）：
  ///    · 整张卡 → 学习目标卡组的词表（`selected-words-card`）；
  ///    · 「取消目标」→ 取消学习目标（`_TargetBanner` 在新版不出现，入口在这里）；
  ///    · 图例各项 → 对应档位的词表（标熟/熟悉/一般/不熟/未学）。
  /// ⚠️ 与设计稿的差异：设计稿的图例不可点；这里保留点击是有意的——
  ///    那是用户一直在用的「看某一档词表」入口。
  Widget _memoryCardNew(AppState app) {
    final inMemory = _target.total; // 五段之和 = 已加入记忆的词数
    final unselected = _target.all - inMemory;
    final book = app.book;
    final scope = book?.name ?? '全部词汇';
    final isTarget = _bookId != null && _bookId == book?.id;
    // 六段：与下面那本卡组那条**同一个算式、同一个分母**（红线）。
    final counts = progressBarCounts(_target.bands, unselected);
    final pct = _target.all == 0 ? 0 : (inMemory * 100 / _target.all).round();
    final days = BookCard.estimateDays(_target, _quota);
    final segs = kProgressSegmentsOf(context);

    /// 图例的一枚：8px 圆点 + 12.5px 文案（设计稿 Main 行四）。
    /// 「标熟」为 0 时按 55% 不透明度淡出（沿用旧「0 档淡出」约定）。
    Widget legend(int i, int n) {
      final seg = segs[i];
      final item = Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: seg.color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text('${seg.label} $n',
            style: TextStyle(fontSize: 12.5, color: context.k.t2)),
      ]);
      // 「未选」不是记忆档位（`_openBand` 只有 0..4 五档）⇒ 不可点。
      final onTap = (i < 5 && n > 0) ? () => _openBand(i, n) : null;
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Opacity(opacity: n == 0 ? 0.55 : 1.0, child: item),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: context.k.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: kCardShadow(context),
      ),
      child: GestureDetector(
        key: const Key('selected-words-card'),
        // 整张卡可点 = 「点击查看」→ 学习目标卡组的词表。
        onTap: _openTargetList,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ---- 行一：标题 + 范围 + 学习目标胶囊 + 取消目标 + ⋮ ----
              Row(
                children: [
                  Text('已选单词',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.k.text)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('· $scope',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: context.k.t2)),
                  ),
                  if (isTarget) ...[
                    Container(
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      decoration: BoxDecoration(
                        color: context.k.tint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.flag_outlined,
                              size: 11, color: context.k.deep),
                          const SizedBox(width: 3),
                          Text('学习目标',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.k.deep)),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _cancelTarget(),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        child: Text('取消目标',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: context.k.deep)),
                      ),
                    ),
                  ],
                  // 2026-11-06 用户：「很难找到设为学习目标」——没有目标时，这里原来什么都没有
                  // （⋮ 里也只有「进入词表」），唯一入口是左滑卡组 ⇒ 直接给一个胶囊，点开选卡组。
                  if (!isTarget)
                    GestureDetector(
                      key: const Key('home.pickTarget'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () async {
                        await showTargetPicker(context, app);
                        if (mounted) await _load();
                      },
                      child: Container(
                        height: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: context.k.tint,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.k.brand, width: 0.8),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.flag_outlined,
                              size: 13, color: context.k.deep),
                          const SizedBox(width: 3),
                          Text('设学习目标',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: context.k.deep)),
                        ]),
                      ),
                    ),
                  PopupMenuButton<String>(
                    tooltip: '更多',
                    // 收紧按钮自身的内边距：默认 48×48 会把「已选单词」这一行
                    // 撑到 48 高，设计稿那行只有 20 出头（截图里上方空出一大块）。
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: Icon(Icons.more_vert, size: 20, color: context.k.t3),
                    onSelected: (v) async {
                      if (v == 'open') {
                        _openTargetList();
                        return;
                      }
                      if (v == 'pick') {
                        await showTargetPicker(context, app);
                      } else if (v == 'set' && book != null) {
                        // 走统一入口（替换确认 + 引导面板），别再自己 setBook + 提示条
                        await requestSetTarget(context, app, book);
                      } else if (v == 'cancel') {
                        await _cancelTarget(); // 换范围必重查（第二十七轮判据）
                        return;
                      }
                      if (mounted) await _load();
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'open', child: Text('进入词表')),
                      if (book == null)
                        const PopupMenuItem(
                            value: 'pick', child: Text('选一个学习目标…')),
                      if (book != null)
                        PopupMenuItem(
                            value: isTarget ? 'cancel' : 'set',
                            child: Text(isTarget ? '取消学习目标' : '设为学习目标')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // ---- 行二：大号「已选/全部 词」+ 右侧百分比胶囊 ----
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    // 一段 Text.rich：大数字只是样式，**文本内容仍是
                    // 「4/6 词」一整串**——测试用 `textContaining('4/6 词')` 找它，
                    // 拆成两个 Text 就找不到了。
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: '$inMemory',
                            style: TextStyle(
                                fontSize: 26,
                                height: 1.0,
                                fontWeight: FontWeight.w700,
                                color: context.k.text,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                        TextSpan(
                            text: '/${_target.all} 词',
                            style:
                                TextStyle(fontSize: 13, color: context.k.t2)),
                      ]),
                    ),
                  ),
                  Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.k.tint,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text('$pct%',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: context.k.deep)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // ---- 行三：六段条（高度/圆角照设计稿；颜色仍走共用色板）----
              MemorySegmentBar(counts: counts, height: 10, radius: 5),
              const SizedBox(height: 10),
              // ---- 行四：六项图例；一张词都没加入时换成引导语 ----
              if (inMemory == 0)
                Text('还没有加入记忆的单词：点进下面的词库，点底部「顺选」一键挑满今日卡量，或点行首圆圈勾选',
                    style: TextStyle(fontSize: 12, color: context.k.t3))
              else
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < 6; i++) legend(i, counts[i]),
                  ],
                ),
              // ---- 行五：「预计还需 N 天完成」（口径照旧，没剩生词时不出现）----
              if (days != null) ...[
                const SizedBox(height: 8),
                Text('预计还需 $days 天完成',
                    style: TextStyle(fontSize: 12, color: context.k.t3)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 问词单名字（第四十三轮）。默认值给「筛选条件摘要」，
  /// 用户直接回车就行，不用每次自己起名。
  ///
  /// 返回 null = 用户取消。
  Future<String?> _askWordListName(String suggested) async {
    final ctl = TextEditingController(text: suggested);
    ctl.selection =
        TextSelection(baseOffset: 0, extentOffset: suggested.length);
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('存为词单'),
          content: TextField(
            controller: ctl,
            autofocus: true,
            maxLength: 30,
            decoration: InputDecoration(
              hintText: '给这个词单起个名字',
              hintStyle: TextStyle(color: ctx.k.faint),
              counterText: '',
            ),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, ctl.text),
                child: const Text('保存')),
          ],
        ),
      );
    } finally {
      // 第四十四轮全量检测补的：本页会反复存词单，控制器不 dispose 就一路累积。
      ctl.dispose();
    }
  }

  // `_wordListRow` / `_confirmDeleteWordList` **已移除**（第四十五轮方案 A）：
  // 它们随首页那段「我的词单」一起搬去了 `my_words_screen.dart` 的 `WordListsTab`。
  // ⚠️ 但 `WordListDetailScreen` 这个**顶层类留在本文件** —— Tab 那边 import 本文件用它。

  /// 新手引导条（第四十三轮）：只给**第一次打开词库页**的人看。
  ///
  /// 三条纪律：
  ///  ① **只出现一次** —— 判据来自 `AppState.onboardSeen`（meta `onboard_seen`，
  ///     在 `init()` 里读一次；⚠️ **不在 build 里查库**，列表每次重建都查会掉帧）；
  ///  ② 给的是**具体可执行的下一步**（「从最高频 396 词开始」），不是空泛欢迎语 ——
  ///     面对 32,637 词的词库，「从哪开始」是新用户唯一的真问题；
  ///  ③ 点「去看看」或 × **都算看过**，之后永不再出现。
  ///
  /// 为什么推荐「最高频」而不是全库或某个主题：它词数适中（396）、全是最常用的词，
  /// 学完立刻能用上 —— 是"投入产出比最高"的起点。
  Widget _onboardBar(AppState app) {
    if (app.onboardSeen) return const SizedBox.shrink();
    final t1s = _books.where((b) => b.id == 't1');
    if (t1s.isEmpty) return const SizedBox.shrink();
    final t1 = t1s.first;
    return Padding(
      // ⚠️ 只给上下边距：外层 `_bookList` 的 ListView 已有 fromLTRB(12, 8, 12, 24)，
      //    这里再写左右 12 会变成 24，和其它卡片对不齐。
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: context.k.catTint2,
          border: Border.all(color: context.k.catTint, width: 0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(children: [
          Expanded(
            child: Text(
              '不知道从哪开始？建议先学「${t1.name}」（${t1.count} 词），全是最常用的词',
              style: TextStyle(fontSize: 11.5, color: context.k.catDeep),
            ),
          ),
          GestureDetector(
            onTap: () async {
              await app.markOnboardSeen();
              if (!mounted) return;
              // push 的 Future 要接住（unawaited_futures 是 error 级，
              // 第四十四轮验证第四十~四十三轮时抓到）
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => WordListScreen(book: t1)));
              if (mounted) await _load();
            },
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text('去看看 ›',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: context.k.catMid,
                      fontWeight: FontWeight.w500)),
            ),
          ),
          GestureDetector(
            onTap: () => app.markOnboardSeen(),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text('✕',
                  style: TextStyle(fontSize: 11, color: context.k.nFaint2)),
            ),
          ),
        ]),
      ),
    );
  }

  /// 根节点分段（第四十轮）：按 `BookNode.group` 把根节点聚成四段，
  /// 段序固定 = 数据侧 `60_books.py` 里 `_GROUP_OF` 的顺序
  /// （按词频 → 按分类浏览 → 按构词与来源 → 其他）。
  ///
  /// ⚠️ 用 `MapEntry` 而不是 record：项目里还没用过 record 语法，少引入一种写法。
  /// ⚠️ 没有 `group` 的节点（老 books.json、或数据侧未来新增但漏归类的）**不丢**：
  ///    统一收进最后一段且**不带标题** —— 即使数据侧漏归类，最坏也只是「没分段」，
  ///    不会凭空少一行。
  List<MapEntry<String, List<BookNode>>> _groupRoots(List<BookNode> roots) {
    const order = ['按词频', '按分类浏览', '按构词与来源', '其他'];
    final out = <MapEntry<String, List<BookNode>>>[];
    for (final g in order) {
      final items = roots.where((b) => b.group == g).toList();
      if (items.isNotEmpty) out.add(MapEntry(g, items));
    }
    final rest = roots.where((b) => !order.contains(b.group)).toList();
    if (rest.isNotEmpty) out.add(MapEntry('', rest));
    return out;
  }

  // `_sectionLabel` 已删除（第四十一轮）：子层页也要用同一套小标题，
  // 于是提成顶层函数 `segmentLabel`（本文件第 80 行附近）。
  // 留一个私有副本会变成第二份实现，改样式时只改一处就是漂移源。

  /// 整张卡与 ⋮「进入词表」共用的跳转：学习目标卡组的词表（没目标 = 全部词汇）。
  void _openTargetList() {
    final book = context.read<AppState>().book;
    Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => WordListScreen(
              book: book ?? const BookNode(id: 'all', name: '全部词汇', count: 0))),
    ).then((_) => _load());
  }

  void _openBand(int band, int n) {
    final app = context.read<AppState>();
    Navigator.push(
      context,
      MaterialPageRoute(
        // ⚠️ 必须带上学习目标 filter：「已选单词」卡上那五档数就是按它算的
        // （`bookProgress(app.bookFilter)` 的 `bands`），点进来的词表如果不带，
        // 标题写着 12 词、列表里却躺着全库的几百个——数字与列表对不上。
        builder: (_) => MemoryBandScreen(
            band: band,
            count: n,
            filter: app.bookFilter,
            scope: app.book?.name ?? '全部词汇'),
      ),
    );
  }

  void _open(BookNode book) {
    final children = _books.where((b) => b.parent == book.id).toList();
    if (children.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BookChildrenScreen(parent: book, children: children),
        ),
      ).then((_) => _load());
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => WordListScreen(book: book)),
      ).then((_) => _load());
    }
  }
}

/// 新版卡组行的 36px 圆环（U3 B3）：外径 36、环宽 3，内圈由调用方画 30px 圆。
///
/// 环宽 3、填充取 `context.k.brand`（夜间会变亮）、
/// 轨道色随行（当前行 `curTrack`，其余 `ring`）。
class _BookRingPainter extends CustomPainter {
  const _BookRingPainter(this.value, this.track, this.fill);

  /// 0..1（越界会被 clamp）。
  final double value;
  final Color track;

  /// 已完成那段的颜色（调用方传 `context.k.brand`：夜间是亮绿）。
  final Color fill;
  static const _stroke = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (m.min(size.width, size.height) - _stroke) / 2;
    if (r <= 0) return;
    final c = size.center(Offset.zero);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke
          ..isAntiAlias = true
          ..color = track);
    final v = value.clamp(0.0, 1.0).toDouble();
    if (v <= 0) return;
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -m.pi / 2, // 从 12 点方向起
        2 * m.pi * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _stroke
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true
          ..color = fill);
  }

  @override
  bool shouldRepaint(_BookRingPainter old) =>
      old.value != value || old.track != track || old.fill != fill;
}

