part of 'db.dart';

extension AppDbSearch on AppDb {

  Future<int> wordCount() async {
    final d = await db;
    final r = await d.rawQuery('SELECT COUNT(*) c FROM words');
    return Sqflite.firstIntValue(r) ?? 0;
  }

  Future<int> countByFilter(Map<String, dynamic>? filter) async {
    final d = await db;
    final (where, args) = AppDb.buildFilter(filter);
    final r = await d.rawQuery(
        'SELECT COUNT(*) c FROM words WHERE $where AND ${AppDb.listVisibleSql}', args);
    return Sqflite.firstIntValue(r) ?? 0;
  }

  Future<List<WordCard>> wordsByFilter(Map<String, dynamic>? filter,
      {int limit = 2000, int offset = 0, String sort = 'rank'}) async {
    final d = await db;
    final (where, args) = AppDb.buildFilter(filter);

    final rows = await d.rawQuery(
      "SELECT * FROM words WHERE $where AND "

      '${AppDb.listVisibleSql} '
      'ORDER BY ${AppDb.orderByClause(sort)} LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
    return rows.map(WordCard.fromDb).toList();
  }

  Future<List<WordCard>> wordsByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final d = await db;
    final ph = List.filled(ids.length, '?').join(',');
    final rows = await d.rawQuery('SELECT * FROM words WHERE id IN ($ph)', ids);
    final byId = <String, WordCard>{
      for (final r in rows) r['id'] as String: WordCard.fromDb(r),
    };
    return [
      for (final i in ids)
        if (byId[i] != null) byId[i]!,
    ];
  }

  static String? _nextPrefix(String s) {
    if (s.isEmpty) return null;
    final last = s.codeUnitAt(s.length - 1);
    if (last >= 0xFFFF) return null;
    return '${s.substring(0, s.length - 1)}${String.fromCharCode(last + 1)}';
  }

  static const int _kExampleFallbackThreshold = 30;

