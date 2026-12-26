library;

import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/k_colors.dart';
import '../ai_tools.dart' show AiHomeTabs;
import '../app_state.dart';
import '../db.dart';
import '../fsrs.dart';
import '../models.dart' show MemoryBands, kEmptyBands;
import '../ratings.dart';
import '../skill_overview.dart';
import '../widgets/day_stats_sheet.dart';
import '../widgets/k_polish.dart';
import '../widgets/kata_coach_tour.dart';
import '../widgets/memory_ring.dart'
    show kMemorySegmentsOf, MemorySegmentBar, memoryBandCounts;
import '../widgets/review_heatmap.dart';
import '../widgets/segmented_pill_bar.dart';
import '../widgets/skill_overview_card.dart';
import '../widgets/speak_button.dart' show kSpeakGreen;
import '../widgets/study_report_sheet.dart';
import 'listening_lab_screen.dart';
import 'sentence_lab_screen.dart';
import 'speaking_lab_screen.dart';
import 'text_reader_screen.dart';
import 'writing_lab_screen.dart';

part 'stats_charts.dart';

const TextStyle kStatTitle =
    TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
const TextStyle kStatBig = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    fontFeatures: [FontFeature.tabularFigures()]);
const TextStyle kStatBody = TextStyle(fontSize: 13);
const double kStatCaptionSize = 11.5;

TextStyle statCaption(BuildContext context) => TextStyle(
    fontSize: kStatCaptionSize, color: context.k.nFaint2, height: 1.4);

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.k.line.withValues(alpha: 0.75),
          width: 0.8,
        ),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

double statStep(num max, List<double> candidates) {
  for (final s in candidates) {
    if (max / s <= 4) return s;
  }
  return candidates.last;
}

double statIntStep(num max) =>
    statStep(max, [1, 2, 5, 10, 20, 25, 50, 100, 200, 500, 1000, 2000, 5000]);

double statPctStep(num max) => statStep(max, [0.05, 0.1, 0.2, 0.25, 0.5, 1.0]);

bool statBinVisible(int reviews) => reviews >= statBinMinReviews;
bool statBinSolid(int reviews) => reviews >= statBinSolidReviews;

const int statBinMinReviews = 10;

const int statBinSolidReviews = 30;

double statAxisMax(num max, double step) {
  if (max <= 0) return step;
  return step * (max / step).ceil();
}

String statDayLabel(DateTime d) => '${d.month}/${d.day}';

