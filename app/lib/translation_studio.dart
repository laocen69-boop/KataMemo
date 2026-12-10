/// 中印双向翻译训练引擎（纯 Dart · 零新依赖 · Android + Web 通用）。
///
/// 离线引擎融合 4 个开源算法：
/// 1. chrF++（Popović, 2017）：字符 n-gram + 词 n-gram F-score，天然适配印尼语黏着词缀与中文。
/// 2. 词级/字级 Myers/LCS Diff：离线对比用户译文与参考译文，标出删/增差异。
/// 3. Sastrawi 风格词干/语态比对：基于 `indoMorphParses` 识别「词根命中但词缀/主被动不同」。
/// 4. Krashen `i+1` 可理解输入排序：按本地 SRS 已掌握词比例为已学词例句排优。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'indo_morph.dart';
import 'models.dart';

enum TranslateDirection { zh2id, id2zh }

enum TranslateLevel { beginner, intermediate, advanced }

enum TranslateSource { curated, learned, custom }

class TranslationItem {
  final String id;
  final TranslateLevel level;
  final String topic;
  final String zh;
  final String idFormal;
  final String idCasual;
  final List<String> hints;
  final List<String> keyTokens;
  final String grammarPoint;
  final String? sourceWordId;

  const TranslationItem({
    required this.id,
    required this.level,
    required this.topic,
    required this.zh,
    required this.idFormal,
    this.idCasual = '',
    this.hints = const [],
    this.keyTokens = const [],
    this.grammarPoint = '',
    this.sourceWordId,
  });
}

class TranslationDiffSeg {
  final String type; // keep | del | add
  final String text;

  const TranslationDiffSeg({required this.type, required this.text});
}

class OfflineTranslationReport {
  final double chrfScore;
  final List<TranslationDiffSeg> diffs;
  final List<String> hitTokens;
  final List<String> missedTokens;
  final List<String> stemVoiceHints;
  final bool matchedCasual;
  final String comparedRef;

  const OfflineTranslationReport({
    required this.chrfScore,
    required this.diffs,
    required this.hitTokens,
    required this.missedTokens,
    required this.stemVoiceHints,
    required this.matchedCasual,
    required this.comparedRef,
  });
}

class AiTranslationEval {
  final int score;
  final int accuracy;
  final int grammar;
  final int register;
  final int naturalness;
  final String corrected;
  final String casualAlt;
  final List<TranslationDiffSeg> diffs;
  final List<String> notes;
  final String nativeTip;

  const AiTranslationEval({
    required this.score,
    required this.accuracy,
    required this.grammar,
    required this.register,
    required this.naturalness,
    required this.corrected,
    required this.casualAlt,
    required this.diffs,
    required this.notes,
    required this.nativeTip,
  });
}

class TranslationProgress {
  final Set<String> done;
  final Set<String> wrong;
  final int zh2idCount;
  final int id2zhCount;

  const TranslationProgress({
    this.done = const {},
    this.wrong = const {},
    this.zh2idCount = 0,
    this.id2zhCount = 0,
  });

  TranslationProgress copyWith({
    Set<String>? done,
    Set<String>? wrong,
    int? zh2idCount,
    int? id2zhCount,
  }) =>
      TranslationProgress(
        done: done ?? this.done,
        wrong: wrong ?? this.wrong,
        zh2idCount: zh2idCount ?? this.zh2idCount,
        id2zhCount: id2zhCount ?? this.id2zhCount,
      );

  String toJsonString() => jsonEncode({
        'done': done.toList()..sort(),
        'wrong': wrong.toList()..sort(),
        'stats': {'zh2id': zh2idCount, 'id2zh': id2zhCount},
      });

  factory TranslationProgress.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const TranslationProgress();
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map) return const TranslationProgress();
      final done = <String>{
        if (obj['done'] is List)
          for (final x in obj['done'] as List) x.toString(),
      };
      final wrong = <String>{
        if (obj['wrong'] is List)
          for (final x in obj['wrong'] as List) x.toString(),
      };
      final stats = obj['stats'];
      final z2i = stats is Map ? ((stats['zh2id'] as num?)?.toInt() ?? 0) : 0;
      final i2z = stats is Map ? ((stats['id2zh'] as num?)?.toInt() ?? 0) : 0;
      return TranslationProgress(
        done: done,
        wrong: wrong,
        zh2idCount: z2i,
        id2zhCount: i2z,
      );
    } catch (_) {
      return const TranslationProgress();
    }
  }
}

String _normalizeForEval(String s) {
  final lower = s
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e');
  return lower
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s-]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

List<String> _tokenizeWords(String s, {required bool isChinese}) {
  final clean = _normalizeForEval(s);
  if (clean.isEmpty) return const [];
  if (isChinese) {
    final compact = clean.replaceAll(' ', '');
    return [for (final r in compact.runes) String.fromCharCode(r)];
  }
  return clean.split(' ').where((w) => w.isNotEmpty).toList();
}

Map<String, int> _ngramCounts(List<String> items, int n) {
  final map = <String, int>{};
  if (items.length < n) return map;
  for (var i = 0; i <= items.length - n; i++) {
    final key = items.sublist(i, i + n).join('\u0001');
    map[key] = (map[key] ?? 0) + 1;
  }
  return map;
}

