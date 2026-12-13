/// 易混形近词对比区块（基于核心 T1–T4 词库的 Damerau-Levenshtein 距离 = 1 索引）。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../db.dart';
import '../indo_morph.dart';
import '../models.dart';
import '../spell_suggest.dart';
import '../theme/k_colors.dart';
import 'speak_button.dart';

class ConfusableSection extends StatefulWidget {
  final WordCard card;
  final void Function(String wordId) onTapWord;

  const ConfusableSection({
    super.key,
    required this.card,
    required this.onTapWord,
  });

  @override
  State<ConfusableSection> createState() => _ConfusableSectionState();
}

class _ConfusableSectionState extends State<ConfusableSection> {
  static final Expando<Future<SymSpellIndex>> _indexCache =
      Expando<Future<SymSpellIndex>>('confusableIndex');

  List<WordCard> _items = const [];

  static Future<SymSpellIndex> _indexFor(AppDb db) {
    return _indexCache[db] ??= db.coreConfusableVocabIds().then(SymSpellIndex.new);
  }

  static Set<String> _stemSet(String id, [String? baseWord]) {
    final out = <String>{id};
    if (baseWord != null && baseWord.trim().isNotEmpty) {
      out.add(baseWord.trim().toLowerCase());
    }
    for (final p in indoMorphParses(id)) {
      out.add(p.root);
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ConfusableSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card.id != widget.card.id) {
      _load();
    }
  }

  Future<void> _load() async {
    final card = widget.card;
    final id = card.id.trim().toLowerCase();
    if (id.length < 4 || card.word.contains(' ') || card.word.contains('-')) {
      if (mounted && _items.isNotEmpty) {
        setState(() => _items = const []);
      }
      return;
    }

    try {
      final db = context.read<AppState>().db;
      final index = await _indexFor(db);
      final baseStems = _stemSet(id, card.baseWord);
      final ids = index.confusables(
        id,
        maxResults: 4,
        exclude: (c) {
          final candStems = _stemSet(c);
          return candStems.any(baseStems.contains);
        },
      );
      if (ids.isEmpty) {
        if (mounted && _items.isNotEmpty) {
          setState(() => _items = const []);
        }
        return;
      }
      final cards = await db.wordsByIds(ids);
      final filtered = [
        for (final c in cards)
          if (c.id != card.id &&
              !_stemSet(c.id, c.baseWord).any(baseStems.contains))
            c,
      ];
      if (!mounted) return;
      setState(() => _items = filtered);
    } catch (_) {
      // 忽略索引加载失败，无命中时不渲染。
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final k = context.k;
    return Container(
      key: const ValueKey('confusable-section'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.border.withValues(alpha: 0.75), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '易混形近词 · 差 1 字母',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const Spacer(),
              Text(
                '${_items.length} 个',
                style: TextStyle(fontSize: 12, color: k.t3),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 0.5,
                color: k.border.withValues(alpha: 0.5),
              ),
            InkWell(
              onTap: () => widget.onTapWord(_items[i].id),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                child: Row(
                  children: [
                    Text(
                      _items[i].word,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: k.deep,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        (_items[i].zhClean ?? _items[i].zh ?? '').trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: k.t2),
                      ),
                    ),
                    SpeakButton(card: _items[i], iconSize: 18),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
