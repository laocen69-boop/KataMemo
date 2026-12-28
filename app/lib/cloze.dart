/// 拼写题（中-印尼模式，用户 2026-09-26 第三十六轮照同类记忆 App改）的**判读与渲染**：
/// 哪条例句能当题目、挖掉哪一段、用户输的算不算对。
///
/// 分工（**两边都有一份实现，靠测试钉住一致性，别只改一边**）
/// --------------------------------------------------------
/// · **数据侧** `scripts/rebuild/cloze.py` 是严判据：它决定「这张卡出不出得了题」
///   （句子够不够长、是不是义项串），并给能出题的例句打上 `ex[].q`（要挖的那段原文）。
///   `A53_ex_gen.py` 也用它挑出「没题可出」的卡去补例句。
/// · **界面侧**（本文件）只负责三件事：找词、画挖空、判对错。首选数据里标好的 `q`；
///   一条 `q` 都没有时（用户刚改写过的例句、或老库还没重导）用 [clozeSpan] 现算 ——
///   「改例句就能解锁出题」这条靠它当场生效，不用等重跑管线。
/// · 两份实现的**一致性由测试钉住**：`app/test/cloze_test.dart` 拿真实词库逐条对拍
///   「Dart 找出来的 span == 数据里的 q」，对不上就红。
///
/// 匹配口径（与 `cloze.py` 逐条对齐）
/// -------------------------------
/// 只认**词本身 + 附着词尾**（`untuk` 认句中的 `untuk` / `untukmu`）：
/// `dv[]` 里那些派生词形不认（`aku` 的 `mengaku` 是**另一个词条**，拿它考 `aku` 是错的，
/// 派生词形本该有自己的卡）。认不出来的卡靠补例句解决，不在这里放宽。
library;

import 'indo_morph.dart';
import 'models.dart';

/// 附着词/语气词尾（与 `passive.dart` 的 `kParticleSuffixes` 同一张表）。
const List<String> kClozeParticles = [
  'nya',
  'lah',
  'kah',
  'tah',
  'pun',
  'ku',
  'mu'
];

/// 题面下限/上限（词数）——与 `cloze.py` 的 `MIN_WORDS`/`MAX_WORDS` 同值。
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

/// 折叠：小写 → 去音标符 → 只留 a–z（与 `cloze.py` 的 `fold()` 同口径）。
///
/// ⚠️ 与 `AppDb.fold()` **不是**同一件事：那个是「主键形态」（保留数字与中间连字符，
/// 只剥首尾标点）。这里做的是**句中取词后比对**，所以只留字母。
String foldCloze(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final m = _kAccents[ch] ?? ch;
    if (m.codeUnitAt(0) >= 0x61 && m.codeUnitAt(0) <= 0x7a) b.write(m);
  }
  return b.toString();
}

/// 句中一个词（保留原文的起止位置，挖空要按位置切）。
class ClozeToken {
  final int start;
  final int end;
  final String text;
  const ClozeToken(this.start, this.end, this.text);
  String get folded => foldCloze(text);
}

final RegExp _kTokRe = RegExp(r"[A-Za-z\u00C0-\u024F']+");

/// 切词：只认字母串（`Rp5.000` 里切出 `Rp`）。
List<ClozeToken> clozeTokens(String text) => [
      for (final m in _kTokRe.allMatches(text))
        ClozeToken(m.start, m.end, m.group(0)!)
    ];

/// 挖空的一段（[start]/[end] 是**原文**下标，含首尾）。
class ClozeSpan {
  final int start;
  final int end;
  final String text;
  const ClozeSpan(this.start, this.end, this.text);

  /// 挖空前后的两截（渲染用：中间画下划线 + 空白）。
  String before(String src) => src.substring(0, start);
  String after(String src) => src.substring(end);
}

const List<String> _kHomographSuffixes = ['-abbr', '-alt', '-prop'];

String _stripHomographSuffix(String id) {
  for (final suf in _kHomographSuffixes) {
    if (id.endsWith(suf)) {
      return id.substring(0, id.length - suf.length);
    }
  }
  return id;
}

final RegExp _kAlnumOnlyRe = RegExp(r'^[A-Za-z0-9]+$');
final RegExp _kDigitRe = RegExp(r'[0-9]');