String _trendHint(int mode) => switch (mode) {
      0 => '每个点 = 当天过过的词数：一个词一天只算 1 次，按它「第一次作答」'
          '时的评分分四条折线（轻松／记得／吃力／再记，见下方图例），浅灰面积是总量',
      1 => '每个点 = 这 7 天的「当天过过词数」之和（今天往前滚动取 30 段），'
          '四条折线分别对应四档，浅灰面积是总量',
      _ => '每个点 = 该自然月里各天「过过词数」之和，四条折线分别对应四档，浅灰面积是总量',
    };

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, this.focusTick});

  final ValueNotifier<int>? focusTick;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen>
    with TickerProviderStateMixin {

  late final TabController _tab = TabController(length: 4, vsync: this);

  Map<String, int> _today = {};
  int _streak = 0;
  List<ForgetBin> _forgetCurve = [];

  int get _forgetReviews => _forgetCurve.fold(0, (a, b) => a + b.reviews);

  Map<String, ({int easy, int know, int fuzzy, int forget})> _daily = {};

  int _trendMode = 0;

  int _trendUnit = 0;

  double? _medianS;

  List<double> _stabilities = const [];

  double? _recallRate;

  Map<String, int> _dailySeconds = {};

  MemoryBands _bands = kEmptyBands;
  int _memTotal = 0;

  List<({String topic, int total, int started, MemoryBands bands})> _topics =
      [];
  List<({DateTime day, int count})> _upcoming = const [];
  SkillOverview? _skills;

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    widget.focusTick?.addListener(_load);
  }

  @override
  void dispose() {
    widget.focusTick?.removeListener(_load);
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    // 首屏「总览」必需数据优先并发/单次加载，避免被次级 Tab 拖住整页骨架屏
    final today = await app.db.todayStats();
    final streak = await app.db.streakDays();
    final curveAndRecall = await app.db.forgetCurveAndRecall();
    final daily = await app.db.dailyWordRatingCounts(days: 950);
    final progress = await app.db.bookProgress(null, includeAll: false);
    SkillOverview? skills;
    try {
      skills = await SkillOverview.load(app.db);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _today = today;
      _streak = streak;
      _recallRate = curveAndRecall.recallRate;
      _forgetCurve = curveAndRecall.bins;
      _daily = daily;
      _bands = progress.bands;
      _memTotal = progress.total;
      _skills = skills;
      _loading = false;
    });
    // 次级 Tab（主题/趋势/模型）后台补齐，不阻塞总览首屏
    final stabilities = await app.db.learnedStabilities();
    double? medianS;
    if (stabilities.isNotEmpty) {
      final mid = stabilities.length ~/ 2;
      medianS = stabilities.length.isOdd
          ? stabilities[mid]
          : (stabilities[mid - 1] + stabilities[mid]) / 2;
    }
    final seconds = await app.db.dailyStudySeconds(days: 90);
    final topics = await app.db.topicProgress(top: 8);
    final upcoming = await app.db.upcomingDueByDay(days: 14);
    if (!mounted) return;
    setState(() {
      _stabilities = stabilities;
      _medianS = medianS;
      _dailySeconds = seconds;
      _topics = topics;
      _upcoming = upcoming;
    });
  }

  Future<void> _openSkillStudio(SkillKind kind) async {
    final page = switch (kind) {
      SkillKind.listening => const ListeningLabScreen(),
      SkillKind.speaking => const SpeakingLabScreen(),
      SkillKind.reading => const TextReaderScreen(),
      SkillKind.writing => const WritingLabScreen(),
      SkillKind.translation => const SentenceLabScreen(),
    };
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) unawaited(_load());
  }

  void _openStudyReport() {
    final totalSec = _dailySeconds.values.fold<int>(0, (a, b) => a + b);
    final data = StudyReportData(
      generatedAt: DateTime.now(),
      streakDays: _streak,
      todayTotal: _today['total'] ?? 0,
      todayNew: _today['new'] ?? 0,
      totalStarted:
          _bands.mastered + _bands.familiar + _bands.fair + _bands.weak,
      totalEnrolled: _memTotal,
      bands: _bands,
      recallRate: _recallRate,
      medianStabilityDays: _medianS,
      totalStudyMinutes: (totalSec / 60).round(),
      last14DaysActive: computeLast14DaysActive(_daily),
      currentBookName: context.read<AppState>().book?.name,
    );
    showStudyReportSheet(context, data);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.k.nBg,
      appBar: AppBar(
        title: const Text('统计'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          IconButton(
            key: const ValueKey('stats.report'),
            icon: const Icon(Icons.ios_share_outlined),
            tooltip: '生成学习战报',
            onPressed: _loading ? null : _openStudyReport,
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: CoachAnchor(
            id: 'stats.tabs',
            child: SegmentedTabPillBar(
              controller: _tab,
              labels: const ['总览', '主题', '趋势', '模型'],
            ),
          ),
        ),
      ),
      body: _loading
          ? const KSkeletonPage(key: Key('stats.skeleton'))
          : TabBarView(
              controller: _tab,
              children: [

                _page([
                  CoachAnchor(id: 'stats.hero', child: _summaryHeader()),
                  const SizedBox(height: 14),
                  _sectionLabel('掌握情况'),
                  const SizedBox(height: 8),
                  _masteryCard(),
                  const SizedBox(height: 14),
                  ReviewHeatmapCard(daily: _daily),
                  const SizedBox(height: 14),
                  if (_skills != null) ...[
                    SkillOverviewCard(
                      overview: _skills!,
                      onTapSkill: _openSkillStudio,
                    ),
                    const SizedBox(height: 14),
                  ],
                  CoachAnchor(id: 'stats.report', child: _reportActionCard()),
                  const SizedBox(height: 20),
                  _sourceFooter(context),
                ]),

                _page([
                  _topicMapCard(),
                  const SizedBox(height: 20),
                  _sourceFooter(context),
                ]),

                _trendPage(context),

                _page([
                  _memoryCurveCard(),
                  const SizedBox(height: 12),
                  _forgetCurveCard(),
                ]),
              ],
            ),
    );
  }

  Widget _sourceFooter(BuildContext context) => Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_user_outlined,
                size: 13, color: context.k.nFaint2),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '数据来源：本机学习记录 · 音标参考 KBBI（本版不含 KBBI 释义）',
                style: TextStyle(fontSize: 11, color: context.k.nFaint2),
              ),
            ),
          ],
        ),
      );

  Widget _page(List<Widget> children) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 84),
          children: children,
        ),
      );

  Widget _trendPage(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final h = math.max(360.0, box.maxHeight - 74);
        return RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 84),
            child: Column(
              children: [
                SizedBox(height: h, child: _trendCard()),
                const SizedBox(height: 14),
                _upcomingForecastCard(),
                const SizedBox(height: 20),
                _sourceFooter(context),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _upcomingForecastCard() {
    final k = context.k;
    final items = _upcoming;
    final total = items.fold<int>(0, (a, b) => a + b.count);
    final peak = items.fold<int>(0, (m, e) => math.max(m, e.count));
    final step = statIntStep(peak);
    final axisMax = statAxisMax(peak, step);
    return Container(
      key: const ValueKey('stats.upcomingForecast'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('未来 14 天到期预报',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: k.text)),
              ),
              const SizedBox(width: 8),
              Text('共 $total 张 · 峰值 $peak',
                  style: TextStyle(fontSize: 11.5, color: k.t3)),
            ],
          ),
          const SizedBox(height: 4),
          Text('含今日待复习与逾期积压，方便评估是否控制新词量',
              style: TextStyle(fontSize: 11.5, color: k.t3)),
          const SizedBox(height: 14),
          if (items.isEmpty || total == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('未来 14 天暂无到期复习计划',
                    style: TextStyle(fontSize: 12.5, color: k.t3)),
              ),
            )
          else
            SizedBox(
              height: 165,
              child: BarChart(
                BarChartData(
                  maxY: axisMax,
                  minY: 0,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: step,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: k.line,
                      strokeWidth: 0.6,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: step,
                        getTitlesWidget: (v, _) => Text(
                          v.toInt().toString(),
                          style: TextStyle(fontSize: 10, color: k.t3),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= items.length) {
                            return const SizedBox.shrink();
                          }
                          if (i != 0 && i % 3 != 0 && i != items.length - 1) {
                            return const SizedBox.shrink();
                          }
                          final label =
                              i == 0 ? '今' : statDayLabel(items[i].day);
                          return Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(label,
                                style: TextStyle(fontSize: 10, color: k.t3)),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => k.text.withValues(alpha: 0.88),
                      getTooltipItem: (group, _, rod, __) {
                        final i = group.x;
                        final d = items[i].day;
                        final lbl = i == 0 ? '今天（含逾期）' : statDayLabel(d);
                        return BarTooltipItem(
                          '$lbl：${rod.toY.round()} 张',
                          TextStyle(
                            color: k.surface,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < items.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: items[i].count.toDouble(),
                            width: 10,
                            color: i == 0 ? k.deep : k.brand,
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4)),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 2),
        child: Text(text,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: context.k.g700)),
      );

  String _headline() {
    final todayWords = (_today['new'] ?? 0) + (_today['review'] ?? 0);
    if (todayWords == 0) {
      return _streak > 0 ? '今天还没开始，连续 $_streak 天的记录别断在这儿' : '今天还没开始，先过几个词吧';
    }
    if (_streak >= 2) return '今天已过 $todayWords 个词，连续 $_streak 天';
    return '今天已过 $todayWords 个词';
  }

  Widget _summaryHeader() {
    final newW = _today['new'] ?? 0;
    final revW = _today['review'] ?? 0;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            context.k.brand.withValues(alpha: isLight ? 0.09 : 0.14),
            context.k.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: context.k.brand.withValues(alpha: 0.18),
          width: 1,
        ),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: context.k.brand.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: kSpeakGreen.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.insights_outlined,
                    size: 16, color: kSpeakGreen),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_headline(),
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35)),
              ),
              if (newW + revW == 0 && AiHomeTabs.select != null) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => AiHomeTabs.select!(0),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: context.k.tint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '去学习 ›',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.k.deep,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _QuadCell(
                value: '$newW',
                label: '今日新学',
                color: kSpeakGreen,
              ),
              const SizedBox(width: 8),
              _QuadCell(
                value: '$revW',
                label: '今日复习',
                color: context.k.q2,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _QuadCell(
                value: '$_streak',
                label: '连续天数',
                color: context.k.q3,
              ),
              const SizedBox(width: 8),
              _QuadCell(
                value: _recallRate == null
                    ? '—'
                    : '${(_recallRate! * 100).round()}%',
                label: '总体回忆率',
                color: context.k.q4,
              ),
            ],
          ),
          const SizedBox(height: 14),

          Divider(height: 1, thickness: 0.5, color: context.k.line),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('近 30 天学习时长',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: context.k.nT2)),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.k.brand.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(_recentSecondsLabel(),
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: context.k.deep)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: _Sparkline(series: _last30Seconds()),
          ),
        ],
      ),
    );
  }

  String _recentSecondsLabel() {
    final list = _last30Seconds();
    final total = list.fold<int>(0, (a, b) => a + b);
    if (total < 60) return '共 $total 秒';
    if (total < 3600) return '共 ${(total / 60).round()} 分钟';
    return '共 ${(total / 3600).toStringAsFixed(1)} 小时';
  }

  List<int> _last30Seconds() {
    final sNow = DateTime.now().subtract(const Duration(hours: AppDb.kRolloverHour));
    final today = DateTime(sNow.year, sNow.month, sNow.day);
    String key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    return [
      for (var i = 29; i >= 0; i--)
        _dailySeconds[key(today.subtract(Duration(days: i)))] ?? 0
    ];
  }

  Widget _masteryCard() {
    final counts = memoryBandCounts(_bands);

    final segs = kMemorySegmentsOf(context);
    return StatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('记忆分布', style: kStatTitle),
              const Spacer(),

              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: context.k.nFaint2.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('在记忆 $_memTotal 词',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: context.k.nT2)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          MemorySegmentBar(counts: counts, height: 12, radius: 6),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            children: [
              for (var i = 0; i < segs.length; i++)
                _LegendDot(
                  color: segs[i].color,
                  label: segs[i].label,
                  value: counts[i],
                  total: _memTotal,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _reportActionCard() {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('stats.reportButton'),
        borderRadius: BorderRadius.circular(16),
        onTap: _openStudyReport,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                kSpeakGreen.withValues(alpha: isLight ? 0.14 : 0.22),
                context.k.surface,
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: kSpeakGreen.withValues(alpha: 0.28),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: kSpeakGreen.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.ios_share_outlined,
                    size: 19, color: kSpeakGreen),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '生成我的学习战报 · 晒图打卡',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.k.deep,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '导出学习数据卡片，记录你的印尼语进步',
                      style: TextStyle(fontSize: 11.5, color: context.k.nT2),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 20, color: context.k.deep),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topicMapCard() {
    if (_topics.isEmpty) {
      return StatCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('主题地图', style: kStatTitle),
            const SizedBox(height: 10),
            Text('还没有加入记忆的词，先选几个词库开始学。', style: statCaption(context)),
          ],
        ),
      );
    }
    return StatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('主题地图', style: kStatTitle),
          const SizedBox(height: 4),
          Text('每个主题里「记得住」的词占该主题的比例（条越长越牢）', style: statCaption(context)),
          const SizedBox(height: 12),
          for (final t in _topics) ...[
            _TopicBar(topic: t.topic, total: t.total, bands: t.bands),
            const SizedBox(height: 9),
          ],
          Text(
            '一个词可以同时属于多个主题，各主题的词数加起来会大于总词数，'
            '所以这里只能横着比，不能加起来算。',
            style: statCaption(context),
          ),
        ],
      ),
    );
  }

  Widget _trendCard() {
    final chart = _trendUnit == 0
        ? _TrendChart(daily: _daily, mode: _trendMode, onTapDay: _openDay)
        : _RecallRateChart(daily: _daily, mode: _trendMode);
    return StatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('学习趋势', style: kStatTitle),
              const Spacer(),
              _UnitSwitch(
                unit: _trendUnit,
                onChanged: (u) => setState(() => _trendUnit = u),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _TrendModeSwitch(
            mode: _trendMode,
            onChanged: (m) => setState(() => _trendMode = m),
          ),
          const SizedBox(height: 12),
          Expanded(child: chart),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: context.k.nFaint2.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(Icons.info_outline_rounded,
                      size: 14, color: context.k.nFaint2),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _trendUnit == 0
                        ? _trendHint(_trendMode)
                        : '每个点 = 该窗口内「第一次作答就是记得或轻松」的词占全部过词的比例。'
                            '分子分母都取自同一天的第一次作答（与量模式同一份数据）。',
                    style: TextStyle(
                      fontSize: 11,
                      color: context.k.nFaint2,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openDay(DateTime day) => showDayStatsSheet(context, day);

  Widget _memoryCurveCard() {
    final app = context.read<AppState>();
    return StatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('记忆曲线', style: kStatTitle),
              const Spacer(),
              Text('目标保留率 ${(app.retention * 100).round()}%',
                  style: TextStyle(fontSize: 12, color: context.k.nT2)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _medianS == null
                ? '还没有足够的复习数据。曲线按记忆稳定性 S 绘制，'
                    'S 是你的已学词的中位稳定性，学一段时间后这里会变成你自己的曲线。'
                : '曲线 = 全量已学词在「距上次复习 N 天」时的期望回忆率'
                    '（共 ${_stabilities.length} 词，中位稳定性 S = ${_medianS!.toStringAsFixed(1)} 天）。'
                    '实际回忆率 = 跨天复习的回忆成功率。',
            style: statCaption(context),
          ),
          const SizedBox(height: 12),
          SizedBox(
              height: 170,
              child: _MemoryCurveChart(
                targetRetention: app.retention,
                actualRecall: _recallRate,
                medianS: _medianS,
                stabilities: _stabilities,
              )),
        ],
      ),
    );
  }

  Widget _forgetCurveCard() {
    return StatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('遗忘率（按复习间隔）', style: kStatTitle),
              const Spacer(),
              Text('共 $_forgetReviews 次复习',
                  style: TextStyle(fontSize: 12, color: context.k.nT2)),
            ],
          ),
          const SizedBox(height: 8),

          Text(
            '每根柱子 = 距上次复习的天数落在该档时，复习答「再记」'
            '的比例。\n'
            '分母是该档的「复习次数」：一个词一天只算一次、'
            '取当天第一次作答，第一次出现的那天算新学不算复习。\n'
            '同一档里忘得早的词不会被漏掉——'
            '这就是你自己实测出来的遗忘曲线。',
            style: statCaption(context),
          ),
          const SizedBox(height: 12),
          SizedBox(height: 172, child: _ForgetCurveChart(data: _forgetCurve)),
        ],
      ),
    );
  }
}