  Future<List<WordCard>> searchAll(String query,
      {Map<String, dynamic>? filter, int limit = 200}) async {
    final d = await db;
    final keys =
        query.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (keys.isEmpty) return const [];

    final k0 = keys.first;
    final folded0 = AppDb.fold(k0);
    final hasAscii0 =
        RegExp(r'[0-9a-zA-Z]').hasMatch(k0) && folded0.isNotEmpty;

    if (filter == null &&
        keys.length == 1 &&
        hasAscii0 &&
        !k0.startsWith('-') &&
        !k0.startsWith("'") &&
        RegExp(r'^[a-zA-Z0-9\u00C0-\u024F-]+$').hasMatch(k0)) {
      final hi = _nextPrefix(folded0);
      if (hi != null) {
        final fastRows = await d.rawQuery(
          'SELECT id FROM words '
          'WHERE enabled = 1 AND id >= ? AND id < ? '
          'ORDER BY (id != ?), (rank IS NULL), rank ASC, word ASC LIMIT ?',
          [folded0, hi, folded0, limit],
        );
        if (fastRows.length >= limit) {
          return wordsByIds([for (final r in fastRows) r['id'] as String]);
        }
      }
    }

    final (fw, fa) = AppDb.buildFilter(filter);
    final f0 = hasAscii0 ? AppDb._escLike(folded0) : '\u0000';
    final r0 = hasAscii0 ? AppDb._escLike(k0) : '\u0000';
    final z0 = AppDb._escLike(k0);
    final orderArgs = <Object?>[
      f0,
      '$f0%',
      '$r0%',
      z0,
      '$z0；%',
      '$z0、%',
      '$z0（%',
      '$z0%',
      '%$z0%',
      '%$z0%',
    ];
    const orderSql = r"ORDER BY CASE WHEN id = ? THEN 0 "
        r"WHEN id LIKE ? ESCAPE '\' THEN 1 "
        r"WHEN word LIKE ? ESCAPE '\' THEN 2 "
        r"WHEN zh = ? THEN 3 "
        r"WHEN (zh LIKE ? ESCAPE '\' OR zh LIKE ? ESCAPE '\' OR zh LIKE ? ESCAPE '\') THEN 4 "
        r"WHEN zh LIKE ? ESCAPE '\' THEN 5 "
        r"WHEN zh LIKE ? ESCAPE '\' THEN 6 "
        r"WHEN COALESCE(search_aliases,'') LIKE ? ESCAPE '\' THEN 7 "
        'ELSE 8 END, '
        '  (rank IS NULL), rank ASC, word ASC LIMIT ?';

    final partsFast = <String>[];
    final argsFast = <Object?>[...fa];
    for (final k in keys) {
      final raw = AppDb._escLike(k);
      final kf = AppDb.fold(k);
      if (RegExp(r'[0-9a-zA-Z]').hasMatch(k) && kf.isNotEmpty) {
        partsFast.add(r"(id LIKE ? ESCAPE '\' OR word LIKE ? ESCAPE '\' "
            r"OR zh LIKE ? ESCAPE '\' "
            r"OR COALESCE(search_aliases,'') LIKE ? ESCAPE '\')");
        argsFast.addAll([
          '%${AppDb._escLike(kf)}%',
          '%$raw%',
          '%$raw%',
          '%$raw%',
        ]);
      } else {
        partsFast.add(r"(zh LIKE ? ESCAPE '\' "
            r"OR COALESCE(search_aliases,'') LIKE ? ESCAPE '\')");
        argsFast.addAll(['%$raw%', '%$raw%']);
      }
    }
    final whereFast = partsFast.join(' AND ');

    if (filter == null) {
      final idRows = await d.rawQuery(
        'SELECT id FROM words '
        'WHERE enabled = 1 AND $whereFast $orderSql',
        [...argsFast, ...orderArgs, limit],
      );
      if (idRows.length >= limit ||
          idRows.length >= _kExampleFallbackThreshold) {
        return wordsByIds([for (final r in idRows) r['id'] as String]);
      }
    } else {
      final rows = await d.rawQuery(
        'SELECT * FROM words '
        'WHERE enabled = 1 AND $fw AND $whereFast $orderSql',
        [...argsFast, ...orderArgs, limit],
      );
      if (rows.length >= limit || rows.length >= _kExampleFallbackThreshold) {
        return rows.map(WordCard.fromDb).toList();
      }
    }

    final partsFull = <String>[];
    final argsFull = <Object?>[...fa];
    for (final k in keys) {
      final raw = AppDb._escLike(k);
      final kf = AppDb.fold(k);
      if (RegExp(r'[0-9a-zA-Z]').hasMatch(k) && kf.isNotEmpty) {
        partsFull.add(r"(id LIKE ? ESCAPE '\' OR word LIKE ? ESCAPE '\' "
            r"OR zh LIKE ? ESCAPE '\' "
            r"OR COALESCE(search_aliases,'') LIKE ? ESCAPE '\' "
            r"OR COALESCE(examples,'') LIKE ? ESCAPE '\')");
        argsFull.addAll([
          '%${AppDb._escLike(kf)}%',
          '%$raw%',
          '%$raw%',
          '%$raw%',
          '%$raw%',
        ]);
      } else {
        partsFull.add(r"(zh LIKE ? ESCAPE '\' "
            r"OR COALESCE(search_aliases,'') LIKE ? ESCAPE '\' "
            r"OR COALESCE(examples,'') LIKE ? ESCAPE '\')");
        argsFull.addAll(['%$raw%', '%$raw%', '%$raw%']);
      }
    }
    final whereFull = partsFull.join(' AND ');
    final fullRows = await d.rawQuery(
      'SELECT * FROM words '
      'WHERE enabled = 1 AND $fw AND $whereFull $orderSql',
      [...argsFull, ...orderArgs, limit],
    );
    return fullRows.map(WordCard.fromDb).toList();
  }

  Future<WordCard?> searchWords(String q, {bool prefixFallback = false}) async {
    final d = await db;
    final raw = q.trim().toLowerCase();
    if (raw.isEmpty) return null;
    final key = AppDb.fold(raw);
    if (key.isEmpty) return null;
    final rows =
        await d.query('words', where: 'id = ?', whereArgs: [key], limit: 1);
    if (rows.isNotEmpty) return WordCard.fromDb(rows.first);
    if (!prefixFallback) return null;
    final rows2 = await d.query('words',
        where: 'id LIKE ?',
        whereArgs: ['$key%'],
        orderBy: '(rank IS NULL), rank ASC',
        limit: 1);
    return rows2.isEmpty ? null : WordCard.fromDb(rows2.first);
  }

