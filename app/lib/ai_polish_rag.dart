/// 本地双库多路聚焦检索与 AI 润色系统提示词（零额外 API 调用）。
///
/// 适配原则（与 `ai_tools.dart` 的 `referenceHitsFor` / `sliceReferenceText` 对齐）：
///   · 不把 200+ 字学生整篇作文直接丢进触发词路由（会误触 `saya / kami / sudah / yang` 等无关词）；
///   · 先从离线规则报错与原文语言学信号抽取**精准短子查询**，定向命中核心规范条目，
///     再用该聚焦子查询驱动 `sliceReferenceText` 括号感知切片，确保高信噪比。
library;

import 'ai_skill.dart' show kIndoReference, kIndoTutorSkill;
import 'ai_tools.dart'
    show referenceHitsFor, sanitizeReferenceText, sliceReferenceText;
import 'grammar/grammar_models.dart';

/// 应用文写作 AI 批改与润色专属系统提示词（继承核心规范 + 写作把关铁律）。
const String kWritingPolishSystemPrompt = '''$kIndoTutorSkill

【应用文写作批改与润色专属规则】
1. 忠实原意微调：保持学生原本要表达的事实、立场与段落逻辑，绝不擅自改写成另一个故事。
2. 严守语域边界：正式/半正式公文严禁保留 `gak/nggak/udah/aja/banget/gimana/bikin/kasih` 等口语词；非正式便条可自然得体，但不得生硬堆砌公文套话。
3. 硬核 EYD V 与 KBBI 标准词：
   - 对照连词 `sedangkan/melainkan/tetapi` 前加逗号；主句在前时 `bahwa/karena/agar/supaya` 前不加逗号，从句前置时从句后加逗号。
   - 严格区分被动前缀 `di-`（连写：`ditulis`）与地点介词 `di`（分写：`di Jakarta`）；印尼盾写 `Rp50.000,00`（`Rp` 后不加点不加空格）。
   - 替换非标准拼写（`aktifitas→aktivitas`、`analisa→analisis`、`apotik→apotek`、`resiko→risiko`、`ijin→izin`）。
4. 有效句（Kalimat Efektif）：消除成分冗余（`agar supaya`、`para hadirin sekalian`、`adalah merupakan`、`*Kepada Yth.`、`*Waktu dan tempat kami persilakan`），修复介词误置主语前导致缺主语的病句（`Bagi/Dalam/Kepada ... + 动词`）。
5. BIPA 5–7 评分校准：BIPA 5 重在语义通顺与基础得体；BIPA 6 须兼顾职场语域与隐含义表达；BIPA 7 须严控近义词精度、衔接词与篇章连贯度。
6. 禁提任何参考书名、教材名或章节页码，严格仅输出合法 JSON。''';

/// 造句与翻译 AI 批改/润色专属系统提示词。
const String kSentencePolishSystemPrompt = '''$kIndoTutorSkill

【造句与翻译润色专属规则】
1. 重点核查主被动语态（`meN-` vs `di-`）、否定极性（`bukan` 否定名词/对比 vs `tidak` 否定动形）及 `di/ke` 连分写。
2. 汉译印参考译文须符合 KBBI 标准书面语（kata baku）与印尼语自然搭配，避免逐字硬译中式表达；印译汉须通顺地道。
3. 禁提任何参考书名、教材名或章节页码，严格仅输出合法 JSON。''';