class _QuadCell extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  const _QuadCell(
      {required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: context.k.surface.withValues(alpha: isLight ? 0.88 : 0.72),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: context.k.line.withValues(alpha: 0.6),
            width: 0.6,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: kStatCaptionSize,
                      fontWeight: FontWeight.w500,
                      color: context.k.nT2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: context.k.g800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final int value;
  final int total;
  const _LegendDot({
    required this.color,
    required this.label,
    required this.value,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final pct = total <= 0 ? 0 : (value / total * 100).round();
    final dim = value == 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: dim ? color.withValues(alpha: 0.35) : color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text('$label $value',
            style: TextStyle(
                fontSize: 12.5,
                color: dim ? context.k.g400 : context.k.g800,
                fontWeight: dim ? FontWeight.w400 : FontWeight.w600)),
        if (!dim && total > 0) ...[
          const SizedBox(width: 3),
          Text('$pct%',
              style: TextStyle(fontSize: 11.5, color: context.k.nFaint2)),
        ],
      ],
    );
  }
}

class _TopicBar extends StatelessWidget {
  final String topic;
  final int total;
  final MemoryBands bands;
  const _TopicBar(
      {required this.topic, required this.total, required this.bands});

  @override
  Widget build(BuildContext context) {
    final solid = bands.mastered + bands.familiar;
    final frac = total <= 0 ? 0.0 : (solid / total).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(topic,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5)),
            ),
            Text('$solid / $total',
                style: TextStyle(
                    fontSize: 11.5,
                    color: context.k.nT2,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
        const SizedBox(height: 4),

        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 8,
            color: context.k.nFaint2.withValues(alpha: 0.12),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: frac,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      kSpeakGreen.withValues(alpha: 0.78),
                      kSpeakGreen,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _UnitSwitch extends StatelessWidget {
  final int unit;
  final void Function(int) onChanged;
  const _UnitSwitch({required this.unit, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const labels = ['词数', '回忆率'];
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: context.k.nFaint2.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < labels.length; i++)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: i == unit ? context.k.surface : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: i == unit && isLight
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(labels[i],
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                i == unit ? FontWeight.w700 : FontWeight.w500,
                            color: i == unit ? context.k.deep : context.k.nT2)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