double _ngramFScore(List<String> hyp, List<String> ref, int maxN, double beta) {
  var sumF = 0.0;
  var orders = 0;
  final beta2 = beta * beta;
  for (var n = 1; n <= maxN; n++) {
    final hMap = _ngramCounts(hyp, n);
    final rMap = _ngramCounts(ref, n);
    if (hMap.isEmpty || rMap.isEmpty) continue;
    var overlap = 0;
    for (final e in hMap.entries) {
      final rc = rMap[e.key];
      if (rc != null) overlap += math.min(e.value, rc);
    }
    final hTot = hyp.length - n + 1;
    final rTot = ref.length - n + 1;
    if (hTot <= 0 || rTot <= 0) continue;
    final p = overlap / hTot;
    final r = overlap / rTot;
    if (p + r > 0) {
      sumF += (1 + beta2) * p * r / (beta2 * p + r);
    }
    orders++;
  }
  return orders == 0 ? 0.0 : sumF / orders;
}

/// chrF++（Popović, 2017）：字符 n-gram（1..6）与词 n-gram（1..2）平均 F-score，返回 0..100。
double chrfPlusPlus(
  String hyp,
  String ref, {
  int charN = 6,
  int wordN = 2,
  double beta = 2.0,
}) {
  final hNorm = _normalizeForEval(hyp);
  final rNorm = _normalizeForEval(ref);
  if (hNorm.isEmpty || rNorm.isEmpty) return 0.0;
  if (hNorm == rNorm) return 100.0;

  final hChars = [
    for (final r in hNorm.replaceAll(' ', '').runes) String.fromCharCode(r)
  ];
  final rChars = [
    for (final r in rNorm.replaceAll(' ', '').runes) String.fromCharCode(r)
  ];
  final charF = _ngramFScore(hChars, rChars, math.min(charN, math.min(hChars.length, rChars.length)), beta);

  final hasSpaces = hNorm.contains(' ') || rNorm.contains(' ');
  final hWords = _tokenizeWords(hNorm, isChinese: !hasSpaces);
  final rWords = _tokenizeWords(rNorm, isChinese: !hasSpaces);
  final wordF = _ngramFScore(hWords, rWords, math.min(wordN, math.min(hWords.length, rWords.length)), beta);

  final combined = ((charF * charN) + (wordF * wordN)) / (charN + wordN);
  return (combined * 100.0).clamp(0.0, 100.0);
}

