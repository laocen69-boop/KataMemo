/// 难词 + 近期词「微情景串烧」纯函数、提示词构造与命中校验。
library;

import 'dart:convert';

import 'indo_morph.dart';

class MicroStoryBlank {
  final String sentence;
  final String answer;
  final String hint;

  const MicroStoryBlank({
    required this.sentence,
    required this.answer,
    required this.hint,
  });

  Map<String, dynamic> toJson() => {
        'sentence': sentence,
        'answer': answer,
        'hint': hint,
      };

  static String _sanitizeHint(String hint, String answer) {
    var h = hint.trim();
    if (h.isEmpty || answer.trim().isEmpty) return h;
    h = h.replaceAll(
      RegExp(r'[（(]\s*(?:原文[为是：:\s]|答案[为是：:\s]|原形\s+)[^）)]*[）)]'),
      '',
    );
    final ansEsc = RegExp.escape(answer.trim());
    h = h.replaceAll(
      RegExp('(?<![A-Za-z\\u00C0-\\u024F])$ansEsc(?![A-Za-z\\u00C0-\\u024F])',
          caseSensitive: false),
      '____',
    );
    h = h.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return h;
  }

  static MicroStoryBlank? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final sent = (raw['sentence'] as String? ?? '').trim();
    final ans = (raw['answer'] as String? ?? '').trim();
    final hint = _sanitizeHint(raw['hint'] as String? ?? '', ans);
    if (sent.isEmpty || ans.isEmpty || !sent.contains('____')) return null;
    return MicroStoryBlank(sentence: sent, answer: ans, hint: hint);
  }
}

class MicroStoryResult {
  final String title;
  final String idText;
  final String zhText;
  final List<String> targetWords;
  final String grammarFocus;
  final List<MicroStoryBlank> clozeBlanks;
  final bool isDemo;

  /// 正文中未命中的目标词（用于提示用户 AI 是否漏词）。
  final List<String> missingWords;

  /// 正文中命中的折叠词形集合（传给 `TappableIdText(highlight: ...)` 高亮展示）。
  final Set<String> highlightTokens;

  const MicroStoryResult({
    required this.title,
    required this.idText,
    required this.zhText,
    required this.targetWords,
    this.grammarFocus = '',
    this.clozeBlanks = const [],
    this.isDemo = false,
    this.missingWords = const [],
    this.highlightTokens = const {},
  });

  int get hitCount => targetWords.length - missingWords.length;

  Map<String, dynamic> toJson() => {
        'title': title,
        'idText': idText,
        'zhText': zhText,
        'targetWords': targetWords,
        'grammarFocus': grammarFocus,
        'clozeBlanks': [for (final b in clozeBlanks) b.toJson()],
        'missingWords': missingWords,
        'highlightTokens': highlightTokens.toList(),
      };

  static MicroStoryResult? fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final idText = (decoded['idText'] as String? ?? '').trim();
      final zhText = (decoded['zhText'] as String? ?? '').trim();
      if (idText.isEmpty) return null;
      final targets = [
        if (decoded['targetWords'] is List)
          for (final w in decoded['targetWords'] as List)
            if ('$w'.trim().isNotEmpty) '$w'.trim(),
      ];
      final blanks = [
        if (decoded['clozeBlanks'] is List)
          for (final b in decoded['clozeBlanks'] as List)
            if (MicroStoryBlank.fromJson(b) != null)
              MicroStoryBlank.fromJson(b)!,
      ];
      final matched = matchStoryTargets(idText, targets);
      return MicroStoryResult(
        title: (decoded['title'] as String? ?? '').trim().isEmpty
            ? '微情景串烧练习'
            : (decoded['title'] as String).trim(),
        idText: idText,
        zhText: zhText,
        targetWords: targets,
        grammarFocus: (decoded['grammarFocus'] as String? ?? '').trim(),
        clozeBlanks: blanks,
        missingWords: matched.missingWords,
        highlightTokens: matched.highlightTokens,
      );
    } catch (_) {
      return null;
    }
  }
}

final RegExp _kTokenRe =
    RegExp(r"[A-Za-zéêèáàîïóôúû]+(?:-[A-Za-zéêèáàîïóôúû]+)?");
final RegExp _kClozeEdgePunctRe =
    RegExp(r"""^[\s.,!?;:'"()\[\]{}<>«»“”‘’„–—…、。「」『』]+|[\s.,!?;:'"()\[\]{}<>«»“”‘’„–—…、。「」『』]+$""");

