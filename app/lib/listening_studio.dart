/// 分级听力与听写工坊核心引擎（BIPA 1–6 真人精听 + BIPA 1–7 AI 自由练习，纯 Dart · 零新依赖）。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import 'translation_studio.dart'
    show
        EydIssue,
        TranslationDiffSeg,
        chrfPlusPlus,
        detectStemVoiceHints,
        kBipaStagesFull,
        runEydVDiagnostics,
        wordLevelLcsDiff;

enum ListeningMode { comprehension, cloze, dictation }

class ListeningItem {
  final String id;
  final int stage; // 1..6 (BIPA 1..6)
  final String topic;
  final String idText;
  final String zh;
  final List<String> distractorsZh;
  final String clozeWord;
  final String audioAsset;
  final double durationSec;
  final String speakerGender;
  final String source;
  final String license;
  final String attribution;
  final String grammarNote;

  const ListeningItem({
    required this.id,
    required this.stage,
    required this.topic,
    required this.idText,
    required this.zh,
    required this.distractorsZh,
    required this.clozeWord,
    required this.audioAsset,
    required this.durationSec,
    this.speakerGender = 'unknown',
    this.source = '',
    this.license = '',
    this.attribution = '',
    this.grammarNote = '',
  });

  factory ListeningItem.fromJson(Map<String, dynamic> j) {
    return ListeningItem(
      id: (j['id'] ?? '').toString(),
      stage: ((j['stage'] as num?)?.toInt() ?? 1).clamp(1, 6),
      topic: (j['topic'] ?? '精听训练').toString(),
      idText: (j['idText'] ?? '').toString(),
      zh: (j['zh'] ?? '').toString(),
      distractorsZh: ((j['distractorsZh'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      clozeWord: (j['clozeWord'] ?? '').toString(),
      audioAsset: (j['audioAsset'] ?? '').toString(),
      durationSec: ((j['durationSec'] as num?)?.toDouble() ?? 0.0),
      speakerGender: (j['speakerGender'] ?? 'unknown').toString(),
      source: (j['source'] ?? '').toString(),
      license: (j['license'] ?? '').toString(),
      attribution: (j['attribution'] ?? '').toString(),
      grammarNote: (j['grammarNote'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'stage': stage,
        'topic': topic,
        'idText': idText,
        'zh': zh,
        'distractorsZh': distractorsZh,
        'clozeWord': clozeWord,
        'audioAsset': audioAsset,
        'durationSec': durationSec,
        'speakerGender': speakerGender,
        'source': source,
        'license': license,
        'attribution': attribution,
        'grammarNote': grammarNote,
      };
}

/// 从资源包加载 BIPA 1–6 真人精听题库；禁用缓存以便测试缺失资源时可捕获异常。
Future<List<ListeningItem>> loadListeningBank() async {
  try {
    final raw = await rootBundle.loadString(
      'assets/data/listening_bank.json',
      cache: false,
    );
    return parseListeningBankJson(raw);
  } catch (_) {
    return const [];
  }
}

List<ListeningItem> parseListeningBankJson(String raw) {
  final obj = jsonDecode(raw);
  final List<dynamic> list = obj is Map ? (obj['items'] as List? ?? const []) : (obj as List);
  return list
      .whereType<Map>()
      .map((m) => ListeningItem.fromJson(Map<String, dynamic>.from(m)))
      .where((e) => e.id.isNotEmpty && e.idText.isNotEmpty && e.zh.isNotEmpty)
      .toList();
}

/// 基于题目 ID 确定性打乱 4 个中文选项（1 正解 + 3 干扰），返回选项与正解下标。
({List<String> options, int correctIndex}) shuffledListeningOptions(
    ListeningItem item) {
  final tagged = <(String text, bool isCorrect)>[
    (item.zh, true),
    for (final d in item.distractorsZh.take(3)) (d, false),
  ];
  var h = 2166136261;
  for (final code in item.id.codeUnits) {
    h ^= code;
    h = (h * 16777619) & 0x7fffffff;
  }
  final rng = math.Random(h);
  for (var i = tagged.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = tagged[i];
    tagged[i] = tagged[j];
    tagged[j] = tmp;
  }
  final options = [for (final t in tagged) t.$1];
  final correctIndex = tagged.indexWhere((t) => t.$2);
  return (options: options, correctIndex: correctIndex);
}

String buildClozeSentence(ListeningItem item) {
  final word = item.clozeWord.trim();
  if (word.isEmpty) return item.idText;
  final re = RegExp('\\b${RegExp.escape(word)}\\b', caseSensitive: false);
  if (re.hasMatch(item.idText)) {
    return item.idText.replaceFirst(re, '_____');
  }
  return item.idText;
}

class ListeningClozeResult {
  final bool correct;
  final String expected;
  final String userAnswer;
  final List<EydIssue> eydIssues;

  const ListeningClozeResult({
    required this.correct,
    required this.expected,
    required this.userAnswer,
    this.eydIssues = const [],
  });
}

ListeningClozeResult evaluateListeningCloze(
    ListeningItem item, String userAnswer) {
  final cleanUser =
      userAnswer.trim().toLowerCase().replaceAll(RegExp(r'[.,!?;:"\x27()]'), '');
  final cleanRef = item.clozeWord
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[.,!?;:"\x27()]'), '');
  final eyd = runEydVDiagnostics(userAnswer);
  return ListeningClozeResult(
    correct: cleanUser.isNotEmpty && cleanUser == cleanRef,
    expected: item.clozeWord,
    userAnswer: userAnswer.trim(),
    eydIssues: eyd,
  );
}

class ListeningDictationReport {
  final double chrfScore;
  final List<TranslationDiffSeg> diffs;
  final List<EydIssue> eydIssues;
  final List<String> stemVoiceHints;
  final bool polarityMismatch;
  final List<String> formatHints;

  const ListeningDictationReport({
    required this.chrfScore,
    required this.diffs,
    this.eydIssues = const [],
    this.stemVoiceHints = const [],
    this.polarityMismatch = false,
    this.formatHints = const [],
  });
}

const Set<String> _kListenIdNegators = {
  'tidak', 'bukan', 'belum', 'jangan', 'tanpa', 'tak', 'nggak', 'gak', 'enggak',
};

bool _hasIdNegation(String text) {
  final norm = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  return norm.any(_kListenIdNegators.contains);
}

ListeningDictationReport evaluateListeningDictation(
  ListeningItem item,
  String userText,
) {
  var score = chrfPlusPlus(userText, item.idText);
  final eyd = runEydVDiagnostics(userText);
  if (eyd.isNotEmpty) {
    final penalty = math.min(18.0, eyd.length * 6.0);
    score = math.max(0.0, score - penalty);
  }

  final formatHints = <String>[];
  final uTrim = userText.trim();
  final rTrim = item.idText.trim();
  var formatPenalty = 0.0;
  if (uTrim.isNotEmpty && rTrim.isNotEmpty) {
    if (RegExp(r'^[A-ZÀ-Ÿ]').hasMatch(rTrim) &&
        RegExp(r'^[a-zà-ÿ]').hasMatch(uTrim)) {
      formatHints.add('句首字母请大写');
      formatPenalty += 2.0;
    }
    final rEnd = rTrim[rTrim.length - 1];
    if ((rEnd == '.' || rEnd == '?' || rEnd == '!') &&
        !RegExp(r'[.?!]$').hasMatch(uTrim)) {
      formatHints.add('句末建议补全标点（$rEnd）');
      formatPenalty += 2.0;
    }
  }
  if (formatPenalty > 0) {
    score = math.max(0.0, score - math.min(4.0, formatPenalty));
  }

  final polarityMismatch =
      _hasIdNegation(item.idText) != _hasIdNegation(userText);
  if (polarityMismatch) {
    score = math.min(score, 45.0);
  }

  final diffs = wordLevelLcsDiff(userText, item.idText, isChinese: false);
  final stemHints = detectStemVoiceHints(userText, item.idText);
  return ListeningDictationReport(
    chrfScore: score,
    diffs: diffs,
    eydIssues: eyd,
    stemVoiceHints: stemHints,
    polarityMismatch: polarityMismatch,
    formatHints: formatHints,
  );
}

/// 听力工坊 FSRS 间隔复习与错题进度（随备份包 `listening_progress_v1` 持久化）。
class ListeningProgress {
  static const List<int> _dayIntervals = [3, 7, 18, 45];

  final Set<String> doneIds;
  final Set<String> wrongIds;
  final Map<String, int> nextReviewMs;
  final Map<String, int> masteryReps;

  const ListeningProgress({
    this.doneIds = const {},
    this.wrongIds = const {},
    this.nextReviewMs = const {},
    this.masteryReps = const {},
  });

  bool isDueReview(String itemId, int nowMs) {
    final due = nextReviewMs[itemId];
    return due != null && due <= nowMs;
  }

  int dueReviewCount(Iterable<String> candidateIds, int nowMs) {
    var count = 0;
    for (final id in candidateIds) {
      if (isDueReview(id, nowMs)) count++;
    }
    return count;
  }

  ListeningProgress recordResult(
    String itemId, {
    required bool mastered,
    int? nowMs,
  }) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    const dayMs = 86400000;
    final nextDone = {...doneIds};
    final nextWrong = {...wrongIds};
    final nextDue = {...nextReviewMs};
    final nextReps = {...masteryReps};

    if (mastered) {
      nextDone.add(itemId);
      nextWrong.remove(itemId);
      final reps = (nextReps[itemId] ?? 0) + 1;
      nextReps[itemId] = reps;
      final days = _dayIntervals[math.min(reps - 1, _dayIntervals.length - 1)];
      nextDue[itemId] = now + days * dayMs;
    } else {
      nextWrong.add(itemId);
      nextReps[itemId] = 0;
      nextDue[itemId] = now + dayMs;
    }

    return ListeningProgress(
      doneIds: nextDone,
      wrongIds: nextWrong,
      nextReviewMs: nextDue,
      masteryReps: nextReps,
    );
  }

  String toJsonString() => jsonEncode({
        'done': doneIds.toList(),
        'wrong': wrongIds.toList(),
        'nextReviewMs': nextReviewMs,
        'masteryReps': masteryReps,
      });

  factory ListeningProgress.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const ListeningProgress();
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map) return const ListeningProgress();
      Set<String> readSet(String k) => {
            for (final v in (obj[k] as List? ?? const []))
              if (v != null && v.toString().isNotEmpty) v.toString(),
          };
      Map<String, int> readIntMap(String k) {
        final rawMap = obj[k];
        if (rawMap is! Map) return const {};
        return {
          for (final e in rawMap.entries)
            if (e.value is num) e.key.toString(): (e.value as num).toInt(),
        };
      }

      return ListeningProgress(
        doneIds: readSet('done'),
        wrongIds: readSet('wrong'),
        nextReviewMs: readIntMap('nextReviewMs'),
        masteryReps: readIntMap('masteryReps'),
      );
    } catch (_) {
      return const ListeningProgress();
    }
  }
}

class FreeListeningQuestion {
  final String promptZh;
  final List<String> optionsZh;
  final int correctIndex;
  final String explanationZh;

  const FreeListeningQuestion({
    required this.promptZh,
    required this.optionsZh,
    required this.correctIndex,
    this.explanationZh = '',
  });
}

class FreeListeningSession {
  final int bipaStage;
  final String topic;
  final String title;
  final String idPassage;
  final String zhTranslation;
  final List<String> vocabNotes;
  final List<FreeListeningQuestion> questions;

  const FreeListeningSession({
    required this.bipaStage,
    required this.topic,
    required this.title,
    required this.idPassage,
    required this.zhTranslation,
    this.vocabNotes = const [],
    this.questions = const [],
  });
}

String buildFreeListeningPrompt({
  required int bipaStage,
  required String topic,
  List<String> learnedWords = const [],
}) {
  final st = kBipaStagesFull.firstWhere(
    (s) => s.number == bipaStage,
    orElse: () => kBipaStagesFull.first,
  );
  final wordCountHint = switch (bipaStage) {
    1 => '30–45 词（2–3 句简单日常对话或独白）',
    2 => '45–65 词（3–4 句日常场景短文）',
    3 => '65–90 词（4–5 句完整情境叙述）',
    4 => '90–120 词（正式书面语或新闻短讯）',
    5 => '110–150 词（职场/社会议题评论）',
    6 => '130–180 词（深度新闻或学术述评）',
    _ => '180–240 词（学术讲座、政策演说或深度评论）',
  };
  final vocabLine = learnedWords.isEmpty
      ? ''
      : '请尽量自然融入以下用户已学词汇中的 3–5 个：${learnedWords.take(12).join("、")}。\n';
  return '''你是印尼语 BIPA 1–7 听力命题专家。请严格遵循 EYD V 拼写规范，生成一段全新的印尼语听力素材及 3 道中文理解选择题。
- 难度等级：${st.bipaCode}（CEFR ${st.cefr} · ${st.title}）
- 场景主题：$topic
- 篇幅要求：$wordCountHint
$vocabLine
请仅输出一个合法 JSON 对象（不要加多余解释），其中 3 道选择题的 correctIndex 请在 0–3 之间合理分布（避免全为 0），且 4 个选项互斥、无重复，字段如下：
{
  "title": "简短中文标题（6-14字）",
  "idPassage": "完整的印尼语听力正文（纯印尼语，不含中文括号注释）",
  "zhTranslation": "自然准确的全文中文翻译",
  "vocabNotes": ["核心词/搭配1：中文解释", "核心词/搭配2：中文解释", "核心词/搭配3：中文解释"],
  "questions": [
    {
      "promptZh": "中文听力理解题干",
      "optionsZh": ["选项A", "选项B", "选项C", "选项D"],
      "correctIndex": 0,
      "explanationZh": "一句话解析"
    }
  ]
}''';
}

FreeListeningSession? parseFreeListeningResponse(
  String raw, {
  required int bipaStage,
  required String topic,
}) {
  var cleaned = raw.trim();
  cleaned = cleaned.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
  cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
  final start = cleaned.indexOf('{');
  final end = cleaned.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  try {
    final obj = jsonDecode(cleaned.substring(start, end + 1));
    if (obj is! Map) return null;
    final idPassage = (obj['idPassage'] ?? '').toString().trim();
    final zhTranslation = (obj['zhTranslation'] ?? '').toString().trim();
    if (idPassage.isEmpty) return null;

    final qs = <FreeListeningQuestion>[];
    for (final q in (obj['questions'] as List? ?? const [])) {
      if (q is! Map) continue;
      final promptZh = (q['promptZh'] ?? '').toString().trim();
      if (promptZh.isEmpty) continue;
      final seenOpts = <String>{};
      final opts = <String>[];
      for (final e in ((q['optionsZh'] as List?) ?? const [])) {
        final s = e.toString().trim();
        if (s.isNotEmpty && seenOpts.add(s)) {
          opts.add(s);
        }
      }
      if (opts.length < 2) continue;
      final idx = ((q['correctIndex'] as num?)?.toInt() ?? 0)
          .clamp(0, opts.length - 1);
      qs.add(FreeListeningQuestion(
        promptZh: promptZh,
        optionsZh: opts,
        correctIndex: idx,
        explanationZh: (q['explanationZh'] ?? '').toString().trim(),
      ));
    }
    if (qs.isEmpty) return null;

    return FreeListeningSession(
      bipaStage: bipaStage,
      topic: topic,
      title: (obj['title'] ?? '$topic · BIPA $bipaStage').toString().trim(),
      idPassage: idPassage,
      zhTranslation: zhTranslation,
      vocabNotes: ((obj['vocabNotes'] as List?) ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      questions: qs,
    );
  } catch (_) {
    return null;
  }
}