/// 词级/字级 LCS Diff，返回连续合并后的 `keep` / `del` / `add` 片段。
List<TranslationDiffSeg> wordLevelLcsDiff(
  String userText,
  String refText, {
  bool isChinese = false,
}) {
  final a = _tokenizeWords(userText, isChinese: isChinese);
  final b = _tokenizeWords(refText, isChinese: isChinese);
  if (a.isEmpty && b.isEmpty) return const [];
  if (a.isEmpty) {
    return [TranslationDiffSeg(type: 'add', text: refText.trim())];
  }
  if (b.isEmpty) {
    return [TranslationDiffSeg(type: 'del', text: userText.trim())];
  }

  final m = a.length;
  final n = b.length;
  final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));
  for (var i = m - 1; i >= 0; i--) {
    for (var j = n - 1; j >= 0; j--) {
      if (a[i] == b[j]) {
        dp[i][j] = dp[i + 1][j + 1] + 1;
      } else {
        dp[i][j] = math.max(dp[i + 1][j], dp[i][j + 1]);
      }
    }
  }

  final raw = <TranslationDiffSeg>[];
  var i = 0;
  var j = 0;
  while (i < m && j < n) {
    if (a[i] == b[j]) {
      raw.add(TranslationDiffSeg(type: 'keep', text: a[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      raw.add(TranslationDiffSeg(type: 'del', text: a[i]));
      i++;
    } else {
      raw.add(TranslationDiffSeg(type: 'add', text: b[j]));
      j++;
    }
  }
  while (i < m) {
    raw.add(TranslationDiffSeg(type: 'del', text: a[i++]));
  }
  while (j < n) {
    raw.add(TranslationDiffSeg(type: 'add', text: b[j++]));
  }

  // 合并相邻同类型片段
  final sep = isChinese ? '' : ' ';
  final merged = <TranslationDiffSeg>[];
  for (final seg in raw) {
    if (merged.isNotEmpty && merged.last.type == seg.type) {
      final prev = merged.removeLast();
      merged.add(TranslationDiffSeg(
        type: seg.type,
        text: '${prev.text}$sep${seg.text}',
      ));
    } else {
      merged.add(seg);
    }
  }
  return merged;
}

Set<String> _rootsOfToken(String token) {
  final out = <String>{token};
  for (final p in indoMorphParses(token)) {
    out.add(p.root);
  }
  for (final suf in const ['kan', 'an', 'i']) {
    if (token.endsWith(suf) && token.length - suf.length >= 3) {
      final stem = token.substring(0, token.length - suf.length);
      out.add(stem);
      for (final p in indoMorphParses(stem)) {
        out.add(p.root);
      }
    }
  }
  if (token.startsWith('di') && token.length >= 5) {
    out.add(token.substring(2));
  }
  if (token.startsWith('ke') && token.length >= 5) {
    out.add(token.substring(2));
  }
  return out;
}

/// Sastrawi 风格词干/语态比对：识别「词根命中但词缀/语态不同」。
List<String> detectStemVoiceHints(String userId, String refId) {
  final uTokens = _tokenizeWords(userId, isChinese: false);
  final rTokens = _tokenizeWords(refId, isChinese: false);
  final uSet = uTokens.toSet();
  final rSet = rTokens.toSet();

  final rRootToWord = <String, String>{};
  for (final rw in rTokens) {
    if (uSet.contains(rw)) continue;
    for (final root in _rootsOfToken(rw)) {
      if (root.length >= 3) rRootToWord.putIfAbsent(root, () => rw);
    }
  }

  final hints = <String>[];
  final seen = <String>{};
  for (final uw in uTokens) {
    if (rSet.contains(uw)) continue;
    for (final root in _rootsOfToken(uw)) {
      final rw = rRootToWord[root];
      if (rw != null && rw != uw && seen.add('$uw->$rw')) {
        hints.add(
            '词根「$root」已命中，但词缀/语态不同（你写了 $uw，参考为 $rw），请核对主被动或词缀搭配');
        break;
      }
    }
  }
  return hints;
}

OfflineTranslationReport evaluateOfflineTranslation(
  TranslationItem item,
  String userText,
  TranslateDirection dir,
) {
  if (dir == TranslateDirection.id2zh) {
    final score = chrfPlusPlus(userText, item.zh);
    final diffs = wordLevelLcsDiff(userText, item.zh, isChinese: true);
    final cleanUser = userText.replaceAll(RegExp(r'\s+'), '');
    final hits = <String>[];
    final misses = <String>[];
    for (final k in item.keyTokens) {
      if (cleanUser.contains(k)) {
        hits.add(k);
      } else {
        misses.add(k);
      }
    }
    return OfflineTranslationReport(
      chrfScore: score,
      diffs: diffs,
      hitTokens: hits,
      missedTokens: misses,
      stemVoiceHints: const [],
      matchedCasual: false,
      comparedRef: item.zh,
    );
  }

  final formalScore = chrfPlusPlus(userText, item.idFormal);
  final casualScore =
      item.idCasual.isNotEmpty ? chrfPlusPlus(userText, item.idCasual) : -1.0;
  final useCasual = casualScore > formalScore;
  final bestRef = useCasual ? item.idCasual : item.idFormal;
  final bestScore = useCasual ? casualScore : formalScore;

  final uWords = _tokenizeWords(userText, isChinese: false);
  final uRoots = <String>{
    for (final w in uWords) ..._rootsOfToken(w),
  };
  final hits = <String>[];
  final misses = <String>[];
  for (final tok in item.keyTokens) {
    final low = _normalizeForEval(tok);
    if (uRoots.contains(low)) {
      hits.add(tok);
    } else {
      misses.add(tok);
    }
  }

  return OfflineTranslationReport(
    chrfScore: bestScore,
    diffs: wordLevelLcsDiff(userText, bestRef, isChinese: false),
    hitTokens: hits,
    missedTokens: misses,
    stemVoiceHints: detectStemVoiceHints(userText, bestRef),
    matchedCasual: useCasual,
    comparedRef: bestRef,
  );
}

/// Krashen `i+1` 可理解输入选句：优先挑选已知词比例在 75%–95% 的双语例句。
List<TranslationItem> buildLearnedTranslationItems(
  List<WordCard> pool,
  Set<String> knownWordIds, {
  int limit = 20,
}) {
  final scored = <(double score, TranslationItem item)>[];
  final seenText = <String>{};

  for (final c in pool) {
    for (var i = 0; i < c.examples.length; i++) {
      final ex = c.examples[i];
      final idText = ex.text.trim();
      final zhText = (ex.zh ?? '').trim();
      if (idText.isEmpty || zhText.isEmpty) continue;
      final tokens = _tokenizeWords(idText, isChinese: false);
      if (tokens.length < 4 || tokens.length > 26) continue;
      if (!seenText.add(idText.toLowerCase())) continue;

      var known = 0;
      for (final t in tokens) {
        if (knownWordIds.contains(t) || t.length <= 3) {
          known++;
        } else {
          final parsed = indoMorphParses(t);
          if (parsed.any((p) => knownWordIds.contains(p.root))) {
            known++;
          }
        }
      }
      final ratio = known / tokens.length;
      // 理想 i+1 区间以 0.85 为峰值的三角得分
      final dist = (ratio - 0.85).abs();
      final iPlus1Score = 1.0 - dist;

      final lv = tokens.length <= 8
          ? TranslateLevel.beginner
          : (tokens.length <= 15
              ? TranslateLevel.intermediate
              : TranslateLevel.advanced);

      scored.add((
        iPlus1Score,
        TranslationItem(
          id: 'card:${c.id}:$i',
          level: lv,
          topic: '已学词实战 · ${c.word}',
          zh: zhText,
          idFormal: idText,
          hints: [c.word],
          keyTokens: [c.id.toLowerCase()],
          grammarPoint:
              '核心词「${c.word}」（${c.zhClean ?? ''}）在真实语境中的搭配用法。',
          sourceWordId: c.id,
        ),
      ));
    }
  }

  scored.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final s in scored.take(limit)) s.$2];
}