/// 微情景串烧 AI 短文生成专属系统提示词（继承核心规范 + 情境复现把关铁律）。
const String kMicroStorySystemPrompt = '''$kIndoTutorSkill

【微情景串烧生成专属规则】
1. 全部目标词自然入文：把学生给定的每一个目标词都真实写进连贯日常场景中（可用标准词缀变化，但确保词根清晰可辨），绝不遗漏、绝不生硬堆砌或列清单。
2. 语域自适应（避免书面规则与口语词打架）：若目标词本身带「口语 / (口)」标记（如 `mager`、`santuy`、`jaim`、`bokek`），请将其放在自然的引号内朋友对话或日常聊天场景中使用；其余书面/通用词与叙述旁白严格遵循 EYD V 与 KBBI 标准书面语。
3. 硬核语法自检：严守 `di/ke` 介词分写与被动前缀 `di-` 连写；第一、二人称施事严禁使用 `di-`（须用对象语态「代词+词根」）；`-nya/-ku/-mu/-lah/-kah` 连写不加连字符（全大写缩写如 `KTP-nya` 除外）。
4. 完形题精准可答：3 道完形填空每题必须挖空 1 个目标词（用 `____` 标出），`answer` 填原文该空处的确切词形；`hint` 只写中文词义与词形要求（如「拜访，填 meN-…-i 形式，词根 kunjung」），严禁泄露完整 `answer` 原词或写「原文为……」。分析词根时须写准确词根（如 `menghadapi` 词根为 `hadap`，不是 `*hadapi`）。
5. 禁提任何参考书名、教材名或章节页码，严格仅输出合法 JSON 对象。''';

/// 分级听力自由练习 AI 命题专属系统提示词。
const String kListeningGenSystemPrompt = '''$kIndoTutorSkill

【分级听力自由练习命题专属规则】
1. 难度与语域匹配：严格贴合指定 BIPA 1–7 等级与场景主题；BIPA 1–2 用清晰自然的日常短句，BIPA 4+ 用标准新闻/职场/学术书面语（kata baku）。
2. 正字法与语法自检：严守 EYD V 拼写、标点与 `di/ke` 介词分写及被动前缀 `di-` 连写；第一、二人称施事严禁误用 `di-`；正文不含中文括号注释。
3. 干扰项有效且互斥：3 道选择题的 4 个选项语义互斥、无重复，`correctIndex` 在 0–3 合理分布，解析简明精准。
4. 禁提任何参考书名、教材名或章节页码，严格仅输出合法 JSON 对象。''';

/// 分级阅读 i+1 降维改写专属系统提示词。
const String kReaderIPlusOneSystemPrompt = '''$kIndoTutorSkill

【分级阅读 i+1 降维改写专属规则】
1. 忠实原意降维：完整保留原文核心事实与逻辑脉络，超过约 22 词的长句务必拆成 2 句清晰易读的自然短句，控制生词密度接近 `i+1`。
2. 严守规范表达：遵循 EYD V 正字法、KBBI VI 标准词形（kata baku）、主被动语态及 `di/ke` 连分写规则，绝不夹杂非正式缩写或随意口语词。
3. 禁提任何参考书名、教材名或章节页码，严格仅输出合法 JSON。''';

const String _kKeyEffective = '有效句 编辑 写作';
const String _kKeySpelling = '拼写 标点 分写 分行 缩略 正字法';
const String _kKeyNorm = '规范 常见误用';
const String _kKeyRegister = '交际 语域对照 场合表达';
const String _kKeyVoice = '语态 被动 主动 对象语态 di- ter- ke-an oleh';
const String _kKeyAffixMe = 'me-词缀 meN- 鼻音化 脱落';
const String _kKeyNegation = '否定 tidak bukan belum jangan 不没';
const String _kKeyPreposition = '介词 di ke dari pada daripada';

final RegExp _reColloquial = RegExp(
  r'\b(gak|nggak|enggak|udah|aja|banget|bikin|kasih|gimana|gue|gua|lu|lo|pake|makasih|nyampe)\b',
  caseSensitive: false,
);
final RegExp _reEffectiveTrap = RegExp(
  r'\b(kepada\s+yth|agar\s+supaya|demi\s+untuk|adalah\s+merupakan|waktu\s+dan\s+tempat|para\s+\w+\s+sekalian|meskipun\b.{1,50}\b(?:tetapi|namun)|karena\b.{1,50}\bmaka)\b|(?:^|[.!?]\s*)(bagi|dalam|kepada)\s+[^.!?,]{2,35}\b(diharapkan|membahas|dimohon|diwajibkan)\b',
  caseSensitive: false,
);
final RegExp _rePunctOrEyd = RegExp(
  r'\b(sedangkan|melainkan|tetapi|bahwa|karena|agar|supaya)\b|\bRp\.?\s*\d|-(nya|ku|mu|lah|kah)\b|\bdi\s+(baca|tulis|kirim|buat|ambil|lakukan|hadapi|adakan|undang)\b',
  caseSensitive: false,
);
final RegExp _reNegation = RegExp(
  r'\b(bukan|tidak|belum|jangan)\b',
  caseSensitive: false,
);
final RegExp _rePreposition = RegExp(
  r'\b(daripada|kepada|pada|di\s+mana)\b',
  caseSensitive: false,
);

