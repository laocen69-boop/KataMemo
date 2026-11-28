library;

import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../db.dart';
import '../platform/io_shim.dart' show Platform;
import '../theme/k_colors.dart';
import '../version.dart' show kAiChat;
import 'speak_button.dart' show kSpeakGreen;

/// 全局语义锚点注册表：页面挂载时登记 `GlobalKey`，卸载时自动注销。
/// 这样教程不依赖硬编码位置，控件增删或平台隐藏时会自动跳过。
class CoachRegistry {
  CoachRegistry._();

  static final Map<String, GlobalKey> _keys = {};

  static void register(String id, GlobalKey key) {
    _keys[id] = key;
  }

  static void unregister(String id, GlobalKey key) {
    if (identical(_keys[id], key)) {
      _keys.remove(id);
    }
  }

  static GlobalKey? keyOf(String id) => _keys[id];
}

/// 轻量语义锚点包装器：零布局影响，自动向 [CoachRegistry] 登记/注销。
class CoachAnchor extends StatefulWidget {
  const CoachAnchor({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<CoachAnchor> createState() => _CoachAnchorState();
}

class _CoachAnchorState extends State<CoachAnchor> {
  final GlobalKey _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    CoachRegistry.register(widget.id, _key);
  }

  @override
  void didUpdateWidget(covariant CoachAnchor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      CoachRegistry.unregister(oldWidget.id, _key);
      CoachRegistry.register(widget.id, _key);
    }
  }

  @override
  void dispose() {
    CoachRegistry.unregister(widget.id, _key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(key: _key, child: widget.child);
  }
}

typedef CoachTextBuilder = String Function(BuildContext context);

/// 声明式引导步骤定义：支持动态条件 [when] 与动态文案生成器。
class CoachStepSpec {
  const CoachStepSpec({
    required this.anchorId,
    required this.titleBuilder,
    required this.descriptionBuilder,
    this.when,
    this.spotlightPadding = 8.0,
    this.spotlightRadius = 18.0,
  });

  final String anchorId;
  final CoachTextBuilder titleBuilder;
  final CoachTextBuilder descriptionBuilder;
  final bool Function(BuildContext context)? when;
  final double spotlightPadding;
  final double spotlightRadius;
}

/// 一个功能模块的引导定义。
class CoachTourDef {
  const CoachTourDef({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.steps,
  });

