library;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models.dart' show MemoryBands, kEmptyBands;
import '../theme/k_colors.dart';
import 'memory_ring.dart'
    show kMemorySegmentsOf, MemorySegmentBar, memoryBandCounts;
import 'segmented_pill_bar.dart';
import 'speak_button.dart' show kSpeakGreen;

typedef TopicProgressItem = ({
  String topic,
  int total,
  int started,
  MemoryBands bands,
});

enum _ChartMode { bands, share }

enum _SortMode { count, weakest, strongest }

/// 统计页「主题」Tab 主视图：
/// 1. 顶部 3 格概览（已涉猎主题 / 最牢固 / 最薄弱）
/// 2. 环形扇形图（切换：五档掌握分布 ↔ Top 6 主题词条人次占比）
///    - 扇区不内嵌文字（`showTitle: false`），所有标签进独立图例，杜绝重叠；
///    - 窄屏（< 340）自动上下堆叠，宽屏左右并排；
///    - 点击下方任意主题行可联动切为该主题的五档分布。
/// 3. 「主题地图」列表（排序 + 展开全部 + 五档分段条 + 跳转该主题词库）。
///
/// ⚠️ 保持既有测试锁定的两句文案：`主题地图` 与 `一个词可以同时属于多个主题`。
class TopicStatsView extends StatefulWidget {
  const TopicStatsView({
    super.key,
    required this.topics,
    required this.overallBands,
    required this.overallTotal,
    this.onOpenTopic,
  });

  final List<TopicProgressItem> topics;
  final MemoryBands overallBands;
  final int overallTotal;
  final ValueChanged<TopicProgressItem>? onOpenTopic;

  @override
  State<TopicStatsView> createState() => _TopicStatsViewState();
}

class _TopicStatsViewState extends State<TopicStatsView> {
  _ChartMode _chartMode = _ChartMode.bands;
  _SortMode _sortMode = _SortMode.count;
  bool _expanded = false;
  String? _selectedTopic;
  int _touchedIndex = -1;

  static const _sharePalette = <Color>[
    Color(0xFF2E9A7A),
    Color(0xFF3E7CB1),
    Color(0xFFE09F3E),
    Color(0xFFD66853),
    Color(0xFF7B6D8D),
    Color(0xFF5FA8A0),
    Color(0xFF9AA5B1),
  ];

  static double _masteryRate(TopicProgressItem t) {
    if (t.total <= 0) return 0;
    return (t.bands.mastered + t.bands.familiar) / t.total;
  }

  TopicProgressItem? get _selectedItem {
    if (_selectedTopic == null) return null;
    for (final t in widget.topics) {
      if (t.topic == _selectedTopic) return t;
    }
    return null;
  }

  List<TopicProgressItem> _sortedTopics() {
    final list = [...widget.topics];
    switch (_sortMode) {
      case _SortMode.count:
        list.sort((a, b) {
          final c = b.total.compareTo(a.total);
          return c != 0 ? c : a.topic.compareTo(b.topic);
        });
      case _SortMode.weakest:
        list.sort((a, b) {
          final c = _masteryRate(a).compareTo(_masteryRate(b));
          if (c != 0) return c;
          final c2 = b.total.compareTo(a.total);
          return c2 != 0 ? c2 : a.topic.compareTo(b.topic);
        });
      case _SortMode.strongest:
        list.sort((a, b) {
          final c = _masteryRate(b).compareTo(_masteryRate(a));
          if (c != 0) return c;
          final c2 = b.total.compareTo(a.total);
          return c2 != 0 ? c2 : a.topic.compareTo(b.topic);
        });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final topics = widget.topics;
    if (topics.isEmpty) {
      return _TopicCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('主题地图',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Text(
              '还没有加入记忆的词，先选几个词库开始学。',
              style: TextStyle(fontSize: 12, color: context.k.nT2),
            ),
          ],
        ),
      );
    }

