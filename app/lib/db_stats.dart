part of 'db.dart';

extension AppDbStats on AppDb {

  Future<({int all, int total, int started, int due, MemoryBands bands})>
      bookProgress(
    Map<String, dynamic>? filter, {
    DateTime? now,
    bool includeAll = true,
  }) async {
    final d = await db;
    final t0 = AppDb.dayEndMs(now);
    final (fw, fa) = AppDb.buildFilter(filter);
    final r = filter == null
        ? await d.rawQuery('''
      SELECT COUNT(*) AS total,
             COUNT(s.card_id) AS started,
             SUM(CASE WHEN s.due IS NOT NULL AND s.due < ? THEN 1 ELSE 0 END) AS due,
             ${AppDb._bandCols()}
      FROM (
        SELECT card_id FROM srs
        UNION
        SELECT card_id FROM plan
      ) e
      JOIN words w ON w.id = e.card_id
      LEFT JOIN srs s ON s.card_id = e.card_id
      WHERE w.enabled = 1
    ''', [t0])
        : await d.rawQuery('''
      SELECT COUNT(*) AS total,
             COUNT(s.card_id) AS started,
             SUM(CASE WHEN s.due IS NOT NULL AND s.due < ? THEN 1 ELSE 0 END) AS due,
             ${AppDb._bandCols()}
      FROM words w
      LEFT JOIN srs s ON s.card_id = w.id
      LEFT JOIN plan pl ON pl.card_id = w.id
      WHERE ${AppDb.inMemorySql} AND $fw
    ''', [t0, ...fa]);
    final all = includeAll
        ? (Sqflite.firstIntValue(await d.rawQuery(
              'SELECT COUNT(*) c FROM words w WHERE ${AppDb.listVisibleSql} AND $fw',
              fa,
            )) ??
            0)
        : 0;
    final row = r.first;
    return (
      all: all,
      total: (row['total'] as int?) ?? 0,
      started: (row['started'] as int?) ?? 0,
      due: (row['due'] as int?) ?? 0,
      bands: AppDb._bandsOf(row),
    );
  }