  final String id;
  final String name;
  final String subtitle;
  final List<CoachStepSpec> steps;
}

/// 全应用分模块新手引导目录（自适应过滤不存在/未挂载的锚点）。
final List<CoachTourDef> kCoachTours = [
  CoachTourDef(
    id: 'core',
    name: '核心流程总览',
    subtitle: '4 步上手选词库、设目标、搜词与工具箱',
    steps: [
      CoachStepSpec(
        anchorId: 'core.today',
        titleBuilder: (_) => '今日任务与每日卡量',
        descriptionBuilder: (_) =>
            '这里显示今天的新学与复习进度。点击即可开始背词，点右侧数字可以随时调整每日卡量。',
      ),
      CoachStepSpec(
        anchorId: 'core.books',
        titleBuilder: (_) => '挑选词库与学习目标',
        descriptionBuilder: (_) =>
            '按词频、主题、词性挑选词库把词加入记忆；左滑任意词库，还能将它设为优先学习的长期目标。',
      ),
      CoachStepSpec(
        anchorId: 'core.search',
        titleBuilder: (_) => kIsWeb ? '全库搜词与文本抓词' : '全库搜词与拍照抓词',
        descriptionBuilder: (_) => kIsWeb
            ? '支持印尼语、中文与派生词搜索；左上角图标可直接粘贴段落批量抓词。'
            : '支持印尼语、中文与派生词搜索；左上角相机可对书本拍照抓词，或粘贴文本提取生词。',
      ),
      CoachStepSpec(
        anchorId: 'core.tools_tab',
        titleBuilder: (_) => '语法 · 精读 · AI 工具箱',
        descriptionBuilder: (_) =>
            '语法手册、写作指南、分级精读、本地词典与 AI 助手都收纳在底部「工具」里，点开各板块还会有专属导览。',
      ),
    ],
  ),
  CoachTourDef(
    id: 'study',
    name: '背词与评分',
    subtitle: '翻面发音、FSRS-6 记忆评分与词卡工具',
    steps: [
      CoachStepSpec(
        anchorId: 'study.card',
        titleBuilder: (_) => '正面看词 · 点击翻面',
        descriptionBuilder: (_) =>
            '先回忆词义与读音，轻点卡片或按空格/回车翻面查看完整释义、例句与派生词。',
      ),
      CoachStepSpec(
        anchorId: 'study.ratings',
        titleBuilder: (_) => '如实评分 · FSRS-6 智能排期',
        descriptionBuilder: (_) =>
            '根据回忆难易选择「困难 / 模糊 / 记得 / 轻松」，算法会自动计算最佳复习间隔；右滑可撤销上一张。',
      ),
      CoachStepSpec(
        anchorId: 'study.actions',
        titleBuilder: (_) => '助记 · 编辑 · AI 讲词',
        descriptionBuilder: (_) =>
            '翻面后可随时写助记、编辑词条，或直接点 ✨ 让 AI 结合当前词给出例句与用法辨析。',
      ),
    ],
  ),
  CoachTourDef(
    id: 'tools',
    name: '工具箱导览',
    subtitle: '语法手册、精读/抓词/AI/词典与学习资产',
    steps: [
      CoachStepSpec(
        anchorId: 'tools.grammar',
        titleBuilder: (_) => '语法手册与写作指南',
        descriptionBuilder: (_) =>
            '系统梳理印尼语词缀、语态、句型与书信写作范式，每页都支持自由批注笔记与配套小练习。',
      ),
      CoachStepSpec(
        anchorId: 'tools.grid',
        titleBuilder: (_) => '四大实战工具',
        descriptionBuilder: (_) =>
            '生词高亮阅读、${kIsWeb ? '文本抓词' : '拍照/文本抓词'}、${kAiChat ? 'AI 印尼语助手与' : ''}本地词典，一站打通阅读、查词与建卡。',
      ),
      CoachStepSpec(
        anchorId: 'tools.assets',
        titleBuilder: (_) => '收藏 · 战报 · 断签顺延',
        descriptionBuilder: (_) =>
            '这里集中管理收藏词单、生成打卡学习战报；如果几天没背积压了复习，可用「断签温和顺延」分摊压力。',
      ),
    ],
  ),
  CoachTourDef(
    id: 'reader',
    name: '文章分级精读',
    subtitle: '精读库、自由粘贴、生词高亮与 AI 精讲',
    steps: [
      CoachStepSpec(
        anchorId: 'reader.tabs',
        titleBuilder: (_) => '三种阅读模式切换',
        descriptionBuilder: (_) =>
            '内置分级「精读库」开箱即读，也可以切到「自由粘贴」导入任意新闻段落，或在「最近阅读」续读进度。',
      ),
      CoachStepSpec(
        anchorId: 'reader.articles',
        titleBuilder: (_) => '分级文章与外部新闻入口',
        descriptionBuilder: (_) =>
            '卡片标注了当前文章的已掌握比例，点击进入精读；下方还附带印尼语主流新闻网站直达入口。',
      ),
      CoachStepSpec(
        anchorId: 'reader.toolbar',
        titleBuilder: (_) => '高亮过滤 · 译文 · 字号调节',
        descriptionBuilder: (_) =>
            '进入文章后，可一键切换只看生词、纯净模式、双语对照译文与字号大小；点任意单词都能即时查义与加卡。',
      ),
    ],
  ),
  CoachTourDef(
    id: 'stats',
    name: '统计与学习战报',
    subtitle: '四维数据看板、平滑曲线与战报分享',
    steps: [
      CoachStepSpec(
        anchorId: 'stats.tabs',
        titleBuilder: (_) => '四页数据维度',
        descriptionBuilder: (_) =>
            '在「总览 / 主题 / 趋势 / 模型」之间切换，既能看每日学习曲线与回忆率，也能查看 FSRS-6 实测遗忘曲线。',
      ),
      CoachStepSpec(
        anchorId: 'stats.hero',
        titleBuilder: (_) => '今日仪表盘与近 30 天趋势',
        descriptionBuilder: (_) =>
            '顶部汇总今日新学、复习、连续天数与总体回忆率，下方迷你曲线直观展示近 30 天投入时长。',
      ),
      CoachStepSpec(
        anchorId: 'stats.report',
        titleBuilder: (_) => '生成学习战报',
        descriptionBuilder: (_) =>
            '点击这里生成高颜值学习战报卡片或文本摘要，方便复盘阶段成果或打卡分享。',
      ),
    ],
  ),
  CoachTourDef(
    id: 'ai_settings',
    name: 'AI 助手配置',
    subtitle: '模型服务商选择、Key 配置与快捷入口',
    steps: [
      CoachStepSpec(
        anchorId: 'ai.tabs',
        when: (_) => kAiChat,
        titleBuilder: (_) => '三页清晰配置',
        descriptionBuilder: (_) =>
            '「模型配置」填服务商与 Key，「对话与入口」管悬浮球与学习记忆，「说明与参考」可查常用词汇与模型榜单。',
      ),
      CoachStepSpec(
        anchorId: 'ai.provider',
        titleBuilder: (_) => '直连大模型 · Key 仅存本地',
        descriptionBuilder: (_) =>
            '选择常用服务商并填入 API Key 即可使用；Key 只保存在你自己的设备中，不经任何作者服务器中转。',
      ),
    ],
  ),
];

/// 运行期导览控制器：负责状态持久化、条件过滤与防重入调度。
class CoachTourController {
  CoachTourController._();