/// 容错解析 AI 翻译四维批改 JSON。
AiTranslationEval? parseTranslationEvalJson(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$', multiLine: true)
      .firstMatch(s);
  if (fence != null) {
    s = fence.group(1)!.trim();
  } else {
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start >= 0 && end > start) {
      s = s.substring(start, end + 1);
    }
  }
  try {
    final obj = jsonDecode(s);
    if (obj is! Map) return null;
    final corrected = (obj['corrected'] as String? ?? '').trim();
    if (corrected.isEmpty) return null;
    final score = ((obj['score'] as num?)?.toInt() ?? 80).clamp(0, 100);
    final dims = obj['dims'];
    int dimOf(String k) {
      if (dims is Map && dims[k] is num) {
        return (dims[k] as num).toInt().clamp(0, 100);
      }
      return score;
    }

    final diffs = <TranslationDiffSeg>[];
    if (obj['diffs'] is List) {
      for (final d in obj['diffs'] as List) {
        if (d is! Map) continue;
        final t = (d['type'] as String? ?? 'keep').trim().toLowerCase();
        final txt = (d['text'] as String? ?? '');
        if (txt.isEmpty) continue;
        diffs.add(TranslationDiffSeg(
          type: (t == 'del' || t == 'add') ? t : 'keep',
          text: txt,
        ));
      }
    }
    final notes = <String>[
      if (obj['notes'] is List)
        for (final n in obj['notes'] as List)
          if (n.toString().trim().isNotEmpty) n.toString().trim(),
    ];
    return AiTranslationEval(
      score: score,
      accuracy: dimOf('accuracy'),
      grammar: dimOf('grammar'),
      register: dimOf('register'),
      naturalness: dimOf('naturalness'),
      corrected: corrected,
      casualAlt: (obj['casual_alt'] as String? ?? '').trim(),
      diffs: diffs,
      notes: notes,
      nativeTip: (obj['native_tip'] as String? ?? '').trim(),
    );
  } catch (_) {
    return null;
  }
}