/// 根据学生文本与离线诊断信号，抽取聚焦的 KB 路由计划（避免长文本误触泛触发词）。
List<({String exactKey, String subQuery})> extractFocusedKbQueries({
  required String queryText,
  List<String> extraSignals = const [],
  String? genreHint,
}) {
  final plan = <({String exactKey, String subQuery})>[];
  final seen = <String>{};
  void add(String key, String subQuery) {
    if (kIndoReference.containsKey(key) && seen.add(key)) {
      plan.add((exactKey: key, subQuery: subQuery));
    }
  }

  final sigText = [
    ...extraSignals,
    if (genreHint != null) genreHint,
  ].join(' ').toLowerCase();

  // 1) 强信号：正文实测到的明确语病 / 口语 / EYD V 标点特征（最高优先级）
  if (_reEffectiveTrap.hasMatch(queryText)) {
    add(_kKeyEffective, '有效句 缺主语 冗余 Kepada Yth 连词叠用');
  }
  if (_reColloquial.hasMatch(queryText)) {
    add(_kKeyEffective, '口语改书面 bikin 正式 正式化');
  }
  if (_rePunctOrEyd.hasMatch(queryText)) {
    add(_kKeySpelling, 'EYD V 标点 逗号 sedangkan bahwa Rp 分写');
  }

  // 2) 离线规则诊断 & 文体信号定向映射
  if (sigText.contains('冗余') ||
      sigText.contains('有效句') ||
      sigText.contains('kalimat efektif') ||
      sigText.contains('缺主语') ||
      sigText.contains('公文')) {
    add(_kKeyEffective, '有效句 冗余 缺主语 Kepada Yth');
  }
  if (sigText.contains('标点') ||
      sigText.contains('大写') ||
      sigText.contains('分写') ||
      sigText.contains('连写') ||
      sigText.contains('eyd') ||
      sigText.contains('正字')) {
    add(_kKeySpelling, 'EYD V 标点 逗号 分写 书信标点 Rp');
  }
  if (sigText.contains('标准词') ||
      sigText.contains('不规范') ||
      sigText.contains('kata baku') ||
      sigText.contains('拼写')) {
    add(_kKeyNorm, '标准词 非规范形 kata baku');
  }
  if (sigText.contains('语域') ||
      sigText.contains('礼貌') ||
      sigText.contains('正式') ||
      sigText.contains('敬语') ||
      sigText.contains('书信') ||
      sigText.contains('邮件')) {
    add(_kKeyRegister, '正式敬语 场合表达 礼貌');
  }
  if (sigText.contains('语态') || sigText.contains('被动')) {
    add(_kKeyVoice, '被动 主动 di- 对象语态');
  }
  if (sigText.contains('词缀') || sigText.contains('men-')) {
    add(_kKeyAffixMe, 'meN- 鼻音化 脱落');
  }

  // 3) 短句语法信号（造句 / 翻译场景）
  if (_reNegation.hasMatch(queryText)) {
    add(_kKeyNegation, '否定 bukan tidak belum jangan');
  }
  if (_rePreposition.hasMatch(queryText)) {
    add(_kKeyPreposition, '介词 di pada kepada daripada');
  }

  return plan;
}