  static const String metaKey = 'coach_tours_v1';

  /// 测试默认不自动弹出导览，避免干扰已有页面的自动化断言；专项导览测试可显式开启。
  static bool autoTriggerEnabledInTests = false;

  static bool _showing = false;

  static bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static CoachTourDef? tourById(String id) {
    for (final t in kCoachTours) {
      if (t.id == id) return t;
    }
    return null;
  }

  static Future<({bool auto, Set<String> seen})> loadState(AppDb db) async {
    final raw = await db.metaGet(metaKey);
    if (raw == null || raw.isEmpty) {
      return (auto: true, seen: <String>{});
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final auto = map['auto'] as bool? ?? true;
      final seen = <String>{
        for (final e in (map['seen'] as List? ?? const [])) e.toString(),
      };
      return (auto: auto, seen: seen);
    } catch (_) {
      return (auto: true, seen: <String>{});
    }
  }

  static Future<void> _saveState(
      AppDb db, bool auto, Set<String> seen) async {
    await db.metaSet(
      metaKey,
      jsonEncode({
        'auto': auto,
        'seen': seen.toList(),
      }),
    );
  }

  static Future<void> setAutoEnabled(AppDb db, bool enabled) async {
    final st = await loadState(db);
    await _saveState(db, enabled, st.seen);
  }

  static Future<void> markSeen(AppDb db, String tourId) async {
    final st = await loadState(db);
    if (st.seen.contains(tourId)) return;
    await _saveState(db, st.auto, {...st.seen, tourId});
  }

  static Future<void> resetOne(AppDb db, String tourId) async {
    final st = await loadState(db);
    final next = {...st.seen}..remove(tourId);
    await _saveState(db, st.auto, next);
  }

  static Future<void> resetAll(AppDb db) async {
    final st = await loadState(db);
    await _saveState(db, st.auto, <String>{});
  }

  /// 动态解析当前页面上「真正挂载且可见」的步骤，自动跳过不存在的锚点。
  static List<KataCoachStep> resolveSteps(
      BuildContext context, CoachTourDef tour) {
    final out = <KataCoachStep>[];
    for (final spec in tour.steps) {
      if (spec.when != null && !spec.when!(context)) continue;
      final key = CoachRegistry.keyOf(spec.anchorId);
      final ctx = key?.currentContext;
      if (ctx == null) continue;
      final ro = ctx.findRenderObject();
      if (ro is! RenderBox || !ro.hasSize || !ro.attached) continue;
      if (ro.size.width <= 0 || ro.size.height <= 0) continue;
      out.add(KataCoachStep(
        targetKey: key!,
        title: spec.titleBuilder(context),
        description: spec.descriptionBuilder(context),
        spotlightPadding: spec.spotlightPadding,
        spotlightRadius: spec.spotlightRadius,
      ));
    }
    return out;
  }

