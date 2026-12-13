/// 纯 Dart 轻量 SymSpell（1-delete 索引 + Damerau-Levenshtein 距离 ≤ 2 拼写容错）。
library;

class SymSpellIndex {
  final List<String> _vocab;
  final Map<String, int> _rank;
  final Map<String, List<int>> _deletes;

  SymSpellIndex._(this._vocab, this._rank, this._deletes);

  factory SymSpellIndex(Iterable<String> words) {
    final vocab = <String>[];
    final rank = <String, int>{};
    final deletes = <String, List<int>>{};

    for (final raw in words) {
      final w = raw.trim().toLowerCase();
      if (w.length < 3 || rank.containsKey(w)) continue;
      final idx = vocab.length;
      vocab.add(w);
      rank[w] = idx;
      for (var i = 0; i < w.length; i++) {
        final d = w.substring(0, i) + w.substring(i + 1);
        (deletes[d] ??= <int>[]).add(idx);
      }
    }
    return SymSpellIndex._(vocab, rank, deletes);
  }

  /// 返回最多 [maxResults] 个拼写建议（按编辑距离 1→2，其次词频顺序排列）。
  List<String> suggest(String rawQuery, {int maxResults = 5, int maxDist = 2}) {
    final q = rawQuery.trim().toLowerCase();
    if (q.length < 3 || q.length > 24) return const [];

    final candIds = <int>{};
    if (_rank.containsKey(q)) candIds.add(_rank[q]!);

    void addDeletes(List<int>? list) {
      if (list == null) return;
      candIds.addAll(list);
    }

    addDeletes(_deletes[q]);
    for (var i = 0; i < q.length; i++) {
      final d1 = q.substring(0, i) + q.substring(i + 1);
      if (_rank.containsKey(d1)) candIds.add(_rank[d1]!);
      addDeletes(_deletes[d1]);
    }

    final scored = <({String word, int dist, int rank})>[];
    for (final id in candIds) {
      final w = _vocab[id];
      if ((w.length - q.length).abs() > maxDist) continue;
      final dist = _damerauLevenshtein(q, w, maxDist);
      if (dist >= 1 && dist <= maxDist) {
        scored.add((word: w, dist: dist, rank: id));
      }
    }

    scored.sort((a, b) {
      final dc = a.dist.compareTo(b.dist);
      return dc != 0 ? dc : a.rank.compareTo(b.rank);
    });
    return [for (final s in scored.take(maxResults)) s.word];
  }

  /// 返回与 [rawWord] 仅差 1 次编辑（Damerau-Levenshtein 距离 = 1）的易混形近词。
  List<String> confusables(
    String rawWord, {
    int maxResults = 4,
    bool Function(String candidate)? exclude,
  }) {
    final q = rawWord.trim().toLowerCase();
    if (q.length < 4 || q.length > 24) return const [];
    if (q.contains(' ') || q.contains('-')) return const [];

    final candidates = suggest(q, maxResults: maxResults * 4, maxDist: 1);
    final out = <String>[];
    for (final w in candidates) {
      if ((w.length - q.length).abs() > 1) continue;
      if (exclude != null && exclude(w)) continue;
      out.add(w);
      if (out.length >= maxResults) break;
    }
    return out;
  }

  static int _damerauLevenshtein(String a, String b, int limit) {
    final n = a.length;
    final m = b.length;
    if ((n - m).abs() > limit) return limit + 1;
    final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = 0; i <= n; i++) {
      dp[i][0] = i;
    }
    for (var j = 0; j <= m; j++) {
      dp[0][j] = j;
    }
    for (var i = 1; i <= n; i++) {
      for (var j = 1; j <= m; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var v = dp[i - 1][j] + 1;
        final ins = dp[i][j - 1] + 1;
        final sub = dp[i - 1][j - 1] + cost;
        if (ins < v) v = ins;
        if (sub < v) v = sub;
        if (i > 1 &&
            j > 1 &&
            a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
            a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          final trans = dp[i - 2][j - 2] + 1;
          if (trans < v) v = trans;
        }
        dp[i][j] = v;
      }
    }
    return dp[n][m];
  }
}
