library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme/k_colors.dart';
import '../widgets/k_polish.dart';
import '../widgets/memory_ring.dart';
import '../widgets/speak_button.dart';
import '../widgets/word_search.dart' show SrsLevelMap, loadLevels, strengthOf;
import '../widgets/word_sheet.dart';
import 'select_screen.dart' show wordEnrolled;
import 'word_detail_screen.dart';

class WordFamilyScreen extends StatefulWidget {
  final String rootId;
  final String? highlightWordId;

  const WordFamilyScreen({
    super.key,
    required this.rootId,
    this.highlightWordId,
  });

  @override
  State<WordFamilyScreen> createState() => _WordFamilyScreenState();
}

class _WordFamilyScreenState extends State<WordFamilyScreen> {
  bool _loading = true;
  bool _enrolling = false;
  List<WordCard> _family = const [];
  SrsLevelMap _levels = const {};
  Set<String> _planned = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final db = context.read<AppState>().db;
    final list = await db.wordFamily(widget.rootId);
    final ids = [for (final c in list) c.id];
    final levels = await loadLevels(db, list);
    final planned = await db.plannedIds(ids);
    if (!mounted) return;
    setState(() {
      _family = list;
      _levels = levels;
      _planned = planned;
      _loading = false;
    });
  }

  bool _isEnrolled(WordCard c) =>
      wordEnrolled(c.id, c.enabled, planned: _planned, levels: _levels);

  Future<void> _openCard(WordCard card) async {
    await showWordSheet(
      context,
      card.id,
      onOpenDetail: (id) async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
        );
      },
    );
    if (mounted) unawaited(_load());
  }

  Future<void> _enrollMissing(List<WordCard> missing) async {
    if (_enrolling || missing.isEmpty) return;
    setState(() => _enrolling = true);
    try {
      final app = context.read<AppState>();
      await app.remember([for (final c in missing) c.id]);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将 ${missing.length} 个词族新词加入记忆')),
      );
    } finally {
      if (mounted) setState(() => _enrolling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final rootCard = _family
        .where((c) => c.id == widget.rootId.toLowerCase())
        .firstOrNull;
    final missing = [
      for (final c in _family)
        if (c.canEnroll && !_isEnrolled(c)) c,
    ];

    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        title: Text('词族图谱 · ${rootCard?.word ?? widget.rootId}'),
        titleTextStyle: mainAppBarTitleStyle(context),
      ),
      body: _loading
          ? const KSkeletonPage(key: Key('word_family.skeleton'))
          : _family.isEmpty
              ? Center(
                  child: Text(
                    '暂未找到「${widget.rootId}」的同族派生词',
                    style: TextStyle(fontSize: 13.5, color: k.t2),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        children: [
                          _rootHero(k, rootCard),
                          const SizedBox(height: 16),
                          ..._buildClusters(k),
                        ],
                      ),
                    ),
                    if (missing.isNotEmpty)
                      SafeArea(
                        top: false,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                          decoration: BoxDecoration(
                            color: k.surface,
                            border: Border(
                              top: BorderSide(color: k.line, width: 0.6),
                            ),
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              key: const Key('word_family.enrollAll'),
                              style: FilledButton.styleFrom(
                                backgroundColor: k.brand,
                                foregroundColor: k.onbrand,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _enrolling
                                  ? null
                                  : () => _enrollMissing(missing),
                              icon: const Icon(Icons.playlist_add_rounded,
                                  size: 19),
                              label: Text(
                                _enrolling
                                    ? '加入中…'
                                    : '将本族未学词加入记忆（${missing.length} 词）',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }

  Widget _rootHero(KColors k, WordCard? rootCard) {
    final enrolledCount = _family.where(_isEnrolled).length;
    final learnedCount = _family
        .where((c) => (_levels[c.id]?.reps ?? 0) > 0)
        .length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.brand.withValues(alpha: 0.45), width: 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '词根中心',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: k.deep,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '共 ${_family.length} 词 · 已学 $learnedCount · 已加入 $enrolledCount',
                  style: TextStyle(
                    fontSize: 12,
                    color: k.t2,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (rootCard != null) SpeakButton(card: rootCard, iconSize: 20),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            rootCard?.word ?? widget.rootId,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: k.text,
            ),
          ),
          if ((rootCard?.zhClean ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              rootCard!.zhClean!,
              style: TextStyle(fontSize: 14, color: k.t2, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildClusters(KColors k) {
    final roots = <WordCard>[];
    final verbs = <WordCard>[];
    final nouns = <WordCard>[];
    final others = <WordCard>[];

    for (final c in _family) {
      if (c.id == widget.rootId.toLowerCase()) {
        roots.add(c);
        continue;
      }
      final pos = (c.wordClass ?? '').toLowerCase();
      if (pos.startsWith('v')) {
        verbs.add(c);
      } else if (pos.startsWith('n')) {
        nouns.add(c);
      } else {
        others.add(c);
      }
    }

    final groups = <(String, List<WordCard>)>[
      if (roots.isNotEmpty) ('核心词根', roots),
      if (verbs.isNotEmpty) ('动词派生（${verbs.length}）', verbs),
      if (nouns.isNotEmpty) ('名词派生（${nouns.length}）', nouns),
      if (others.isNotEmpty) ('形容词与其它（${others.length}）', others),
    ];

    return [
      for (final g in groups) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            g.$1,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: k.deep,
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final c in g.$2) _familyNode(k, c)],
        ),
        const SizedBox(height: 16),
      ],
    ];
  }

  Widget _familyNode(KColors k, WordCard c) {
    final st = strengthOf(_levels, c.id);
    final enrolled = _isEnrolled(c);
    final isCurrent = widget.highlightWordId != null &&
        c.id == widget.highlightWordId!.toLowerCase();
    final breakdown = c.affixes.isNotEmpty
        ? c.affixBreakdown
        : (c.wordClassLabelsCombined.isNotEmpty
            ? c.wordClassLabelsCombined
            : '');

    return KPressable(
      onTap: () => _openCard(c),
      child: Container(
        width: 171,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: isCurrent ? k.tint.withValues(alpha: 0.65) : k.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: isCurrent ? k.brand : k.border,
            width: isCurrent ? 1.2 : 0.7,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (st.band != MemoryBand.none)
                  MemoryRing(strength: st, size: 16)
                else
                  Icon(
                    enrolled
                        ? Icons.check_circle_outline_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: enrolled ? k.brand : k.faint,
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    c.word,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: k.text,
                    ),
                  ),
                ),
              ],
            ),
            if (breakdown.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                breakdown,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: k.deep,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              c.zhClean ?? '（暂无释义）',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, height: 1.35, color: k.t2),
            ),
          ],
        ),
      ),
    );
  }
}