  /// 首次进入某模块时自动触发（仅当开启自动引导且本模块未看过、且当前有可展示锚点）。
  static Future<bool> maybeStart(
    BuildContext context,
    String tourId, {
    ScrollController? scrollController,
    Duration delay = const Duration(milliseconds: 360),
  }) async {
    if (_showing) return false;
    if (_isTestEnv && !autoTriggerEnabledInTests) return false;
    final tour = tourById(tourId);
    if (tour == null) return false;

    final app = context.read<AppState>();
    if (!app.ready) return false;
    final st = await loadState(app.db);
    if (!st.auto || st.seen.contains(tourId)) return false;

    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (!context.mounted || _showing) return false;

    final steps = resolveSteps(context, tour);
    if (steps.isEmpty) return false;

    _showing = true;
    try {
      await showKataCoachTour(
        context,
        steps: steps,
        scrollController: scrollController,
      );
      await markSeen(app.db, tourId);
      return true;
    } finally {
      _showing = false;
    }
  }

  /// 手动立即播放指定模块引导（忽略已读状态）。
  static Future<bool> startNow(
    BuildContext context,
    String tourId, {
    ScrollController? scrollController,
  }) async {
    if (_showing) return false;
    final tour = tourById(tourId);
    if (tour == null) return false;
    final steps = resolveSteps(context, tour);
    if (steps.isEmpty) return false;

    final db = context.read<AppState>().db;
    _showing = true;
    try {
      await showKataCoachTour(
        context,
        steps: steps,
        scrollController: scrollController,
      );
      await markSeen(db, tourId);
      return true;
    } finally {
      _showing = false;
    }
  }
}

/// 单个聚光灯导览步骤数据。
class KataCoachStep {
  const KataCoachStep({
    required this.targetKey,
    required this.title,
    required this.description,
    this.spotlightPadding = 8.0,
    this.spotlightRadius = 18.0,
  });

  final GlobalKey targetKey;
  final String title;
  final String description;
  final double spotlightPadding;
  final double spotlightRadius;
}

/// 全离线聚光灯 + 弯曲箭头分步导览（适配手机与 Web 居中画框 0px 偏移对齐）。
Future<void> showKataCoachTour(
  BuildContext context, {
  required List<KataCoachStep> steps,
  ScrollController? scrollController,
  VoidCallback? onFinished,
}) async {
  if (steps.isEmpty) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: '新手指引',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) => _KataCoachTourOverlay(
      steps: steps,
      scrollController: scrollController,
    ),
    transitionBuilder: (_, anim, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
      child: child,
    ),
  );
  onFinished?.call();
}

class _KataCoachTourOverlay extends StatefulWidget {
  const _KataCoachTourOverlay({
    required this.steps,
    this.scrollController,
  });

  final List<KataCoachStep> steps;
  final ScrollController? scrollController;

  @override
  State<_KataCoachTourOverlay> createState() => _KataCoachTourOverlayState();
}

