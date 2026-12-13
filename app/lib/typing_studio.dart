library;

import 'dart:math' as math;

import 'models.dart';

enum TypingKeyResult { correct, wordCompleted, wrong, ignored }

String _foldAccent(String ch) {
  switch (ch.toLowerCase()) {
    case 'é':
    case 'è':
    case 'ê':
    case 'ë':
      return 'e';
    case 'á':
    case 'à':
    case 'â':
      return 'a';
    case 'í':
    case 'ì':
    case 'î':
      return 'i';
    case 'ó':
    case 'ò':
    case 'ô':
      return 'o';
    case 'ú':
    case 'ù':
    case 'û':
      return 'u';
    default:
      return ch.toLowerCase();
  }
}

bool typingCharMatches(String targetChar, String inputChar) {
  if (targetChar.isEmpty || inputChar.isEmpty) return false;
  final t = _foldAccent(targetChar);
  final i = _foldAccent(inputChar);
  if (t == i) return true;
  if ((t == '-' || t == ' ') && (i == '-' || i == ' ')) return true;
  return false;
}

class TypingSession {
  final List<WordCard> cards;
  int index = 0;
  int cursor = 0;
  int combo = 0;
  int maxCombo = 0;
  int correctChars = 0;
  int errorChars = 0;
  int completedWords = 0;
  DateTime? startedAt;
  bool finished = false;
  final List<WordCard> weakCards = [];
  final Map<String, int> charMistakes = {};
  final Map<String, int> charConfusions = {};

  void _markWeak(WordCard? card) {
    if (card == null) return;
    if (!weakCards.any((w) => w.id == card.id)) {
      weakCards.add(card);
    }
  }

  TypingSession(this.cards) {
    if (cards.isEmpty) finished = true;
  }

  WordCard? get current =>
      (!finished && index >= 0 && index < cards.length) ? cards[index] : null;

  String get targetWord => current?.word.trim() ?? '';

  TypingKeyResult feedChar(String ch, {DateTime? now}) {
    final w = targetWord;
    if (finished || w.isEmpty || ch.isEmpty) return TypingKeyResult.ignored;
    if (cursor >= w.length) return TypingKeyResult.ignored;

    startedAt ??= now ?? DateTime.now();
    final charOne = ch.substring(0, 1);
    if (typingCharMatches(w[cursor], charOne)) {
      cursor++;
      correctChars++;
      if (cursor >= w.length) {
        combo++;
        maxCombo = math.max(maxCombo, combo);
        completedWords++;
        return TypingKeyResult.wordCompleted;
      }
      return TypingKeyResult.correct;
    } else {
      errorChars++;
      combo = 0;
      _markWeak(current);
      final exp = _foldAccent(w[cursor]);
      final got = _foldAccent(charOne);
      if (exp.length == 1 &&
          exp.codeUnitAt(0) >= 0x61 &&
          exp.codeUnitAt(0) <= 0x7a) {
        charMistakes[exp] = (charMistakes[exp] ?? 0) + 1;
        if (got.length == 1 &&
            got.codeUnitAt(0) >= 0x61 &&
            got.codeUnitAt(0) <= 0x7a &&
            exp != got) {
          final key = '$exp->$got';
          charConfusions[key] = (charConfusions[key] ?? 0) + 1;
        }
      }
      return TypingKeyResult.wrong;
    }
  }

  void nextWord() {
    if (finished) return;
    if (index + 1 >= cards.length) {
      finished = true;
      cursor = 0;
      return;
    }
    index++;
    cursor = 0;
  }

  void skipWord() {
    _markWeak(current);
    combo = 0;
    nextWord();
  }

  double wpm({DateTime? now}) {
    final start = startedAt;
    if (start == null || correctChars == 0) return 0;
    final elapsedMs = (now ?? DateTime.now()).difference(start).inMilliseconds;
    final minutes = math.max(elapsedMs, 1000) / 60000.0;
    return (correctChars / 5.0) / minutes;
  }

  double get accuracyPct {
    final total = correctChars + errorChars;
    if (total == 0) return 100.0;
    return correctChars * 100.0 / total;
  }

  List<({String expected, String typed, int count})> topConfusions({
    int minCount = 2,
    int limit = 4,
  }) {
    final items = <({String expected, String typed, int count})>[];
    charConfusions.forEach((k, v) {
      if (v < minCount) return;
      final parts = k.split('->');
      if (parts.length == 2) {
        items.add((expected: parts[0], typed: parts[1], count: v));
      }
    });
    items.sort((a, b) => b.count.compareTo(a.count));
    return items.take(limit).toList();
  }

  List<({String char, int count})> topMissedChars({
    int minCount = 2,
    int limit = 5,
  }) {
    final items = <({String char, int count})>[
      for (final e in charMistakes.entries)
        if (e.value >= minCount) (char: e.key, count: e.value),
    ];
    items.sort((a, b) => b.count.compareTo(a.count));
    return items.take(limit).toList();
  }
}
