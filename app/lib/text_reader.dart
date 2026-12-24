/// 跨端粘贴文章阅读与生词高亮分析（纯 Dart，零 `dart:io` 依赖）。
///
/// 复用词库 `wordsByIds` 批量匹配（1–4 词短语贪心消费）+ 去重 `searchWordWithMorph`
/// 形态还原（附着词 / 被动 / 连写介词），并结合 `srsLevels` + `plannedIds` 标出
/// 「已掌握 / 学习中 / 生词」状态与文章词汇覆盖率。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'db.dart';
import 'indo_slang.dart';
import 'models.dart';

enum ReaderWordStatus { plain, unknown, learning, known }

class ReaderToken {
  final String raw;
  final WordCard? card;
  final ReaderWordStatus status;

  const ReaderToken(
    this.raw, {
    this.card,
    this.status = ReaderWordStatus.plain,
  });
}

class SubtitleCue {
  final String timestamp;
  final String text;

  const SubtitleCue({required this.timestamp, required this.text});
}

final RegExp _srtVttTsRe = RegExp(
  r'^(?:(\d{1,2}):)?(\d{2}):(\d{2})[.,]\d{3}\s*-->\s*(?:\d{1,2}:)?\d{2}:\d{2}[.,]\d{3}',
);
final RegExp _lrcLineRe = RegExp(r'^\[(\d{1,2}:\d{2})(?:\.\d{1,3})?\]\s*(.*)$');
final RegExp _htmlTagRe = RegExp(r'<[^>]+>');