class _KataCoachTourOverlayState extends State<_KataCoachTourOverlay>
    with TickerProviderStateMixin {
  final GlobalKey _overlayKey = GlobalKey();
  int _index = 0;
  Rect? _fromRect;
  Rect? _toRect;
  double _fromRadius = 18.0;
  double _toRadius = 18.0;
  Size? _lastOverlaySize;
  bool _relayoutScheduled = false;

  late final AnimationController _moveCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusStep(0));
  }

  @override
  void dispose() {
    _moveCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Size _overlaySize(BuildContext context) {
    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (overlayBox != null && overlayBox.hasSize) {
      return overlayBox.size;
    }
    return MediaQuery.of(context).size;
  }

  Rect? _measureRawRect(KataCoachStep step) {
    final ctx = step.targetKey.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    final ancestor =
        (overlayBox != null && overlayBox.attached) ? overlayBox : null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: ancestor);
    return (topLeft & box.size).inflate(step.spotlightPadding);
  }

  Rect _clampRectToScreen(Rect raw, Size screenSize) {
    final left =
        raw.left.clamp(6.0, max(6.0, screenSize.width - 28.0)).toDouble();
    final top =
        raw.top.clamp(6.0, max(6.0, screenSize.height - 28.0)).toDouble();
    final right =
        raw.right.clamp(left + 20.0, screenSize.width - 6.0).toDouble();
    final bottom =
        raw.bottom.clamp(top + 20.0, screenSize.height - 6.0).toDouble();
    return Rect.fromLTRB(left, top, right, bottom);
  }

  Future<void> _focusStep(int nextIndex) async {
    if (!mounted) return;
    final step = widget.steps[nextIndex];
    final size = _overlaySize(context);
    final mediaPad = MediaQuery.of(context).padding;

    final visibleTop = mediaPad.top + 60.0;
    final visibleBottom = size.height - mediaPad.bottom - 92.0;

    var raw = _measureRawRect(step);
    final targetCtx = step.targetKey.currentContext;
    final needsScroll =
        raw == null || raw.top < visibleTop || raw.bottom > visibleBottom;

    if (needsScroll &&
        targetCtx != null &&
        Scrollable.maybeOf(targetCtx) != null) {
      await Scrollable.ensureVisible(
        targetCtx,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        alignment: 0.25,
      );
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      raw = _measureRawRect(step);
    } else if (needsScroll &&
        raw == null &&
        widget.scrollController != null &&
        widget.scrollController!.hasClients) {
      final sc = widget.scrollController!;
      final targetOffset = nextIndex == 0 ? 0.0 : sc.position.maxScrollExtent;
      sc.jumpTo(targetOffset);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      raw = _measureRawRect(step);
    }

    final resolved = raw != null
        ? _clampRectToScreen(raw, size)
        : Rect.fromCenter(
            center: Offset(size.width / 2, size.height * 0.35),
            width: min(size.width - 48, 320.0),
            height: 84,
          );
    setState(() {
      _fromRect = _toRect ?? resolved;
      _toRect = resolved;
      _fromRadius = _toRadius;
      _toRadius = step.spotlightRadius;
      _index = nextIndex;
    });
    unawaited(_moveCtrl.forward(from: 0));
  }

  void _next() {
    if (_index + 1 < widget.steps.length) {
      _focusStep(_index + 1);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _prev() {
    if (_index > 0) {
      _focusStep(_index - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final media = MediaQuery.of(context);
    final step = widget.steps[_index];
    final total = widget.steps.length;
    final isLast = _index + 1 == total;

    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        key: _overlayKey,
        builder: (context, constraints) {
          final screen = constraints.biggest;
          if (_lastOverlaySize != null &&
              _lastOverlaySize != screen &&
              !_relayoutScheduled) {
            _relayoutScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _relayoutScheduled = false;
              if (mounted) unawaited(_focusStep(_index));
            });
          }
          _lastOverlaySize = screen;

          return AnimatedBuilder(
            animation: Listenable.merge([_moveCtrl, _pulseCtrl]),
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_moveCtrl.value);
              final rect = (_fromRect != null && _toRect != null)
                  ? Rect.lerp(_fromRect, _toRect, t)!
                  : Rect.fromCenter(
                      center: Offset(screen.width / 2, screen.height * 0.32),
                      width: min(screen.width - 48, 320.0),
                      height: 88,
                    );
              final radius = lerpDouble(_fromRadius, _toRadius, t) ?? 18.0;
              final pulse = _pulseCtrl.value;

              final safeTop = media.padding.top + 12.0;
              final safeBottom = media.padding.bottom + 14.0;
              final spaceAbove = max(0.0, rect.top - safeTop);
              final spaceBelow =
                  max(0.0, (screen.height - safeBottom) - rect.bottom);
              final placeBelow = spaceBelow >= spaceAbove;
              final avail = placeBelow ? spaceBelow : spaceAbove;
              final arrowGap = (avail - 180.0).clamp(24.0, 42.0);
              final maxCardH = max(120.0, avail - arrowGap - 4.0);

              final cardW = min(screen.width - 32.0, 340.0);
              final cardLeft = (rect.center.dx - cardW / 2)
                  .clamp(16.0, screen.width - cardW - 16.0);

              final double? cardTop =
                  placeBelow ? (rect.bottom + arrowGap) : null;
              final double? cardBottom =
                  placeBelow ? null : (screen.height - (rect.top - arrowGap));

              final targetTargetX =
                  rect.center.dx.clamp(rect.left + 16.0, rect.right - 16.0);
              final cardAnchorX =
                  lerpDouble(cardLeft + cardW / 2, targetTargetX, 0.32)!;
              final bob = sin(pulse * pi) * 2.5;
              final arrowStart = placeBelow
                  ? Offset(cardAnchorX, cardTop! - 4.0)
                  : Offset(cardAnchorX, (screen.height - cardBottom!) + 4.0);
              final arrowEnd = placeBelow
                  ? Offset(targetTargetX, rect.bottom + 6.0 + bob)
                  : Offset(targetTargetX, rect.top - 6.0 - bob);
              final showArrow = (arrowStart - arrowEnd).distance >= 18.0;

              return Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _next,
                      child: CustomPaint(
                        painter: _SpotlightBackdropPainter(
                          rect: rect,
                          radius: radius,
                          pulse: pulse,
                          glowColor: kSpeakGreen,
                        ),
                      ),
                    ),
                  ),
                  if (showArrow)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _CurvedArrowPainter(
                            start: arrowStart,
                            end: arrowEnd,
                            screenWidth: screen.width,
                            glowColor: kSpeakGreen,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: cardLeft,
                    width: cardW,
                    top: cardTop,
                    bottom: cardBottom,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: maxCardH),
                      child: Container(
                        key: const ValueKey('kata_coach_card'),
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        decoration: BoxDecoration(
                          color: k.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: k.line.withValues(alpha: 0.7),
                            width: 0.8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0A1622)
                                  .withValues(alpha: 0.28),
                              blurRadius: 28,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: k.tint,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '第 ${_index + 1} / $total 步',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: k.deep,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures()
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => Navigator.of(context).pop(),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 3,
                                      ),
                                      child: Text(
                                        '跳过',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: k.t3,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                step.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: k.text,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                step.description,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.48,
                                  color: k.t2,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  for (var i = 0; i < total; i++) ...[
                                    AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      width: i == _index ? 16 : 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: i == _index
                                            ? kSpeakGreen
                                            : k.line,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                    ),
                                    if (i + 1 < total) const SizedBox(width: 4),
                                  ],
                                  const Spacer(),
                                  if (_index > 0) ...[
                                    TextButton(
                                      onPressed: _prev,
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        minimumSize: const Size(0, 34),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        '上一步',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  FilledButton(
                                    onPressed: _next,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: kSpeakGreen,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      minimumSize: const Size(0, 34),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                    ),
                                    child: Text(
                                      isLast ? '知道了' : '下一步',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _SpotlightBackdropPainter extends CustomPainter {
  const _SpotlightBackdropPainter({
    required this.rect,
    required this.radius,
    required this.pulse,
    required this.glowColor,
  });

  final Rect rect;
  final double radius;
  final double pulse;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Offset.zero & size);
    final holeRRect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final holePath = Path()..addRRect(holeRRect);
    final scrimPath =
        Path.combine(PathOperation.difference, fullPath, holePath);

    canvas.drawPath(
      scrimPath,
      Paint()..color = const Color(0xFF0E1C2A).withValues(alpha: 0.66),
    );

    canvas.drawRRect(
      holeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..color = glowColor.withValues(alpha: 0.34 + 0.18 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    canvas.drawRRect(
      holeRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = Colors.white.withValues(alpha: 0.94),
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightBackdropPainter old) =>
      old.rect != rect ||
      old.radius != radius ||
      old.pulse != pulse ||
      old.glowColor != glowColor;
}

class _CurvedArrowPainter extends CustomPainter {
  const _CurvedArrowPainter({
    required this.start,
    required this.end,
    required this.screenWidth,
    required this.glowColor,
  });

  final Offset start;
  final Offset end;
  final double screenWidth;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = (start.dy + end.dy) / 2;
    final dx = end.dx - start.dx;
    final double bow = dx.abs() < 20
        ? (end.dx > screenWidth * 0.5 ? -26.0 : 26.0)
        : dx.sign * -24.0;
    final ctrl = Offset(
      ((start.dx + end.dx) / 2 + bow).clamp(18.0, screenWidth - 18.0),
      midY,
    );

    final shaftPath = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);

    final angle = atan2(end.dy - ctrl.dy, end.dx - ctrl.dx);
    const wingLen = 11.5;
    const spread = 0.54;
    final wingA = Offset(
      end.dx - wingLen * cos(angle - spread),
      end.dy - wingLen * sin(angle - spread),
    );
    final wingB = Offset(
      end.dx - wingLen * cos(angle + spread),
      end.dy - wingLen * sin(angle + spread),
    );
    final headPath = Path()
      ..moveTo(wingA.dx, wingA.dy)
      ..lineTo(end.dx, end.dy)
      ..lineTo(wingB.dx, wingB.dy);

    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = glowColor.withValues(alpha: 0.38)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(shaftPath, haloPaint);
    canvas.drawPath(headPath, haloPaint);

    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    canvas.drawPath(shaftPath, linePaint);
    canvas.drawPath(headPath, linePaint);

    canvas.drawCircle(start, 3.2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _CurvedArrowPainter old) =>
      old.start != start ||
      old.end != end ||
      old.screenWidth != screenWidth ||
      old.glowColor != glowColor;
}
