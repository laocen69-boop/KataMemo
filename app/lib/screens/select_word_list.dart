part of 'select_screen.dart';

/// 词书单词列表（叶子）
/// 卡组页底部「顺选 / 随机」的当前模式（2026-10-18）。
/// - `none`：没有自动挑选，勾选完全由用户手动控制；
/// - `sequential` / `random`：该模式的绿框亮起，勾选是它刚选出来的那一批。
/// 再点同一个钮 = 取消（清空勾选、绿框灭）；点另一个 = 切换（清空后重选）。
enum _PickMode { none, sequential, random }

class WordListScreen extends StatefulWidget {
  final BookNode book;

  /// 从学习页「去添加卡片」进来（2026-10-18 用户要求）。
  /// 为 true 时左上角那个返回箭头**临时**换成「返回学习页面」绿底白字胶囊，
  /// 用户挑完词一键回学习页；为 false 时保持原来的箭头（词库页、搜索页进来）。
  final bool fromStudy;

  const WordListScreen({super.key, required this.book, this.fromStudy = false});

  @override
  State<WordListScreen> createState() => _WordListScreenState();
}

class _WordListScreenState extends State<WordListScreen>
    with _PagedScroll<WordListScreen> {
  List<WordCard> _words = [];
  bool _loading = true;
  final Map<String, bool> _selection = {};
  _PickMode _pickMode = _PickMode.none;

  /// 首屏行数（原 2000）。
  ///
  /// 2000 行的代价：`SELECT *` 出来后要在 UI isolate 上同步跑 2000 次
  /// `WordCard.fromDb`（≈1.59 MB 反序列化），界面「卡一下才出来」。
  /// 改成 200 + 滚到底自动续，观感与内存都稳。
  static const _pageSize = 200;
  static const _pageStep = 200;

  /// 「只看没掌握的」是**客户端**过滤（记忆程度不是 SQL 列），
  /// 分页会与它打架（某页可能被滤空），所以那个模式仍一次取满 2000。
  static const _weakPageSize = 2000;

  bool _hasMore = true;
  bool _loadingMore = false;
  final _scroll = ScrollController();

  // 常驻搜索（印尼语 + 中文双向）。_query 非空时列表显示 _results。
  final _searchCtl = TextEditingController();
  String _query = '';
  List<WordCard> _results = [];
  bool _searching = false;

  /// 每词记忆程度（批量查出来的）。
  SrsLevelMap _levels = {};
  bool _onlyWeak = false;

  /// 已在记忆计划里的词（行尾按钮画勾用）。
  Set<String> _planned = {};

  /// 本页上被用户「移出记忆」的词 —— 行不重取，靠它立刻变灰
  /// （`WordCard.enabled` 是取数那一刻的旧值，见 `_enrolledOf`）。
  final Set<String> _dropped = {};

  /// 额度已用量 = 今天**作答过的去重词数**（复习也算；闸门扣的就是它）。
  int _todayDone = 0;

  /// 统计条四格里 1/2/3 格的**范围过滤**（第 20 轮照同类记忆 App截图：三格是可点的过滤器，
  /// 高亮那格 = 当前生效的）：
  ///   `unselected` 只看还没加入记忆的（**默认**，截图里高亮的就是这一格）、
  ///   `selected` 只看已在记忆里的、`all` 全都看。
  ///
  /// 它取代了旧的「选词模式 + 显示全部」：选词模式不再是个开关——
  /// 圆圈**常驻**在每行左边（照截图），范围由这三格切。
  /// ⚠️ 它是**客户端过滤**，所以分页要配 `_scheduleFill` 兜底（与旧选词模式同一条坑）；
  /// 空列表且分组计数说「这一格真的为 0」时不再空转续页（见 [_scopeTotal]）。
  String _scope = 'unselected';

  /// [_scope] → `AppDb.groupCounts` 的 scope 值（第四十四轮全量检测修的 P1）：
  /// db 那边约定的是 `'enrolled'`（见 `groupCounts` 文档），UI 这边三格叫
  /// `'selected'` —— 原先把 `_scope` 原样传过去，`'selected'` 两边都不匹配
  /// ⇒ cond 为空串，**「已选」格的分组计数按全库算**：数字与列表对不上、
  /// 空态判定永远不成立、`_scheduleFill` 在「已选但没加入词」的卡组里
  /// 一页页把整本书空爬完。
  String get _scopeForDb => _scope == 'selected' ? 'enrolled' : _scope;

  /// 折叠起来的分组（分组头右边的箭头）。键 = 分组键。
  final Set<String> _collapsed = {};

  /// **页内提示条**（第三十四轮）：加入/移出/批量操作的反馈不再走 SnackBar
  /// —— 底部黑框会**盖住底部的操作条**（用户原话「有的时候会挡着按钮」）。
  /// 改成页面自己的一小条横幅，固定在底条**上方**、3 秒自动消失（点一下也能关），
  /// 位置由本页的 Column 决定，永远不遮任何按钮。
  String? _notice;
  Timer? _noticeTimer;

  void _showNotice(String msg) {
    _noticeTimer?.cancel();
    setState(() => _notice = msg);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  /// 分组计数 —— **整组的条数，不是已加载行数**（`AppDb.groupCounts`，
  /// 按当前 [librarySort] 决定的分组模式 + 当前 _scope 查出来）。
  /// 键：字母模式 = 首字母（大写）/ `#`；词频模式 = tier。
  Map<String, int> _gcounts = const {};

  /// [_gcounts] 已经查回来过一次。**空 map 不等于「还没查」**：某一格真的
  /// 一个词都没有时 SQL 就是返回空表 —— 拿 `isEmpty` 当「未加载」会让
  /// 「这一格为 0」永远判不出来（空状态出不来、`_scheduleFill` 也不短路），
  /// 所以加载状态单独用这个旗子记。
  bool _countsReady = false;

  /// 顶栏放大镜点开的就地搜索框（第 20 轮：搜索入口从「常驻在页面顶部」
  /// 收到顶栏，点开才出现）。
  bool _searchOpen = false;

  late final SceneAtlas? _bookAtlas =
      SceneAtlasRegistry.atlasForBook(widget.book.id);
  late bool _showAtlas = false;
  Map<String, WordCard> _atlasCardsById = const {};
  Set<String> _atlasPlannedIds = const {};
  bool _atlasLoading = false;
  bool _atlasLoaded = false;
  bool _atlasPrecached = false;

  Future<void> _ensureAtlasLoaded() async {
    final atlas = _bookAtlas;
    if (atlas == null || _atlasLoaded || _atlasLoading) return;
    _atlasLoading = true;
    final app = context.read<AppState>();
    final ids = <String>{
      for (final v in atlas.views)
        for (final p in v.allPins) p.wordId,
    }.toList();
    final cards = ids.isEmpty
        ? const <WordCard>[]
        : await app.db.wordsByIdsChunked(ids);
    final planned = cards.isEmpty
        ? const <String>{}
        : await app.db.plannedIds([for (final c in cards) c.id]);
    if (!mounted) return;
    setState(() {
      _atlasCardsById = {for (final c in cards) c.id: c};
      _atlasPlannedIds = planned;
      _atlasLoading = false;
      _atlasLoaded = true;
    });
  }

  void _precacheBookAtlas() {
    final atlas = _bookAtlas;
    if (atlas == null || _atlasPrecached) return;
    _atlasPrecached = true;
    final assets = <String>{
      for (final v in atlas.views)
        for (final s in v.effectiveSections)
          if (s.assetPath != null && s.assetPath!.isNotEmpty) s.assetPath!,
    };
    for (final a in assets) {
      precacheImage(AssetImage(a), context, onError: (_, __) {});
    }
  }

  Widget _atlasModePill() {
    final k = context.k;
    Widget seg(String label, bool active, VoidCallback onTap) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: active ? k.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : const [],
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 13,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? k.deep : k.t2,
              ),
            ),
          ),
        );

    return Container(
      key: const ValueKey('book.atlasWordToggle'),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: k.alt,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('单词', !_showAtlas, () {
            if (_showAtlas) setState(() => _showAtlas = false);
          }),
          seg('图解', _showAtlas, () {
            if (!_showAtlas) {
              setState(() {
                _showAtlas = true;
                _searchOpen = false;
                _query = '';
                _results = [];
                _searching = false;
              });
              _ensureAtlasLoaded();
            }
          }),
        ],
      ),
    );
  }

  BookProgress? _progress;

  /// 当前排序决定的分组模式：字母序 → 首字母分组，词频序 → 词频档分组。
  /// 用户 2026-09-23：「通过右上角调节排序顺序来切换」。
  String _groupModeOf(String sort) =>
      sort.startsWith('alpha') ? 'letter' : 'tier';

  /// 首字母分组键，与 SQL 侧 `CASE WHEN word GLOB '[A-Za-z]*' … END` **必须一致**
  /// （都是 ASCII 字母才算，`é`/`-kan`/数字一律归 `#`），否则计数与分组会对不上。
  static String letterKeyOf(String word) {
    if (word.isEmpty) return '#';
    final c = word[0];
    return RegExp(r'[A-Za-z]').hasMatch(c) ? c.toUpperCase() : '#';
  }

  /// 当前这一格的**全书总数**（分组计数之和）。null = 不可信
  /// （「只看没掌握的」是客户端筛的，SQL 计数不认它）或计数还没到
  /// （[_countsReady] 还没立起来）。
  /// 用来：① 空列表时直接给空状态，不空转把整本爬完；② `_scheduleFill` 的短路。
  int? _scopeTotal() {
    if (_onlyWeak || !_countsReady) return null;
    return _gcounts.values.fold<int>(0, (a, b) => a + b);
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _load();
    if (_bookAtlas != null) _ensureAtlasLoaded();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bookAtlas != null) _precacheBookAtlas();
  }

  // ---- 续页骨架（_autoFill / _anchorJump / _maybeLoadMore / _scheduleFill）
  //      在 [_PagedScroll]（select_paging.dart，2026-10-22 三页合并），这里只接钩子。
  @override
  ScrollController get _pageScroll => _scroll;
  @override
  bool get _pageHasMore => _hasMore;
  @override
  bool get _pageLoadingMore => _loadingMore;
  @override
  Future<void> _pageLoadMore() => _loadMore();
  @override
  double get _pageThreshold => 600;
  @override
  bool get _scrollLoadBlocked => _onlyWeak || _query.isNotEmpty;

  /// ⚠️ 分组计数说「这一格真的为 0」时**不排**（[_scopeTotal]）：那时列表
  /// 走空状态视图、压根没有 ListView，排了也只是空转。
  @override
  bool get _autoFillBlocked =>
      _onlyWeak || _query.isNotEmpty || _scopeTotal() == 0;

  /// 有序词书的**客户端重排**（2026-10-01）。
  ///
  /// 背景：星期 / 月份 / 数字 / 序数 / 时间单位 / 频率 这类场景有**天然次序**，
  /// 按词频排会乱（「八月」可能排在「一月」前面）。数据侧在节点上带了
  /// `order`（= 成员 id 的有序列表，见 `BookNode.order`），这里按它重排。
  ///
  /// 三条纪律：
  ///  ① **只在默认的「词频」排序下生效**（`sort == 'rank'`）。用户在右上角
  ///     排序菜单里主动选了「按字母」，一律尊重用户选择，这里不插手。
  ///  ② 这些场景的词数都 ≤ 17，远小于 `_pageStep`（200）⇒ 一页就取完，
  ///     所以客户端重排**不会与分页冲突**（不存在「第二页的词插不回第一页」）。
  ///  ③ `order` 里没列到的词**不丢**，按原相对次序排在最后（等价稳定排序）。
  List<WordCard> _applyBookOrder(List<WordCard> list, String sort) {
    final ord = widget.book.order;
    if (ord.isEmpty || sort != 'rank' || list.length < 2) return list;
    final pos = <String, int>{};
    for (var i = 0; i < ord.length; i++) {
      pos[ord[i]] = i;
    }
    // key = 在 order 里的位置；不在 order 里的用 ord.length + 原下标，
    // 这样既排到最后、又保持它们之间的原有次序。
    final keyed = <MapEntry<int, WordCard>>[];
    for (var i = 0; i < list.length; i++) {
      keyed.add(MapEntry(pos[list[i].id] ?? (ord.length + i), list[i]));
    }
    keyed.sort((a, b) => a.key.compareTo(b.key));
    return [for (final e in keyed) e.value];
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    final app = context.read<AppState>();
    final more = await app.db.wordsByFilter(widget.book.filter,
        limit: _pageStep, offset: _words.length, sort: app.librarySort);
    final lv = await loadLevels(app.db, more);
    final planned = await app.db.plannedIds([for (final w in more) w.id]);
    if (!mounted) return;
    setState(() {
      _words = _applyBookOrder([..._words, ...more], app.librarySort);
      _levels = {..._levels, ...lv};
      _planned = {..._planned, ...planned};
      _hasMore = more.length >= _pageStep;
      _loadingMore = false;
    });
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final size = _onlyWeak ? _weakPageSize : _pageSize;
    var page = await app.db
        .wordsByFilter(widget.book.filter, limit: size, sort: app.librarySort);
    final prog = await app.db.bookProgress(widget.book.filter);
    // 一次批量取记忆程度（逐词查是 N+1）。它同时就是「学过没有」的判据，
    // 所以不再单独查 `startedIds`——那一列在新口径下和 `_levels` 完全重合。
    final lv = await loadLevels(app.db, page);
    // 「哪些已在记忆计划里」——行尾按钮画勾用（同样一次 IN 查完）
    final planned = await app.db.plannedIds([for (final w in page) w.id]);
    final todayDone = await app.db.todayAnsweredWords();
    // 分组头的数：**整组的条数**（不是本页加载了几行），且跟着当前范围走
    // （第 20 轮四格统计条 = 过滤器，分组计数必须数同一批）。
    final counts = await app.db.groupCounts(widget.book.filter,
        mode: _groupModeOf(app.librarySort), scope: _scopeForDb);
    if (!mounted) return;
    if (_onlyWeak) {
      // 「只看没掌握的」：把已掌握（≥180 天）的滤掉，留下需要管的
      page = [
        for (final w in page)
          if (strengthOf(lv, w.id).band != MemoryBand.mastered) w
      ];
    }
    // 有序词书（星期/月份/数字…）按节点自带的成员顺序展示（2026-10-01）
    page = _applyBookOrder(page, app.librarySort);
    setState(() {
      _words = page;
      _autoFill = true; // 重新取数 = 列表换了，「折叠时先别续页」作废
      _progress = prog;
      _levels = lv;
      _planned = planned;
      _todayDone = todayDone;
      _gcounts = counts;
      _countsReady = true;
      _dropped.clear(); // 重新取数 = 页面上的旧「刚移出」标记作废
      _loading = false;
      _hasMore = !_onlyWeak && page.length >= size;
    });
  }

  /// 只重查分组计数（**换范围**时用：行是客户端过滤的、不用重取，
  /// 但分组头上的数是 SQL 出的、必须跟着范围重新数一遍）。
  Future<void> _loadCounts() async {
    final app = context.read<AppState>();
    final c = await app.db.groupCounts(widget.book.filter,
        mode: _groupModeOf(app.librarySort), scope: _scopeForDb);
    if (!mounted) return;
    setState(() {
      _gcounts = c;
      _countsReady = true;
    });
  }

  /// 常驻搜索框：印尼语词形 / 中文释义 / 例句，双向搜。
  ///
  /// 原先是 AppBar 上一个图标 → 弹对话框 → 只认「主键精确或前缀」，
  /// 中文根本搜不了。现在直接搜，并且把命中原因标出来（词形/释义/例句）。
  /// 控件与根页共用（`widgets/word_search.dart`），这里只多传一个搜索范围。
  Widget _searchBar() => WordSearchBar(
        controller: _searchCtl,
        query: _query,
        scope: widget.book.name,
        autofocus: _searchOpen,
        onSubmit: _runSearch,
        onClear: () {
          _searchCtl.clear();
          // 清搜索 = 回到分组列表，兜底要恢复可用（第四十四轮补：
          // 注释一直承诺「换搜索时重开」，实际这条路径漏了——
          // 折叠过分组→搜索→清搜索后列表可能短过一屏又不续页）。
          _autoFill = true;
          setState(() {
            _query = '';
            _results = [];
          });
        },
      );

  Future<void> _runSearch(String v) async {
    final q = v.trim();
    if (q.isEmpty) return;
    setState(() => _searching = true);
    final app = context.read<AppState>();
    final r = await app.db.searchAll(q,
        filter: widget.book.filter, limit: kIsWeb ? 100 : 300);
    // 搜索结果也要显示记忆圆环与「已在记忆」标记——不仅要查 srs，还要查 plan（未背过的已选词）
    final lv = r.isEmpty ? const <String, ({int state, double stability, int reps, int lapses})>{} : await loadLevels(app.db, r);
    final planned = r.isEmpty ? const <String>{} : await app.db.plannedIds([for (final w in r) w.id]);
    if (!mounted) return;
    setState(() {
      _query = q;
      _results = r;
      _levels = {..._levels, ...lv};
      _planned = {..._planned, ...planned};
      _dropped.removeAll(planned);
      _searching = false;
    });
  }

  /// 从词详情页返回后，静默刷新当前已加载行与搜索结果的记忆状态与顶部统计条（不重置分页、不丢滚动位置）。
  Future<void> _refreshAfterDetail() async {
    if (!mounted) return;
    final app = context.read<AppState>();
    final all = <WordCard>[..._words, ..._results];
    if (all.isEmpty) return;
    final ids = [for (final w in all) w.id];
    final freshById = {
      for (final c in await app.db.wordsByIds(ids)) c.id: c,
    };
    final refreshedWords = [
      for (final w in _words) freshById[w.id] ?? w,
    ];
    final refreshedResults = [
      for (final w in _results) freshById[w.id] ?? w,
    ];
    final merged = <WordCard>[...refreshedWords, ...refreshedResults];
    final lv = await loadLevels(app.db, merged);
    final planned = await app.db.plannedIds([for (final w in merged) w.id]);
    final prog = await app.db.bookProgress(widget.book.filter);
    final counts = await app.db.groupCounts(widget.book.filter,
        mode: _groupModeOf(app.librarySort), scope: _scopeForDb);
    if (!mounted) return;
    setState(() {
      _words = refreshedWords;
      _results = refreshedResults;
      _levels = lv;
      _planned = planned;
      _progress = prog;
      _gcounts = counts;
      _dropped.removeAll(planned);
      _selection.removeWhere((id, _) {
        final c = freshById[id];
        return c != null &&
            wordEnrolled(c.id, c.enabled,
                dropped: _dropped, planned: _planned, levels: _levels);
      });
    });
  }

  /// 订阅收窄：本页只依赖「当前词库」与「每日额度」两个值。
  ///
  /// 原先是 `context.watch<AppState>()`，于是任何一次 notifyListeners
  /// （背词时点「加入记忆」也会）都从这里一路重建到列表整树。
  /// 用 getter 而不是 build 里的局部变量：build 之外的辅助方法也要用这两个值。
  String? get _bookId => context.select<AppState, String?>((a) => a.book?.id);
  int get _quota => context.select<AppState, int>((a) => a.dailyQuota);

  // 旧的两个辅助方法（`_checkItem` / `_sortItem`）随第三十九轮的 ⋮ 面板重做**一起删除**：
  // 它们返回 `PopupMenuItem`，而面板已改成自绘的底部圆角卡片（见 [_openMoreSheet]），
  // 不再走 Material 下拉菜单。留着会报 `unused_element`（项目要求 analyze 0 issue）。

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>(); // 动作用，不订阅
    final searching = _query.isNotEmpty;
    // 三格统计条的范围过滤（默认「未选」= 截图里高亮的那格）；
    // 搜索结果不过滤——搜「makan」就是想看到 makan 本身，哪怕已经在学。
    final shown = searching ? _results : _visibleRows();
    // 分组（第 20 轮照同类记忆 App截图）：按当前排序的分组模式把已显示的行分桶，
    // **按首次出现顺序** ⇒ 同一组的行天然连续，SQL 的排序一个字都没动。
    // 搜索时不分组——结果按相关度排，分组会把它切碎。
    final byLetter = _groupModeOf(app.librarySort) == 'letter';
    final groups = <String, List<WordCard>>{};
    final gorder = <String>[];
    if (!searching) {
      for (final w in shown) {
        final k = _groupKey(w, byLetter);
        final g = groups[k];
        if (g == null) {
          groups[k] = [w];
          gorder.add(k);
        } else {
          g.add(w);
        }
      }
    }
    // 扁平条目：String = 分组头的键、WordCard = 该组的一行；折叠的组不进列表。
    final entries = <Object>[];
    for (final k in gorder) {
      entries.add(k);
      if (!_collapsed.contains(k)) entries.addAll(groups[k]!);
    }
    // 勾选的计数（第三十四轮起已加入的行也能勾）：
    //   nAdd = 勾的词里**还没加入**的 ⇒ 底部绿钮「加入记忆」作用在这一批。
    // ⚠️ 反方向那个数（已在记忆、供「移出勾选的词」用）搬去了 [_removeCount]：
    //    第三十九轮起面板改用那个方法**现算**——留在这里会变成未使用变量。
    // 取不到行（刚续页前勾的）按加入候选算 —— 与 [_applySelection] 的兜底一致。
    final byId = {
      for (final w in _words) w.id: w,
      for (final w in _results) w.id: w,
    };
    var nAdd = 0;
    for (final id in _selection.keys) {
      final w = byId[id];
      if (w == null || !_enrolledOf(w)) nAdd++;
    }
    _scheduleFill();
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        // 从学习页进来时把左上角返回箭头位换成「返回学习页面」胶囊：
        // **工具条高度不变**（还是 56），只多给一点横向宽度（100），
        // 胶囊 92×32、字号 11.5、单行不折（`softWrap:false` + ellipsis 兜底），
        // 不会顶到标题（`centerTitle` 下标题在剩余空间居中）。
        leadingWidth: widget.fromStudy ? 100 : null,
        leading: widget.fromStudy
            ? Padding(
                padding: const EdgeInsets.only(left: 8, top: 12, bottom: 12),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: kSpeakGreen,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Text('返回学习页面',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white)),
                  ),
                ),
              )
            : null,
        // 标题单行省略：`fromStudy` 时左侧胶囊吃掉 100dp，长卡组名
        // （如「金融银行 · 高频核心词」）不给 maxLines 会折成两行顶破工具条。
        title: _bookAtlas != null
            ? _atlasModePill()
            : Text(widget.book.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
        actions: [
          IconButton(
            icon: Icon(_searchOpen ? Icons.close : Icons.search),
            tooltip: _searchOpen ? '收起搜索' : '搜索',
            onPressed: _toggleSearch,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert),
            tooltip: '更多',
            onPressed: _openMoreSheet,
          ),
        ],
      ),
      body: (_bookAtlas != null && _showAtlas && !searching && !_searchOpen)
          ? (_atlasLoading
              ? const Center(child: CircularProgressIndicator())
              : _bookAtlas.id == 'id_unified_map'
                  ? UnifiedIndonesiaMap(
                      cardsById: _atlasCardsById,
                      plannedIds: _atlasPlannedIds,
                      initialRegionId: widget.book.id,
                      onTogglePlan: (card) async {
                        final app = context.read<AppState>();
                        await app.db.planWord([card.id]);
                        if (!mounted) return;
                        setState(() {
                          _atlasPlannedIds = {..._atlasPlannedIds, card.id};
                          _planned = {..._planned, card.id};
                        });
                        app.bumpPlan();
                      },
                      onOpenDetail: (card) => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WordDetailScreen(cardId: card.id),
                        ),
                      ),
                    )
                  : SceneAtlasView(
                      atlas: _bookAtlas,
                      headerText: '${widget.book.name} · ${_bookAtlas.title}',
                      cardsById: _atlasCardsById,
                      plannedIds: _atlasPlannedIds,
                      floatingBottomCard: true,
                      onTogglePlan: (card) async {
                        final app = context.read<AppState>();
                        await app.db.planWord([card.id]);
                        if (!mounted) return;
                        setState(() {
                          _atlasPlannedIds = {..._atlasPlannedIds, card.id};
                          _planned = {..._planned, card.id};
                        });
                        app.bumpPlan();
                      },
                      onOpenDetail: (card) => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => WordDetailScreen(cardId: card.id),
                        ),
                      ),
                    ))
          : _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // 搜索框点开才出现（顶栏放大镜）；有查询在跑时也必须留着，
                // 否则「看得到结果、关不掉」。
                if (_searchOpen || searching) _searchBar(),
                // 搜索时占位让给结果，进度与四格先收起来，免得一屏塞太满
                if (!searching) ...[
                  _progressStrip(app),
                  _statStrip(nAdd),
                ],
                if (searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _searching
                            ? '搜索中…'
                            : '「$_query」命中 ${_results.length} 个'
                                '${_results.length >= 300 ? '（已截断，请加关键词缩小范围）' : ''}',
                        style: TextStyle(fontSize: 12.5, color: context.k.nT2),
                      ),
                    ),
                  ),
                // 「无词频」卡组的说明条（2026-10-15 用户：「给无词频卡组加个提示，
                // 表示是数据源里没数据」）：搜索时让位给结果。
                if (!searching && widget.book.id == 'nofreq') _noFreqNotice(),
                Expanded(
                  // 这一格真的一个词都没有（分组计数说的，不是分页没取完）
                  // ⇒ 直接给空状态 + 跳转按钮，不空转把整本爬完。
                  child: !searching && shown.isEmpty && _scopeTotal() == 0
                      ? _scopeEmptyView()
                      : searching && _results.isEmpty && !_searching
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  '没找到「$_query」。\n'
                                  '可以试试：只输词根（搜 makanan 试 makan）、'
                                  '或改用中文（搜「吃」）。',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 13, color: context.k.nT2),
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scroll,
                              // 末尾多一项（非搜索态）：续页时显示「加载中」，
                              // 没有下一页了才显示合计。
                              // ⚠️ 判据是 `_loadingMore` 而不是 `_hasMore`：以前只要
                              // 「还有下一页」就无条件挂转圈，可滚动到底的回调一旦没触发
                              // （列表被客户端滤空 → 根本没有可滚的距离），转圈就没有出口，
                              // 用户看到的就是「长按多选后无限转圈」。
                              itemCount:
                                  searching ? shown.length : entries.length + 1,
                              itemBuilder: (ctx, i) {
                                if (!searching && i >= entries.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 18),
                                    child: Center(
                                      child: _loadingMore
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2))
                                          : Text(
                                              _hasMore
                                                  ? '— 已显示 ${shown.length} 词，继续下滑加载 —'
                                                  : '— 共 ${shown.length} 词 —',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: context.k.nFaint2)),
                                    ),
                                  );
                                }
                                // 搜索结果平铺（按相关度排，不分组）
                                if (searching) {
                                  final w = shown[i];
                                  return _wordRow(w,
                                      hint: matchHint(w, _query));
                                }
                                final e = entries[i];
                                if (e is WordCard) return _wordRow(e);
                                final key = e as String;
                                return _groupHeader(key, groups[key]!);
                              },
                            ),
                ),
                // 页内提示条（第三十四轮）：在底条**上方**，绝不遮挡按钮。
                _noticeBar(),
                _bottomBar(nAdd, _removeCount()),
              ],
            ),
    );
  }

  /// 「无词频」卡组顶部的说明：这些词在词频数据源（wordfreq 印尼语语料）里**没有数据**，
  /// 所以分不进最高频…低频的任何一档；它们仍在原来的层里，这里只是多一个入口。
  /// 文案只说事实，不暗示「冷僻」——没数据 ≠ 不常用。
  Widget _noFreqNotice() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          border: Border.all(color: context.k.nEdge, width: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'wordfreq 与牌组语料都没有收录这些词，无法按词频排序；它们仍可正常学习，'
          '按意义去词性/主题里找。词仍在原来的层里，这里只是多一个入口。',
          style: TextStyle(fontSize: 12, height: 1.45, color: context.k.nT2),
        ),
      ),
    );
  }

  /// 加入/移出反馈的小横幅。替代 SnackBar：SnackBar 挂在**根** ScaffoldMessenger
  /// 上、显示在屏幕最底部 —— 正好盖住本页的顺选/随机/加入记忆三个钮
  ///（用户原话「有的时候会挡着按钮」）。这一条由本页 Column 摆位，
  /// 出现时把列表往上顶一点，按钮永远露在外面；3 秒自动消失，点一下立即关。
  Widget _noticeBar() {
    final msg = _notice;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      transitionBuilder: (c, a) => SizeTransition(
          sizeFactor: a, child: FadeTransition(opacity: a, child: c)),
      child: msg == null
          ? const SizedBox(width: double.infinity)
          : GestureDetector(
              key: ValueKey(msg),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _notice = null),
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: context.k.nInk,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  Icon(Icons.info_outline,
                      size: 15, color: context.k.surface.withValues(alpha: 0.8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(msg,
                        style: TextStyle(
                            fontSize: 12.5,
                            color: context.k.surface,
                            height: 1.3)),
                  ),
                ]),
              ),
            ),
    );
  }

  /// 本库进度 + 「设为学习目标」——**细条版**（第 20 轮用户：
  /// 「保留，但要做的更小更细，在四格上面，长度和现在一样，但一定要做细，
  /// 缩小字体，同时设计好美感」）：条子 6 → 4 高、字号 12.5/11.5 → 11、
  /// 上下留白收紧；左右仍是 16 边距 ⇒ **长度与四格那一行、与改版前一致**。
  ///
  /// ⚠️ 进度条**必须**和词库首页那本卡组下面的一条同源：两者都吃
  /// `BookProgress.bands`（= `AppDb._bandCols(inMemorySql)` 的五档 SQL），
  /// 以前这里是「已学 / 在记忆」一根单色绿条，外面是分段条 ——
  /// 同一个库在里外两页给出两个不同的「进度」，用户报的就是这个不一致。
  /// 2026-09-20 起里外都是**六段**（第六段 = 本库「未选」的差额）。
  Widget _progressStrip(AppState app) {
    final p = _progress;
    final isCurrent = _bookId == widget.book.id;
    final started = p?.started ?? 0;
    final inMemory = p?.total ?? widget.book.count;
    final left = (inMemory - started).clamp(0, inMemory);
    // 走 BookCard.estimateDays，别在这里再写一份：(left / quota).ceil() 在
    // 额度为 0 时会算出 Infinity，而这里原先没有保护。
    final days = BookCard.estimateDays((
      all: p?.all ?? widget.book.count,
      total: inMemory,
      started: started,
      due: p?.due ?? 0,
      bands: p?.bands ?? kEmptyBands
    ), _quota);

    final tiny = TextStyle(fontSize: 11, color: context.k.nFaint);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '在记忆 $inMemory / ${p?.all ?? widget.book.count} 词 · '
                  '已学 $started${(p?.due ?? 0) > 0 ? ' · 待复习 ${p!.due}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tiny,
                ),
              ),
              if (isCurrent)
                TextButton(
                  onPressed: () => requestClearTarget(context, app),
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 24),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  child: Text('取消目标',
                      style: TextStyle(fontSize: 11.5, color: kSpeakGreen)),
                )
              else
                // 2026-11-06 用户：「用户还是很难找到设为学习目标这个按钮」——原来是 11.5 号
                // 绿字、没底没框，看着像说明文字 ⇒ 改成带旗子图标的浅绿胶囊。
                GestureDetector(
                  key: const Key('book.setTarget'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => requestSetTarget(context, app, widget.book),
                  child: Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: context.k.tint,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: context.k.brand, width: 0.8),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.flag_outlined, size: 14, color: context.k.deep),
                      const SizedBox(width: 4),
                      Text('设为学习目标',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: context.k.deep)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          // 六段分段条：与词库首页那条**逐段同源同色**（2026-09-20 用户要求
          // 「进入卡组内部后的进度条要与外部的进度条一致，共用一套统计」，
          // 同一轮把「未选」那段也带进来，里外两处连灰色都对得上）。
          // 高度 6 → 4、圆角 3 → 2（第 20 轮「一定要做细」）。
          MemorySegmentBar(
              counts: progressBarCounts(p?.bands ?? kEmptyBands,
                  (p?.all ?? widget.book.count) - inMemory),
              height: 4,
              radius: 2),
          const SizedBox(height: 4),
          Text(
            // inMemory == 0 时 left 也是 0：以前直接落到「本库已全部学过」，
            // 新用户第一次点进卡组就看到这句（2026-10-22 模拟器走查发现）。
            inMemory == 0
                ? '还没有词加入记忆'
                : left == 0
                ? '本库已全部学过'
                : days == null
                    ? '还剩 $left 词未学'
                        '${_quota <= 0 ? '（今日卡量为 0，今天不排新卡）' : ''}'
                    : '还剩 $left 词未学 · 按每天 $_quota 张约 $days 天完成',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tiny,
          ),
        ],
      ),
    );
  }

  /// 当前范围过滤后应显示的行（客户端过滤；搜索结果不走这里）。
  List<WordCard> _visibleRows() => _scope == 'all'
      ? _words
      : [
          for (final w in _words)
            if ((_scope == 'selected') == _enrolledOf(w)) w
        ];

  /// 当前屏幕上**能被勾选**的行 —— ⋮「全选未加入」与分组圈用同一个口径
  /// （搜着的时候以结果列表为准）。
  List<WordCard> _selectableRows() => [
        for (final w in (_query.isNotEmpty ? _results : _visibleRows()))
          if (_selectable(w)) w
      ];

  /// 四格统计条（照同类记忆 App截图，**四格等宽**）：
  /// 未选 / 已选% / 全部 / 今日待选。
  ///
  /// 前三格**可点 = 范围过滤器**（高亮 = 当前生效的那格，截图里高亮在「未选」
  /// ⇒ 默认就是它）；第四格不可点，显示的数与底部绿钮的**分子同一个**
  /// （当前勾选、还没点「加入」的张数）。
  Widget _statStrip(int nAdd) {
    final p = _progress;
    final all = p?.all ?? widget.book.count;
    final total = (p?.total ?? 0).clamp(0, all);
    final unselected = all - total;
    final pct = pctLabel(total, all);
    Widget cell(String key, String value, String label,
        {bool active = false, bool green = false, VoidCallback? onTap}) {
      return Expanded(
        child: InkWell(
          key: Key(key),
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 54,
            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: active ? context.k.nPanel2 : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // 宽度兜底：数字再长（四位数、`100%`）也只许缩小、不许折行。
                // 一格只有屏宽的四分之一（≈81dp），19px 的 `100.00%` 正好在
                // 折行边缘上（用户 2026-09-26：「已选 100.00% 会占两行」）。
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: green ? kSpeakGreen : context.k.nInk2)),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      maxLines: 1,
                      style: TextStyle(fontSize: 12, color: context.k.nFaint2)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Row(children: [
        cell('cell-unselected', '$unselected', '未选',
            active: _scope == 'unselected',
            green: _scope == 'unselected',
            onTap: () => _setScope('unselected')),
        cell('cell-selected', pct, '已选',
            active: _scope == 'selected',
            green: _scope == 'selected',
            onTap: () => _setScope('selected')),
        cell('cell-all', '$all', '全部',
            active: _scope == 'all',
            green: _scope == 'all',
            onTap: () => _setScope('all')),
        // 第四格：与底部绿钮同一个数（勾上、还没点「加入」的**加入候选**数），
        // 不可点。勾的已加入的词不算在这格里（它们是移出候选，走 ⋮）。
        cell('cell-today', '$nAdd', '今日待选', green: true),
      ]),
    );
  }

  /// 换范围（统计条前三格点一下）。行是**客户端过滤**的、不用重取，
  /// 但分组头的数是 SQL 出的 ⇒ 计数必须跟着范围重查（[_loadCounts]）。
  Future<void> _setScope(String s) async {
    if (_scope == s) return;
    // 换范围 = 一次全新的列表，「折叠时先别续页」那条约束作废（见 [_autoFill]）
    _autoFill = true;
    setState(() => _scope = s);
    await _loadCounts();
  }

  /// 这一格真的一个词都没有（分组计数说的，不是分页没取完）时的空状态。
  /// 给一条出路（跳到别的格），否则用户会以为词库缺词。
  Widget _scopeEmptyView() {
    final all = _progress?.all ?? widget.book.count;
    String msg;
    (String, String)? jump; //（按钮文字，切到哪一格）
    if (all == 0) {
      msg = '这个词库里还没有词';
      jump = null;
    } else if (_scope == 'unselected') {
      msg = '这个范围里的词都已加入记忆了';
      jump = ('查看已加入的词', 'selected');
    } else if (_scope == 'selected') {
      msg = '还没有词加入记忆';
      jump = ('查看全部词汇', 'all');
    } else {
      msg = '这个词库里没有词';
      jump = null;
    }
    final j = jump;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 40, color: context.k.g400),
            const SizedBox(height: 10),
            Text(msg,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.k.nT2)),
            if (j != null)
              TextButton(onPressed: () => _setScope(j.$2), child: Text(j.$1)),
          ],
        ),
      ),
    );
  }

  /// 分组键：与 [_groupModeOf] 配套，也与 SQL 侧 `groupCounts` 逐字同判据。
  String _groupKey(WordCard w, bool byLetter) =>
      byLetter ? letterKeyOf(w.word) : w.tier;

  /// 折叠 / 展开一个分组。
  ///
  /// 两件事一起做（第 36 轮修「折叠闪动」）：
  ///   ① 折叠 → 关掉自动续页兜底（[_autoFill]）；展开 → 打开。
  ///      折叠后列表必然变短，兜底会当场把下一页灌进来，看起来像折叠没生效；
  ///   ② 折叠后**把列表定住**：`_scroll` 的偏移可能因为内容变短被夹小
  ///      （Flutter 自己会把 pixels 夹到新的 maxScrollExtent），夹完用户
  ///      看到的是画面猛地往下一跳。这里记下被点的那颗头的屏幕位置，
  ///      重排后按差值把偏移补回去，头就停在原地（补不回去时不动，交给 Flutter）。
  void _toggleGroup(String key) {
    final box = _headerAnchor[key]?.currentContext?.findRenderObject();
    final before = box is RenderBox ? box.localToGlobal(Offset.zero).dy : null;
    setState(() {
      if (_collapsed.contains(key)) {
        _collapsed.remove(key);
        _autoFill = true; // 展开 = 用户又要看内容了
      } else {
        _collapsed.add(key);
        _autoFill = false; // 见 [_autoFill] 的注释
      }
    });
    if (before == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final rb = _headerAnchor[key]?.currentContext?.findRenderObject();
      if (rb is! RenderBox) return;
      final delta = rb.localToGlobal(Offset.zero).dy - before;
      if (delta.abs() < 0.5) return;
      final pos = _scroll.position;
      // 这一下是**程序化**的锚点校正，不是用户滚动——
      // `_maybeLoadMore` 靠 [_anchorJump] 认出来，不去重开 [_autoFill]。
      _anchorJump = true;
      try {
        _scroll.jumpTo((pos.pixels + delta).clamp(0.0, pos.maxScrollExtent));
      } finally {
        _anchorJump = false;
      }
    });
  }

  /// 分组头 → 它的 [GlobalKey]（只给 [_toggleGroup] 定位用，不参与列表 diff）。
  final Map<String, GlobalKey> _headerAnchor = {};

  /// 分组头（照截图：勾选圈 + 组名 + 全组条数 + 折叠箭头；46 高、灰底）。
  ///
  /// 圈的状态只看组里**还没加入**的那些行：全勾上 = 绿勾；一组里没有可勾的
  /// = 灰勾（与行里「已在记忆里」的灰圈同义），点了没反应。
  /// 整条可点 = 折叠/展开（圈自己那块由内层 [RingCheck] 先吃掉）。
  /// 条数取 SQL 的整组计数（[_gcounts]）；「只看没掌握的」是客户端筛的、
  /// SQL 不认它 ⇒ 那种模式下退回已加载行数（见 [AppDb.groupCounts]）。
  Widget _groupHeader(String key, List<WordCard> rows) {
    final byLetter =
        _groupModeOf(context.read<AppState>().librarySort) == 'letter';
    final checking = [
      for (final w in rows)
        if (_selectable(w)) w
    ];
    final allOn =
        checking.isNotEmpty && checking.every((w) => _selection[w.id] ?? false);
    final open = !_collapsed.contains(key);
    final title = byLetter ? (key == '#' ? '其他' : key) : rows.first.tierLabel;
    final count = _onlyWeak ? rows.length : (_gcounts[key] ?? rows.length);
    return Container(
      key: _headerAnchor.putIfAbsent(key, () => GlobalKey()),
      height: 46,
      color: context.k.nPanel1,
      child: InkWell(
        onTap: () => _toggleGroup(key),
        child: Row(children: [
          const SizedBox(width: 8),
          RingCheck(
            size: 24,
            selected: allOn,
            enabled: checking.isNotEmpty,
            onTap: () => setState(() {
              for (final w in checking) {
                if (allOn) {
                  _selection.remove(w.id);
                } else {
                  _selection[w.id] = true;
                }
              }
            }),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.k.g700)),
          ),
          Text('$count',
              style: TextStyle(fontSize: 13.5, color: context.k.nFaint2)),
          Icon(open ? Icons.expand_less : Icons.expand_more,
              size: 20, color: context.k.nFaint2),
          const SizedBox(width: 6),
        ]),
      ),
    );
  }

  /// 列表里的一行（分组列表与搜索结果共用）。照截图的三件事：
  /// **圆圈常驻**（勾选与点行体开详情是两件事）、行尾只有**喇叭 + `>`**
  ///（方框第 20 轮去掉了：勾圈、长按、底部三个钮已经把加入/移出做完）、
  /// **长按 = 单个加入/移出记忆**。
  Widget _wordRow(WordCard w, {String? hint}) => WordTile(
        card: w,
        book: widget.book,
        highlightQuery: _query.isNotEmpty ? _query : null,
        selectMode: true,
        chevron: true,
        // 「未选」过滤下每一行本来都是没加入的，灰字+小标是重复信息
        //（而截图里那些行是黑的）；搜索结果与「已选/全部」恢复标记。
        markNotEnrolled: hint != null || _scope != 'unselected',
        // 第三十四轮起每一行的圆圈都可点；第三十五轮补回成员标记：
        // 已加入的行默认画**灰勾**（= 「已选」的标记，第三十四轮曾把灰勾
        // 盖成空心圈、被用户点名），点它变绿勾 = ⋮「移出勾选的词」的候选。
        selectable: true,
        member: _enrolledOf(w),
        selected: _selection[w.id] ?? false,
        hint: hint,
        strength: strengthOf(_levels, w.id),
        enrolled: _enrolledOf(w),
        onSelectTap: () => _toggleCheck(w),
        onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => WordDetailScreen(cardId: w.id, contextBook: widget.book)))
            .then((_) => _refreshAfterDetail()),
        onLongPress: () => _togglePlan(w),
      );

  /// 点圆圈：勾 / 取消勾。**已加入的行也能勾**（第三十四轮）：勾的已加入词是
  /// ⋮「移出勾选的词」的候选；没加入的勾是绿钮「加入记忆」的候选 ——
  /// 两个方向在 build 里按 [_enrolledOf] 分别计数。
  void _toggleCheck(WordCard w) {
    setState(() {
      // 手动勾选后，顺选/随机那批已经不是当前勾选的全部 ⇒ 退出模式、绿框灭。
      _pickMode = _PickMode.none;
      // `Map.remove` 返回 `bool?` —— 勾过就取消，没勾过才置上
      if (_selection.remove(w.id) != true) _selection[w.id] = true;
    });
  }

  /// 顶栏放大镜：点开就地搜索框（autofocus），再点收起**连查询一起清掉**
  /// —— 否则屏幕上留着结果、搜索框却没了，像个卡死的页面。
  void _toggleSearch() {
    if (_searchOpen) {
      _searchCtl.clear();
      // 与 onClear 同一条理由：收起搜索回到分组列表，兜底恢复可用。
      _autoFill = true;
      setState(() {
        _searchOpen = false;
        _query = '';
        _results = [];
        _searching = false;
      });
    } else {
      setState(() {
        _searchOpen = true;
        if (_bookAtlas != null) _showAtlas = false;
      });
    }
  }

  /// 勾选里**已在记忆**的条数（面板「移出勾选的词(N)」用）。
  /// 口径与 build 里那段一致：取不到行（刚续页前勾的）按「加入候选」算，不计数。
  int _removeCount() {
    final byId = {
      for (final w in _words) w.id: w,
      for (final w in _results) w.id: w,
    };
    var n = 0;
    for (final id in _selection.keys) {
      final w = byId[id];
      if (w != null && _enrolledOf(w)) n++;
    }
    return n;
  }

  /// ⋮ 面板的一项（第三十九轮）。
  ///
  /// ⚠️ 用 `GestureDetector` 不用 `InkWell`：测试环境没有
  /// `shaders/ink_sparkle.frag`，InkWell 一点就抛 `Asset not found`
  /// （日历格子那边踩过，见 MEMORY.md 第三十三轮 R7）。
  Widget _sheetCell(BuildContext ctx, String label, String value,
      {bool enabled = true, bool danger = false, bool highlight = false}) {
    return GestureDetector(
      // ⚠️ 必须用**面板自己的** `ctx`：`_sheetCell` 是 State 的方法，
      //    它捕获的 `context` 是**页面的** —— 用它 pop 会把整个页面弹掉。
      onTap: enabled ? () => Navigator.pop(ctx, value) : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: highlight ? context.k.catTint : null,
          border: Border.all(
            color: highlight
                ? context.k.catMid
                : (enabled ? context.k.g300 : context.k.g200),
            width: 0.5,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: highlight ? FontWeight.w500 : FontWeight.w400,
              color: !enabled
                  ? context.k.g400
                  : danger
                      ? context.k.redDeep
                      : highlight
                          ? context.k.catDeep
                          : context.k.g800,
            )),
      ),
    );
  }

  /// ⋮ 面板（第三十九轮重做）。
  ///
  /// 为什么不再用 `PopupMenuButton`：原来一个下拉塞 12 项纯文字，
  /// 与 App 的同类记忆 App风格不搭；更麻烦的是「全部移出本词库」与「按字母排序」
  /// 长得一模一样，手滑就出事。现在排序压成一行四个 chip（当前项绿底），
  /// 勾选/显示各一行，危险操作红字独立成行。
  ///
  /// ⚠️ 三个数字的口径**一个都没改**（nRemove / 可全选行 / 已加入行），
  ///    只是换了外壳；点完照旧交给 [_onMenu] 分发。
  Future<void> _openMoreSheet() async {
    final sort = context.read<AppState>().librarySort;
    final nRemove = _removeCount();
    final canSelAll = _selectableRows().isNotEmpty;
    final canSelEnrolled = _enrolledVisibleRows().isNotEmpty;
    final hasSel = _selection.isNotEmpty;
    final hasOrder = widget.book.order.isNotEmpty;

    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.k.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
              const SizedBox(height: 10),
              Row(children: [
                for (final m in const [
                  MapEntry('rank', '语料排名 ↓'),
                  MapEntry('rankDesc', '语料排名 ↑'),
                  MapEntry('alpha', 'A→Z'),
                  MapEntry('alphaDesc', 'Z→A'),
                ])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx, m.key),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: sort == m.key ? context.k.catTint : null,
                          border: Border.all(
                            color: sort == m.key
                                ? context.k.catMid
                                : context.k.g300,
                            width: 0.5,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(m.value,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: sort == m.key
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: sort == m.key
                                  ? context.k.catDeep
                                  : context.k.g700,
                            )),
                      ),
                    ),
                  ),
              ]),
              if (hasOrder) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                      color: context.k.catTint,
                      borderRadius: BorderRadius.circular(5)),
                  child: Text('此词库有固定次序：按「词频」排序时按自身顺序展示',
                      style: TextStyle(fontSize: 11, color: context.k.catMid)),
                ),
              ],
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: _sheetCell(
                      ctx,
                      context.read<AppState>().book?.id == widget.book.id
                          ? '取消学习目标'
                          : '设为学习目标',
                      'target',
                      highlight:
                          context.read<AppState>().book?.id != widget.book.id),
                ),
                Expanded(
                  child: _sheetCell(
                      ctx, _onlyWeak ? '显示全部词汇' : '只看没掌握的', 'weak',
                      highlight: _onlyWeak),
                ),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                    child:
                        _sheetCell(ctx, '全选本页', 'selAll', enabled: canSelAll)),
                Expanded(
                    child: _sheetCell(ctx, '全选已加入', 'selEnrolled',
                        enabled: canSelEnrolled)),
                Expanded(
                    child:
                        _sheetCell(ctx, '清空勾选', 'selClear', enabled: hasSel)),
              ]),
              const Divider(height: 14, thickness: 0.5),
              Row(children: [
                Expanded(
                    child: _sheetCell(ctx, '移出勾选（$nRemove）', 'rmChecked',
                        enabled: nRemove > 0, danger: true)),
                Expanded(
                    child: _sheetCell(ctx, '全部加入本词库', 'all', danger: true)),
                Expanded(
                    child: _sheetCell(ctx, '全部移出本词库', 'none', danger: true)),
              ]),
              const SizedBox(height: 4),
              Text('带「全部」的两项与移出会影响整库成员，点完还有二次确认',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: context.k.nFaint2)),
            ],
          ),
        ),
      ),
    );
    if (picked != null) await _onMenu(picked);
  }

  /// ⋮ 菜单分发：排序四选一走 `setLibrarySort`（分组模式跟着换，见
  /// [_groupModeOf]），其余是勾选/批量。
  Future<void> _onMenu(String v) async {
    if (AppDb.kSortModes.contains(v)) {
      await context.read<AppState>().setLibrarySort(v);
      if (!mounted) return;
      // 换排序 = 整个分组结构都换了，旧的折叠键没有意义
      setState(_collapsed.clear);
      await _load(); // 换顺序 = 从第一页重新取（分组计数也跟着换模式重查）
      return;
    }
    switch (v) {
      case 'target':
        // 2026-11-06：⋮ 里也能设 / 取消学习目标（多一个入口，用户「很难找到」）
        final app = context.read<AppState>();
        if (app.book?.id == widget.book.id) {
          await requestClearTarget(context, app);
        } else {
          await requestSetTarget(context, app, widget.book);
        }
        return;
      case 'selAll':
        // 只勾**当前可见且还没加入**的行（「全选本页」）；
        // 按卡量挑词请走底栏「顺选 / 随机」，整库加入走「全部加入本词库」。
        final picked = _selectableRows();
        setState(() {
          _pickMode = _PickMode.none;
          _selection.clear();
          for (final w in picked) {
            _selection[w.id] = true;
          }
        });
        _showNotice('已勾上当前可见 ${picked.length} 个词（加入后按每日卡量排队），点右下「加入记忆」确认');
      case 'selEnrolled':
        // 批量移出的选词帮手（第三十四轮）：把当前范围里**已在记忆**的词全勾上，
        // 配合「移出勾选的词」一起用 —— 免得在「已选」范围里一个一个点。
        setState(() {
          _pickMode = _PickMode.none;
          for (final w in _enrolledVisibleRows()) {
            _selection[w.id] = true;
          }
        });
      case 'selClear':
        setState(() {
          _pickMode = _PickMode.none;
          _selection.clear();
        });
      case 'rmChecked':
        await _removeChecked();
      default:
        await _bulk(v); // weak / all / none
    }
  }

  /// 当前范围（或搜索结果）里**已在记忆**的行 —— ⋮「全选已加入的词」的口径。
  List<WordCard> _enrolledVisibleRows() => [
        for (final w in (_query.isNotEmpty ? _results : _visibleRows()))
          if (_enrolledOf(w)) w
      ];

  /// 把勾选里**已在记忆**的词批量移出（⋮「移出勾选的词」，第三十四轮）。
  ///
  /// 用户原话：「再设法设置一个批量取消加入记忆的功能，设置在右上角三个点吧」。
  /// 走 [AppState.forget]（删 plan + 屏蔽 enabled），与长按单个移出同一条路 ——
  /// 已学过的进度保留，重新加入接着学。需确认：批量翻成员身份没有撤销键。
  Future<void> _removeChecked() async {
    final app = context.read<AppState>();
    final byId = {
      for (final w in _words) w.id: w,
      for (final w in _results) w.id: w,
    };
    final ids = [
      for (final id in _selection.keys)
        if (byId[id] == null || _enrolledOf(byId[id]!)) id
    ];
    if (ids.isEmpty) {
      _showNotice('勾选里没有已加入记忆的词（没加入的直接点绿钮加入即可）');
      return;
    }
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('把勾选的 ${ids.length} 个词移出记忆？'),
        content: const Text('这些词将不再进入学习队列。已学过的进度会保留，'
            '重新加入就能接着学。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true), child: const Text('移出')),
        ],
      ),
    );
    if (r != true) return;
    if (!mounted) return;
    await app.forget(ids);
    if (!mounted) return;
    _showNotice('已把 ${ids.length} 个词移出记忆（进度保留，加回来接着学）');
    setState(() {
      _pickMode = _PickMode.none;
      _selection.clear();
      _loading = true;
    });
    await _load();
  }

  /// 底部操作区（2026-10-24 收口）：
  /// - 上排：勾选状态 + 今日可学额度 +「清空」；
  /// - 下排：一个「顺选 / 随机」分段控件 + 唯一的实心主按钮「加入记忆 N」。
  ///
  /// 原来三个等宽按钮（顺选 / 随机 / 加入记忆）形成一条工具条，视觉节奏
  /// 和参考应用太近；现在把两个挑选模式收进同一个分段控件，只留一个主 CTA。
  /// 行为不变：顺选/随机仍只勾选不写入；再点同一项取消并清空；N = 0 时禁用。
  Widget _bottomBar(int nAdd, int nRemove) {
    final k = context.k;
    final count = _selection.length;
    final quotaText = _remainQuota > 0 ? '今日还能学 $_remainQuota 张' : '今日卡量已满';
    final summary = count == 0 ? '还没勾选 · $quotaText' : '已勾选 $count 个 · $quotaText';
    final removeOnly = nAdd == 0 && nRemove > 0;
    final both = nAdd > 0 && nRemove > 0;

    Widget modeTab(String label, _PickMode mode, VoidCallback onTap) {
      final on = _pickMode == mode;
      return Expanded(
        child: SizedBox(
          height: 34,
          child: FilledButton(
            key: Key('wordlist.mode.${mode.name}'),
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: on ? k.surface : Colors.transparent,
              foregroundColor: on ? k.text : k.nT2,
              side: on
                  ? BorderSide(color: k.line, width: 0.5)
                  : BorderSide.none,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12, fontWeight: on ? FontWeight.w600 : FontWeight.w500)),
          ),
        ),
      );
    }

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: k.surface,
          border: Border(top: BorderSide(color: k.line, width: 0.5)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Text(summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: k.nT2)),
            ),
            if (count > 0)
              GestureDetector(
                key: const Key('wordlist.clear'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  _selection.clear();
                  _pickMode = _PickMode.none;
                }),
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
                  child: Text('清空',
                      style: TextStyle(fontSize: 11, color: k.deep)),
                ),
              ),
          ]),
          const SizedBox(height: 7),
          Row(children: [
            Expanded(
              flex: 10,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: k.nPanel3,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  modeTab('顺选', _PickMode.sequential, _sequentialPick),
                  const SizedBox(width: 2),
                  modeTab('随机', _PickMode.random, _randomPick),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 11,
              child: SizedBox(
                height: 44,
                child: both
                    ? Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: FilledButton(
                                key: const Key('wordlist.addBtn'),
                                onPressed: () => _applySelection(),
                                style: FilledButton.styleFrom(
                                  backgroundColor: kSpeakGreen,
                                  foregroundColor: k.onbrand,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6),
                                ),
                                child: Text('加入 $nAdd',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: OutlinedButton(
                                key: const Key('wordlist.removeBtn'),
                                onPressed: () => _removeChecked(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: k.danger,
                                  side: BorderSide(color: k.danger),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6),
                                ),
                                child: Text('移出 $nRemove',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ),
                        ],
                      )
                    : FilledButton(
                        key: Key(removeOnly
                            ? 'wordlist.removeBtn'
                            : 'wordlist.addBtn'),
                        onPressed: removeOnly
                            ? () => _removeChecked()
                            : (nAdd == 0 ? null : () => _applySelection()),
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              removeOnly ? k.danger : kSpeakGreen,
                          foregroundColor: k.onbrand,
                          disabledBackgroundColor:
                              kSpeakGreen.withValues(alpha: 0.35),
                          disabledForegroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: Text(
                            removeOnly ? '移出记忆 $nRemove' : '加入记忆 $nAdd',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  /// 「顺选」：按**当前列表的显示顺序**从上往下**勾上**一批（第三十四轮起
  /// 不再直接写入 —— 用户原话「不是点了就加入记忆的，是点了之后自动选上，
  /// 然后点击右边的加入记忆才能真正加入记忆，是对加入记忆这个功能的辅助」）。
  /// 数量 = 今日剩余额度（[_pickCount]，额度满了退 100）；范围 = 整本词库
  /// （SQL 侧本来就跳过已在记忆里的）；已勾上的自动跳过（接着往下挑）。
  Future<void> _sequentialPick() async {
    if (_pickMode == _PickMode.sequential) {
      setState(() {
        _pickMode = _PickMode.none;
        _selection.clear();
      });
      _showNotice('已取消顺选，勾选已清空');
      return;
    }
    final app = context.read<AppState>();
    final ids = await app.db.selectableIdsByFilter(widget.book.filter,
        limit: _pickCount,
        sort: app.librarySort,
        exclude: const []);
    if (!mounted) return;
    if (ids.isEmpty) {
      setState(() {
        _pickMode = _PickMode.none;
        _selection.clear();
      });
      _showNotice('这个范围里已经没有可勾选的词了（剩下的都已经在记忆里了）');
      return;
    }
    setState(() {
      _pickMode = _PickMode.sequential;
      _selection
        ..clear()
        ..addAll({for (final id in ids) id: true});
    });
    _showNotice('已按当前顺序勾上 ${ids.length} 个词，'
        '点右下「加入记忆」确认${_remainQuota > 0 ? '（今日还能学 $_remainQuota 张）' : '（今日卡量已满）'}'
        '；再点「顺选」取消');
  }

  /// 「顺选 / 随机加 N 个」的 N。
  ///
  /// 用户 2026-09-17：「卡组里的加入记忆也不能根据新学的差额随机选择加入」——
  /// 所以 N 取**今日剩余额度**。额度已满时退回 100：
  /// **加入记忆不受额度限制**（同类记忆 App 也是这个口径——选词随便选，每天学多少由上限管），
  /// 加进去明天接着学即可。
  ///
  /// ⚠️ 剩余额度用 `_todayDone`（今日**作答过的去重词数**）而不是新词数：
  /// 2026-09-19 用户把额度口径改成「复习 + 新学的总额」，用错了分子会一直
  /// 显示「还能学 N」而实际一张都排不出来——正是他报的「改额度也不能再学」。
  /// 剩余额度（**不夹 0**）：`_pickCount` 在它 ≤ 0 时退到 100——
  /// 加入记忆不受额度限制（同类记忆 App 口径），额度用完也能继续选词，
  /// 明天从这些词里发。展示用的「还能学 N 张」走夹 0 的那版。
  /// ⚠️ 这里必须用 `context.read` 而**不是** [_quota]（`select`）：
  /// [_pickCount] 只在**事件处理**里被调（顺选 / 随机的回调），而 provider 的
  /// `select` 只允许在 build 里订阅 —— 在回调里调它直接断言炸
  /// 「Tried to use context.select outside of the build method」（第 20 轮
  /// 底部「顺选」钮首测就踩中；老的菜单「随机加」其实也一直踩着，只是没测试）。
  /// 订阅仍由 build 里的 [_quota] 负责，这里只读当前值。
  int get _remainQuota => context.read<AppState>().dailyQuota - _todayDone;

  int get _pickCount {
    final quota = context.read<AppState>().dailyQuota;
    return _remainQuota > 0 ? _remainQuota : quota;
  }

  /// 按筛选条件随机**勾上**一批生词（第三十四轮起不写入，见 [_sequentialPick]；
  /// 再点一次「随机」会在已勾的基础上接着随机挑 —— [exclude] 排除已勾的）。
  Future<void> _randomPick() async {
    if (_pickMode == _PickMode.random) {
      setState(() {
        _pickMode = _PickMode.none;
        _selection.clear();
      });
      _showNotice('已取消随机，勾选已清空');
      return;
    }
    final app = context.read<AppState>();
    final ids = await app.db.randomSelectableIds(widget.book.filter, _pickCount,
        exclude: const []);
    if (!mounted) return;
    if (ids.isEmpty) {
      setState(() {
        _pickMode = _PickMode.none;
        _selection.clear();
      });
      _showNotice('这个范围里已经没有可勾选的词了（剩下的都已经在记忆里了）');
      return;
    }
    setState(() {
      _pickMode = _PickMode.random;
      _selection
        ..clear()
        ..addAll({for (final id in ids) id: true});
    });
    _showNotice('已随机勾上 ${ids.length} 个词，点右下「加入记忆」确认'
        '${_remainQuota > 0 ? '（今日还能学 $_remainQuota 张）' : '（今日卡量已用完，明天接着学）'}'
        '；再点「随机」取消');
  }

  /// 行尾「+」：单条加入 / 移出（经典式随手加）。
  Future<void> _togglePlan(WordCard w) async {
    final app = context.read<AppState>();
    final wasEnrolled = _enrolledOf(w);
    if (wasEnrolled) {
      await app.forget([w.id]);
    } else {
      await app.remember([w.id], sourceBook: widget.book);
    }
    if (!mounted) return;
    setState(() {
      if (wasEnrolled) {
        _dropped.add(w.id);
        _planned.remove(w.id);
      } else {
        _dropped.remove(w.id);
        _planned.add(w.id);
        _selection.remove(w.id); // 已加入的词退出勾选，免得底部计数虚高
      }
    });
    _showNotice(
        wasEnrolled ? '「${w.word}」已移出记忆，不再进入学习队列（进度保留）' : '「${w.word}」已加入记忆');
  }

  /// **是否在记忆里**（与 `AppDb.inMemorySql` 逐字同判据，全文见 [wordEnrolled]）。
  ///
  /// `_dropped` 是本页的「刚被移出」名单：行数据里的 `enabled` 是取数那一刻的
  /// 旧值，光删 `_planned` 判不出移出（学过的词还有 srs 行），列表就会
  /// 继续给它上颜色。
  bool _enrolledOf(WordCard w) => wordEnrolled(w.id, w.enabled,
      dropped: _dropped, planned: _planned, levels: _levels);

  /// 这个词还能不能被勾进「加入记忆」的批量操作 = **还没在记忆里**。
  ///
  /// 旧判据是「没学过」（只看 srs），在新口径下会漏掉一类词：
  /// 加入了记忆但一次都没学的（有 plan、无 srs）。它们明明已经在记忆里了，
  /// 却仍显示成可勾选，勾上再点「加入」什么也不会发生。
  bool _selectable(WordCard w) => !_enrolledOf(w);

  /// 把勾选的词一次性**加入**记忆（底部绿钮）。
  ///
  /// 只发「还没在记忆里」的那些（重复写 plan 没意义）。
  /// ⚠️ 第 20 轮起**只有加入这一个方向**：旧选词模式底部还有「移出记忆 (N)」，
  /// 新布局里没有「勾一批移出」的入口了——移出单个走**长按**、整库走 ⋮「全部移出」。
  /// （勾上的行本来就被范围过滤保证「还没加入」；批量加完 [_selection] 会清空，
  /// 所以正常路径下下面那个「都已在记忆里」兜底很少见。）
  Future<void> _applySelection() async {
    final app = context.read<AppState>();
    final byId = {
      for (final w in _words) w.id: w,
      for (final w in _results) w.id: w
    };
    final ids = _selection.keys.where((id) {
      final w = byId[id];
      // 取不到行 = 这个 id 已经不在当前列表里（比如刚续过页）——
      // 加入方向照发（`planWord` 是幂等的 replace）。
      if (w == null) return true;
      return !_enrolledOf(w);
    }).toList();
    if (ids.isEmpty) {
      if (!mounted) return;
      _showNotice('勾上的都已经在记忆里了');
      return;
    }
    await app.remember(ids, sourceBook: widget.book);
    if (!mounted) return;
    _showNotice('已把 ${ids.length} 个词加入记忆，会排进下一组学习队列');
    setState(() {
      _pickMode = _PickMode.none;
      _selection.clear();
      _loading = true;
    });
    await _load();
  }

  /// 全量批量操作：作用在**整个筛选结果**上，不只是已加载的那一页。
  ///
  /// 旧菜单里还有一条「清空置顶（保留在记忆里）」——`plan` 从置顶表升格成
  /// **成员表**之后它已经没有意义了（删 plan 行就是移出记忆），所以整条去掉。
  Future<void> _bulk(String action) async {
    final app = context.read<AppState>();
    if (action == 'weak') {
      setState(() {
        _onlyWeak = !_onlyWeak;
        _loading = true;
      });
      await _load();
      return;
    }
    // 「随机加」不再从菜单进（第 20 轮挪到底部「随机」钮，直接调 _randomPick）
    final join = action == 'all';
    // 先确认：一次误点就能把几千（在「全部词汇」下是三万）个词的成员身份翻掉，
    // 而且**没有撤销键**。用户报的「学完之后改额度都不能再学了」里就有一条
    // 成因是这种批量——`enabled` 被整库置 0 后 `newWords` 再也取不到词。
    if (!await _confirmBulk(join)) return;
    if (!mounted) return;
    final n = join
        ? await app.db.planByFilter(widget.book.filter)
        : await app.db.unenrollByFilter(widget.book.filter);
    if (!mounted) return;
    _showNotice(join ? '已把本词库 $n 个未加入的词加入记忆' : '已把本词库 $n 个词移出记忆（进度保留，加回来接着学）');
    setState(() {
      _loading = true;
      _pickMode = _PickMode.none;
      _selection.clear(); // 整库都动过了，屏幕上的勾全部过时
    });
    await _load();
  }

  /// 批量加入 / 移出的确认框。返回 false = 用户取消。
  Future<bool> _confirmBulk(bool join) async {
    final scope = widget.book.name;
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(join ? '把「$scope」全部加入记忆？' : '把「$scope」全部移出记忆？'),
        content: Text(join
            ? '该范围里所有还没加入记忆的词都会被点名，之后按每天的卡量排队学。'
                '词很多时这会占满后面很多天的队列。'
            : '这些词将不再进入学习队列。已学过的进度会保留，'
                '重新加入就能接着学。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(join ? '全部加入' : '全部移出')),
        ],
      ),
    );
    return r ?? false;
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _scroll.dispose();
    _searchCtl.dispose();
    super.dispose();
  }
}
