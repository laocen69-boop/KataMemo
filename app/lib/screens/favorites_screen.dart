library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme/k_colors.dart';
import '../widgets/word_search.dart' show SrsLevelMap, loadLevels, strengthOf;
import '../widgets/word_tile.dart';
import 'select_screen.dart' show wordEnrolled;
import 'word_detail_screen.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<WordCard> _words = [];
  SrsLevelMap _levels = const {};
  Set<String> _planned = const {};
  final Set<String> _sel = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final ws = await app.db.favorites();
    final lv = await loadLevels(app.db, ws);
    final planned = await app.db.plannedIds([for (final w in ws) w.id]);
    if (!mounted) return;
    setState(() {
      _words = ws;
      _levels = lv;
      _planned = planned;
      _sel.removeWhere(
          (id) => planned.contains(id) || lv.containsKey(id) || !ws.any((w) => w.id == id));
      _loading = false;
    });
  }

  bool _enrolledOf(WordCard w) =>
      wordEnrolled(w.id, w.enabled, planned: _planned, levels: _levels);

  Future<void> _enrollSelected() async {
    if (_sel.isEmpty) return;
    final app = context.read<AppState>();
    final ids = _sel.toList();
    await app.remember(ids);
    if (!mounted) return;
    setState(() => _sel.clear());
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已将 ${ids.length} 个收藏词加入记忆')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unenrolledIds = [
      for (final w in _words)
        if (w.canEnroll && !_enrolledOf(w)) w.id,
    ];
    final allPicked =
        unenrolledIds.isNotEmpty && _sel.length == unenrolledIds.length;
    return Scaffold(
      appBar: AppBar(
        title: Text('收藏（${_words.length}）'),
        actions: [
          if (unenrolledIds.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  if (allPicked) {
                    _sel.clear();
                  } else {
                    _sel
                      ..clear()
                      ..addAll(unenrolledIds);
                  }
                });
              },
              child: Text(allPicked ? '取消全选' : '全选未加入'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _words.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      '还没有收藏的单词。\n在单词详情页点右上角的星标即可收藏。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: context.k.nT2),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: _words.length,
                  itemBuilder: (ctx, i) {
                    final w = _words[i];
                    final enrolled = _enrolledOf(w);
                    final canJoin = w.canEnroll;
                    return WordTile(
                      card: w,
                      selectMode: canJoin,
                      selected: _sel.contains(w.id),
                      selectable: canJoin && !enrolled,
                      member: enrolled,
                      enrolled: enrolled,
                      strength: strengthOf(_levels, w.id),
                      onSelectTap: canJoin
                          ? () {
                              if (enrolled) return;
                              setState(() {
                                if (!_sel.add(w.id)) _sel.remove(w.id);
                              });
                            }
                          : null,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => WordDetailScreen(cardId: w.id)),
                      ).then((_) => _load()),
                      onLongPress: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => WordDetailScreen(cardId: w.id)),
                      ).then((_) => _load()),
                    );
                  },
                ),
      bottomNavigationBar: _sel.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.k.brand,
                    foregroundColor: context.k.onbrand,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _enrollSelected,
                  child: Text('加入记忆（已选 ${_sel.length} 个）'),
                ),
              ),
            ),
    );
  }
}