String _foldWord(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll('é', 'e')
    .replaceAll('ê', 'e')
    .replaceAll('è', 'e')
    .replaceAll('á', 'a')
    .replaceAll('à', 'a')
    .replaceAll('î', 'i')
    .replaceAll('ï', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ô', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('û', 'u');

/// 释义是否含明显口语/俚语语域标注（便于提示词让口语词落在自然对话里）。
bool isColloquialZh(String zh) {
  return zh.contains('（口）') ||
      zh.contains('(口)') ||
      zh.contains('口语') ||
      zh.contains('（俚）') ||
      zh.contains('(cak)');
}

/// 清洗完形填空输入/标准答案（去首尾空白与标点、折小写）。
String normalizeClozeAnswer(String raw) =>
    _foldWord(raw.replaceAll(_kClozeEdgePunctRe, ''));

/// 宽容标点与重音符差异的完形判题。
bool isClozeCorrect(String input, String answer) {
  final got = normalizeClozeAnswer(input);
  final ans = normalizeClozeAnswer(answer);
  return got.isNotEmpty && got == ans;
}

/// 校验 [idText] 中实际命中的目标词（支持词形变化/词根还原与短语子串），
/// 并返回应传给 [TappableIdText.highlight] 的正文折叠词形集合。
({
  List<String> hitWords,
  List<String> missingWords,
  Set<String> highlightTokens,
}) matchStoryTargets(
  String idText,
  List<String> targetWords, {
  Map<String, String> targetBases = const {},
}) {
  if (targetWords.isEmpty || idText.trim().isEmpty) {
    return (
      hitWords: const [],
      missingWords: List<String>.from(targetWords),
      highlightTokens: const {},
    );
  }

  final lowerText = _foldWord(idText);
  // 预提取正文中每个词 token 的 (折叠形, 可能的词根集合)
  final textTokens = <({String folded, Set<String> stems})>[];
  for (final m in _kTokenRe.allMatches(idText)) {
    final ft = _foldWord(m.group(0)!);
    if (ft.isEmpty) continue;
    final stems = <String>{ft};
    for (final p in indoMorphParses(ft)) {
      if (p.root.length >= 3) stems.add(p.root);
    }
    textTokens.add((folded: ft, stems: stems));
  }

  final hits = <String>[];
  final misses = <String>[];
  final hl = <String>{};

  for (final rawTarget in targetWords) {
    final target = rawTarget.trim();
    if (target.isEmpty) continue;
    final ft = _foldWord(target);

    if (ft.contains(' ')) {
      if (lowerText.contains(ft)) {
        hits.add(target);
        for (final part in ft.split(RegExp(r'\s+'))) {
          if (part.length >= 2) hl.add(part);
        }
      } else {
        misses.add(target);
      }
      continue;
    }

    final targetKeys = <String>{ft};
    final explicitBase = _foldWord(targetBases[target] ?? '');
    if (explicitBase.length >= 3) targetKeys.add(explicitBase);
    for (final p in indoMorphParses(ft)) {
      if (p.root.length >= 3) targetKeys.add(p.root);
    }

    var found = false;
    for (final tok in textTokens) {
      if (tok.folded == ft ||
          (ft.length >= 4 && tok.stems.any(targetKeys.contains)) ||
          (explicitBase.length >= 4 && tok.stems.contains(explicitBase))) {
        hl.add(tok.folded);
        found = true;
      }
    }
    if (found) {
      hits.add(target);
    } else {
      misses.add(target);
    }
  }

  return (hitWords: hits, missingWords: misses, highlightTokens: hl);
}

/// 构造生成「难词 / 近期在学词 + 薄弱语法」微情景短文的提示词。
String buildMicroStoryPrompt({
  required List<({String word, String zh})> targetWords,
  Map<String, String> wordMeta = const {},
  String learnerWeakSpots = '',
  String referenceContext = '',
  int bipaLevel = 3,
  String sourceLabel = '最容易遗忘',
}) {
  final hasColloquial = targetWords.any(
    (w) =>
        isColloquialZh(w.zh) ||
        (wordMeta[w.word]?.contains('口语') ?? false),
  );
  final wordLines = [
    for (final w in targetWords)
      () {
        final zhClean = w.zh.trim();
        final meta = (wordMeta[w.word] ?? '').trim();
        final extra = [
          if (zhClean.isNotEmpty) zhClean,
          if (meta.isNotEmpty) meta,
        ].join(' · ');
        return '- ${w.word}${extra.isEmpty ? '' : '（$extra）'}';
      }(),
  ].join('\n');

  final weakBlock = learnerWeakSpots.trim().isEmpty
      ? ''
      : '\n请同时针对以下学生薄弱点设计 1–2 处自然用法示范：\n${learnerWeakSpots.trim()}\n';

  final refBlock = referenceContext.trim().isEmpty
      ? ''
      : '\n【参考语法规范】\n${referenceContext.trim()}\n';

  final registerRule = hasColloquial
      ? '2. 语域自适应：上述目标词中含口语词，请将口语词放进引号内的朋友日常对话里；叙述旁白与其他标准词严格符合 EYD V；'
      : '2. 全文严格符合 EYD V（如介词 di/ke 与被动前缀 di- 分连写规范、禁止非标准口语拼写）；';

  final targetWordRange = bipaLevel <= 2 ? '60–100 词' : '80–130 词';

  return '''请把下面这组学生$sourceLabel的印尼语目标词（共 ${targetWords.length} 个），自然地串进一篇 **$targetWordRange**（难度 BIPA $bipaLevel）的连贯日常微情景短文里：
$wordLines
$weakBlock$refBlock
要求：
1. 必须自然用上上述**全部 ${targetWords.length} 个目标词**，一个都不能漏（可用标准词缀变化，但确保词根清晰可见）；
$registerRule
3. 基于短文出 3 道完形填空题（每题挖空 1 个目标词，句子中必须用 `____` 标出空格，`answer` 填原文该空的确切词形；`hint` 只写中文提示与所需词缀要求，例如「面对；应对，填 meN-…-i 形式（词根 hadap）」，**严禁在 `hint` 中出现完整 `answer` 词或“原文为……”**）。

请严格只输出一个合法 JSON 对象，不要加 Markdown 解释：
{
  "title": "简短印尼语标题",
  "idText": "$targetWordRange印尼语短文正文",
  "zhText": "自然准确的中文全文翻译",
  "grammarFocus": "一句话中文点拨（说明本篇重点示范的词缀或易混语法）",
  "clozeBlanks": [
    {"sentence": "带 ____ 的单句", "answer": "标准答案词", "hint": "中文提示（含词形要求）"}
  ]
}''';
}

String? _extractJsonObject(String raw) {
  var s = raw.trim();
  final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(s);
  if (fenced != null) s = fenced.group(1)!.trim();
  final start = s.indexOf('{');
  final end = s.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  return s.substring(start, end + 1);
}

MicroStoryResult? parseMicroStoryJson(
  String raw,
  List<String> fallbackWords, {
  Map<String, String> targetBases = const {},
}) {
  final jsonStr = _extractJsonObject(raw);
  if (jsonStr == null) return null;
  try {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map) return null;
    final idText = (decoded['idText'] as String? ?? '').trim();
    final zhText = (decoded['zhText'] as String? ?? '').trim();
    if (idText.isEmpty) return null;
    final title = (decoded['title'] as String? ?? '').trim();
    final grammarFocus = (decoded['grammarFocus'] as String? ?? '').trim();
    final blanks = <MicroStoryBlank>[];
    final rawBlanks = decoded['clozeBlanks'];
    if (rawBlanks is List) {
      for (final b in rawBlanks) {
        final parsed = MicroStoryBlank.fromJson(b);
        if (parsed != null) blanks.add(parsed);
      }
    }
    final matched = matchStoryTargets(
      idText,
      fallbackWords,
      targetBases: targetBases,
    );
    return MicroStoryResult(
      title: title.isEmpty ? '微情景串烧练习' : title,
      idText: idText,
      zhText: zhText,
      targetWords: fallbackWords,
      grammarFocus: grammarFocus,
      clozeBlanks: blanks,
      missingWords: matched.missingWords,
      highlightTokens: matched.highlightTokens,
    );
  } catch (_) {
    return null;
  }
}

/// 离线默认微情景示例（零 API Key 即可试听朗读、点词查词、高亮与完形练习）。
MicroStoryResult buildOfflineDemoMicroStory() {
  const targets = [
    'rencana',
    'mengunjungi',
    'berangkat',
    'cuaca',
    'menikmati',
    'pulang',
  ];
  const idText =
      'Pada hari Sabtu pagi, saya dan teman-teman membuat rencana untuk mengunjungi kota Bandung. '
      'Kami berangkat dari Jakarta pukul tujuh pagi agar tidak terkena macet di jalan tol. '
      'Saat tiba di sana, cuaca terasa sangat sejuk dan nyaman. '
      'Kami berjalan-jalan di taman kota, lalu menikmati secangkir kopi hangat bersama. '
      'Sebelum matahari terbenam, kami bersiap untuk pulang ke rumah dengan hati yang gembira.';
  final matched = matchStoryTargets(idText, targets);
  return MicroStoryResult(
    title: 'Rencana Akhir Pekan di Bandung',
    idText: idText,
    zhText:
        '周六早上，我和朋友们制定了去万隆游玩的计划。为了不在高速公路上堵车，我们早上七点就从雅加达出发。'
        '到达那里时，天气让人觉得非常凉爽舒适。我们在城市公园散步，然后一起享用了一杯热咖啡。'
        '在日落之前，我们心情愉快地准备回家。',
    targetWords: targets,
    grammarFocus:
        '注意介词 di（在……，如 di Bandung、di jalan tol、di taman kota）一律与地名/名词分写；'
        '动词 mengunjungi（拜访/参观）由词根 kunjung + meN-…-i 构成（k 脱落）。',
    clozeBlanks: const [
      MicroStoryBlank(
        sentence: 'Saya dan teman-teman membuat ____ untuk pergi ke Bandung.',
        answer: 'rencana',
        hint: '计划（名词原形）',
      ),
      MicroStoryBlank(
        sentence: 'Kami ____ dari Jakarta pukul tujuh pagi.',
        answer: 'berangkat',
        hint: '出发（动词原形）',
      ),
      MicroStoryBlank(
        sentence: 'Kami ____ secangkir kopi hangat bersama di taman.',
        answer: 'menikmati',
        hint: '享用/享受（动词，填 meN-…-i 形式）',
      ),
    ],
    isDemo: true,
    missingWords: matched.missingWords,
    highlightTokens: matched.highlightTokens,
  );
}