/// 从本地 68 专题语法规范库 + 内置 33 篇写作指南检索最相关片段并脱敏截断。
String buildLocalPolishContext({
  required String queryText,
  List<String> extraSignals = const [],
  GDoc? writingDoc,
  String? genreHint,
  int maxChars = 1200,
}) {
  final cleanQuery = queryText.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (cleanQuery.isEmpty &&
      extraSignals.isEmpty &&
      (genreHint == null || genreHint.trim().isEmpty)) {
    return '';
  }

  final sections = <String>[];
  final pickedKeys = <String>{};

  // 1) 多路聚焦子查询检索（最多取 2 条核心规范，并用对应聚焦子查询驱动切片）
  final focusedPlan = extractFocusedKbQueries(
    queryText: cleanQuery,
    extraSignals: extraSignals,
    genreHint: genreHint,
  );
  for (final item in focusedPlan) {
    if (pickedKeys.length >= 2) break;
    final body = kIndoReference[item.exactKey];
    if (body == null || !pickedKeys.add(item.exactKey)) continue;
    final sliced =
        sliceReferenceText(body, item.subQuery, 380, title: item.exactKey);
    if (sliced.isNotEmpty) {
      sections.add('【语法规范 · ${item.exactKey}】\n$sliced');
    }
  }

  // 兜底：仅对短句查询（≤80 字，如单句造句/翻译）允许走通用触发词/BM25，绝不对长作文做整篇模糊触发
  if (pickedKeys.isEmpty && cleanQuery.isNotEmpty && cleanQuery.length <= 80) {
    for (final e in referenceHitsFor(cleanQuery)) {
      if (pickedKeys.length >= 2) break;
      if (!pickedKeys.add(e.key)) continue;
      final sliced = sliceReferenceText(e.value, cleanQuery, 380, title: e.key);
      if (sliced.isNotEmpty) {
        sections.add('【语法规范 · ${e.key}】\n$sliced');
      }
    }
  }

  // 2) 内置 33 篇写作指南（按文体与信号词匹配最贴近的一篇）
  if (writingDoc != null && writingDoc.pages.isNotEmpty) {
    final snippet =
        cleanQuery.length > 160 ? cleanQuery.substring(0, 160) : cleanQuery;
    final guide = _matchWritingGuideExcerpt(
      writingDoc,
      genreHint: genreHint,
      extraSignals: extraSignals,
      querySnippet: snippet,
    );
    if (guide.isNotEmpty) {
      sections.add(guide);
    }
  }

  if (sections.isEmpty) return '';
  final joined = sections.join('\n\n');
  if (joined.length <= maxChars) return joined;
  return '${joined.substring(0, maxChars - 1)}…';
}

String _matchWritingGuideExcerpt(
  GDoc doc, {
  String? genreHint,
  List<String> extraSignals = const [],
  String querySnippet = '',
}) {
  final tokens = <String>{
    for (final raw in [
      if (genreHint != null) genreHint,
      ...extraSignals,
      ...querySnippet.split(RegExp(r'\s+')).take(10),
    ])
      ...raw
          .toLowerCase()
          .split(RegExp(r'[\s,，、/·（）()]+'))
          .where((t) => t.length >= 2),
  };
  if (tokens.isEmpty) return '';

  GPage? bestPage;
  var bestScore = 0;
  for (final p in doc.pages) {
    final hay = '${p.title} ${p.titleId} ${p.summary} ${p.aliases.join(' ')}'
        .toLowerCase();
    var score = 0;
    for (final t in tokens) {
      if (hay.contains(t)) {
        score += p.title.toLowerCase().contains(t) ? 3 : 1;
      }
    }
    if (score > bestScore) {
      bestScore = score;
      bestPage = p;
    }
  }
  if (bestPage == null || bestScore <= 0) return '';

  final lines = <String>[];
  if (bestPage.summary.trim().isNotEmpty) {
    lines.add(bestPage.summary.trim());
  }
  for (final b in bestPage.blocks) {
    if (lines.join('\n').length >= 320) break;
    switch (b) {
      case GLeadBlock(:final text) || GTextBlock(:final text):
        if (text.trim().isNotEmpty) lines.add(text.trim());
      case GStepsBlock(:final items) || GPitBlock(:final items):
        for (final it in items.take(3)) {
          if (it.trim().isNotEmpty) lines.add('· ${it.trim()}');
        }
      case GExBlock(:final items):
        for (final ex in items.take(1)) {
          if (ex.plain.trim().isNotEmpty) {
            lines.add('例：${ex.plain.trim()}');
          }
        }
      default:
        break;
    }
  }
  final body = sanitizeReferenceText(lines.join('\n')).trim();
  if (body.isEmpty) return '';
  final clipped = body.length > 340 ? '${body.substring(0, 339)}…' : body;
  return '【写作指南 · ${bestPage.title}】\n$clipped';
}