  Future<
          ({
            WordCard? card,
            CliticParse? clitic,
            PassiveParse? passive,
            SpacingParse? spacing,
            DerivedParse? derived
          })>
      searchWordWithMorph(String q) async {
    final folded = AppDb.fold(q);

    final exact = await searchWords(q);
    if (exact != null) {
      final p = await _passiveOfCard(exact);
      if (p == null) {
        return (
          card: exact,
          clitic: null,
          passive: null,
          spacing: null,
          derived: null
        );
      }
      return (
        card: await searchWords(p.active),
        clitic: null,
        passive: p,
        spacing: null,
        derived: null
      );
    }

    for (final cand in cliticParses(folded)) {
      final c = await searchWords(cand.base);
      if (c != null) {

        final p = await _passiveOfCard(c);
        if (p == null) {
          return (
            card: c,
            clitic: cand,
            passive: null,
            spacing: null,
            derived: null
          );
        }
        return (
          card: await searchWords(p.active),
          clitic: cand,
          passive: p,
          spacing: null,
          derived: null
        );
      }

      for (final d in derivedParses(cand.base)) {
        final root = await searchWords(d.root);
        if (root == null || root.isNonStandardVariantCard) continue;
        return (
          card: root,
          clitic: null,
          passive: null,
          spacing: null,
          derived: DerivedParse(
            clicked: folded,
            root: root.id,
            suffix: '${d.suffix} + ${cand.clitic}',
          ),
        );
      }
    }

    final spacingParts = kSpacingVariants[folded];
    if (spacingParts != null) {
      final (prefix, rest) = spacingParts;
      final phrase = '$prefix $rest';
      final phraseCard = await searchWords(phrase);
      if (phraseCard != null) {
        return (
          card: phraseCard,
          clitic: null,
          passive: null,
          spacing: SpacingParse(
            clicked: folded,
            prefix: prefix,
            rest: rest,
            target: phraseCard.id,
            phraseCard: true,
          ),
          derived: null
        );
      }
      final restCard = await searchWords(rest);
      if (restCard != null) {
        return (
          card: restCard,
          clitic: null,
          passive: null,
          spacing: SpacingParse(
            clicked: folded,
            prefix: prefix,
            rest: rest,
            target: restCard.id,
            phraseCard: false,
          ),
          derived: null
        );
      }
    }

    for (final part in kParticleSuffixes) {
      if (!folded.endsWith(part) || folded.length - part.length < 3) continue;
      final base = folded.substring(0, folded.length - part.length);
      final baseHit = await searchWords(base);
      if (baseHit != null) {
        return (
          card: baseHit,
          clitic: CliticParse(
            form: folded,
            base: baseHit.word,
            clitic: '-$part',
          ),
          passive: null,
          spacing: null,
          derived: null
        );
      }
      for (final d in derivedParses(base)) {
        final root = await searchWords(d.root);
        if (root == null || root.isNonStandardVariantCard) continue;
        return (
          card: root,
          clitic: CliticParse(form: folded, base: base, clitic: '-$part'),
          passive: null,
          spacing: null,
          derived: d,
        );
      }
      for (final p in passiveParses(base)) {
        final act = await searchWords(p.active);
        if (act == null || act.isNonStandardVariantCard) continue;
        return (
          card: act,
          clitic: CliticParse(form: folded, base: base, clitic: '-$part'),
          passive: p,
          spacing: null,
          derived: null,
        );
      }
    }
    for (final p in passiveParses(folded)) {
      final act = await searchWords(p.active);

      if (act == null || act.isNonStandardVariantCard) continue;
      return (
        card: act,
        clitic: null,
        passive: p,
        spacing: null,
        derived: null
      );
    }

    for (final p in derivedParses(folded)) {
      final root = await searchWords(p.root);
      if (root == null || root.isNonStandardVariantCard) continue;
      return (
        card: root,
        clitic: null,
        passive: null,
        spacing: null,
        derived: p
      );
    }

    for (final p in procliticParses(folded)) {
      final direct = await searchWords(p.base);
      if (direct != null) {
        return (
          card: direct,
          clitic: p,
          passive: null,
          spacing: null,
          derived: null
        );
      }
      for (final cand in activeCandidates(p.base)) {
        final hit = await searchWords(cand);
        if (hit != null) {
          return (
            card: hit,
            clitic: p,
            passive: null,
            spacing: null,
            derived: null
          );
        }
      }
    }

    if (folded.startsWith('se') && folded.length >= 5) {
      final stem = folded.substring(2);
      final root = await searchWords(stem);
      if (root != null && !root.isNonStandardVariantCard) {
        return (
          card: root,
          clitic: null,
          passive: null,
          spacing: null,
          derived: DerivedParse(clicked: folded, root: root.id, suffix: 'se-'),
        );
      }
    }

    for (final cand in indoMorphParses(folded)) {
      final root = await searchWords(cand.root);
      if (root == null || root.isNonStandardVariantCard) continue;
      return (
        card: root,
        clitic: null,
        passive: null,
        spacing: null,
        derived: cand,
      );
    }
    return (
      card: null,
      clitic: null,
      passive: null,
      spacing: null,
      derived: null
    );
  }