/// 30 道分级精编中印双向翻译题（100% 原创，符合 EYD V 规范）。
const List<TranslationItem> kCuratedTranslations = [
  // ---- 初级（10 题：日常生存与社交）----
  TranslationItem(
    id: 'tr-beg-01',
    level: TranslateLevel.beginner,
    topic: '点餐饮食',
    zh: '请问这盘炒饭多少钱？我要一份不放辣的。',
    idFormal: 'Permisi, berapa harga sepiring nasi goreng ini? Saya pesan satu yang tidak pedas.',
    idCasual: 'Permisi, nasi goreng seporsi berapa ya? Satu yang tidak pedas.',
    hints: ['harga', 'pesan', 'pedas'],
    keyTokens: ['berapa', 'harga', 'nasi', 'goreng', 'pedas'],
    grammarPoint: '「多少钱」常用 berapa harga；修饰语「不辣的」用 yang tidak pedas 后置。',
  ),
  TranslationItem(
    id: 'tr-beg-02',
    level: TranslateLevel.beginner,
    topic: '问路出行',
    zh: '从这里去最近的地铁站怎么走？',
    idFormal: 'Bagaimana cara pergi ke stasiun kereta terdekat dari sini?',
    idCasual: 'Ke stasiun terdekat dari sini lewat mana ya?',
    hints: ['stasiun', 'terdekat', 'cara'],
    keyTokens: ['stasiun', 'terdekat', 'dari', 'sini'],
    grammarPoint: '最高级 ter-（terdekat 最近的）；介词 ke 与 dari 一律分写。',
  ),
  TranslationItem(
    id: 'tr-beg-03',
    level: TranslateLevel.beginner,
    topic: '日常采购',
    zh: '我每天早上都去菜市场买新鲜水果和蔬菜。',
    idFormal: 'Setiap pagi saya pergi ke pasar untuk membeli buah segar dan sayuran.',
    idCasual: 'Tiap pagi saya ke pasar beli buah segar sama sayur.',
    hints: ['pasar', 'beli', 'segar'],
    keyTokens: ['setiap', 'pagi', 'pasar', 'beli', 'buah'],
    grammarPoint: '表目的常用 untuk + 动词原形/主动式（untuk membeli）。',
  ),
  TranslationItem(
    id: 'tr-beg-04',
    level: TranslateLevel.beginner,
    topic: '时间作息',
    zh: '今天早上七点我坐火车去雅加达。',
    idFormal: 'Pagi ini pada pukul tujuh saya naik kereta api ke Jakarta.',
    idCasual: 'Pagi ini jam tujuh saya naik kereta ke Jakarta.',
    hints: ['pukul', 'naik', 'kereta'],
    keyTokens: ['pagi', 'tujuh', 'naik', 'kereta', 'jakarta'],
    grammarPoint: '书面报时用 pukul，口语常用 jam；交通工具「乘坐」用 naik。',
  ),
  TranslationItem(
    id: 'tr-beg-05',
    level: TranslateLevel.beginner,
    topic: '语言交流',
    zh: '不好意思，请您说慢一点，我还在学印尼语。',
    idFormal: 'Maaf, tolong berbicara lebih pelan, karena saya masih belajar bahasa Indonesia.',
    idCasual: 'Maaf, ngomongnya pelan-pelan ya, saya masih belajar bahasa Indonesia.',
    hints: ['tolong', 'pelan', 'belajar'],
    keyTokens: ['maaf', 'pelan', 'belajar', 'bahasa', 'indonesia'],
    grammarPoint: 'bahasa 小写而 Indonesia 首字母大写；客气请求用 tolong。',
  ),
  TranslationItem(
    id: 'tr-beg-06',
    level: TranslateLevel.beginner,
    topic: '天气生活',
    zh: '今天下午可能会下大雨，出门前别忘了带伞。',
    idFormal: 'Sore ini mungkin akan turun hujan deras, jadi jangan lupa membawa payung sebelum keluar.',
    idCasual: 'Sore ini kayaknya bakal hujan deras, jangan lupa bawa payung sebelum keluar.',
    hints: ['mungkin', 'hujan', 'payung'],
    keyTokens: ['hujan', 'deras', 'jangan', 'lupa', 'payung'],
    grammarPoint: '禁止祈使「别忘了」用 jangan lupa；大雨搭配 hujan deras。',
  ),
  TranslationItem(
    id: 'tr-beg-07',
    level: TranslateLevel.beginner,
    topic: '住宿租房',
    zh: '这间房间很干净，而且离学校也很近。',
    idFormal: 'Kamar ini sangat bersih, dan letaknya juga sangat dekat dengan kampus.',
    idCasual: 'Kamar ini bersih banget, terus dekat juga sama kampus.',
    hints: ['bersih', 'dekat', 'kampus'],
    keyTokens: ['kamar', 'bersih', 'dekat', 'kampus'],
    grammarPoint: '「离……近」固定搭配 dekat dengan ...，不可直译成 *dekat dari。',
  ),
  TranslationItem(
    id: 'tr-beg-08',
    level: TranslateLevel.beginner,
    topic: '手机通讯',
    zh: '麻烦把地址发到我的手机上，我等一下联系你。',
    idFormal: 'Tolong kirimkan alamatnya ke ponsel saya, nanti saya akan menghubungi Anda.',
    idCasual: 'Tolong kirim alamatnya ke HP saya ya, nanti saya hubungi kamu.',
    hints: ['kirim', 'alamat', 'hubungi'],
    keyTokens: ['kirim', 'alamat', 'nanti', 'hubung'],
    grammarPoint: '附着词 -nya（alamatnya）必须连写；正式第二人称 Anda 永远大写。',
  ),
  TranslationItem(
    id: 'tr-beg-09',
    level: TranslateLevel.beginner,
    topic: '结账支付',
    zh: '请问这里可以用无现金扫码付款吗？',
    idFormal: 'Permisi, apakah di sini bisa membayar secara nontunai menggunakan kode QR?',
    idCasual: 'Permisi, di sini bisa bayar pakai QRIS nggak?',
    hints: ['bayar', 'nontunai', 'pakai'],
    keyTokens: ['sini', 'bisa', 'bayar', 'nontunai'],
    grammarPoint: '一般疑问句正式用 apakah 放句首；nontunai 连写，di sini 分写。',
  ),
  TranslationItem(
    id: 'tr-beg-10',
    level: TranslateLevel.beginner,
    topic: '周末安排',
    zh: '这个星期天我想在家休息，看看书、喝喝茶。',
    idFormal: 'Pada hari Minggu ini saya ingin beristirahat di rumah sambil membaca buku dan minum teh.',
    idCasual: 'Minggu ini saya mau santai di rumah saja, baca buku sambil minum teh.',
    hints: ['istirahat', 'rumah', 'sambil'],
    keyTokens: ['minggu', 'istirahat', 'rumah', 'buku', 'teh'],
    grammarPoint: '星期名 Minggu 大写而 hari 小写；两个动作同时进行用 sambil。',
  ),

  // ---- 中级（10 题：校园与职场沟通）----
  TranslationItem(
    id: 'tr-mid-01',
    level: TranslateLevel.intermediate,
    topic: '职场例会',
    zh: '每周一早上，我们团队都会开一次简短的会议讨论工作进度。',
    idFormal: 'Setiap hari Senin pagi, tim kami mengadakan rapat singkat untuk membahas perkembangan kerja.',
    idCasual: 'Tiap Senin pagi, tim kita selalu meeting sebentar buat bahas progres kerja.',
    hints: ['rapat', 'singkat', 'bahas'],
    keyTokens: ['senin', 'tim', 'rapat', 'bahas', 'kerja'],
    grammarPoint: '「召开会议」地道动词搭配是 mengadakan rapat；Senin 首字母大写。',
  ),
  TranslationItem(
    id: 'tr-mid-02',
    level: TranslateLevel.intermediate,
    topic: '校园学习',
    zh: '虽然作业很多，但是安静的图书馆让我能更专心学习。',
    idFormal: 'Meskipun tugas kuliah sangat banyak, suasana perpustakaan yang tenang membuat saya lebih fokus belajar.',
    idCasual: 'Walaupun tugas kuliah numpuk, perpustakaan yang tenang bikin saya lebih fokus belajar.',
    hints: ['meskipun', 'perpustakaan', 'fokus'],
    keyTokens: ['tugas', 'perpustakaan', 'tenang', 'fokus'],
    grammarPoint: '书面语「虽然……但是……」只需前用 meskipun/walaupun，后半句不再加 tetapi。',
  ),
  TranslationItem(
    id: 'tr-mid-03',
    level: TranslateLevel.intermediate,
    topic: '办公协作',
    zh: '这份报告我已经检查过了，明天早上之前会发给你。',
    idFormal: 'Laporan ini sudah saya periksa, dan akan saya kirimkan kepada Anda sebelum besok pagi.',
    idCasual: 'Laporan ini sudah aku cek, besok pagi sebelum jam kerja aku kirim ya.',
    hints: ['laporan', 'periksa', 'kirim'],
    keyTokens: ['laporan', 'sudah', 'periksa', 'kirim', 'besok'],
    grammarPoint: '第一人称被动式不用 di-，直接用「主语(受事)+sudah saya+动词原形」：sudah saya periksa。',
  ),
  TranslationItem(
    id: 'tr-mid-04',
    level: TranslateLevel.intermediate,
    topic: '数码生活',
    zh: '现在很多地方都可以网上挂号，节省了不少排队时间。',
    idFormal: 'Saat ini banyak fasilitas kesehatan menyediakan pendaftaran secara daring, sehingga menghemat waktu antrean.',
    idCasual: 'Sekarang banyak tempat sudah bisa daftar online, jadi hemat waktu antre.',
    hints: ['daftar', 'daring', 'hemat'],
    keyTokens: ['daftar', 'daring', 'hemat', 'waktu'],
    grammarPoint: '「线上地」正式用 secara daring；名词「队列」标准拼写为 antrean（不写 *antrian）。',
  ),
  TranslationItem(
    id: 'tr-mid-05',
    level: TranslateLevel.intermediate,
    topic: '观点对比',
    zh: '雅加达的节奏很快，而日惹的生活方式则更从容悠闲。',
    idFormal: 'Ritme kehidupan di Jakarta sangat cepat, sedangkan gaya hidup di Yogyakarta terasa lebih santai.',
    idCasual: 'Hidup di Jakarta serba cepat, kalau di Jogja jauh lebih santai.',
    hints: ['ritme', 'sedangkan', 'santai'],
    keyTokens: ['jakarta', 'cepat', 'sedangkan', 'yogyakarta', 'santai'],
    grammarPoint: '对比连词 sedangkan 前面必须加逗号。',
  ),
  TranslationItem(
    id: 'tr-mid-06',
    level: TranslateLevel.intermediate,
    topic: '文化旅游',
    zh: '无论是国内游客还是外国游客，都很喜欢参观当地的传统手工作坊。',
    idFormal: 'Baik wisatawan dalam negeri maupun mancanegara sangat gemar mengunjungi sanggar kerajinan tradisional setempat.',
    idCasual: 'Turis lokal maupun luar negeri sama-sama suka mampir ke tempat kerajinan tradisional di sini.',
    hints: ['wisatawan', 'maupun', 'kerajinan'],
    keyTokens: ['wisatawan', 'maupun', 'kerajinan', 'tradisional'],
    grammarPoint: '固定并列结构 baik ... maupun ... 表示「无论……还是……」，maupun 连写。',
  ),
  TranslationItem(
    id: 'tr-mid-07',
    level: TranslateLevel.intermediate,
    topic: '问题解决',
    zh: '为了避免跨部门误解，请把重要决定都写进会议纪要里。',
    idFormal: 'Untuk mencegah kesalahpahaman antardivisi, harap tulis seluruh keputusan penting di dalam catatan rapat.',
    idCasual: 'Biar nggak salah paham antardivisi, tolong catat semua keputusan penting di notulen ya.',
    hints: ['cegah', 'antardivisi', 'catatan'],
    keyTokens: ['cegah', 'antardivisi', 'keputusan', 'rapat'],
    grammarPoint: '前缀 antar-（跨……）与名词连写（antardivisi）；ke-...-an 构成抽象名词 keputusan。',
  ),
  TranslationItem(
    id: 'tr-mid-08',
    level: TranslateLevel.intermediate,
    topic: '健康习惯',
    zh: '睡前少看手机屏幕，能帮你睡得更香、第二天更有精神。',
    idFormal: 'Mengurangi paparan layar ponsel sebelum tidur dapat membantu Anda tidur lebih nyenyak dan lebih bertenaga keesokan harinya.',
    idCasual: 'Kurangi main HP sebelum tidur biar tidurnya lebih nyenyak dan besoknya lebih segar.',
    hints: ['kurang', 'layar', 'tidur'],
    keyTokens: ['layar', 'sebelum', 'tidur', 'nyenyak'],
    grammarPoint: '动名词作主语用 meN- 形式（Mengurangi ... dapat membantu ...）。',
  ),
  TranslationItem(
    id: 'tr-mid-09',
    level: TranslateLevel.intermediate,
    topic: '印尼地理',
    zh: '因为位于赤道附近，印尼全年只有雨季和旱季两个季节。',
    idFormal: 'Karena terletak di dekat garis khatulistiwa, Indonesia hanya memiliki dua musim sepanjang tahun, yaitu musim hujan dan musim kemarau.',
    idCasual: 'Karena dekat khatulistiwa, di Indonesia cuma ada dua musim: musim hujan sama kemarau.',
    hints: ['terletak', 'khatulistiwa', 'kemarau'],
    keyTokens: ['khatulistiwa', 'dua', 'musim', 'hujan', 'kemarau'],
    grammarPoint: '「位于」用 ter- 静态动词 terletak，不用 *berletak；「旱季」是 musim kemarau。',
  ),
  TranslationItem(
    id: 'tr-mid-10',
    level: TranslateLevel.intermediate,
    topic: '学习经验',
    zh: '如果每天坚持背二十分钟单词，三个月后就能明显看出进步。',
    idFormal: 'Apabila Anda rutin menghafal kosakata selama dua puluh menit setiap hari, kemajuan akan terlihat jelas setelah tiga bulan.',
    idCasual: 'Kalau tiap hari rajin hafalin kosakata dua puluh menit, tiga bulan lagi pasti kelihatan bedanya.',
    hints: ['hafal', 'kosakata', 'kemajuan'],
    keyTokens: ['hafal', 'kosakata', 'menit', 'kemajuan', 'bulan'],
    grammarPoint: '「进步」抽象名词 kemajuan；被动可见用 terlihat jelas。',
  ),

  // ---- 进阶（10 题：商务函电与正式书面）----
  TranslationItem(
    id: 'tr-adv-01',
    level: TranslateLevel.advanced,
    topic: '商务询盘',
    zh: '感谢贵司上周发来的产品报价，目前我们正在对各项技术规格进行评估。',
    idFormal: 'Terima kasih atas penawaran harga produk yang perusahaan Anda kirimkan pekan lalu; saat ini kami sedang mengevaluasi seluruh spesifikasi teknisnya.',
    idCasual: 'Makasih ya penawaran harga minggu lalu, sekarang tim kami lagi review spesifikasi teknisnya.',
    hints: ['penawaran', 'evaluasi', 'spesifikasi'],
    keyTokens: ['terima', 'kasih', 'penawaran', 'harga', 'evaluasi'],
    grammarPoint: '商务感谢固定搭配 Terima kasih atas + 名词短语；yang ... kirimkan 为定语从句。',
  ),
  TranslationItem(
    id: 'tr-adv-02',
    level: TranslateLevel.advanced,
    topic: '交期协调',
    zh: '由于原材料到货延迟，本批货物的交付日期恐怕需要顺延五天。',
    idFormal: 'Sehubungan dengan keterlambatan kedatangan bahan baku, jadwal pengiriman barang batch ini kemungkinan perlu ditunda selama lima hari.',
    idCasual: 'Karena bahan bakunya telat datang, pengiriman barang kali ini kayaknya mundur lima hari.',
    hints: ['keterlambatan', 'pengiriman', 'tunda'],
    keyTokens: ['bahan', 'baku', 'pengiriman', 'tunda', 'hari'],
    grammarPoint: '书面原因衔接常用 Sehubungan dengan ...；「被推迟」用被动式 ditunda。',
  ),
  TranslationItem(
    id: 'tr-adv-03',
    level: TranslateLevel.advanced,
    topic: '合作洽谈',
    zh: '我们期待与贵方建立长期、互利共赢的供应链合作关系。',
    idFormal: 'Kami berharap dapat menjalin kerja sama rantai pasok jangka panjang yang saling menguntungkan dengan pihak Anda.',
    idCasual: 'Kami harap bisa kerja sama rantai pasok jangka panjang yang sama-sama menguntungkan.',
    hints: ['jalin', 'kerja sama', 'rantai pasok'],
    keyTokens: ['harap', 'kerja', 'sama', 'jangka', 'panjang'],
    grammarPoint: 'kerja sama 必须分写；「建立合作」固定搭配是 menjalin kerja sama。',
  ),
  TranslationItem(
    id: 'tr-adv-04',
    level: TranslateLevel.advanced,
    topic: '售后沟通',
    zh: '如在验收过程中发现任何质量问题，请在四十八小时内书面通知我方。',
    idFormal: 'Apabila ditemukan kendala kualitas selama proses pemeriksaan barang, harap segera memberitahukan kepada kami secara tertulis dalam waktu empat puluh delapan jam.',
    idCasual: 'Kalau pas cek barang ada masalah kualitas, tolong langsung kabari kami tertulis dalam 48 jam ya.',
    hints: ['kualitas', 'pemeriksaan', 'tertulis'],
    keyTokens: ['kualitas', 'proses', 'tertulis', 'jam'],
    grammarPoint: '标准拼写 kualitas（不写 *kwalitas）；「以书面形式」为 secara tertulis。',
  ),
  TranslationItem(
    id: 'tr-adv-05',
    level: TranslateLevel.advanced,
    topic: '物流贸易',
    zh: '更高效的港口互联互通不仅能降低货运成本，还能提升区域出口竞争力。',
    idFormal: 'Konektivitas pelabuhan yang lebih efisien tidak hanya mampu menekan biaya pengiriman barang, tetapi juga meningkatkan daya saing ekspor kawasan.',
    idCasual: 'Pelabuhan yang lebih lancar bukan cuma bikin ongkos kirim turun, tapi juga naikkan daya saing ekspor.',
    hints: ['konektivitas', 'efisien', 'daya saing'],
    keyTokens: ['pelabuhan', 'efisien', 'biaya', 'daya', 'saing'],
    grammarPoint: '并列关联词 tidak hanya ..., tetapi juga ... 中 tetapi 前加逗号。',
  ),
  TranslationItem(
    id: 'tr-adv-06',
    level: TranslateLevel.advanced,
    topic: '绿色能源',
    zh: '能源转型离不开稳定电网与大容量储能技术的支撑。',
    idFormal: 'Transisi menuju energi bersih tidak terlepas dari dukungan jaringan listrik yang andal serta teknologi penyimpanan daya berkapasitas besar.',
    idCasual: 'Peralihan ke energi bersih tetap butuh jaringan listrik yang stabil dan baterai berkapasitas besar.',
    hints: ['transisi', 'andal', 'penyimpanan'],
    keyTokens: ['energi', 'jaringan', 'listrik', 'andal'],
    grammarPoint: '「可靠」标准拼写为 andal（不加 h）；「离不开」可用 tidak terlepas dari。',
  ),
  TranslationItem(
    id: 'tr-adv-07',
    level: TranslateLevel.advanced,
    topic: '生态保护',
    zh: '负责任的生态旅游能够在保护自然栖息地的同时带动周边社区经济。',
    idFormal: 'Pengelolaan ekowisata yang bertanggung jawab mampu melindungi habitat alami sekaligus menggerakkan perekonomian masyarakat di sekitar kawasan konservasi.',
    idCasual: 'Ekowisata yang bertanggung jawab bisa menjaga alam sekaligus bantu ekonomi warga sekitar.',
    hints: ['ekowisata', 'bertanggung jawab', 'sekaligus'],
    keyTokens: ['ekowisata', 'bertanggung', 'jawab', 'habitat', 'ekonomi'],
    grammarPoint: 'bertanggung jawab 必须分写；sekaligus 连接两个并列动作「同时……」。',
  ),
  TranslationItem(
    id: 'tr-adv-08',
    level: TranslateLevel.advanced,
    topic: '合规法规',
    zh: '无论市场环境如何变化，企业都必须严格遵守当地法规并履行社会责任。',
    idFormal: 'Bagaimanapun kondisi pasar berubah, setiap perusahaan wajib mematuhi peraturan setempat secara ketat serta menjalankan tanggung jawab sosial.',
    idCasual: 'Situasi pasar berubah seperti apa pun, perusahaan tetap wajib taat aturan lokal dan tanggung jawab sosial.',
    hints: ['mematuhi', 'peraturan', 'tanggung jawab'],
    keyTokens: ['pasar', 'wajib', 'peraturan', 'tanggung', 'jawab'],
    grammarPoint: 'bagaimanapun 属封闭连写词之一；「遵守法规」搭配 mematuhi peraturan。',
  ),
  TranslationItem(
    id: 'tr-adv-09',
    level: TranslateLevel.advanced,
    topic: '教育观察',
    zh: '人工智能只是辅助教学的工具，无法替代课堂上师生之间真诚的交流。',
    idFormal: 'Kecerdasan buatan hanyalah alat bantu pembelajaran yang tidak dapat menggantikan interaksi tulus antara pengajar dan peserta didik di dalam kelas.',
    idCasual: 'AI itu cuma alat bantu belajar, tetap nggak bisa gantiin interaksi langsung guru dan murid di kelas.',
    hints: ['kecerdasan buatan', 'menggantikan', 'interaksi'],
    keyTokens: ['kecerdasan', 'buatan', 'alat', 'bantu', 'interaksi'],
    grammarPoint: '「人工智能」为 kecerdasan buatan；附着词 -lah（hanyalah）连写表限定「仅仅是」。',
  ),
  TranslationItem(
    id: 'tr-adv-10',
    level: TranslateLevel.advanced,
    topic: '会议总结',
    zh: '敬请各位负责人在本周五下午五点前将修改后的方案上传至共享文件夹。',
    idFormal: 'Dimohon kepada seluruh penanggung jawab untuk mengunggah rancangan yang telah direvisi ke folder bersama paling lambat hari Jumat pukul lima sore.',
    idCasual: 'Tolong semua PIC unggah draft yang sudah direvisi ke folder bersama sebelum Jumat jam lima sore ya.',
    hints: ['unggah', 'revisi', 'paling lambat'],
    keyTokens: ['penanggung', 'jawab', 'unggah', 'jumat', 'sore'],
    grammarPoint: '「最迟……」商务固定表达 paling lambat ...；「上传」标准词为 mengunggah。',
  ),
];
