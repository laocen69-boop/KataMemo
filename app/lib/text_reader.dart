library;

import 'dart:math' as math;

import 'db.dart';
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

final RegExp _wordRe = RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ]+(?:-[A-Za-zÀ-ÖØ-öø-ÿ]+)*");

String _foldToken(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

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

Future<TextReaderResult> analyzeReadingText(AppDb db, String text) async {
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
      }
    }
  }

  final byId = <String, WordCard>{};
  final allCand = candidateFolds.toList();
  for (var i = 0; i < allCand.length; i += 500) {
    final part = allCand.sublist(i, math.min(i + 500, allCand.length));
    final cards = await db.wordsByIds(part);
    for (final c in cards) {
      byId[c.id] = c;
    }
  }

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
        final single = byId[seg.fold] ?? morphMap[seg.fold];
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
        tokens.add(ReaderToken(r.raw, card: r.card, status: st));
      }
    }
    paragraphs.add(tokens);
  }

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