bool _isAlnumAcronym(String id) =>
    _kAlnumOnlyRe.hasMatch(id) && _kDigitRe.hasMatch(id);

/// 在 [text] 里找这张卡的词形 → 挖空段；找不到返回 null。
///
/// 词形里带空格（`isi ulang`）或连字符（重叠式 `anak-anak`）时按**整段**匹配，
/// 中间允许连字符/空白互换（`anak-anak` 与 `anak anak` 都算）——与 `cloze.py` 同规则。
ClozeSpan? clozeSpan(String text, String cardId) {
  if (text.isEmpty || cardId.trim().isEmpty) return null;
  // 同形拆分卡（`<宿主>-abbr` / `-alt` / `-prop`）：要挖的是句子里的基础词形——与 `cloze.py` 同规则
  cardId = _stripHomographSuffix(cardId);
  final wid = foldCloze(cardId);
  if (wid.isEmpty) return null;
  // 字母+数字混合的单一缩略语（如 K3、P5M、SP1）：按整词精确边界匹配，避免被 split 成纯字母片段
  if (_isAlnumAcronym(cardId)) {
    final pat = RegExp(
      r'(?<![A-Za-z0-9\u00C0-\u024F])' +
          RegExp.escape(cardId) +
          r'(?![A-Za-z0-9\u00C0-\u024F])',
      caseSensitive: false,
    );
    final m = pat.firstMatch(text);
    return m == null ? null : ClozeSpan(m.start, m.end, m.group(0)!);
  }
  final parts = cardId
      .split(RegExp(r"[^A-Za-z\u00C0-\u024F]+"))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return null;
  if (parts.length > 1) {
    // ⚠️ 必须 `caseSensitive: false`：重叠式/词组在**句首**是首字母大写的
    //（`Anak-anak bermain…`），大小写敏感就一条都匹配不上。
    // 与 `cloze.py` 的 `re.IGNORECASE` 同一条判据（两边都栽过才补的）。
    final pat = RegExp(
        r'(?<![A-Za-z\u00C0-\u024F])' +
            parts.map(RegExp.escape).join(r'[-\s]+') +
            r'(?![A-Za-z\u00C0-\u024F])',
        caseSensitive: false);
    final m = pat.firstMatch(text);
    if (m == null) return null;
    return ClozeSpan(m.start, m.end, m.group(0)!);
  }
  final cands = <String>{wid};
  for (final p in kClozeParticles) {
    cands.add('$wid$p');
  }
  for (final t in clozeTokens(text)) {
    if (cands.contains(t.folded)) return ClozeSpan(t.start, t.end, t.text);
  }
  return null;
}

/// 兜底题面判据（**只在数据里没有 `q` 时用**，见文件头）。
///
/// `cloze.py` 那边还接了 `anki_parse.looks_like_example` 的一整套（义项串、
/// 音标语记、截断记号…）——那套是管线的事，界面只挡最刺眼的：太短、太长、
/// 带 `[1]` / `~` / `--` 的义项残渣。宁可少出一道题，也不出一道看不懂的。
bool clozeLooksUsable(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  final n = _kTokRe.allMatches(t).length;
  if (n < kClozeMinWords || n > kClozeMaxWords) return false;
  if (t.contains('[') || t.contains(']') || t.contains('~')) return false;
  return !t.contains('--');
}

/// 一道拼写题：例句 + 挖空段。
class ClozeQuestion {
  final int index; // 在 `card.examples` 里的下标
  final String text; // 例句原文
  final String? zh; // 例句中文
  final ClozeSpan span;
  const ClozeQuestion(
      {required this.index, required this.text, this.zh, required this.span});

  String get answer => span.text;
}

