library;

import 'dart:async' show unawaited;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart' show MemoryBands;
import '../platform/io_shim.dart';
import '../telemetry.dart';
import '../theme/k_colors.dart';
import 'memory_ring.dart'
    show MemorySegmentBar, kMemorySegmentsOf, memoryBandCounts;

class StudyReportData {
  final DateTime generatedAt;
  final int streakDays;
  final int todayTotal;
  final int todayNew;
  final int totalStarted;
  final int totalEnrolled;
  final MemoryBands bands;
  final double? recallRate;
  final double? medianStabilityDays;
  final int totalStudyMinutes;
  final List<bool> last14DaysActive;
  final String? currentBookName;

  const StudyReportData({
    required this.generatedAt,
    required this.streakDays,
    required this.todayTotal,
    required this.todayNew,
    required this.totalStarted,
    required this.totalEnrolled,
    required this.bands,
    this.recallRate,
    this.medianStabilityDays,
    required this.totalStudyMinutes,
    required this.last14DaysActive,
    this.currentBookName,
  });

  int get active14Days => last14DaysActive.where((e) => e).length;
}

List<bool> computeLast14DaysActive(
  Map<String, ({int easy, int know, int fuzzy, int forget})> daily, {
  DateTime? now,
}) {
  final base = now ?? DateTime.now();
  final today = DateTime(base.year, base.month, base.day);
  return [
    for (var i = 13; i >= 0; i--)
      () {
        final d = today.subtract(Duration(days: i));
        final k =
            '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        final c = daily[k];
        if (c == null) return false;
        return (c.easy + c.know + c.fuzzy + c.forget) > 0;
      }(),
  ];
}

String formatStudyReportText(StudyReportData d) {
  final date =
      '${d.generatedAt.year}-${d.generatedAt.month.toString().padLeft(2, '0')}-${d.generatedAt.day.toString().padLeft(2, '0')}';
  final recallStr =
      d.recallRate == null ? '—' : '${(d.recallRate! * 100).round()}%';
  final stabStr = d.medianStabilityDays == null
      ? '—'
      : '${d.medianStabilityDays!.toStringAsFixed(1)} 天';
  final book = d.currentBookName?.trim();
  final buf = StringBuffer()
    ..writeln('【KataMemo 印尼语学习打卡】$date')
    ..writeln('• 连续学习：${d.streakDays} 天（近14天活跃 ${d.active14Days}/14 天）')
    ..writeln('• 今日完成：${d.todayTotal} 词（新学 ${d.todayNew} 词）')
    ..writeln(
        '• 累计已学：${d.totalStarted} 词（掌握 ${d.bands.mastered} · 熟悉 ${d.bands.familiar}）')
    ..writeln('• 记忆保持率：$recallStr · 中位稳定性：$stabStr · 累计投入：${d.totalStudyMinutes} 分钟');
  if (book != null && book.isNotEmpty) {
    buf.writeln('• 当前词库：$book');
  }
  buf.write('#KataMemo #印尼语学习打卡');
  return buf.toString();
}

Future<StudyReportData> loadStudyReportData(
  AppDb db, {
  String? currentBookName,
}) async {
  final today = await db.todayStats();
  final streak = await db.streakDays();
  final recall = await db.overallRecallRate();
  final stabilities = await db.learnedStabilities();
  double? medianS;
  if (stabilities.isNotEmpty) {
    final mid = stabilities.length ~/ 2;
    medianS = stabilities.length.isOdd
        ? stabilities[mid]
        : (stabilities[mid - 1] + stabilities[mid]) / 2;
  }
  final daily = await db.dailyWordRatingCounts(days: 14);
  final totalSec = await db.totalStudySeconds();
  final progress = await db.bookProgress(null);
  final bands = progress.bands;
  return StudyReportData(
    generatedAt: DateTime.now(),
    streakDays: streak,
    todayTotal: today['total'] ?? 0,
    todayNew: today['new'] ?? 0,
    totalStarted: bands.mastered + bands.familiar + bands.fair + bands.weak,
    totalEnrolled: progress.total,
    bands: bands,
    recallRate: recall,
    medianStabilityDays: medianS,
    totalStudyMinutes: (totalSec / 60).round(),
    last14DaysActive: computeLast14DaysActive(daily),
    currentBookName: currentBookName,
  );
}

Future<void> showStudyReportSheet(
  BuildContext context,
  StudyReportData data,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _StudyReportSheet(data: data),
  );
}

class _StudyReportSheet extends StatefulWidget {
  final StudyReportData data;
  const _StudyReportSheet({required this.data});