  Future<bool> _stemLooksReal(String stem) async {
    if (stem.length < 4) return false;

    final s = await searchWords(stem);
    if (s != null && !s.isNonStandardVariantCard) return true;
    for (final suf in const ['kan', 'i']) {
      if (!stem.endsWith(suf)) continue;
      final root = stem.substring(0, stem.length - suf.length);
      if (root.length < kPassiveMinStemLen) continue;
      final r = await searchWords(root);
      if (r != null && !r.isNonStandardVariantCard) return true;
    }
    return false;
  }

  Future<PassiveParse?> _passiveOfCard(WordCard card) async {
    final id = card.id;
    if (!id.startsWith('di') || id.length < 2 + kPassiveMinStemLen) return null;
    final byAffix = card.affixes.any((a) => a.morph.startsWith('di-'));
    if (!byAffix && !await _stemLooksReal(id.substring(2))) return null;
    for (final p in passiveParses(id)) {
      if (p.particle.isNotEmpty) continue;
      final act = await searchWords(p.active);
      if (act != null && !act.isNonStandardVariantCard) {
        return PassiveParse(
          clicked: p.clicked,
          form: p.form,
          particle: p.particle,
          stem: p.stem,
          active: p.active,
          ownCard: id,
        );
      }
    }
    return null;
  }

  Future<List<String>> topicsOfWord(String query) async {
    final t = query.trim();
    if (t.isEmpty) return const [];
    final key = AppDb.fold(t);
    if (key.isEmpty) return const [];
    final d = await db;
    final rows = await d.query('words',
        columns: ['topics'],
        where: "enabled != 0 AND topics IS NOT NULL AND "
            "(id = ? OR word = ? OR word = ? OR zh = ?)",
        whereArgs: [key, t, t.toLowerCase(), t],
        limit: 1);
    final raw = rows.isEmpty ? null : rows.first['topics'] as String?;
    if (raw == null || raw.isEmpty) return const [];
    return raw.split(',').where((s) => s.trim().isNotEmpty).toList();
  }

  Future<List<WordCard>> wordFamily(String rootId, {int limit = 80}) async {
    final folded = AppDb.fold(rootId);
    if (folded.isEmpty) return const [];
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT * FROM words
      WHERE (id = ? OR base_word = ?)
        AND (tier != 'lookup' OR enabled = 1)
      ORDER BY (id = ?) DESC, (rank IS NULL), rank ASC, word ASC
      LIMIT ?
    ''', [folded, folded, folded, limit]);
    return rows.map(WordCard.fromDb).toList();
  }

  /// 核心 T1–T4 单字词 ID（仅含无空格无连字符、长度 ≥4 的词），用于易混形近词索引。
  Future<List<String>> coreConfusableVocabIds() async {
    final d = await db;
    final rows = await d.rawQuery('''
      SELECT id FROM words
      WHERE tier IN ('t1','t2','t3','t4')
        AND enabled = 1
        AND instr(word, ' ') = 0
        AND instr(word, '-') = 0
        AND length(id) >= 4
      ORDER BY (rank IS NULL), rank ASC
    ''');
    return [for (final r in rows) r['id'] as String];
  }
}