  Future<
          Map<String,
              ({int all, int total, int started, int due, MemoryBands bands})>>
      bookProgressBatch(List<({String id, Map<String, dynamic>? filter})> books,
          {DateTime? now}) async {
    final items = [
      for (final b in books)
        if (b.filter != null) b
    ];
    if (items.isEmpty) return const {};
    final d = await db;

    final t0 = AppDb.dayEndMs(now);
    final out = <String,
        ({int all, int total, int started, int due, MemoryBands bands})>{};
    // 分批（每批最多 12 个词库）做「两段无大 JOIN 聚合」：
    // ① 仅扫 words 算 all_（零 LEFT JOIN）；
    // ② 从 srs ∪ plan 小集合驱动 JOIN words 算 total/started/due/五档分布。
    // 实测 17 节点从 983ms 降至 278ms（3.5×），结果完全一致且避开 SQLite 变量上限。
    const chunkSize = 12;
    for (var start = 0; start < items.length; start += chunkSize) {
      final end =
          start + chunkSize < items.length ? start + chunkSize : items.length;
      final batch = items.sublist(start, end);

      final allCols = <String>[];
      final allArgs = <Object?>[];
      final memCols = <String>[];
      final memArgs = <Object?>[];
      for (var i = 0; i < batch.length; i++) {
        final (fw, fa) = AppDb.buildFilter(batch[i].filter);
        allCols.add(
            'SUM(CASE WHEN ($fw) AND ${AppDb.listVisibleSql} THEN 1 ELSE 0 END) AS a_$i');
        allArgs.addAll(fa);

        memCols
          ..add('SUM(CASE WHEN ($fw) THEN 1 ELSE 0 END) AS t_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND s.card_id IS NOT NULL THEN 1 ELSE 0 END) AS s_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND s.due IS NOT NULL AND s.due < ? THEN 1 ELSE 0 END) AS d_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND COALESCE(s.reps,0) > 0 AND s.stability >= 180 THEN 1 ELSE 0 END) AS b0_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND COALESCE(s.reps,0) > 0 AND s.stability >= 60 AND s.stability < 180 THEN 1 ELSE 0 END) AS b1_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND COALESCE(s.reps,0) > 0 AND s.stability >= 7 AND s.stability < 60 THEN 1 ELSE 0 END) AS b2_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND COALESCE(s.reps,0) > 0 AND COALESCE(s.stability,0) < 7 THEN 1 ELSE 0 END) AS b3_$i')
          ..add(
              'SUM(CASE WHEN ($fw) AND COALESCE(s.reps,0) = 0 THEN 1 ELSE 0 END) AS b4_$i');
        memArgs
          ..addAll(fa)
          ..addAll(fa)
          ..addAll(fa)
          ..add(t0)
          ..addAll(fa)
          ..addAll(fa)
          ..addAll(fa)
          ..addAll(fa)
          ..addAll(fa);
      }

      final allRow = (await d.rawQuery(
        'SELECT ${allCols.join(', ')} FROM words w',
        allArgs,
      ))
          .first;
      final memRow = (await d.rawQuery(
        'SELECT ${memCols.join(', ')} '
        'FROM (SELECT card_id FROM srs UNION SELECT card_id FROM plan) e '
        'JOIN words w ON w.id = e.card_id '
        'LEFT JOIN srs s ON s.card_id = e.card_id '
        'WHERE w.enabled = 1',
        memArgs,
      ))
          .first;

      for (var i = 0; i < batch.length; i++) {
        out[batch[i].id] = (
          all: (allRow['a_$i'] as int?) ?? 0,
          total: (memRow['t_$i'] as int?) ?? 0,
          started: (memRow['s_$i'] as int?) ?? 0,
          due: (memRow['d_$i'] as int?) ?? 0,
          bands: (
            mastered: (memRow['b0_$i'] as int?) ?? 0,
            familiar: (memRow['b1_$i'] as int?) ?? 0,
            fair: (memRow['b2_$i'] as int?) ?? 0,
            weak: (memRow['b3_$i'] as int?) ?? 0,
            newSel: (memRow['b4_$i'] as int?) ?? 0,
          ),
        );
      }
    }
    return out;
  }

  Future<List<WordCard>> wordsByBand(int band,
      {int limit = 200, int offset = 0, Map<String, dynamic>? filter}) async {
    final d = await db;
    final (fw, fa) = AppDb.buildFilter(filter);
    final order = band >= 3 ? 'w.rank ASC' : 's.stability ASC';

    final rows = await d.rawQuery(
      'SELECT w.* FROM words w '
      'LEFT JOIN srs s ON s.card_id = w.id '
      'LEFT JOIN plan pl ON pl.card_id = w.id '
      'WHERE ${AppDb.inMemorySql} AND (${AppDb._bandWhere(band)}) AND $fw '
      'ORDER BY $order LIMIT ? OFFSET ?',
      [...fa, limit, offset],
    );
    return rows.map(WordCard.fromDb).toList();
  }