    final selected = _selectedItem;
    final candidates = topics.where((t) => t.started >= 3).toList();
    final pool = candidates.isNotEmpty ? candidates : topics;
    final strongest = pool.reduce((a, b) {
      final cmp = _masteryRate(a).compareTo(_masteryRate(b));
      if (cmp != 0) return cmp > 0 ? a : b;
      return a.total >= b.total ? a : b;
    });
    final weakest = pool.reduce((a, b) {
      final cmp = _masteryRate(a).compareTo(_masteryRate(b));
      if (cmp != 0) return cmp < 0 ? a : b;
      return a.total >= b.total ? a : b;
    });

    final sorted = _sortedTopics();
    final visible =
        _expanded || sorted.length <= 8 ? sorted : sorted.take(8).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _summaryRow(context, topics.length, strongest, weakest),
        const SizedBox(height: 12),
        _chartCard(context, selected),
        const SizedBox(height: 12),
        _topicListCard(context, sorted, visible, selected),
      ],
    );
  }

  Widget _summaryRow(
    BuildContext context,
    int count,
    TopicProgressItem strongest,
    TopicProgressItem weakest,
  ) {
    final sPct = (_masteryRate(strongest) * 100).round();
    final wPct = (_masteryRate(weakest) * 100).round();
    return Row(
      children: [
        Expanded(
          child: _SummaryMiniCard(
            label: '已涉猎主题',
            value: '$count',
            sub: '有记录主题',
            valueColor: context.k.nT1,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryMiniCard(
            label: '最牢固主题',
            value: strongest.topic,
            sub: '掌握 $sPct%',
            valueColor: kSpeakGreen,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _SummaryMiniCard(
            label: '最薄弱主题',
            value: weakest.topic,
            sub: '掌握 $wPct%',
            valueColor: context.k.s3,
          ),
        ),
      ],
    );
  }

  Widget _chartCard(BuildContext context, TopicProgressItem? selected) {
    final captionColor = context.k.nT2;
    return _TopicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '主题分布',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              if (selected != null && _chartMode == _ChartMode.bands)
                Flexible(
                  child: GestureDetector(
                    key: const ValueKey('topic-clear-selection'),
                    onTap: () => setState(() {
                      _selectedTopic = null;
                      _touchedIndex = -1;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: kSpeakGreen.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              selected.topic,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: kSpeakGreen,
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(Icons.close,
                              size: 13, color: kSpeakGreen),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedPillBar(
            activeIndex: _chartMode.index,
            labels: const ['掌握分布', '主题占比'],
            compact: true,
            padding: EdgeInsets.zero,
            onChanged: (i) => setState(() {
              _chartMode = _ChartMode.values[i];
              _touchedIndex = -1;
            }),
          ),
          const SizedBox(height: 14),
          if (_chartMode == _ChartMode.bands)
            _bandsDonut(context, selected)
          else
            _shareDonut(context),
          const SizedBox(height: 10),
          Text(
            _chartMode == _ChartMode.bands
                ? (selected == null
                    ? '当前展示全库已加入记忆的词（点击下方任意主题可单独查看该主题）'
                    : '当前仅统计「${selected.topic}」内已加入记忆的 ${selected.total} 个词')
                : '按主题词条人次占比（取前 6 个主题，同一词跨主题会重复计数）',
            style: TextStyle(fontSize: 11.5, color: captionColor),
          ),
        ],
      ),
    );
  }

  Widget _bandsDonut(BuildContext context, TopicProgressItem? selected) {
    final bands = selected?.bands ?? widget.overallBands;
    final total = selected?.total ??
        (widget.overallTotal > 0
            ? widget.overallTotal
            : memoryBandCounts(bands).fold<int>(0, (a, b) => a + b));
    final segs = kMemorySegmentsOf(context);
    final counts = memoryBandCounts(bands);
    final solid = bands.mastered + bands.familiar;
    final pct = total > 0 ? ((solid / total) * 100).round() : 0;

    final entries = <({
      int index,
      String label,
      Color color,
      int value,
      String? topicKey,
    })>[
      for (var i = 0; i < segs.length; i++)
        (
          index: i,
          label: segs[i].label,
          color: segs[i].color,
          value: counts[i],
          topicKey: null,
        ),
    ];

    final active = _touchedIndex >= 0 && _touchedIndex < entries.length
        ? entries[_touchedIndex]
        : null;
    final centerTop = active != null
        ? '${total > 0 ? ((active.value / total) * 100).round() : 0}%'
        : '$pct%';
    final centerSub =
        active != null ? '${active.label} ${active.value}' : '掌握 $solid/$total';

    return _ResponsiveDonut(
      entries: entries,
      total: total,
      touchedIndex: _touchedIndex,
      centerTop: centerTop,
      centerSub: centerSub,
      centerColor: active?.color ?? kSpeakGreen,
      onTouch: (idx) => setState(() => _touchedIndex = idx),
    );
  }

  Widget _shareDonut(BuildContext context) {
    final byCount = [...widget.topics]
      ..sort((a, b) {
        final c = b.total.compareTo(a.total);
        return c != 0 ? c : a.topic.compareTo(b.topic);
      });
    final topN = byCount.take(6).toList();
    final rest = byCount.skip(6).toList();
    final restSum = rest.fold<int>(0, (s, t) => s + t.total);
    final sumTotal = byCount.fold<int>(0, (s, t) => s + t.total);

    final entries = <({
      int index,
      String label,
      Color color,
      int value,
      String? topicKey,
    })>[
      for (var i = 0; i < topN.length; i++)
        (
          index: i,
          label: topN[i].topic,
          color: _sharePalette[i % _sharePalette.length],
          value: topN[i].total,
          topicKey: topN[i].topic,
        ),
      if (restSum > 0)
        (
          index: topN.length,
          label: '其他 ${rest.length} 项',
          color: _sharePalette.last,
          value: restSum,
          topicKey: null,
        ),
    ];

    final active = _touchedIndex >= 0 && _touchedIndex < entries.length
        ? entries[_touchedIndex]
        : null;
    final centerTop = active != null
        ? '${sumTotal > 0 ? ((active.value / sumTotal) * 100).round() : 0}%'
        : '${widget.topics.length}';
    final centerSub =
        active != null ? '${active.label} ${active.value}' : '主题总数';

    return _ResponsiveDonut(
      entries: entries,
      total: sumTotal,
      touchedIndex: _touchedIndex,
      centerTop: centerTop,
      centerSub: centerSub,
      centerColor: active?.color ?? context.k.nT1,
      onTouch: (idx) {
        setState(() {
          _touchedIndex = idx;
          if (idx >= 0 && idx < entries.length && entries[idx].topicKey != null) {
            _selectedTopic = entries[idx].topicKey;
          }
        });
      },
    );
  }

  Widget _topicListCard(
    BuildContext context,
    List<TopicProgressItem> sorted,
    List<TopicProgressItem> visible,
    TopicProgressItem? selected,
  ) {
    final k = context.k;
    return _TopicCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '主题地图',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '点选主题联动上方环形图，点右侧箭头进入该主题词库',
            style: TextStyle(fontSize: 11.5, color: k.nT2),
          ),
          const SizedBox(height: 10),
          SegmentedPillBar(
            activeIndex: _sortMode.index,
            labels: const ['词数最多', '掌握率低', '掌握率高'],
            compact: true,
            padding: EdgeInsets.zero,
            onChanged: (i) => setState(() => _sortMode = _SortMode.values[i]),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < visible.length; i++) ...[
            _TopicMapRow(
              item: visible[i],
              selected: selected?.topic == visible[i].topic,
              onSelect: () => setState(() {
                final same = _selectedTopic == visible[i].topic;
                _selectedTopic = same ? null : visible[i].topic;
                _chartMode = _ChartMode.bands;
                _touchedIndex = -1;
              }),
              onOpen: widget.onOpenTopic == null
                  ? null
                  : () => widget.onOpenTopic!(visible[i]),
            ),
            if (i < visible.length - 1) const SizedBox(height: 8),
          ],
          if (sorted.length > 8) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                key: const ValueKey('topic-expand-toggle'),
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
                label: Text(
                  _expanded ? '收起前 8 个' : '展开全部（共 ${sorted.length} 个主题）',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            '一个词可以同时属于多个主题，各主题的词数加起来会大于总词数，'
            '所以这里只能横着比，不能加起来算。',
            style: TextStyle(fontSize: 11.5, color: k.nT2),
          ),
        ],
      ),
    );
  }
}