/// 解析 `.srt` / `.vtt` 字幕或 `.lrc` 歌词；普通文章返回 `null`。
List<SubtitleCue>? parseSubtitles(String raw) {
  final normalized = raw
      .replaceFirst('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final lines = normalized.split('\n');

  final cues = <SubtitleCue>[];
  var i = 0;
  while (i < lines.length) {
    final trimmed = lines[i].trim();
    final m = _srtVttTsRe.firstMatch(trimmed);
    if (m != null) {
      final hh = int.tryParse(m.group(1) ?? '') ?? 0;
      final mm = m.group(2)!;
      final ss = m.group(3)!;
      final ts = hh > 0 ? '$hh:$mm:$ss' : '$mm:$ss';
      i++;
      final buf = <String>[];
      while (i < lines.length) {
        final cur = lines[i].trim();
        if (cur.isEmpty || _srtVttTsRe.hasMatch(cur)) break;
        final cleaned = cur
            .replaceAll(_htmlTagRe, '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        if (cleaned.isNotEmpty) buf.add(cleaned);
        i++;
      }
      if (buf.isNotEmpty) {
        cues.add(SubtitleCue(timestamp: ts, text: buf.join(' ')));
      }
      continue;
    }
    i++;
  }
  if (cues.isNotEmpty) return cues;

  final lrcCues = <SubtitleCue>[];
  for (final line in lines) {
    final m = _lrcLineRe.firstMatch(line.trim());
    if (m == null) continue;
    final ts = m.group(1)!;
    var lyric = m.group(2) ?? '';
    while (true) {
      final nested = _lrcLineRe.firstMatch(lyric.trim());
      if (nested == null) break;
      lyric = nested.group(2) ?? '';
    }
    lyric = lyric.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (lyric.isNotEmpty) {
      lrcCues.add(SubtitleCue(timestamp: ts, text: lyric));
    }
  }
  if (lrcCues.length >= 2) return lrcCues;
  return null;
}

class TextReaderResult {
  final List<List<ReaderToken>> paragraphs;
  final List<WordCard> uniqueCards;
  final Map<String, ReaderWordStatus> statusById;
  final int totalWords;
  final int knownCount;
  final int learningCount;
  final int unknownCount;
  final List<String?> cueTimestamps;

  const TextReaderResult({
    required this.paragraphs,
    required this.uniqueCards,
    required this.statusById,
    required this.totalWords,
    required this.knownCount,
    required this.learningCount,
    required this.unknownCount,
    this.cueTimestamps = const [],
  });

  bool get isSubtitleMode => cueTimestamps.any((t) => t != null);

  double get coveragePct =>
      totalWords == 0 ? 0 : (knownCount + learningCount) * 100 / totalWords;
}

/// 匹配印尼语单词、连字符叠词或序数词（如 `orang-orang`、`tiba-tiba`、`ke-20`）。
final RegExp _wordRe =
    RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ]+(?:-[A-Za-zÀ-ÖØ-öø-ÿ0-9]+)*");

/// 归一化查找键：保留连字符与字母数字，折叠 é/ê 为 e，转小写并折叠空白。
String _foldToken(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// 把一段纯文本拆成「普通分隔段 / 可匹配词段」的线性序列。
typedef _Seg = ({String raw, bool isWord, String fold});

List<_Seg> _tokenizeParagraph(String line) {
  final segs = <_Seg>[];
  var cursor = 0;
  for (final m in _wordRe.allMatches(line)) {
    if (m.start > cursor) {
      segs.add((raw: line.substring(cursor, m.start), isWord: false, fold: ''));
    }
    final raw = m.group(0)!;
    segs.add((raw: raw, isWord: true, fold: _foldToken(raw)));
    cursor = m.end;
  }
  if (cursor < line.length) {
    segs.add((raw: line.substring(cursor), isWord: false, fold: ''));
  }
  return segs;
}

/// 判断词条当前的阅读掌握档位（仅将实际学过 `reps > 0` 的词算入学习中/已掌握，
/// 避免仅「加入计划」但从未学过的词虚高覆盖率）。
ReaderWordStatus readerStatusOf(
  String cardId,
  Map<String, ({int state, double stability, int reps, int lapses})> levels,
  Set<String> planned,
) {
  final lv = levels[cardId];
  if (lv != null && lv.reps > 0) {
    if (lv.stability >= 7.0 || (lv.state == 2 && lv.reps >= 2)) {
      return ReaderWordStatus.known;
    }
    return ReaderWordStatus.learning;
  }
  return ReaderWordStatus.unknown;
}

/// 分析粘贴的印尼语文章，返回分段高亮令牌与统计。
///
/// 性能保护：
///   - `wordsByIds` 500 个一批批量查；
///   - `searchWordWithMorph` 先按词形去重，最多解析前 200 个不重复未命中词，
///     避免 3,000+ 词长文阻塞 UI。
Future<TextReaderResult> analyzeReadingText(
  AppDb db,
  String text, {
  Set<String> ignoredIds = const {},
}) async {
  final cues = parseSubtitles(text);
  final lines = cues != null && cues.isNotEmpty
      ? [for (final c in cues) c.text]
      : text.replaceAll('\r\n', '\n').split('\n');
  final cueTimestamps = cues != null && cues.isNotEmpty
      ? <String?>[for (final c in cues) c.timestamp]
      : const <String?>[];
  final paraSegs = <List<_Seg>>[
    for (final line in lines) _tokenizeParagraph(line),
  ];

  // 提取每段词索引，生成 1..4 词短语候选（相邻词之间仅隔空白才组成短语）
  final candidateFolds = <String>{};
  for (final segs in paraSegs) {
    final wordIndices = <int>[
      for (var i = 0; i < segs.length; i++)
        if (segs[i].isWord) i,
    ];
    for (var wi = 0; wi < wordIndices.length; wi++) {
      final buf = StringBuffer();
      for (var span = 1; span <= 4 && wi + span - 1 < wordIndices.length; span++) {
        final curIdx = wordIndices[wi + span - 1];
        if (span > 1) {
          final prevIdx = wordIndices[wi + span - 2];
          // 中间只允许纯空白分隔，跨标点不拼短语
          var gapOk = true;
          for (var g = prevIdx + 1; g < curIdx; g++) {
            if (segs[g].raw.trim().isNotEmpty) {
              gapOk = false;
              break;
            }
          }
          if (!gapOk) break;
          buf.write(' ');
        }
        buf.write(segs[curIdx].fold);
        candidateFolds.add(buf.toString());
        if (span == 1) {
          final slangStd = resolveIndoSlang(segs[curIdx].fold);
          if (slangStd != null) candidateFolds.add(slangStd);
        }
      }
    }
  }

  // 批量查 exact 词卡（每批 500 个）
  final byId = <String, WordCard>{};
  final allCand = candidateFolds.toList();
  for (var i = 0; i < allCand.length; i += 500) {
    final part = allCand.sublist(i, math.min(i + 500, allCand.length));
    final cards = await db.wordsByIds(part);
    for (final c in cards) {
      byId[c.id] = c;
    }
  }

  // 收集单字未命中去重集合，走一次词形还原兜底
  final missWords = <String>{};
  for (final segs in paraSegs) {
    for (final s in segs) {
      if (s.isWord && !byId.containsKey(s.fold)) {
        missWords.add(s.fold);
      }
    }
  }
  final morphMap = <String, WordCard>{};
  var morphBudget = 200;
  for (final w in missWords) {
    if (morphBudget <= 0) break;
    morphBudget--;
    try {
      final r = await db.searchWordWithMorph(w);
      if (r.card != null) {
        morphMap[w] = r.card!;
      }
    } catch (_) {}
  }

  // 第一遍贪心消费，收集全篇命中的所有 cardId 以便一次批量查 SRS 与 plan
  final matchedCards = <String, WordCard>{};
  final rawRunsByPara = <List<({String raw, WordCard? card})>>[];

  for (final segs in paraSegs) {
    final runs = <({String raw, WordCard? card})>[];
    final wordPosBySeg = <int, int>{};
    final wordIndices = <int>[];
    for (var i = 0; i < segs.length; i++) {
      if (segs[i].isWord) {
        wordPosBySeg[i] = wordIndices.length;
        wordIndices.add(i);
      }
    }

    var i = 0;
    while (i < segs.length) {
      final seg = segs[i];
      if (!seg.isWord) {
        runs.add((raw: seg.raw, card: null));
        i++;
        continue;
      }

      final wi = wordPosBySeg[i]!;
      WordCard? hit;
      var matchedEndSeg = i;

      // 优先尝试 4..2 词短语（仅跨空白）
      for (var span = math.min(4, wordIndices.length - wi); span >= 2; span--) {
        final endSegIdx = wordIndices[wi + span - 1];
        var gapOk = true;
        final foldParts = <String>[];
        for (var k = 0; k < span; k++) {
          final idxK = wordIndices[wi + k];
          foldParts.add(segs[idxK].fold);
          if (k > 0) {
            final prevK = wordIndices[wi + k - 1];
            for (var g = prevK + 1; g < idxK; g++) {
              if (segs[g].raw.trim().isNotEmpty) {
                gapOk = false;
                break;
              }
            }
          }
          if (!gapOk) break;
        }
        if (!gapOk) continue;
        final phraseKey = foldParts.join(' ');
        final c = byId[phraseKey];
        if (c != null) {
          hit = c;
          matchedEndSeg = endSegIdx;
          break;
        }
      }

      if (hit != null) {
        final rawPhrase = [
          for (var j = i; j <= matchedEndSeg; j++) segs[j].raw,
        ].join();
        matchedCards[hit.id] = hit;
        runs.add((raw: rawPhrase, card: hit));
        i = matchedEndSeg + 1;
      } else {
        final slangStd = resolveIndoSlang(seg.fold);
        final single = byId[seg.fold] ??
            (slangStd == null ? null : byId[slangStd]) ??
            morphMap[seg.fold];
        if (single != null) matchedCards[single.id] = single;
        runs.add((raw: seg.raw, card: single));
        i++;
      }
    }
    rawRunsByPara.add(runs);
  }

  final cardIds = matchedCards.keys.toList();
  final levels = await db.srsLevels(cardIds);
  final planned = await db.plannedIds(cardIds);
  final statusById = <String, ReaderWordStatus>{
    for (final id in cardIds) id: readerStatusOf(id, levels, planned),
  };

  var totalWords = 0;
  var knownCount = 0;
  var learningCount = 0;
  var unknownCount = 0;
  final paragraphs = <List<ReaderToken>>[];

  for (final runs in rawRunsByPara) {
    final tokens = <ReaderToken>[];
    for (final r in runs) {
      if (r.card == null) {
        if (_wordRe.hasMatch(r.raw) && r.raw.trim().length >= 2) {
          totalWords++;
          unknownCount++;
        }
        tokens.add(ReaderToken(r.raw));
      } else {
        final st = statusById[r.card!.id] ?? ReaderWordStatus.unknown;
        final isIgnored = ignoredIds.contains(r.card!.id);
        if (!isIgnored) {
          totalWords++;
          switch (st) {
            case ReaderWordStatus.known:
              knownCount++;
            case ReaderWordStatus.learning:
              learningCount++;
            case ReaderWordStatus.unknown:
              unknownCount++;
            case ReaderWordStatus.plain:
              break;
          }
        }
        tokens.add(ReaderToken(r.raw, card: r.card, status: st));
      }
    }
    paragraphs.add(tokens);
  }

  // 生词清单排序：未学排最前，其次学习中，最后已掌握
  final uniqueCards = matchedCards.values.toList()
    ..sort((a, b) {
      final sa = statusById[a.id] ?? ReaderWordStatus.unknown;
      final sb = statusById[b.id] ?? ReaderWordStatus.unknown;
      final order = sa.index.compareTo(sb.index);
      if (order != 0) return order;
      return (a.rank ?? 999999).compareTo(b.rank ?? 999999);
    });

  return TextReaderResult(
    paragraphs: paragraphs,
    uniqueCards: uniqueCards,
    statusById: statusById,
    totalWords: totalWords,
    knownCount: knownCount,
    learningCount: learningCount,
    unknownCount: unknownCount,
    cueTimestamps: cueTimestamps,
  );
}

/// 构造「按个人生词表 i+1 降维改写」提示词（Krashen i+1：保留核心意思与少量目标词，其余替换为高频基础词）。
String buildReaderIPlusOnePrompt({
  required String articleText,
  required List<String> unknownWords,
  int targetKeepCount = 6,
}) {
  final clipped = articleText.trim().length > 2600
      ? articleText.trim().substring(0, 2600)
      : articleText.trim();
  final keepList = unknownWords.take(targetKeepCount).toList();
  final replaceList = unknownWords.skip(targetKeepCount).take(35).toList();
  return '''你是印尼语分级阅读编辑（严格遵守 EYD V 与 KBBI VI 规范）。
请把下面这篇印尼语文章按「i+1 可理解输入（约 92% 已知词 + 8% 目标生词）」做降维改写：

要求：
1. 忠实保留原文核心意思与段落结构，改用更平实、清晰、符合 EYD V 的高频日常印尼语表达；超过约 22 词的长句务必拆成 2 句短句；
2. 尽量保留以下 ${keepList.length} 个重点目标生词（保留原词义）：${keepList.isEmpty ? '（无）' : keepList.join(', ')}；
3. 尽量把以下高难生词替换为更浅显的常见印尼语词或短句解释：${replaceList.isEmpty ? '（按整体难度适度简化）' : replaceList.join(', ')}；
4. 用中文附一段 2–3 句的改写要点说明。

原文：
$clipped

请严格只输出一个合法 JSON 对象：
{
  "simplifiedId": "降维改写后的印尼语全文",
  "keptTargets": ["实际保留的重点目标词"],
  "summaryZh": "中文改写摘要与难点说明"
}''';
}

({String simplifiedId, List<String> keptTargets, String summaryZh})?
    parseReaderIPlusOneJson(String raw) {
  var s = raw.trim();
  final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(s);
  if (fenced != null) s = fenced.group(1)!.trim();
  final start = s.indexOf('{');
  final end = s.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  try {
    final decoded = jsonDecode(s.substring(start, end + 1));
    if (decoded is! Map) return null;
    final id = (decoded['simplifiedId'] as String? ?? '').trim();
    if (id.isEmpty) return null;
    final sum = (decoded['summaryZh'] as String? ?? '').trim();
    final keptRaw = decoded['keptTargets'];
    final kept = <String>[
      if (keptRaw is List)
        for (final x in keptRaw)
          if (x is String && x.trim().isNotEmpty) x.trim(),
    ];
    return (simplifiedId: id, keptTargets: kept, summaryZh: sum);
  } catch (_) {
    return null;
  }
}
