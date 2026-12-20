library;

import 'indo_morph.dart';
import 'models.dart';

const List<String> kClozeParticles = [
  'nya',
  'lah',
  'kah',
  'tah',
  'pun',
  'ku',
  'mu'
];

const int kClozeMinWords = 4;
const int kClozeMaxWords = 28;

const Map<String, String> _kAccents = {
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
};

String foldCloze(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final m = _kAccents[ch] ?? ch;
    if (m.codeUnitAt(0) >= 0x61 && m.codeUnitAt(0) <= 0x7a) b.write(m);
  }
  return b.toString();
}

class ClozeToken {
  final int start;
  final int end;
  final String text;
  const ClozeToken(this.start, this.end, this.text);
  String get folded => foldCloze(text);
}

final RegExp _kTokRe = RegExp(r"[A-Za-z\u00C0-\u024F']+");

List<ClozeToken> clozeTokens(String text) => [
      for (final m in _kTokRe.allMatches(text))
        ClozeToken(m.start, m.end, m.group(0)!)
    ];

class ClozeSpan {
  final int start;
  final int end;
  final String text;
  const ClozeSpan(this.start, this.end, this.text);

  String before(String src) => src.substring(0, start);
  String after(String src) => src.substring(end);
}

ClozeSpan? clozeSpan(String text, String cardId) {
  if (text.isEmpty || cardId.trim().isEmpty) return null;

  if (cardId.endsWith('-abbr')) cardId = cardId.substring(0, cardId.length - 5);
  final parts = cardId
      .split(RegExp(r"[^A-Za-z\u00C0-\u024F]+"))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return null;
  if (parts.length > 1) {

    final pat = RegExp(
        r'(?<![A-Za-z\u00C0-\u024F])' +
            parts.map(RegExp.escape).join(r'[-\s]+') +
            r'(?![A-Za-z\u00C0-\u024F])',
        caseSensitive: false);
    final m = pat.firstMatch(text);
    if (m == null) return null;
    return ClozeSpan(m.start, m.end, m.group(0)!);
  }
  final wid = foldCloze(cardId);
  if (wid.isEmpty) return null;
  final cands = <String>{wid};
  for (final p in kClozeParticles) {
    cands.add('$wid$p');
  }
  for (final t in clozeTokens(text)) {
    if (cands.contains(t.folded)) return ClozeSpan(t.start, t.end, t.text);
  }
  return null;
}

bool clozeLooksUsable(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  final n = _kTokRe.allMatches(t).length;
  if (n < kClozeMinWords || n > kClozeMaxWords) return false;
  if (t.contains('[') || t.contains(']') || t.contains('~')) return false;
  return !t.contains('--');
}

class ClozeQuestion {
  final int index;
  final String text;
  final String? zh;
  final ClozeSpan span;
  const ClozeQuestion(
      {required this.index, required this.text, this.zh, required this.span});

  String get answer => span.text;
}

List<ClozeQuestion> clozeQuestions(List<WordExample> examples, String cardId,
    {int limit = 3}) {
  final targetFold = foldCloze(cardId);
  final strict = <ClozeQuestion>[];
  for (var i = 0; i < examples.length; i++) {
    final e = examples[i];
    final q = e.quiz;
    if (q == null || q.isEmpty) continue;
    final span = clozeSpan(e.text, cardId) ??

        _spanOfAnswer(e.text, q);
    if (span == null) continue;
    strict.add(ClozeQuestion(index: i, text: e.text, zh: e.zh, span: span));
  }
  if (strict.isNotEmpty) {
    final exact = <ClozeQuestion>[];
    final other = <ClozeQuestion>[];
    for (final q in strict) {
      if (targetFold.isNotEmpty && foldCloze(q.answer) == targetFold) {
        exact.add(q);
      } else {
        other.add(q);
      }
    }
    final ordered = [...exact, ...other];
    return ordered.length <= limit ? ordered : ordered.sublist(0, limit);
  }
  for (var i = 0; i < examples.length; i++) {
    final e = examples[i];
    if (!clozeLooksUsable(e.text)) continue;
    final span = clozeSpan(e.text, cardId);
    if (span == null) continue;
    strict.add(ClozeQuestion(index: i, text: e.text, zh: e.zh, span: span));
  }
  final exact = <ClozeQuestion>[];
  final other = <ClozeQuestion>[];
  for (final q in strict) {
    if (targetFold.isNotEmpty && foldCloze(q.answer) == targetFold) {
      exact.add(q);
    } else {
      other.add(q);
    }
  }
  final ordered = [...exact, ...other];
  return ordered.length <= limit ? ordered : ordered.sublist(0, limit);
}