  @override
  State<_StudyReportSheet> createState() => _StudyReportSheetState();
}

enum StudyReportTheme { emerald, obsidian, paper }

class _StudyReportSheetState extends State<_StudyReportSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _saving = false;
  StudyReportTheme _theme = StudyReportTheme.emerald;

  Future<void> _saveImage() async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final boundary = _cardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();
      final d = widget.data.generatedAt;
      final stamp =
          '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
      final fileName = 'katamemo-report-$stamp.png';
      if (kIsWeb) {
        await File(fileName).writeAsBytes(bytes);
        messenger?.showSnackBar(
          SnackBar(content: Text('已下载战报图片 $fileName')),
        );
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final out = File('${dir.path}${Platform.pathSeparator}$fileName');
        await out.writeAsBytes(bytes);
        messenger?.showSnackBar(
          SnackBar(content: Text('战报图片已保存：$fileName')),
        );
      }
      if (mounted) {
        try {
          unawaited(TelemetryService.ping(
              context.read<AppState>().db, event: 'report_share'));
        } catch (_) {}
      }
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('图片生成失败，可点击右侧「复制文字战报」')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyText() async {
    final text = formatStudyReportText(widget.data);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    try {
      unawaited(TelemetryService.ping(
          context.read<AppState>().db, event: 'report_share'));
    } catch (_) {}
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('已复制文字战报，可直接粘贴到打卡群')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: k.nBg,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: k.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final item in const [
                  (StudyReportTheme.emerald, '翠绿'),
                  (StudyReportTheme.obsidian, '黑金'),
                  (StudyReportTheme.paper, '纸韵'),
                ]) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(item.$2, style: const TextStyle(fontSize: 12)),
                      selected: _theme == item.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _theme = item.$1),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: RepaintBoundary(
                    key: _cardKey,
                    child: StudyReportCard(data: widget.data, theme: _theme),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveImage,
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: Text(_saving ? '生成中…' : '保存战报图片'),
                    style: FilledButton.styleFrom(
                      backgroundColor: k.brand,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _copyText,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('复制文字战报'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportPalette {
  final List<Color> headerColors;
  final Color surface;
  final Color cardBg;
  final Color highlightBg;
  final Color line;
  final Color accent;
  final Color accentDeep;
  final Color text;
  final Color textMuted;
  final Color textFaint;

  const _ReportPalette({
    required this.headerColors,
    required this.surface,
    required this.cardBg,
    required this.highlightBg,
    required this.line,
    required this.accent,
    required this.accentDeep,
    required this.text,
    required this.textMuted,
    required this.textFaint,
  });

  factory _ReportPalette.of(StudyReportTheme theme, KColors k) =>
      switch (theme) {
        StudyReportTheme.emerald => _ReportPalette(
            headerColors: [k.deep, k.brand],
            surface: k.surface,
            cardBg: k.alt,
            highlightBg: k.tint.withValues(alpha: 0.55),
            line: k.line,
            accent: k.brand,
            accentDeep: k.deep,
            text: k.text,
            textMuted: k.nT2,
            textFaint: k.nFaint2,
          ),
        StudyReportTheme.obsidian => const _ReportPalette(
            headerColors: [Color(0xFF0E151E), Color(0xFF1E2B3C)],
            surface: Color(0xFF131A24),
            cardBg: Color(0xFF1B2431),
            highlightBg: Color(0xFF232C38),
            line: Color(0xFF293545),
            accent: Color(0xFFE6C27A),
            accentDeep: Color(0xFFE6C27A),
            text: Color(0xFFF4F7FA),
            textMuted: Color(0xFFA7B4C4),
            textFaint: Color(0xFF7D8B9D),
          ),
        StudyReportTheme.paper => const _ReportPalette(
            headerColors: [Color(0xFF243B32), Color(0xFF355448)],
            surface: Color(0xFFFAF5EC),
            cardBg: Color(0xFFF1E8D8),
            highlightBg: Color(0xFFE3ECE6),
            line: Color(0xFFDFD5C3),
            accent: Color(0xFF2D5A47),
            accentDeep: Color(0xFF243B32),
            text: Color(0xFF2A241D),
            textMuted: Color(0xFF6B6052),
            textFaint: Color(0xFF8C8070),
          ),
      };
}

class StudyReportCard extends StatelessWidget {
  final StudyReportData data;
  final StudyReportTheme theme;
  const StudyReportCard({
    super.key,
    required this.data,
    this.theme = StudyReportTheme.emerald,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final p = _ReportPalette.of(theme, k);
    final d = data.generatedAt;
    final dateStr =
        '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
    final recallStr =
        data.recallRate == null ? '—' : '${(data.recallRate! * 100).round()}%';
    final stabStr = data.medianStabilityDays == null
        ? '—'
        : '${data.medianStabilityDays!.toStringAsFixed(1)} 天';
    final segments = kMemorySegmentsOf(context);
    final bandValues = [
      data.bands.mastered,
      data.bands.familiar,
      data.bands.fair,
      data.bands.weak,
    ];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.line, width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. Poster Hero Header
          Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: p.headerColors,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -24,
                top: -28,
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              Positioned(
                right: 36,
                bottom: -36,
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'KataMemo · 印尼语学习战报',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.26),
                              width: 0.6,
                            ),
                          ),
                          child: const Text(
                            'FSRS-6',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '连续打卡',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    '${data.streakDays}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 38,
                                      height: 1.05,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '天',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.92),
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                              width: 0.7,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.local_fire_department_rounded,
                                color: Colors.white,
                                size: 15,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '今日完成 ${data.todayTotal} 词',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      data.currentBookName != null &&
                              data.currentBookName!.trim().isNotEmpty
                          ? '$dateStr · 当前词库「${data.currentBookName!.trim()}」'
                          : '$dateStr · 坚持每日抗遗忘记忆',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // 2. Body: 3 KPI Cards + Mastery Strip + 14-Day Calendar + Proverb Footer
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        icon: Icons.menu_book_outlined,
                        label: '累计已学',
                        value: '${data.totalStarted}',
                        unit: '词',
                        palette: p,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _KpiTile(
                        icon: Icons.verified_outlined,
                        label: '记忆保持率',
                        value: recallStr,
                        unit: '',
                        highlight: true,
                        palette: p,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _KpiTile(
                        icon: Icons.timer_outlined,
                        label: '累计投入',
                        value: '${data.totalStudyMinutes} 分钟',
                        unit: '',
                        palette: p,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '词库掌握分布（共加入 ${data.totalEnrolled} 词）',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.textMuted,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.highlightBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.28),
                          width: 0.6,
                        ),
                      ),
                      child: Text(
                        '中位稳定 $stabStr',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: p.accentDeep,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                MemorySegmentBar(
                  counts: memoryBandCounts(data.bands),
                  height: 9,
                  radius: 5,
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < bandValues.length; i++)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: segments[i].color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${segments[i].label} ${bandValues[i]}',
                            style: TextStyle(
                              fontSize: 11,
                              color: p.textFaint,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 15),
                Row(
                  children: [
                    Text(
                      '近 14 天活跃轨迹（${data.active14Days}/14 天）',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.cardBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${data.active14Days}/14 天',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: p.accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < data.last14DaysActive.length; i++)
                      Expanded(
                        child: Container(
                          height: 18,
                          margin: EdgeInsets.only(
                              right: i == data.last14DaysActive.length - 1
                                  ? 0
                                  : 3.5),
                          decoration: BoxDecoration(
                            gradient: data.last14DaysActive[i]
                                ? LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [p.accent, p.accentDeep],
                                  )
                                : null,
                            color: data.last14DaysActive[i] ? null : p.cardBg,
                            borderRadius: BorderRadius.circular(5),
                            border: data.last14DaysActive[i]
                                ? null
                                : Border.all(
                                    color: p.line.withValues(alpha: 0.6),
                                    width: 0.5,
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '14 天前',
                      style: TextStyle(fontSize: 10, color: p.textFaint),
                    ),
                    const Spacer(),
                    Text(
                      '今天',
                      style: TextStyle(fontSize: 10, color: p.textFaint),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                Divider(height: 1, thickness: 0.6, color: p.line),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sedikit demi sedikit, lama-lama menjadi bukit.',
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: p.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '积少成多，聚沙成塔',
                            style: TextStyle(fontSize: 10.5, color: p.textFaint),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'KataMemo · 离线优先',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final bool highlight;
  final _ReportPalette palette;

  const _KpiTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.palette,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      decoration: BoxDecoration(
        color: highlight ? p.highlightBg : p.cardBg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: highlight
              ? p.accent.withValues(alpha: 0.28)
              : p.line.withValues(alpha: 0.6),
          width: 0.6,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 13,
                color: highlight ? p.accentDeep : p.textFaint,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: p.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: highlight ? p.accentDeep : p.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 2),
                Text(unit, style: TextStyle(fontSize: 11, color: p.textMuted)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