class _ResponsiveDonut extends StatelessWidget {
  const _ResponsiveDonut({
    required this.entries,
    required this.total,
    required this.touchedIndex,
    required this.centerTop,
    required this.centerSub,
    required this.centerColor,
    required this.onTouch,
  });

  final List<({
    int index,
    String label,
    Color color,
    int value,
    String? topicKey,
  })> entries;
  final int total;
  final int touchedIndex;
  final String centerTop;
  final String centerSub;
  final Color centerColor;
  final ValueChanged<int> onTouch;

  static const double _chartBoxSize = 148;
  static const double _centerRadius = 46;
  static const double _baseThickness = 18;
  static const double _activeThickness = 23;

  @override
  Widget build(BuildContext context) {
    final nonZero = entries.where((e) => e.value > 0).toList();
    final sections = nonZero.isEmpty
        ? [
            PieChartSectionData(
              value: 1,
              color: context.k.nFaint2.withValues(alpha: 0.2),
              radius: _baseThickness,
              showTitle: false,
            ),
          ]
        : [
            for (final e in nonZero)
              PieChartSectionData(
                value: e.value.toDouble(),
                color: e.color,
                radius:
                    e.index == touchedIndex ? _activeThickness : _baseThickness,
                showTitle: false,
              ),
          ];

    final chart = SizedBox(
      width: _chartBoxSize,
      height: _chartBoxSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sections: sections,
              centerSpaceRadius: _centerRadius,
              sectionsSpace: nonZero.length > 1 ? 1.8 : 0,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(
                touchCallback: (event, response) {
                  if (!event.isInterestedForInteractions) return;
                  final idx = response?.touchedSection?.touchedSectionIndex ?? -1;
                  if (idx >= 0 && idx < nonZero.length) {
                    final target = nonZero[idx].index;
                    onTouch(target == touchedIndex ? -1 : target);
                  } else if (event is FlTapUpEvent) {
                    onTouch(-1);
                  }
                },
              ),
            ),
          ),
          // 中心文字严格限定在直径 78px 内并用 FittedBox 缩放，绝不可能压到圆环
          IgnorePointer(
            child: SizedBox(
              width: 78,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      centerTop,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: centerColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      centerSub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: context.k.nT2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final e in entries)
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: e.value <= 0
                ? null
                : () => onTouch(e.index == touchedIndex ? -1 : e.index),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: e.index == touchedIndex
                    ? e.color.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: e.color,
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      e.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: e.index == touchedIndex
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: context.k.nT1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${e.value}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.k.nT1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 5),
                  SizedBox(
                    width: 34,
                    child: Text(
                      total > 0 ? '${((e.value / total) * 100).round()}%' : '0%',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.k.nT2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 340) {
          return Column(
            children: [
              Center(child: chart),
              const SizedBox(height: 12),
              legend,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            chart,
            const SizedBox(width: 14),
            Expanded(child: legend),
          ],
        );
      },
    );
  }
}