  Future<int> logRating(String cardId, int rating) async {
    final d = await db;
    return d.insert('study_log', {
      'card_id': cardId,
      'rating': rating,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> deleteLog(int id) async {
    final d = await db;
    await d.delete('study_log', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteSrs(String cardId) async {
    final d = await db;
    await d.delete('srs', where: 'card_id = ?', whereArgs: [cardId]);
  }

  Future<
      ({
        List<({DateTime day, int dayNo, int rating})> days,
        int logs,
        List<int> todayExtra,
      })> cardHistory(String cardId) async {
    final d = await db;

    final rows = await d.rawQuery(
        'SELECT id, ts, rating FROM study_log WHERE card_id = ? ORDER BY id',
        [cardId]);
    if (rows.isEmpty) {
      return (
        days: const <({DateTime day, int dayNo, int rating})>[],
        logs: 0,
        todayExtra: const <int>[],
      );
    }
    final todayKey = _localDayKey(DateTime.now());

    final firstOfDay = <String, ({DateTime day, int rating})>{};
    final extra = <int>[];
    for (final r in rows) {
      final t = DateTime.fromMillisecondsSinceEpoch(r['ts'] as int);
      final s = t.subtract(const Duration(hours: AppDb.kRolloverHour));
      final key = _localDayKey(t);
      if (!firstOfDay.containsKey(key)) {
        firstOfDay[key] = (
          day: DateTime(s.year, s.month, s.day),
          rating: (r['rating'] as int?) ?? 0
        );
      } else if (key == todayKey) {

        extra.add((r['rating'] as int?) ?? 0);
      }
    }
    final keys = firstOfDay.keys.toList()..sort();
    final firstDay = firstOfDay[keys.first]!.day;
    final days = <({DateTime day, int dayNo, int rating})>[
      for (final k in keys)
        (
          day: firstOfDay[k]!.day,
          dayNo: firstOfDay[k]!.day.difference(firstDay).inDays + 1,
          rating: firstOfDay[k]!.rating
        )
    ];
    return (days: days, logs: rows.length, todayExtra: extra);
  }

  static String _localDayKey(DateTime t) {
    final s = t.subtract(const Duration(hours: AppDb.kRolloverHour));
    return '${s.year.toString().padLeft(4, '0')}-'
        '${s.month.toString().padLeft(2, '0')}-'
        '${s.day.toString().padLeft(2, '0')}';
  }

  Future<Map<String, int>> todayStats() async {
    final d = await db;
    final start = AppDb.dayStartMs();
    final r = await d.rawQuery(
        'SELECT rating, COUNT(*) c FROM study_log WHERE ts >= ? GROUP BY rating',
        [start]);
    final map = <String, int>{
      'new': 0,
      'review': 0,
      'easy': 0,
      'forget': 0,
      'fuzzy': 0,
      'know': 0
    };
    for (final row in r) {
      final rating = row['rating'] as int? ?? 0;
      final c = row['c'] as int? ?? 0;
      switch (rating) {

        case 3:
          map['easy'] = (map['easy'] ?? 0) + c;
        case 0:
          map['forget'] = (map['forget'] ?? 0) + c;
        case 1:
          map['fuzzy'] = (map['fuzzy'] ?? 0) + c;
        case 2:
          map['know'] = (map['know'] ?? 0) + c;
      }
    }

    map['new'] = await todayNewCount();

    final all = await todayAnsweredWords();
    map['review'] = (all - (map['new'] ?? 0)).clamp(0, all);
    return map;
  }

  Future<int> streakDays() async {
    final d = await db;
    final rows =
        await d.rawQuery("SELECT k FROM meta WHERE k LIKE 'checkin:%'");
    final days = <String>{
      for (final r in rows) (r['k'] as String).substring('checkin:'.length)
    };
    final today = AppDb.dayStartOf();
    var streak = 0;
    for (var i = 0; i < 365; i++) {
      final key = AppDb._dayKey(today.subtract(Duration(days: i)));
      if (days.contains(key)) {
        streak++;
      } else if (i == 0) {
        continue;
      } else {
        break;
      }
    }
    return streak;
  }

  Future<int> bestStreakDays() async {
    final d = await db;
    final rows =
        await d.rawQuery("SELECT k FROM meta WHERE k LIKE 'checkin:%'");
    final days = [
      for (final r in rows)
        DateTime.parse((r['k'] as String).substring('checkin:'.length))
    ]..sort();
    var best = 0;
    var run = 0;
    DateTime? prev;
    for (final day in days) {
      final d0 = DateTime(day.year, day.month, day.day);
      run = (prev != null && d0.difference(prev).inDays == 1) ? run + 1 : 1;
      if (run > best) best = run;
      prev = d0;
    }
    return best;
  }

  Future<List<Map<String, Object?>>> recentLogs(int days) async {
    final d = await db;
    final start = DateTime.now().subtract(Duration(days: days - 1));
    final s0 = AppDb.dayStartMs(start);
    return d.rawQuery('''
      SELECT l.card_id AS card_id, l.rating AS rating, l.ts AS ts, s.first_seen AS first_seen
      FROM study_log l
      LEFT JOIN srs s ON s.card_id = l.card_id
      WHERE l.ts >= ? ORDER BY l.ts ASC
    ''', [s0]);
  }

  Future<int> todayLogCount() async {
    final d = await db;
    final start = AppDb.dayStartMs();
    final r = await d
        .rawQuery('SELECT COUNT(*) c FROM study_log WHERE ts >= ?', [start]);
    return Sqflite.firstIntValue(r) ?? 0;
  }

  Future<int> todayAnsweredWords() async {
    final d = await db;
    final start = AppDb.dayStartMs();
    final r = await d.rawQuery(
        'SELECT COUNT(DISTINCT card_id) c FROM study_log WHERE ts >= ?',
        [start]);
    return Sqflite.firstIntValue(r) ?? 0;
  }

  Future<int> totalStudySeconds({int gapCapMs = 60000}) async {
    final d = await db;
    final rows = await d.rawQuery('SELECT ts FROM study_log ORDER BY id ASC');
    var ms = 0;
    for (var i = 1; i < rows.length; i++) {
      final prev = (rows[i - 1]['ts'] as num?)?.toInt();
      final cur = (rows[i]['ts'] as num?)?.toInt();
      if (prev == null || cur == null) continue;
      final gap = cur - prev;
      if (gap > 0 && gap <= gapCapMs) ms += gap;
    }
    return (ms / 1000).round();
  }

  Future<Map<String, int>> dailyStudySeconds(
      {int days = 90, int gapCapMs = 60000}) async {
    final d = await db;
    final from = AppDb.dayStartMs(DateTime.now().subtract(Duration(days: days)));
    final rows = await d.rawQuery(
      'SELECT ts FROM study_log WHERE ts >= ? ORDER BY id ASC',
      [from],
    );
    final byDay = <String, int>{};
    for (var i = 1; i < rows.length; i++) {
      final prev = (rows[i - 1]['ts'] as num?)?.toInt();
      final cur = (rows[i]['ts'] as num?)?.toInt();
      if (prev == null || cur == null) continue;
      final gap = cur - prev;
      if (gap > 0 && gap <= gapCapMs) {
        final dt = DateTime.fromMillisecondsSinceEpoch(prev - 14400000);
        final key =
            '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        byDay[key] = (byDay[key] ?? 0) + gap;
      }
    }
    return {
      for (final e in byDay.entries) e.key: (e.value / 1000).round(),
    };
  }

  Future<List<({String topic, int total, int started, MemoryBands bands})>>
      topicProgress(
          {int top = 8, Map<String, dynamic>? filter, DateTime? now}) async {
    final d = await db;
    final (fw, fa) = AppDb.buildFilter(filter);
    final rows = filter == null
        ? await d.rawQuery('''
          SELECT w.topics AS topics,
                 s.card_id AS srs_id,
                 COALESCE(s.reps, 0) AS reps,
                 COALESCE(s.stability, 0) AS stability
          FROM (
            SELECT card_id FROM srs
            UNION
            SELECT card_id FROM plan
          ) e
          JOIN words w ON w.id = e.card_id
          LEFT JOIN srs s ON s.card_id = e.card_id
          WHERE w.enabled = 1 AND COALESCE(w.topics, '') != ''
        ''')
        : await d.rawQuery('''
          SELECT w.topics AS topics,
                 s.card_id AS srs_id,
                 COALESCE(s.reps, 0) AS reps,
                 COALESCE(s.stability, 0) AS stability
          FROM (
            SELECT card_id FROM srs
            UNION
            SELECT card_id FROM plan
          ) e
          JOIN words w ON w.id = e.card_id
          LEFT JOIN srs s ON s.card_id = e.card_id
          WHERE w.enabled = 1 AND COALESCE(w.topics, '') != '' AND $fw
        ''', fa);
    if (rows.isEmpty) return const [];

    final stats = <String, List<int>>{}; // [total, started, mastered, familiar, fair, weak, newSel]
    for (final r in rows) {
      final raw = r['topics'] as String?;
      if (raw == null || raw.isEmpty) continue;
      final started = r['srs_id'] != null;
      final reps = (r['reps'] as num?)?.toInt() ?? 0;
      final stability = (r['stability'] as num?)?.toDouble() ?? 0.0;
      final bandIdx = reps <= 0
          ? 6
          : stability >= 180
              ? 2
              : stability >= 60
                  ? 3
                  : stability >= 7
                      ? 4
                      : 5;
      final seen = <String>{};
      for (final part in raw.split(',')) {
        final t = part.trim();
        if (t.isEmpty || !seen.add(t)) continue;
        final acc = stats.putIfAbsent(t, () => List<int>.filled(7, 0));
        acc[0]++;
        if (started) acc[1]++;
        acc[bandIdx]++;
      }
    }
    if (stats.isEmpty) return const [];

    final entries = stats.entries.toList()
      ..sort((a, b) {
        final cmp = b.value[0].compareTo(a.value[0]);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    final limit = top < entries.length ? top : entries.length;
    return [
      for (var i = 0; i < limit; i++)
        (
          topic: entries[i].key,
          total: entries[i].value[0],
          started: entries[i].value[1],
          bands: (
            mastered: entries[i].value[2],
            familiar: entries[i].value[3],
            fair: entries[i].value[4],
            weak: entries[i].value[5],
            newSel: entries[i].value[6],
          ),
        ),
    ];
  }

  Future<Map<String, ({int easy, int know, int fuzzy, int forget})>>
      dailyWordRatingCounts({int days = 950}) async {
    final d = await db;
    final start = DateTime.now().subtract(Duration(days: days));
    final s0 = AppDb.dayStartMs(start);
    final rows = await d.rawQuery('''
      SELECT strftime('%Y-%m-%d', (l.ts / 1000) - 14400, 'unixepoch', 'localtime') AS d,
             l.rating AS r, COUNT(*) AS c
      FROM (
        SELECT card_id, MIN(id) AS first_id
        FROM study_log WHERE ts >= ?
        GROUP BY card_id,
                 strftime('%Y-%m-%d', (ts / 1000) - 14400, 'unixepoch', 'localtime')
      ) t
      JOIN study_log l ON l.id = t.first_id
      GROUP BY d, r
    ''', [s0]);
    final out = <String, ({int easy, int know, int fuzzy, int forget})>{};
    for (final row in rows) {
      final k = row['d'] as String?;
      if (k == null) continue;
      final prev = out[k] ?? (easy: 0, know: 0, fuzzy: 0, forget: 0);
      final c = (row['c'] as int?) ?? 0;
      out[k] = switch (row['r'] as int? ?? -1) {
        3 => (
            easy: prev.easy + c,
            know: prev.know,
            fuzzy: prev.fuzzy,
            forget: prev.forget
          ),
        2 => (
            easy: prev.easy,
            know: prev.know + c,
            fuzzy: prev.fuzzy,
            forget: prev.forget
          ),
        1 => (
            easy: prev.easy,
            know: prev.know,
            fuzzy: prev.fuzzy + c,
            forget: prev.forget
          ),
        0 => (
            easy: prev.easy,
            know: prev.know,
            fuzzy: prev.fuzzy,
            forget: prev.forget + c
          ),
        _ => prev,
      };
    }
    return out;
  }

  Future<DayStats> dayStatsAt(DateTime day) async {
    final d = await db;
    final start = AppDb.studyDayStartFor(day);
    final t0 = start.millisecondsSinceEpoch;
    final t1 = start.add(const Duration(days: 1)).millisecondsSinceEpoch;

    final agg = await d.rawQuery(
        'SELECT COUNT(DISTINCT card_id) w, COUNT(*) a FROM study_log '
        'WHERE ts >= ? AND ts < ?',
        [t0, t1]);
    final words = (agg.isEmpty ? 0 : (agg.first['w'] as int? ?? 0));
    final answers = (agg.isEmpty ? 0 : (agg.first['a'] as int? ?? 0));

    final nw = await d.rawQuery('''
      SELECT COUNT(*) c FROM (
        SELECT card_id, MIN(ts) AS f FROM study_log GROUP BY card_id
      ) WHERE f >= ? AND f < ?
    ''', [t0, t1]);
    final newWords = (nw.isEmpty ? 0 : (nw.first['c'] as int? ?? 0));

    final rows = await d.rawQuery('''
      SELECT l.rating AS r, COUNT(*) AS c
      FROM (
        SELECT card_id, MIN(id) AS fid FROM study_log
        WHERE ts >= ? AND ts < ? GROUP BY card_id
      ) t JOIN study_log l ON l.id = t.fid
      GROUP BY l.rating
    ''', [t0, t1]);
    var easy = 0, know = 0, fuzzy = 0, forget = 0;
    for (final row in rows) {
      final c = (row['c'] as int?) ?? 0;
      switch (row['r'] as int? ?? -1) {
        case 3:
          easy += c;
        case 2:
          know += c;
        case 1:
          fuzzy += c;
        case 0:
          forget += c;
      }
    }
    return DayStats(
      words: words,
      answers: answers,
      newWords: newWords.clamp(0, words),
      easy: easy,
      know: know,
      fuzzy: fuzzy,
      forget: forget,
    );
  }

  Future<int> learnedWordCount() async {
    final d = await db;
    final r = await d.rawQuery(
        'SELECT COUNT(*) c FROM srs WHERE EXISTS (SELECT 1 FROM words w WHERE w.id = srs.card_id)');
    return Sqflite.firstIntValue(r) ?? 0;
  }

  /// 所有已学词（`srs` 表）的 `card_id` 集合，用于翻译工坊真实 `i+1` 可理解度计算。
  Future<Set<String>> learnedWordIds() async {
    final d = await db;
    final rows = await d.rawQuery('SELECT card_id FROM srs');
    return {
      for (final r in rows)
        if (r['card_id'] != null) (r['card_id'] as String).toLowerCase(),
    };
  }

  /// 带双语例句的已学词卡（按最近复习 / 复习次数降序），用于「已学词 i+1」翻译训练。
  Future<List<WordCard>> learnedCardsWithExamples({int limit = 60}) async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT w.* FROM words w
      JOIN srs s ON s.card_id = w.id
      WHERE w.enabled = 1
        AND w.examples IS NOT NULL
        AND w.examples != ''
        AND w.examples != '[]'
      ORDER BY IFNULL(s.last_review, 0) DESC, s.reps DESC
      LIMIT ?
    ''', [limit]);
    return rows.map(WordCard.fromDb).toList();
  }

  /// 单次扫描 `study_log` 同时计算遗忘曲线分档与总体回忆率，避免统计页重复扫表。
  Future<({List<ForgetBin> bins, double? recallRate})>
      forgetCurveAndRecall() async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT l.card_id AS card_id, l.rating AS r,
             date((l.ts / 1000) - 14400, 'unixepoch', 'localtime') AS d
      FROM (SELECT card_id AS cid, MIN(id) AS fid
            FROM study_log sl
            WHERE EXISTS (SELECT 1 FROM words w WHERE w.id = sl.card_id)
            GROUP BY card_id, date((ts / 1000) - 14400, 'unixepoch', 'localtime')) t
      JOIN study_log l ON l.id = t.fid
      ORDER BY l.card_id ASC, l.ts ASC
    ''');
    final n = _kIntervalLabels.length;
    final reviews = List<int>.filled(n, 0);
    final forgets = List<int>.filled(n, 0);
    final words = List<Set<String>>.generate(n, (_) => <String>{});
    String? card;
    DateTime? prev;
    for (final row in rows) {
      final cid = row['card_id'] as String? ?? '';
      final day = AppDb._asDay(row['d'] as String?);
      if (day == null) continue;
      if (cid != card) {
        card = cid;
        prev = day;
        continue;
      }
      final gap = day.difference(prev!).inDays;
      prev = day;
      final i = AppDb._intervalBin(gap);
      if (i < 0) continue;
      reviews[i]++;
      if ((row['r'] as int? ?? -1) == 0) forgets[i]++;
      words[i].add(cid);
    }
    final bins = [
      for (var i = 0; i < n; i++)
        (
          label: _kIntervalLabels[i],
          reviews: reviews[i],
          forgets: forgets[i],
          words: words[i].length,
        ),
    ];
    var crossReviews = 0;
    var crossForgets = 0;
    for (final b in bins) {
      crossReviews += b.reviews;
      crossForgets += b.forgets;
    }
    if (crossReviews > 0) {
      return (bins: bins, recallRate: (crossReviews - crossForgets) / crossReviews);
    }
    final r = await d.rawQuery(
        'SELECT COUNT(*) c, SUM(CASE WHEN rating >= 1 THEN 1 ELSE 0 END) ok FROM study_log');
    if (r.isEmpty) return (bins: bins, recallRate: null);
    final total = r.first['c'] as int? ?? 0;
    if (total == 0) return (bins: bins, recallRate: null);
    final ok = r.first['ok'] as int? ?? 0;
    return (bins: bins, recallRate: ok / total);
  }

  Future<List<ForgetBin>> forgetRateByInterval() async =>
      (await forgetCurveAndRecall()).bins;

  Future<double?> overallRecallRate() async =>
      (await forgetCurveAndRecall()).recallRate;

  Future<List<double>> learnedStabilities() async {
    final d = await db;
    final r = await d.rawQuery('''
      SELECT stability FROM srs
      WHERE reps > 0 AND stability > 0
        AND EXISTS (SELECT 1 FROM words w WHERE w.id = srs.card_id)
      ORDER BY stability ASC
    ''');
    return [
      for (final x in r)
        if ((x['stability'] as num?) != null) (x['stability'] as num).toDouble(),
    ];
  }

  Future<double?> medianStability() async {
    final d = await db;
    final r = await d.rawQuery('''
      SELECT stability FROM srs
      WHERE reps > 0 AND stability > 0
        AND EXISTS (SELECT 1 FROM words w WHERE w.id = srs.card_id)
      ORDER BY stability ASC
    ''');
    if (r.isEmpty) return null;
    final vals = [
      for (final x in r) (x['stability'] as num?)?.toDouble() ?? 0.0
    ];
    if (vals.isEmpty) return null;
    final mid = vals.length ~/ 2;
    return vals.length.isOdd ? vals[mid] : (vals[mid - 1] + vals[mid]) / 2;
  }

  Future<List<({DateTime day, int count})>> upcomingDueByDay({
    int days = 14,
    DateTime? now,
  }) async {
    final n = now ?? DateTime.now();
    final start = AppDb.dayStartOf(n);
    final end = start.add(Duration(days: days));
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT s.due FROM srs s
      JOIN words w ON w.id = s.card_id
      LEFT JOIN plan pl ON pl.card_id = w.id
      WHERE ${AppDb.inMemorySql} AND s.due IS NOT NULL AND s.due < ?
    ''', [end.millisecondsSinceEpoch]);
    final counts = List<int>.filled(days, 0);
    final startMs = start.millisecondsSinceEpoch;
    for (final r in rows) {
      final due = r['due'] as int?;
      if (due == null) continue;
      if (due < startMs) {
        counts[0]++;
      } else {
        final dt = DateTime.fromMillisecondsSinceEpoch(due);
        final diff = AppDb.dayStartOf(dt).difference(start).inDays;
        final idx = diff.clamp(0, days - 1);
        counts[idx]++;
      }
    }
    return [
      for (var i = 0; i < days; i++)
        (day: start.add(Duration(days: i)), count: counts[i]),
    ];
  }
}