ClozeSpan? _spanOfAnswer(String text, String answer) {
  final a = answer.trim();
  if (a.isEmpty) return null;
  final m = RegExp(
    '(?<![A-Za-z0-9\\u00C0-\\u024F])${RegExp.escape(a)}(?![A-Za-z0-9\\u00C0-\\u024F])',
    caseSensitive: false,
  ).firstMatch(text);
  if (m == null) return null;
  return ClozeSpan(m.start, m.end, text.substring(m.start, m.end));
}

bool clozeAnswerOk(String input,
    {required String cardId, String? cardWord, String? answer}) {
  final x = foldCloze(input);
  if (x.isEmpty) return false;
  if (x == foldCloze(cardId)) return true;
  if (cardWord != null && x == foldCloze(cardWord)) return true;
  if (answer != null && x == foldCloze(answer)) return true;
  return false;
}

enum ClozeNearMissKind {
  sameRoot,

  synonym,
}

Set<String> clozeZhSenses(String? zh) {
  if (zh == null || zh.trim().isEmpty) return const {};
  var s = zh.replaceAll(RegExp(r'[（(][^）)]*[）)]'), '');
  s = s.replaceAll(RegExp(r'^[a-zA-Z/.\s]+\.\s*'), '');
  final out = <String>{};
  for (final part in s.split(RegExp(r'[；;，,、/]+'))) {
    final cleaned = part.trim();
    if (cleaned.isNotEmpty) out.add(cleaned);
  }
  return out;
}

Set<String> clozeCandidateRoots(WordCard card) {
  final out = <String>{};
  void add(String? s) {
    final f = foldCloze(s ?? '');
    if (f.length >= 3) out.add(f);
  }

  add(card.baseWord);
  add(card.affixBase);
  final selfFold = foldCloze(card.id);
  if (selfFold.length >= 3) out.add(selfFold);
  final wordFold = foldCloze(card.word);
  if (wordFold.length >= 3) {
    out.add(wordFold);
    for (final p in indoMorphParses(wordFold)) {
      add(p.root);
    }
  }
  if (selfFold.length >= 3) {
    for (final p in indoMorphParses(selfFold)) {
      add(p.root);
    }
  }
  return out;
}

ClozeNearMissKind? clozeNearMissKind({
  required WordCard target,
  required WordCard typed,
}) {
  if (foldCloze(target.id) == foldCloze(typed.id)) return null;
  final targetRoots = clozeCandidateRoots(target);
  final typedRoots = clozeCandidateRoots(typed);
  if (targetRoots.isNotEmpty && typedRoots.any(targetRoots.contains)) {
    return ClozeNearMissKind.sameRoot;
  }
  final targetSenses = clozeZhSenses(target.zhClean);
  final typedSenses = clozeZhSenses(typed.zhClean);
  if (targetSenses.isNotEmpty && typedSenses.any(targetSenses.contains)) {
    return ClozeNearMissKind.synonym;
  }
  return null;
}

String clozeProgressiveHint({
  required WordCard card,
  required String answer,
  required int level,
}) {
  final ans = answer.trim();
  if (ans.isEmpty || level <= 0) return '';
  final ansFold = foldCloze(ans);
  String? root;
  for (final cand in [card.baseWord, card.affixBase]) {
    final c = (cand ?? '').trim();
    if (c.isNotEmpty && foldCloze(c) != ansFold) {
      root = c;
      break;
    }
  }
  final first = ans.substring(0, 1);
  if (root != null) {
    return level <= 1 ? '提示：词根 $root' : '提示：词根 $root · $first 开头';
  }
  final two = ans.length >= 2 ? ans.substring(0, 2) : ans;
  return level <= 1 ? '提示：$first 开头' : '提示：$two 开头';
}