class _TopicMapRow extends StatelessWidget {
  const _TopicMapRow({
    required this.item,
    required this.selected,
    required this.onSelect,
    this.onOpen,
  });

  final TopicProgressItem item;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final solid = item.bands.mastered + item.bands.familiar;
    final pct = item.total > 0 ? ((solid / item.total) * 100).round() : 0;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onSelect,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? kSpeakGreen.withValues(alpha: 0.08)
              : k.nFaint2.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? kSpeakGreen.withValues(alpha: 0.55)
                : k.line.withValues(alpha: 0.45),
            width: selected ? 1.1 : 0.7,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.topic,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: k.nT1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: pct >= 50 ? kSpeakGreen : k.nT2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$solid/${item.total}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: k.nT2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (onOpen != null) ...[
                  const SizedBox(width: 2),
                  InkResponse(
                    radius: 16,
                    onTap: onOpen,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: k.nFaint2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            MemorySegmentBar(
              counts: memoryBandCounts(
                item.total > 0 ? item.bands : kEmptyBands,
              ),
              height: 7,
              radius: 4,
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMiniCard extends StatelessWidget {
  const _SummaryMiniCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.valueColor,
  });

  final String label;
  final String value;
  final String sub;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return _TopicCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: k.nT2),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: k.nFaint2),
          ),
        ],
      ),
    );
  }
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({required this.child, this.padding});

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