/// 这张卡可以拿来出题的例句（最多 [limit] 条）。
///
/// 优先取**数据里标了 `q`** 的（管线严判据挑过的）；一条都没有时按
/// [clozeLooksUsable] + [clozeSpan] 现算（用户改写过的例句走这条路）。
List<ClozeQuestion> clozeQuestions(List<WordExample> examples, String cardId,
    {int limit = 3}) {
  final targetFold = foldCloze(_stripHomographSuffix(cardId));
  final strict = <ClozeQuestion>[];
  for (var i = 0; i < examples.length; i++) {
    final e = examples[i];
    final q = e.quiz;
    if (q == null || q.isEmpty) continue;
    final span = clozeSpan(e.text, cardId) ??
        // 数据里的 `q` 找不到（词形被改过）时以 `q` 为准画挖空：
        // 位置自己找一遍，实在找不到就跳过这条，不画错位的下划线。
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

/// 按答案原文找它在句中的位置（大小写不敏感、整词边界）。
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

/// 用户输入算不算对（用户 2026-09-26 拍板：「原形/句中形都算对」）。
///
/// 三个都认：句中那个词形（`q`）、卡上的词（含显示形的音标符差异）、
/// 卡的主键。⇒ 卡是 `tulis`、句中是 `menulis` 时，写哪个都对。
/// 只比折叠形：大小写、é/e、首尾标点一律不管。
bool clozeAnswerOk(String input,
    {required String cardId, String? cardWord, String? answer}) {
  final x = foldCloze(input);
  if (x.isEmpty) return false;
  if (x == foldCloze(_stripHomographSuffix(cardId))) return true;
  if (cardWord != null && x == foldCloze(cardWord)) return true;
  if (answer != null && x == foldCloze(answer)) return true;
  return false;
}

/// 中-印尼拼写题「答错但有学习价值」的宽容分类。
enum ClozeNearMissKind {
  /// 同词根不同词缀（如 menjadi ↔ terjadi）
  sameRoot,

  /// 不同词但中文核心义项有精确重合（近义词）
  synonym,
}

/// 提取中文核心义项词条（剥除括号注记与词性前缀，按常见分隔符切分）。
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

/// 收集一张卡的候选词根集合（字段 `baseWord` / `affixBase` + 形态回溯 + 自身折叠形）。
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

/// 判断用户误输入的词 [typed] 与目标词 [target] 是否构成同词根易混词或近义词。
///
/// 判定优先级：`sameRoot`（词缀辨析最精准） > `synonym`（义项精确重合）。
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

/// 生成渐进式拼写提示（level 1 = 词根或首字母；level >= 2 = 词根+首字母 或 前 2 字母）。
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

final RegExp _kWritingMetaRe = RegExp(r'[（(]写作[：:][^）)]+[）)]');

/// 在中→印尼正面、拼写题题面或听音盲打「看释义」中遮蔽意外露出的目标词本身。
///
/// 例如 `yang` 的释义含 `（orang yang datang 来的人）`，直接展示会泄题；
/// 本函数剥离 `（写作：…）` 元标注并把整词（含常见附着词尾及重音折叠形）替换为 `___`，
/// 不误伤中文释义和其他印尼语搭配词。
String maskTargetWordInGloss(
  String? gloss, {
  required String cardId,
  String? cardWord,
}) {
  final raw = (gloss ?? '').trim();
  if (raw.isEmpty) return '';
  var out = raw.replaceAll(_kWritingMetaRe, '').trim();
  if (out.isEmpty) return '';

  final rawTargets = <String>{};
  for (final cand in [cardId, cardWord ?? '']) {
    final c = _stripHomographSuffix(cand.trim());
    if (c.isEmpty) continue;
    rawTargets.add(c);
  }

  for (final target in rawTargets) {
    if (_isAlnumAcronym(target)) {
      if (foldCloze(target).isEmpty) continue;
      final pat = RegExp(
        r'(?<![A-Za-z0-9\u00C0-\u024F])' +
            RegExp.escape(target) +
            r'(?![A-Za-z0-9\u00C0-\u024F])',
        caseSensitive: false,
      );
      out = out.replaceAll(pat, '___');
      continue;
    }
    final parts = target
        .split(RegExp(r"[^A-Za-z\u00C0-\u024F]+"))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) continue;
    if (parts.length > 1) {
      final pat = RegExp(
        r'(?<![A-Za-z\u00C0-\u024F])' +
            parts.map(RegExp.escape).join(r'[-\s]+') +
            r'(?![A-Za-z\u00C0-\u024F])',
        caseSensitive: false,
      );
      out = out.replaceAll(pat, '___');
      continue;
    }
    final wid = foldCloze(parts.first);
    if (wid.length < 2) continue;
    final cands = <String>{wid};
    for (final p in kClozeParticles) {
      cands.add('$wid$p');
    }
    out = out.replaceAllMapped(_kTokRe, (m) {
      final tok = m.group(0)!;
      return cands.contains(foldCloze(tok)) ? '___' : tok;
    });
  }
  return out;
}
