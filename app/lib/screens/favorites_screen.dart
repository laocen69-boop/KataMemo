library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/k_colors.dart';
import '../app_state.dart';
import '../models.dart';
import '../widgets/memory_ring.dart';
import '../widgets/speak_button.dart';
import 'word_detail_screen.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<WordCard> _words = [];
  Map<String, ({int state, double stability, int reps, int lapses})> _levels =
      {};
  final _searchCtl = TextEditingController();
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final ws = await app.db.favorites();
    final lv = await app.db.srsLevels([for (final w in ws) w.id]);
    if (!mounted) return;
    setState(() {
      _words = ws;
      _levels = lv;
      _loading = false;
    });
  }

  Future<void> _unfavorite(WordCard w) async {
    final app = context.read<AppState>();
    await app.db.toggleFavorite(w.id);
    if (!mounted) return;
    setState(() => _words = _words.where((x) => x.id != w.id).toList());
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('已取消收藏「${w.word}」'),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () async {
            await app.db.toggleFavorite(w.id);
            if (mounted) await _load();
          },
        ),
      ),
    );
  }

  List<WordCard> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _words;
    return _words.where((w) {
      if (w.word.toLowerCase().contains(q)) return true;
      final zh = w.zhClean?.toLowerCase() ?? '';
      return zh.contains(q);
    }).toList();
  }

  MemoryStrength _strength(String id) {
    final s = _levels[id];
    if (s == null) return MemoryStrength.unknown;
    return MemoryStrength.of(stability: s.stability, reps: s.reps);
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Scaffold(
      backgroundColor: context.k.nBg,
      appBar: AppBar(title: Text('收藏（${_words.length}）')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _words.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: kSpeakGreen.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.star_border_rounded,
                              size: 30, color: kSpeakGreen),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          '还没有收藏的单词',
                          style: TextStyle(
                              fontSize: 15.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '在单词详情页点右上角的星标即可收藏',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: context.k.nT2),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: Container(
                        decoration: BoxDecoration(
                          color: context.k.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: context.k.line.withValues(alpha: 0.8),
                            width: 0.7,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Icon(Icons.search,
                                size: 18, color: context.k.nFaint2),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchCtl,
                                onChanged: (v) => setState(() => _query = v),
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  hintText: '筛选已收藏单词或释义',
                                  hintStyle: TextStyle(
                                      fontSize: 13.5, color: context.k.nFaint2),
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  _searchCtl.clear();
                                  setState(() => _query = '');
                                },
                                child: Icon(Icons.cancel,
                                    size: 17, color: context.k.nFaint2),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: items.isEmpty
                          ? Center(
                              child: Text(
                                '没有匹配「$_query」的收藏词',
                                style: TextStyle(
                                    fontSize: 13, color: context.k.nT2),
                              ),
                            )
                          : ListView.separated(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 6, 14, 24),
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, i) {
                                final w = items[i];
                                final lv = _strength(w.id);
                                return Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              WordDetailScreen(cardId: w.id)),
                                    ).then((_) => _load()),
                                    child: Ink(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: context.k.surface,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: context.k.line
                                              .withValues(alpha: 0.7),
                                          width: 0.7,
                                        ),
                                        boxShadow: isLight
                                            ? [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.025),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Row(
                                        children: [
                                          MemoryRing(
                                            strength: lv,
                                            size: 38,
                                            child: Text(
                                              w.word.isEmpty
                                                  ? '?'
                                                  : w.word[0].toUpperCase(),
                                              style: TextStyle(
                                                  fontSize: 14,
                                                  color: kSpeakGreen,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(w.word,
                                                          style: const TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              fontSize: 15.5),
                                                          overflow: TextOverflow
                                                              .ellipsis),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 6,
                                                          vertical: 1.5),
                                                      decoration: BoxDecoration(
                                                        color: memoryBandColor(
                                                                context,
                                                                lv.band)
                                                            .withValues(
                                                                alpha: 0.12),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                      ),
                                                      child: Text(lv.shortLabel,
                                                          maxLines: 1,
                                                          style: TextStyle(
                                                              fontSize: 10.5,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: memoryBandColor(
                                                                  context,
                                                                  lv.band))),
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  [
                                                    if (w.zhClean != null)
                                                      w.zhClean!,
                                                    if (w.wordClassLabelsCombined
                                                        .isNotEmpty)
                                                      w.wordClassLabelsCombined,
                                                  ].join(' · '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      fontSize: 12.5,
                                                      color: context.k.nT2),
                                                ),
                                              ],
                                            ),
                                          ),
                                          SpeakButton(card: w, iconSize: 20),
                                          IconButton(
                                            icon: Icon(Icons.star_rounded,
                                                size: 20,
                                                color: Colors.amber.shade700),
                                            tooltip: '取消收藏',
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => _unfavorite(w),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
    );
  }
}
