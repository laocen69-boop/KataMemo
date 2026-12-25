/// 中印双向翻译训练引擎（纯 Dart · 零新依赖 · Android + Web 通用）。
///
/// 离线引擎融合 5 个核心能力：
/// 1. chrF++（Popović, 2017）+ 同义等价归一化：多参考比对，降低合法改写误杀。
/// 2. 词级/字级 LCS Diff：离线标出用户译文与参考译文的删/增差异。
/// 3. EYD V & 汉印偏误规则引擎：离线拦截附着词分写、di/ke 混淆、非标词、冗余连词等硬伤。
/// 4. Sastrawi 风格词干/语态比对：基于 `indoMorphParses` 识别「词根命中但词缀/语态不同」。
/// 5. Krashen `i+1` 可理解输入排序：按真实 SRS 已学词库为双语例句排优。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'indo_morph.dart';
import 'models.dart';

part 'translation_bank.dart';
part 'translation_bank_ext.dart';

enum TranslateDirection { zh2id, id2zh }

enum TranslateLevel { beginner, intermediate, advanced, passage }

enum TranslateSource { curated, learned, custom }

class TranslationItem {
  final String id;
  final TranslateLevel level;
  final String topic;
  final String targetRegister; // formal | casual | neutral
  final String zh;
  final List<String> zhAlts;
  final String idFormal;
  final String idCasual;
  final List<String> idAlts;
  final List<String> hints;
  final List<String> keyTokensId;
  final List<String> keyTokensZh;
  final List<String> chunks;
  final String grammarPoint;
  final String? sourceWordId;

  const TranslationItem({
    required this.id,
    required this.level,
    required this.topic,
    this.targetRegister = 'formal',
    required this.zh,
    this.zhAlts = const [],
    required this.idFormal,
    this.idCasual = '',
    this.idAlts = const [],
    this.hints = const [],
    List<String>? keyTokensId,
    List<String> keyTokens = const [],
    this.keyTokensZh = const [],
    this.chunks = const [],
    this.grammarPoint = '',
    this.sourceWordId,
  }) : keyTokensId = keyTokensId ?? keyTokens;

  List<String> get keyTokens => keyTokensId;
}

class TranslationStage {
  final int number;
  final String bipaCode;
  final String cefr;
  final String title;
  final String goal;

  const TranslationStage({
    required this.number,
    required this.bipaCode,
    required this.cefr,
    required this.title,
    required this.goal,
  });
}

/// 依据印尼教育部《Permendikbud No. 27/2017》SKL BIPA 1–6 × CEFR A1–C2 分阶标准。
const List<TranslationStage> kBipaStages = [
  TranslationStage(
    number: 1,
    bipaCode: 'BIPA 1',
    cefr: 'A1',
    title: '生存基础',
    goal: '自我介绍、点餐问路与日常具体需求，掌握基础语序与 di/ke 分写。',
  ),
  TranslationStage(
    number: 2,
    bipaCode: 'BIPA 2',
    cefr: 'A2',
    title: '日常拓展',
    goal: '描述熟悉环境与生活事务，熟练使用附着词连写、简单请求与被动式。',
  ),
  TranslationStage(
    number: 3,
    bipaCode: 'BIPA 3',
    cefr: 'B1',
    title: '校园职场',
    goal: '连贯表达经历、计划与观点，攻克第一/二人称被动与让步因果连词。',
  ),
  TranslationStage(
    number: 4,
    bipaCode: 'BIPA 4',
    cefr: 'B2',
    title: '专业沟通',
    goal: '汇报事件观察与跨文化职场交际，精准区分 meN-/di- 词缀与规范词形。',
  ),
  TranslationStage(
    number: 5,
    bipaCode: 'BIPA 5',
    cefr: 'C1',
    title: '商务实务',
    goal: '精准处理合同、贸易、合规等复杂长句，稳定输出标准书面语（baku）。',
  ),
  TranslationStage(
    number: 6,
    bipaCode: 'BIPA 6',
    cefr: 'C1–C2',
    title: '语篇精译',
    goal: '驾驭 2–3 句连贯语篇的回指衔接（tersebut / oleh karena itu / padahal）。',
  ),
];

/// 含 BIPA 7 的完整七级（Permendikbud No. 27/2017 规定 BIPA 1–7）。翻译题库目前仅覆盖 1–6，故 kBipaStages 保持 6 级。
const List<TranslationStage> kBipaStagesFull = [
  ...kBipaStages,
  TranslationStage(
    number: 7,
    bipaCode: 'BIPA 7',
    cefr: 'C2',
    title: '专业精通',
    goal: '起草政策建议、学术论文与法律条款等高阶文本，语域精准、规范零失误。',
  ),
];

int stageNumberOfItem(TranslationItem item) {
  final id = item.id;
  if (id.startsWith('tr-beg-')) {
    final n = int.tryParse(id.substring(7)) ?? 1;
    return n <= 35 ? 1 : 2;
  }
  if (id.startsWith('tr-mid-')) {
    final n = int.tryParse(id.substring(7)) ?? 1;
    return n <= 35 ? 3 : 4;
  }
  if (id.startsWith('tr-adv-')) return 5;
  if (id.startsWith('tr-pas-')) return 6;
  return switch (item.level) {
    TranslateLevel.beginner => 1,
    TranslateLevel.intermediate => 3,
    TranslateLevel.advanced => 5,
    TranslateLevel.passage => 6,
  };
}

List<TranslationItem> itemsInBipaStage(int stageNumber) => [
      for (final item in kCuratedTranslations)
        if (stageNumberOfItem(item) == stageNumber) item,
    ];

/// 确定性打乱词块脚手架顺序（同一题每次顺序稳定，且绝不等于原答案顺序）。
List<String> shuffledChunksFor(TranslationItem item) {
  final chunks = item.chunks;
  if (chunks.length <= 1) return chunks;
  final out = [...chunks];
  final rng =
      math.Random(item.id.codeUnits.fold<int>(17, (a, b) => a * 31 + b));
  for (var i = out.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = out[i];
    out[i] = out[j];
    out[j] = tmp;
  }
  var same = true;
  for (var i = 0; i < out.length; i++) {
    if (out[i] != chunks[i]) {
      same = false;
      break;
    }
  }
  if (same) {
    final tmp = out[0];
    out[0] = out[1];
    out[1] = tmp;
  }
  return out;
}

class TranslationDiffSeg {
  final String type; // keep | del | add
  final String text;

  const TranslationDiffSeg({required this.type, required this.text});
}

class EydIssue {
  final String rule;
  final String matched;
  final String suggestion;
  final String explanation;

  const EydIssue({
    required this.rule,
    required this.matched,
    required this.suggestion,
    required this.explanation,
  });
}

class MqmIssue {
  final String category; // 准确 | 漏译 | 词缀语法 | 语态 | 语域 | EYD拼写 | 地道度
  final String severity; // major | minor
  final String span;
  final String fix;
  final String reason;

  const MqmIssue({
    required this.category,
    required this.severity,
    required this.span,
    required this.fix,
    required this.reason,
  });
}

class OfflineTranslationReport {
  final double chrfScore;
  final List<TranslationDiffSeg> diffs;
  final List<String> hitTokens;
  final List<String> missedTokens;
  final List<EydIssue> eydIssues;
  final List<String> stemVoiceHints;
  final bool matchedCasual;
  final bool polarityMismatch;
  final String? registerWarning;
  final String comparedRef;

  const OfflineTranslationReport({
    required this.chrfScore,
    required this.diffs,
    required this.hitTokens,
    required this.missedTokens,
    this.eydIssues = const [],
    required this.stemVoiceHints,
    required this.matchedCasual,
    this.polarityMismatch = false,
    this.registerWarning,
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
  final List<MqmIssue> mqmIssues;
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
    this.mqmIssues = const [],
    required this.notes,
    required this.nativeTip,
  });
}

class TranslationAttempt {
  final int ts;
  final String userText;
  final int score;
  final bool isAi;

  const TranslationAttempt({
    required this.ts,
    required this.userText,
    required this.score,
    this.isAi = false,
  });

  Map<String, Object?> toJson() => {
        'ts': ts,
        'text': userText,
        'score': score,
        'ai': isAi,
      };

  factory TranslationAttempt.fromJson(Map obj) => TranslationAttempt(
        ts: (obj['ts'] as num?)?.toInt() ?? 0,
        userText: (obj['text'] as String? ?? '').trim(),
        score: ((obj['score'] as num?)?.toInt() ?? 0).clamp(0, 100),
        isAi: obj['ai'] == true,
      );
}

class TranslationProgress {
  final Set<String> doneZh2Id;
  final Set<String> doneId2Zh;
  final Set<String> wrongZh2Id;
  final Set<String> wrongId2Zh;
  final Map<String, int> nextReviewAt; // key: "zh2id:<id>" or "id2zh:<id>" -> epochMs
  final Map<String, int> wrongStreak; // key: "zh2id:<id>" -> consecutive wrong marks
  final Map<String, int> masteryReps; // key: "zh2id:<id>" -> consecutive mastered marks
  final Map<String, List<TranslationAttempt>> history; // max 3 per key
  final int zh2idCount;
  final int id2zhCount;

  const TranslationProgress({
    this.doneZh2Id = const {},
    this.doneId2Zh = const {},
    this.wrongZh2Id = const {},
    this.wrongId2Zh = const {},
    this.nextReviewAt = const {},
    this.wrongStreak = const {},
    this.masteryReps = const {},
    this.history = const {},
    this.zh2idCount = 0,
    this.id2zhCount = 0,
  });

  /// 兼容旧字段视图（合并双向已掌握/错题）。
  Set<String> get done => {...doneZh2Id, ...doneId2Zh};
  Set<String> get wrong => {...wrongZh2Id, ...wrongId2Zh};

  Set<String> doneFor(TranslateDirection dir) =>
      dir == TranslateDirection.zh2id ? doneZh2Id : doneId2Zh;

  Set<String> wrongFor(TranslateDirection dir) =>
      dir == TranslateDirection.zh2id ? wrongZh2Id : wrongId2Zh;

  static String attemptKey(TranslateDirection dir, String itemId) =>
      '${dir == TranslateDirection.zh2id ? 'zh2id' : 'id2zh'}:$itemId';

  List<TranslationAttempt> attemptsFor(TranslateDirection dir, String itemId) =>
      history[attemptKey(dir, itemId)] ?? const [];

  bool isDueWrong(TranslateDirection dir, String itemId, int nowMs) {
    if (!wrongFor(dir).contains(itemId)) return false;
    final due = nextReviewAt[attemptKey(dir, itemId)] ?? 0;
    return due <= nowMs;
  }

  /// 间隔复习到期判定：包含错题以及达到遗忘曲线复习点的已掌握题。
  bool isDueReview(TranslateDirection dir, String itemId, int nowMs) {
    if (wrongFor(dir).contains(itemId)) return true;
    if (!doneFor(dir).contains(itemId)) return false;
    final due = nextReviewAt[attemptKey(dir, itemId)] ?? 0;
    return due > 0 && due <= nowMs;
  }

  int dueReviewCount(
    TranslateDirection dir,
    Iterable<String> candidateIds,
    int nowMs,
  ) {
    var count = 0;
    for (final id in candidateIds) {
      if (isDueReview(dir, id, nowMs)) count++;
    }
    return count;
  }

  TranslationProgress recordResult(
    TranslateDirection dir,
    String itemId, {
    required bool mastered,
    String? userText,
    int? score,
    bool isAi = false,
    int? nowMs,
  }) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final key = attemptKey(dir, itemId);
    final nextDoneZ = {...doneZh2Id};
    final nextDoneI = {...doneId2Zh};
    final nextWrongZ = {...wrongZh2Id};
    final nextWrongI = {...wrongId2Zh};
    final nextDue = {...nextReviewAt};
    final nextStreak = {...wrongStreak};
    final nextReps = {...masteryReps};

    if (mastered) {
      if (dir == TranslateDirection.zh2id) {
        nextDoneZ.add(itemId);
        nextWrongZ.remove(itemId);
      } else {
        nextDoneI.add(itemId);
        nextWrongI.remove(itemId);
      }
      nextStreak.remove(key);
      final r = (nextReps[key] ?? 0) + 1;
      nextReps[key] = r;
      // 间隔巩固曲线：第1次 3天 → 7天 → 18天 → 45天
      final days = r == 1 ? 3 : (r == 2 ? 7 : (r == 3 ? 18 : 45));
      nextDue[key] = now + days * 86400000;
    } else {
      if (dir == TranslateDirection.zh2id) {
        nextWrongZ.add(itemId);
        nextDoneZ.remove(itemId);
      } else {
        nextWrongI.add(itemId);
        nextDoneI.remove(itemId);
      }
      nextReps[key] = 0;
      final s = (nextStreak[key] ?? 0) + 1;
      nextStreak[key] = s;
      final days = s <= 1 ? 1 : (s == 2 ? 3 : 7);
      nextDue[key] = now + days * 86400000;
    }

    final nextHist = <String, List<TranslationAttempt>>{
      for (final e in history.entries) e.key: [...e.value],
    };
    final trimmed = (userText ?? '').trim();
    if (trimmed.isNotEmpty) {
      final list = nextHist.putIfAbsent(key, () => []);
      list.insert(
        0,
        TranslationAttempt(
          ts: now,
          userText: trimmed,
          score: (score ?? (mastered ? 85 : 50)).clamp(0, 100),
          isAi: isAi,
        ),
      );
      if (list.length > 3) list.removeRange(3, list.length);
    }

    return TranslationProgress(
      doneZh2Id: nextDoneZ,
      doneId2Zh: nextDoneI,
      wrongZh2Id: nextWrongZ,
      wrongId2Zh: nextWrongI,
      nextReviewAt: nextDue,
      wrongStreak: nextStreak,
      masteryReps: nextReps,
      history: nextHist,
      zh2idCount:
          dir == TranslateDirection.zh2id ? zh2idCount + 1 : zh2idCount,
      id2zhCount:
          dir == TranslateDirection.id2zh ? id2zhCount + 1 : id2zhCount,
    );
  }

  String toJsonString() => jsonEncode({
        'done_zh2id': doneZh2Id.toList()..sort(),
        'done_id2zh': doneId2Zh.toList()..sort(),
        'wrong_zh2id': wrongZh2Id.toList()..sort(),
        'wrong_id2zh': wrongId2Zh.toList()..sort(),
        'next_review': nextReviewAt,
        'wrong_streak': wrongStreak,
        'mastery_reps': masteryReps,
        'history': {
          for (final e in history.entries)
            e.key: [for (final a in e.value) a.toJson()],
        },
        'stats': {'zh2id': zh2idCount, 'id2zh': id2zhCount},
      });

  factory TranslationProgress.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const TranslationProgress();
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map) return const TranslationProgress();

      Set<String> readSet(String k) => {
            if (obj[k] is List)
              for (final x in obj[k] as List) x.toString(),
          };

      var dz = readSet('done_zh2id');
      var di = readSet('done_id2zh');
      var wz = readSet('wrong_zh2id');
      var wi = readSet('wrong_id2zh');

      // 兼容旧版未分方向存储（迁入 zh2id，避免重复计数串台）
      if (dz.isEmpty && di.isEmpty && obj['done'] is List) {
        dz = readSet('done');
      }
      if (wz.isEmpty && wi.isEmpty && obj['wrong'] is List) {
        wz = readSet('wrong');
      }

      final nextDue = <String, int>{};
      if (obj['next_review'] is Map) {
        for (final e in (obj['next_review'] as Map).entries) {
          if (e.value is num) nextDue[e.key.toString()] = (e.value as num).toInt();
        }
      }
      final nextStreak = <String, int>{};
      if (obj['wrong_streak'] is Map) {
        for (final e in (obj['wrong_streak'] as Map).entries) {
          if (e.value is num) nextStreak[e.key.toString()] = (e.value as num).toInt();
        }
      }
      final nextReps = <String, int>{};
      if (obj['mastery_reps'] is Map) {
        for (final e in (obj['mastery_reps'] as Map).entries) {
          if (e.value is num) nextReps[e.key.toString()] = (e.value as num).toInt();
        }
      }
      final hist = <String, List<TranslationAttempt>>{};
      if (obj['history'] is Map) {
        for (final e in (obj['history'] as Map).entries) {
          if (e.value is List) {
            hist[e.key.toString()] = [
              for (final item in (e.value as List))
                if (item is Map) TranslationAttempt.fromJson(item),
            ];
          }
        }
      }
      final stats = obj['stats'];
      final z2i = stats is Map ? ((stats['zh2id'] as num?)?.toInt() ?? 0) : 0;
      final i2z = stats is Map ? ((stats['id2zh'] as num?)?.toInt() ?? 0) : 0;
      return TranslationProgress(
        doneZh2Id: dz,
        doneId2Zh: di,
        wrongZh2Id: wz,
        wrongId2Zh: wi,
        nextReviewAt: nextDue,
        wrongStreak: nextStreak,
        masteryReps: nextReps,
        history: hist,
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
  final charF = _ngramFScore(
      hChars, rChars, math.min(charN, math.min(hChars.length, rChars.length)), beta);

  final hasSpaces = hNorm.contains(' ') || rNorm.contains(' ');
  final hWords = _tokenizeWords(hNorm, isChinese: !hasSpaces);
  final rWords = _tokenizeWords(rNorm, isChinese: !hasSpaces);
  final wordF = _ngramFScore(
      hWords, rWords, math.min(wordN, math.min(hWords.length, rWords.length)), beta);

  final combined = ((charF * charN) + (wordF * wordN)) / (charN + wordN);
  return (combined * 100.0).clamp(0.0, 100.0);
}

// 常见同义词等价组（用于减少合法同义改写的离线误杀）
const Map<String, String> _kIdSynonymMap = {
  'mau': 'ingin',
  'pengen': 'ingin',
  'hendak': 'ingin',
  'bisa': 'dapat',
  'mampu': 'dapat',
  'sanggup': 'dapat',
  'nggak': 'tidak',
  'gak': 'tidak',
  'tak': 'tidak',
  'enggak': 'tidak',
  'tiap': 'setiap',
  'semua': 'seluruh',
  'bikin': 'membuat',
  'buat': 'untuk',
  'supaya': 'agar',
  'biar': 'agar',
  'karena': 'sebab',
  'lantaran': 'sebab',
  'meski': 'meskipun',
  'walau': 'meskipun',
  'walaupun': 'meskipun',
  'kendati': 'meskipun',
  'tapi': 'tetapi',
  'namun': 'tetapi',
  'kalau': 'apabila',
  'jika': 'apabila',
  'bila': 'apabila',
  'udah': 'sudah',
  'telah': 'sudah',
  'lagi': 'sedang',
  'masih': 'tetap',
  'banget': 'sangat',
  'amat': 'sangat',
  'sekali': 'sangat',
  'cuma': 'hanya',
  'saja': 'hanya',
  'sama': 'dengan',
  'pakai': 'menggunakan',
  'gunakan': 'menggunakan',
  'memakai': 'menggunakan',
  'hp': 'ponsel',
  'telepon': 'ponsel',
  'kantor': 'perusahaan',
  'pekan': 'minggu',
  'ongkos': 'biaya',
  'tarif': 'biaya',
  'cek': 'periksa',
  'memeriksa': 'periksa',
  'kirim': 'mengirim',
  'kirimkan': 'mengirim',
  'mengirimkan': 'mengirim',
  'beli': 'membeli',
  'bawa': 'membawa',
  'cari': 'mencari',
  'lihat': 'melihat',
  'baca': 'membaca',
  'tulis': 'menulis',
  'naik': 'menaiki',
  'wajib': 'harus',
  'mesti': 'harus',
  'perlu': 'harus',
  'kayaknya': 'mungkin',
  'barangkali': 'mungkin',
  'sepertinya': 'mungkin',
  'ngomong': 'berbicara',
  'bicara': 'berbicara',
  'kasih': 'memberi',
  'berikan': 'memberi',
  'memberikan': 'memberi',
  'daring': 'online',
  'luring': 'offline',
  'berkewajiban': 'wajib',
  'tunduk': 'mematuhi',
  'hukum': 'peraturan',
  'aturan': 'peraturan',
  'lokal': 'setempat',
  'dinamika': 'kondisi',
  'menunaikan': 'menjalankan',
  'cabai': 'pedas',
  'buatkan': 'pesan',
  'maaf': 'permisi',
  'angkot': 'angkutan',
  'transportasi': 'angkutan',
  'berangkat': 'keluar',
  'ruas': 'jalan',
  'sejumlah': 'banyak',
};

const List<List<String>> _kIdPhraseReplacements = [
  ['tanpa cabai', 'tidak pedas'],
  ['harganya berapa', 'berapa harga'],
  ['berapa harganya', 'berapa harga'],
  ['pelaku usaha', 'perusahaan'],
  ['terlepas dari', 'bagaimanapun'],
  ['tunduk pada', 'mematuhi'],
  ['hukum lokal', 'peraturan setempat'],
  ['satu piring', 'sepiring'],
];

const List<List<String>> _kZhSynonymGroups = [
  ['请问', '麻烦问一下', '打扰一下'],
  ['多少钱', '什么价格', '什么价', '多少块'],
  ['非常', '很', '十分', '特别', '极其'],
  ['可以', '能够', '能', '行'],
  ['必须', '务必', '应当', '需要', '得'],
  ['但是', '不过', '可是', '然而', '却'],
  ['因为', '由于', '鉴于'],
  ['所以', '因此', '因而', '于是'],
  ['如果', '假如', '要是', '倘若'],
  ['虽然', '尽管', '哪怕'],
  ['每天', '天天', '每日'],
  ['目前', '现在', '当前', '眼下'],
  ['手机', '移动电话'],
  ['公司', '贵司', '企业', '我方', '贵方'],
  ['尽快', '抓紧', '及时', '马上'],
  ['帮忙', '帮助', '协助'],
  ['减少', '降低', '削减'],
  ['提升', '提高', '增强'],
  ['规定', '法规', '条例', '制度'],
  ['施工', '修路', '维修', '整修'],
  ['公共交通', '公交', '公车', '公共汽车'],
  ['主干道', '主要道路', '干道'],
  ['提前', '提早', '早'],
  ['出门', '出发', '动身'],
  ['建议', '最好', '推荐'],
  ['尽量', '尽可能', '优先'],
];

String _normalizeSynonyms(String text, {required bool isChinese}) {
  var norm = _normalizeForEval(text);
  if (norm.isEmpty) return norm;
  if (!isChinese) {
    for (final pair in _kIdPhraseReplacements) {
      norm = norm.replaceAll(pair[0], pair[1]);
    }
    final words = norm.split(' ');
    return [
      for (final w in words) _kIdSynonymMap[w] ?? w,
    ].join(' ');
  }
  var out = norm.replaceAll(' ', '');
  for (final group in _kZhSynonymGroups) {
    final canon = group.first;
    for (var i = 1; i < group.length; i++) {
      out = out.replaceAll(group[i], canon);
    }
  }
  return out;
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

// ---------- EYD V & 汉印偏误离线规则引擎 ----------

const Map<String, String> _kDiKeJoinedErrors = {
  'disini': 'di sini',
  'disana': 'di sana',
  'disitu': 'di situ',
  'dirumah': 'di rumah',
  'dikantor': 'di kantor',
  'dipasar': 'di pasar',
  'disekolah': 'di sekolah',
  'dikampus': 'di kampus',
  'didalam': 'di dalam',
  'diatas': 'di atas',
  'dibawah': 'di bawah',
  'diluar': 'di luar',
  'didepan': 'di depan',
  'dibelakang': 'di belakang',
  'disamping': 'di samping',
  'diantara': 'di antara',
  'dimana': 'di mana',
  'kesini': 'ke sini',
  'kesana': 'ke sana',
  'kesitu': 'ke situ',
  'kerumah': 'ke rumah',
  'kekantor': 'ke kantor',
  'kepasar': 'ke pasar',
  'kesekolah': 'ke sekolah',
  'kekampus': 'ke kampus',
  'kedalam': 'ke dalam',
  'kemana': 'ke mana',
  'darimana': 'dari mana',
  'keluar': '', // 合法动词 keluar，不报错
};

/// EYD V：助词 pun 表「也 / 甚至 / 无论」须分写（凝固连词 walaupun/meskipun/maupun 等除外）。
const Map<String, String> _kPunJoinedErrors = {
  'apapun': 'apa pun',
  'siapapun': 'siapa pun',
  'manapun': 'mana pun',
  'kapanpun': 'kapan pun',
};

const Set<String> _kPassiveSplitVerbs = {
  'baca', 'tulis', 'kirim', 'kirimkan', 'buat', 'ambil', 'pakai', 'gunakan',
  'periksa', 'tunda', 'temukan', 'jual', 'beli', 'terima', 'makan', 'minum',
  'lihat', 'dengar', 'buka', 'tutup', 'simpan', 'hapus', 'ubah', 'bayar',
  'antar', 'pesan', 'bantu', 'jelaskan', 'lakukan', 'kerjakan', 'unggah',
  'revisi', 'setujui', 'tolak', 'putuskan', 'berikan',
};

const Map<String, String> _kTidakBakuMap = {
  'antrian': 'antrean',
  'kwalitas': 'kualitas',
  'handal': 'andal',
  'resiko': 'risiko',
  'aktifitas': 'aktivitas',
  'praktek': 'praktik',
  'analisa': 'analisis',
  'sistim': 'sistem',
  'nasehat': 'nasihat',
  'ijin': 'izin',
  'jadual': 'jadwal',
  'karir': 'karier',
  'tekhnik': 'teknik',
  'merubah': 'mengubah',
  'mensukseskan': 'menyukseskan',
  'mempengaruhi': 'memengaruhi',
  'terlanjur': 'telanjur',
  'sekedar': 'sekadar',
  'silahkan': 'silakan',
  'kerjasama': 'kerja sama',
  'tanggungjawab': 'tanggung jawab',
  'terimakasih': 'terima kasih',
  'obyek': 'objek',
  'subyek': 'subjek',
  'efektifitas': 'efektivitas',
  'produktifitas': 'produktivitas',
  'kreatifitas': 'kreativitas',
  'standarisasi': 'standardisasi',
  'pondasi': 'fondasi',
  'prosentase': 'persentase',
  'metoda': 'metode',
  'kongkrit': 'konkret',
  'mengkonsumsi': 'mengonsumsi',
  'menterjemahkan': 'menerjemahkan',
  'antri': 'antre',
  'tehnik': 'teknik',
  'komplit': 'komplet',
  'apotik': 'apotek',
  'atlit': 'atlet',
  'berletak': 'terletak',
  'mentulis': 'menulis',
  'mempukul': 'memukul',
  'mengpukul': 'memukul',
  'mensapu': 'menyapu',
  'mengkirim': 'mengirim',
  'mempakai': 'memakai',
  'menterima': 'menerima',
  'mengubah': '', // 合法，仅防误报
};

/// 离线 EYD V 规范与中文母语高频偏误体检。
List<EydIssue> runEydVDiagnostics(String idText) {
  final text = idText.trim();
  if (text.isEmpty) return const [];
  final issues = <EydIssue>[];
  final seen = <String>{};

  void addIssue(String rule, String matched, String suggestion, String exp) {
    final key = '$rule|$matched';
    if (seen.add(key)) {
      issues.add(EydIssue(
        rule: rule,
        matched: matched,
        suggestion: suggestion,
        explanation: exp,
      ));
    }
  }

  // 1. 附着词（-nya / -ku / -mu / -lah / -kah / -tah）误分写（pun 除外）
  final cliticRe = RegExp(
    r'\b([A-Za-zÀ-ÿ-]+)\s+(nya|ku|mu|lah|kah|tah)\b',
    caseSensitive: false,
  );
  for (final m in cliticRe.allMatches(text)) {
    final base = m.group(1)!;
    final clitic = m.group(2)!;
    // 排除缩写或独立代词 ku 在句首等极端误判，主要抓名词/动词后的附着词
    if (clitic.toLowerCase() == 'ku' && base.length <= 2) continue;
    addIssue(
      '附着词连写',
      m.group(0)!,
      '$base${clitic.toLowerCase()}',
      'EYD V 规定附着词 -$clitic 必须与前词连写，不能加空格。',
    );
  }

  // 2. di / ke 介词误连写 & di- 被动误分写
  final splitPassiveRe = RegExp(r'\bdi\s+([A-Za-z]+)\b', caseSensitive: false);
  for (final m in splitPassiveRe.allMatches(text)) {
    final verb = m.group(1)!.toLowerCase();
    if (_kPassiveSplitVerbs.contains(verb)) {
      addIssue(
        '被动前缀 di- 连写',
        m.group(0)!,
        'di$verb',
        '此处 di 为被动前缀（可对应 meN- 主动），应连写为 di$verb。',
      );
    }
  }

  final words = text.split(RegExp(r'[\s,.;:!?()"“”]+')).where((w) => w.isNotEmpty);
  for (final rawWord in words) {
    final low = rawWord.toLowerCase();
    final diKeFix = _kDiKeJoinedErrors[low];
    if (diKeFix != null && diKeFix.isNotEmpty) {
      addIssue(
        '介词 di/ke 分写',
        rawWord,
        diKeFix,
        '表示处所/方向时 di、ke 为介词，必须与后面词分写（$diKeFix）；口语/聊天常见连写，但正式写作须分写。',
      );
    }
    final punFix = _kPunJoinedErrors[low];
    if (punFix != null) {
      addIssue(
        '助词 pun 分写',
        rawWord,
        punFix,
        'EYD V 规定 pun 表「也/甚至/无论」须分写为「$punFix」（仅 walaupun、meskipun、maupun 等固定连词连写）；口语常见连写，正式写作须分写。',
      );
    }
    final bakuFix = _kTidakBakuMap[low];
    if (bakuFix != null && bakuFix.isNotEmpty) {
      addIssue(
        'KBBI / EYD V 规范词形',
        rawWord,
        bakuFix,
        '标准书面语（baku）规范拼写为「$bakuFix」（避免使用「$rawWord」）。',
      );
    }
  }

  // 3. 中文母语者高频连词冗余与固定介词偏误
  final lower = text.toLowerCase();
  if (RegExp(r'\b(meskipun|walaupun)\b.*\b(tetapi|tapi|namun)\b').hasMatch(lower)) {
    addIssue(
      '让步连词冗余',
      'meskipun/walaupun ... tetapi/namun',
      '只保留前半句 meskipun/walaupun，删去 tetapi',
      '受中文「虽然……但是……」影响易重复；印尼语书面语两个连词不能同句连用。',
    );
  }
  if (RegExp(r'\b(karena|sebab)\b.*\b(maka)\b').hasMatch(lower)) {
    addIssue(
      '因果连词冗余',
      'karena ... maka',
      '保留 karena，删去 maka',
      '受中文「因为……所以……」影响；印尼语因果从句前有 karena 时后句不再用 maka。',
    );
  }
  if (RegExp(r'\bdekat\s+dari\b').hasMatch(lower)) {
    addIssue(
      '固定介词搭配',
      'dekat dari',
      'dekat dengan',
      '表示「离……近」固定搭配是 dekat dengan，不接 dari。',
    );
  }
  if (RegExp(r'\btergantung\s+dari\b').hasMatch(lower)) {
    addIssue(
      '固定介词搭配',
      'tergantung dari',
      'tergantung pada / bergantung pada',
      '「取决于」固定搭配 pada，不用 dari。',
    );
  }
  if (RegExp(r'\bberapa\s+uang\b').hasMatch(lower)) {
    addIssue(
      '中式直译',
      'berapa uang',
      'berapa harga',
      '询问商品价格用地道表达 berapa harga，不用逐字直译 *berapa uang。',
    );
  }
  // 4. 第一/二人称被动语序陷阱：受事提前时，体貌/情态助词须置于代词前（如 sudah saya periksa）
  const aspectSkipBefore = {
    'karena', 'bahwa', 'jika', 'apabila', 'kalau', 'yang', 'sekarang',
    'kemarin', 'besok', 'nanti', 'hari', 'pagi', 'siang', 'sore', 'malam',
    'minggu', 'pekan', 'tahun', 'bulan', 'setelah', 'sebelum', 'meskipun',
    'walaupun', 'tetapi', 'namun', 'dan', 'atau', 'sehingga', 'maka', 'jadi',
    'saat', 'ketika', 'agar', 'supaya', 'lalu', 'kemudian', 'padahal', 'di',
    'ini', 'itu', // 排除仅由 ini/itu 引导的常规主句？不，Laporan ini 正是以 ini 结尾！所以不排除 ini/itu，而是看前缀数量与动词前缀
  };
  const temporalPrefixes = {
    'hari', 'pagi', 'siang', 'sore', 'malam', 'minggu', 'pekan', 'bulan', 'tahun',
  };
  final passiveOrderRe = RegExp(
    r'\b([a-z]+)\s+(saya|aku|kami|kita|anda|kamu)\s+(sudah|telah|akan|harus|mau|ingin|sedang|belum)\s+([a-z]+)\b',
  );
  for (final m in passiveOrderRe.allMatches(lower)) {
    final prevWord = m.group(1)!;
    final pron = m.group(2)!;
    final aspect = m.group(3)!;
    final verb = m.group(4)!;
    if (aspectSkipBefore.contains(prevWord) &&
        prevWord != 'ini' &&
        prevWord != 'itu') {
      continue;
    }
    if (prevWord == 'ini' || prevWord == 'itu' || prevWord == 'depan' || prevWord == 'lalu') {
      final before = lower.substring(0, m.start).trimRight();
      final prevTok = before.split(RegExp(r'\s+')).lastOrNull ?? '';
      if (temporalPrefixes.contains(prevTok)) {
        continue;
      }
    }
    const activeOrModalVerbs = {
      'dapat', 'bisa', 'ada', 'pergi', 'datang', 'pulang', 'tidur',
      'makan', 'minum', 'tiba', 'mulai', 'selesai', 'jadi', 'mau',
      'ingin', 'harus', 'perlu', 'tahu', 'kenal', 'suka', 'cinta',
      'kerja', 'belajar', 'bekerja', 'sampai', 'duduk', 'bangun',
      'lupa', 'ingat', 'punya', 'ke', 'di',
    };
    if (verb.startsWith('me') ||
        verb.startsWith('di') ||
        verb.startsWith('ber') ||
        verb.startsWith('ter') ||
        activeOrModalVerbs.contains(verb)) {
      continue;
    }
    addIssue(
      '人称被动语序',
      '$pron $aspect $verb',
      '$aspect $pron $verb',
      '受事主语提前构成第一/二人称被动句时，体貌/情态词（$aspect）须放在施事代词（$pron）之前，即 $aspect $pron $verb。',
    );
  }

  // 5. 第一/二人称被动残留 meN- 前缀（如 *sudah saya membaca / *belum kami menyelesaikan）
  // 6. yang 关系化受事未被动化（如 *orang yang saya menemui / *rumah yang kami menyewa）
  const meSkipVerbs = {
    'menjadi', 'merasa', 'menuju', 'melalui', 'meninggal', 'menangis',
    'menari', 'menurut', 'memang', 'meskipun', 'melainkan', 'mengapa',
    'menteri', 'media', 'mesin', 'metode', 'meter', 'merah', 'mewah',
  };
  bool isTransitiveMeN(String v) {
    if (v.length < 5 || !v.startsWith('me') || meSkipVerbs.contains(v)) {
      return false;
    }
    return indoMorphParses(v).any((p) => p.suffix.startsWith('meN-'));
  }

  final yangActiveRe = RegExp(
    r'\byang\s+(?:(sudah|telah|belum|akan|sedang|tidak|harus|perlu|baru|sering)\s+)?(saya|aku|kamu|kami|kita|anda)\s+(me[a-z]{3,})\b',
  );
  for (final m in yangActiveRe.allMatches(lower)) {
    final asp = m.group(1);
    final pron = m.group(2)!;
    final verb = m.group(3)!;
    if (!isTransitiveMeN(verb)) continue;
    final prefix = asp == null ? 'yang $pron' : 'yang $asp $pron';
    addIssue(
      'yang 关系化须被动化',
      m.group(0)!,
      '$prefix + 去掉 meN- 的动词（保留 -kan/-i）',
      'yang 只能关系化主语；当先行词是动作受事且施事为 $pron 时，从句须转为一/二人称零前缀被动，不可保留主动前缀 meN-（如 yang saya temui，而非 *yang saya menemui）。',
    );
  }

  final passiveMeNRe = RegExp(
    r'\b(sudah|telah|belum|akan|sedang|tidak|harus|perlu)\s+(saya|aku|kamu|kami|kita|anda)\s+(me[a-z]{3,})\b',
  );
  for (final m in passiveMeNRe.allMatches(lower)) {
    final asp = m.group(1)!;
    final pron = m.group(2)!;
    final verb = m.group(3)!;
    if (!isTransitiveMeN(verb)) continue;
    // 若已被规则 6（yang 关系化）覆盖同一短语，不重复叠加两条
    if (issues.any((e) => e.rule == 'yang 关系化须被动化' && e.matched.contains(m.group(0)!))) {
      continue;
    }
    addIssue(
      '一/二人称被动禁留 meN-',
      m.group(0)!,
      '$asp $pron + 去掉 meN- 的动词（保留 -kan/-i）',
      '体貌/否定词（$asp）置于施事代词（$pron）之前构成一/二人称被动句，动词必须去掉主动前缀 meN-（如 sudah saya baca，不可写 *sudah saya membaca）。',
    );
  }

  return issues;
}

const Set<String> _kLexicalizedWords = {
  'dingin', 'kepala', 'keluar', 'kembali', 'kemarin', 'ketika', 'kepada',
  'dengan', 'dekat', 'dalam', 'dapat', 'datang', 'duduk', 'dengar',
  'kereta', 'kertas', 'kerja', 'keras', 'kecil', 'kenal', 'kelas',
};

Set<String> _rootsOfToken(String token) {
  final out = <String>{token};
  if (_kLexicalizedWords.contains(token)) return out;
  // 剥离附着词（-nya / -ku / -mu / -lah / -kah / -tah）以便命中词根
  final candidates = <String>[token];
  for (final clitic in const ['nya', 'lah', 'kah', 'tah', 'ku', 'mu']) {
    if (token.endsWith(clitic) && token.length - clitic.length >= 3) {
      final base = token.substring(0, token.length - clitic.length);
      out.add(base);
      candidates.add(base);
    }
  }
  for (final cand in [...candidates]) {
    if (cand.startsWith('ber') && cand.length >= 6) {
      final r = 'r${cand.substring(3)}';
      out.add(r);
      candidates.add(r);
    }
    if (cand.startsWith('di') &&
        cand.length >= 6 &&
        !_kLexicalizedWords.contains(cand)) {
      final base = cand.substring(2);
      out.add(base);
      candidates.add(base);
    }
  }
  for (final cand in candidates) {
    for (final p in indoMorphParses(cand)) {
      if (p.root.length >= 3) out.add(p.root);
    }
    for (final suf in const ['kan', 'an', 'i']) {
      if (cand.endsWith(suf) && cand.length - suf.length >= 4) {
        final stem = cand.substring(0, cand.length - suf.length);
        out.add(stem);
        if (!_kLexicalizedWords.contains(stem)) {
          for (final p in indoMorphParses(stem)) {
            if (p.root.length >= 3) out.add(p.root);
          }
        }
      }
    }
  }
  return out;
}

bool _hasVerbalVoiceAffix(String w) =>
    w.startsWith('me') ||
    w.startsWith('di') ||
    w.startsWith('ber') ||
    w.startsWith('ter');

/// Sastrawi 风格词干/语态比对：仅对带动词性词缀的词提示「词根命中但词缀/语态不同」，避免名词/量词误报。
List<String> detectStemVoiceHints(String userId, String refId) {
  final uTokens = _tokenizeWords(userId, isChinese: false);
  final rTokens = _tokenizeWords(refId, isChinese: false);
  final uSet = uTokens.toSet();
  final rSet = rTokens.toSet();

  final rRootToWord = <String, String>{};
  for (final rw in rTokens) {
    if (uSet.contains(rw)) continue;
    for (final root in _rootsOfToken(rw)) {
      if (root.length >= 4) rRootToWord.putIfAbsent(root, () => rw);
    }
  }

  final hints = <String>[];
  final seen = <String>{};
  for (final uw in uTokens) {
    if (rSet.contains(uw)) continue;
    for (final root in _rootsOfToken(uw)) {
      if (root.length < 4) continue;
      final rw = rRootToWord[root];
      if (rw == null || rw == uw) continue;
      // 仅当至少一方带动词性词缀，且不将 se-/per-...-an 与裸名词混为一谈时才提示
      if (!_hasVerbalVoiceAffix(uw) && !_hasVerbalVoiceAffix(rw)) continue;
      if ((uw.startsWith('se') || rw.startsWith('se')) &&
          !uw.startsWith('me') &&
          !rw.startsWith('me')) {
        continue;
      }
      if ((uw.startsWith('per') || rw.startsWith('per')) &&
          !uw.startsWith('memper') &&
          !rw.startsWith('memper') &&
          !uw.startsWith('diper') &&
          !rw.startsWith('diper')) {
        continue;
      }
      if (seen.add('$uw->$rw')) {
        hints.add(
            '词根「$root」已命中，但词缀/语态不同（你写了 $uw，参考为 $rw），请核对主被动或词缀搭配');
        break;
      }
    }
  }
  return hints;
}

const Set<String> _kIdNegators = {
  'tidak', 'bukan', 'belum', 'jangan', 'tanpa', 'tak', 'nggak', 'gak', 'enggak',
  'dilarang', 'larang', 'bebas', 'gagal', 'batal', 'jarang', 'anti', 'non',
};
const List<String> _kZhNegators = ['不', '没', '别', '无', '非', '未', '勿'];
final RegExp _kZhNonNegCompounds = RegExp(
  r'非常|不好意思|不仅|不断|不便|无现金|无线|未来|特别|别人|免费|无论',
);

bool _hasNegation(String text, {required bool isChinese}) {
  final norm = _normalizeForEval(text);
  if (norm.isEmpty) return false;
  if (!isChinese) {
    final words = norm.split(' ');
    return words.any(_kIdNegators.contains);
  }
  final cleaned = norm.replaceAll(_kZhNonNegCompounds, '');
  return _kZhNegators.any(cleaned.contains);
}

const Set<String> _kCasualJakartaMarkers = {
  'makasih', 'nggak', 'gak', 'enggak', 'aja', 'udah', 'pas',
  'gimana', 'dong', 'sih', 'banget', 'bikin', 'kayaknya', 'hp', 'ya', 'spek',
  'cek', 'nyampe', 'bener',
};

OfflineTranslationReport evaluateOfflineTranslation(
  TranslationItem item,
  String userText,
  TranslateDirection dir,
) {
  if (dir == TranslateDirection.id2zh) {
    final refs = <String>[item.zh, ...item.zhAlts];
    var bestRef = item.zh;
    var bestScore = -1.0;
    final synUser = _normalizeSynonyms(userText, isChinese: true);

    for (final r in refs) {
      if (r.trim().isEmpty) continue;
      final rawScore = chrfPlusPlus(userText, r);
      final synRef = _normalizeSynonyms(r, isChinese: true);
      final synScore = chrfPlusPlus(synUser, synRef) * 0.96;
      final s = math.max(rawScore, synScore);
      if (s > bestScore) {
        bestScore = s;
        bestRef = r;
      }
    }
    if (bestScore < 0) bestScore = 0.0;

    final diffs = wordLevelLcsDiff(userText, bestRef, isChinese: true);
    final cleanUser = _normalizeSynonyms(userText, isChinese: true);
    final rawCompact = userText.replaceAll(RegExp(r'\s+'), '');
    final hits = <String>[];
    final misses = <String>[];
    for (final cluster in item.keyTokensZh) {
      final variants = cluster.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final label = variants.first;
      final matched = variants.any((v) {
        final nv = _normalizeSynonyms(v, isChinese: true);
        return rawCompact.contains(v) ||
            cleanUser.contains(v) ||
            (nv.isNotEmpty && cleanUser.contains(nv));
      });
      if (matched) {
        hits.add(label);
      } else {
        misses.add(label);
      }
    }

    final srcCopy = item.idFormal.trim().length >= 8 &&
        chrfPlusPlus(userText, item.idFormal) >= 85.0;
    final refLatinCount = RegExp(r'[A-Za-z]').allMatches(bestRef).length;
    final latinCount = RegExp(r'[A-Za-z]').allMatches(userText).length;
    final cjkCount = RegExp(r'[\u3400-\u9fff]').allMatches(userText).length;
    final heavyLatinMix = latinCount > refLatinCount + 8 &&
        latinCount / math.max(1, latinCount + cjkCount) >= 0.45;

    final polarityMismatch = _hasNegation(bestRef, isChinese: true) !=
        _hasNegation(userText, isChinese: true);
    if (srcCopy) {
      bestScore = math.min(bestScore, 15.0);
    } else if (heavyLatinMix) {
      bestScore = math.max(0.0, bestScore - 25.0);
    } else if (polarityMismatch) {
      bestScore = math.min(bestScore, 45.0);
    } else if (item.keyTokensZh.isNotEmpty) {
      final hitRatio = hits.length / item.keyTokensZh.length;
      final minLen = (bestRef.replaceAll(RegExp(r'\s+'), '').length * 0.4).ceil();
      if (hitRatio >= 0.8 && rawCompact.length >= minLen && bestScore < 68.0) {
        bestScore = math.max(bestScore, 68.0);
      }
    }

    return OfflineTranslationReport(
      chrfScore: bestScore,
      diffs: diffs,
      hitTokens: hits,
      missedTokens: misses,
      eydIssues: const [],
      stemVoiceHints: const [],
      matchedCasual: false,
      polarityMismatch: polarityMismatch,
      comparedRef: bestRef,
    );
  }

  // zh2id：多参考（baku + sehari-hari + idAlts）+ 同义归一化对比
  final candidates = <(String text, bool isCasual)>[
    (item.idFormal, false),
    if (item.idCasual.isNotEmpty) (item.idCasual, true),
    for (final alt in item.idAlts)
      if (alt.trim().isNotEmpty) (alt, false),
  ];

  var bestRef = item.idFormal;
  var bestScore = -1.0;
  var matchedCasual = false;
  final synUser = _normalizeSynonyms(userText, isChinese: false);

  for (final cand in candidates) {
    final rawScore = chrfPlusPlus(userText, cand.$1);
    final synCand = _normalizeSynonyms(cand.$1, isChinese: false);
    final synScore = chrfPlusPlus(synUser, synCand) * 0.96;
    final s = math.max(rawScore, synScore);
    if (s > bestScore) {
      bestScore = s;
      bestRef = cand.$1;
      matchedCasual = cand.$2;
    }
  }
  if (bestScore < 0) bestScore = 0.0;

  final uRawTokens = _tokenizeWords(userText, isChinese: false);
  final uWords = _tokenizeWords(synUser, isChinese: false);
  final uRoots = <String>{
    for (final w in uRawTokens) ..._rootsOfToken(w),
    for (final w in uWords) ..._rootsOfToken(w),
  };
  final hits = <String>[];
  final misses = <String>[];
  for (final cluster in item.keyTokensId) {
    final variants = cluster.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final label = variants.first;
    final matched = variants.any((v) {
      final low = _normalizeForEval(v);
      final synLow = _kIdSynonymMap[low] ?? low;
      return uRoots.contains(low) || uRoots.contains(synLow);
    });
    if (matched) {
      hits.add(label);
    } else {
      misses.add(label);
    }
  }

  final eydIssues = runEydVDiagnostics(userText);
  final polarityMismatch = _hasNegation(bestRef, isChinese: false) !=
      _hasNegation(userText, isChinese: false);

  final srcCopy = item.zh.trim().length >= 6 &&
      chrfPlusPlus(userText, item.zh) >= 85.0;
  final cjkCount = RegExp(r'[\u3400-\u9fff]').allMatches(userText).length;
  final latinCount = RegExp(r'[A-Za-z]').allMatches(userText).length;
  final refTokens = _tokenizeWords(bestRef, isChinese: false);

  String? registerWarning;
  if (item.targetRegister == 'formal') {
    final formalRefTokens = <String>{
      ..._tokenizeWords(item.idFormal, isChinese: false),
      for (final alt in item.idAlts)
        ..._tokenizeWords(alt, isChinese: false),
    };
    final foundCasual = {
      for (final w in uRawTokens)
        if (_kCasualJakartaMarkers.contains(w) &&
            !formalRefTokens.contains(w))
          w,
    }.toList();
    if (foundCasual.isNotEmpty) {
      registerWarning =
          '当前题目要求标准书面语（baku），你的译文偏口语（含 ${foundCasual.join(" / ")}），建议改用正式书面表达。';
      bestScore = math.max(0.0, bestScore - 12.0);
    } else if (matchedCasual) {
      registerWarning = '当前题目要求标准书面语（baku），你的译文更接近日常口语参考。';
    }
  }

  if (eydIssues.isNotEmpty) {
    final eydPenalty = math.min(18.0, eydIssues.length * 6.0);
    bestScore = math.max(0.0, bestScore - eydPenalty);
  }

  if (srcCopy) {
    bestScore = math.min(bestScore, 15.0);
  } else {
    if (cjkCount > 0) {
      bestScore = math.max(0.0, bestScore - 25.0);
      if (cjkCount / math.max(1, cjkCount + latinCount) >= 0.2) {
        bestScore = math.min(bestScore, 25.0);
      }
    }
    if (polarityMismatch) {
      bestScore = math.min(bestScore, 45.0);
    } else if (item.keyTokensId.isNotEmpty &&
        eydIssues.isEmpty &&
        registerWarning == null &&
        cjkCount == 0 &&
        uRawTokens.length >= (refTokens.length * 0.4).ceil()) {
      final hitRatio = hits.length / item.keyTokensId.length;
      if (hitRatio >= 0.8 && bestScore < 68.0) {
        bestScore = math.max(bestScore, 68.0);
      }
    }
  }

  return OfflineTranslationReport(
    chrfScore: bestScore,
    diffs: wordLevelLcsDiff(userText, bestRef, isChinese: false),
    hitTokens: hits,
    missedTokens: misses,
    eydIssues: eydIssues,
    stemVoiceHints: detectStemVoiceHints(userText, bestRef),
    matchedCasual: matchedCasual,
    polarityMismatch: polarityMismatch,
    registerWarning: registerWarning,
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
      final dist = (ratio - 0.85).abs();
      final iPlus1Score = 1.0 - dist;

      final lv = tokens.length <= 8
          ? TranslateLevel.beginner
          : (tokens.length <= 15
              ? TranslateLevel.intermediate
              : TranslateLevel.advanced);

      // 从中文释义提取 2-3 个关键词用于印译汉核对
      final zhKeys = [
        for (final seg in (c.zhClean ?? '')
            .split(RegExp(r'[；;，,、/\s（）()]+'))
            .where((s) => s.trim().length >= 2))
          seg.trim(),
      ].take(3).toList();

      scored.add((
        iPlus1Score,
        TranslationItem(
          id: 'card:${c.id}:$i',
          level: lv,
          topic: '已学词实战 · ${c.word}',
          targetRegister: 'neutral',
          zh: zhText,
          idFormal: idText,
          hints: [c.word],
          keyTokensId: [c.id.toLowerCase()],
          keyTokensZh: zhKeys,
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

/// 容错解析 AI 翻译四维 + MQM 精批 JSON。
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

    final mqmIssues = <MqmIssue>[];
    if (obj['mqm_issues'] is List) {
      for (final m in obj['mqm_issues'] as List) {
        if (m is! Map) continue;
        final cat = (m['category'] as String? ?? '').trim();
        final reason = (m['reason'] as String? ?? '').trim();
        if (cat.isEmpty && reason.isEmpty) continue;
        final sev = (m['severity'] as String? ?? 'minor').trim().toLowerCase();
        mqmIssues.add(MqmIssue(
          category: cat.isEmpty ? '其他' : cat,
          severity: sev == 'major' ? 'major' : 'minor',
          span: (m['span'] as String? ?? '').trim(),
          fix: (m['fix'] as String? ?? '').trim(),
          reason: reason,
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
      mqmIssues: mqmIssues,
      notes: notes,
      nativeTip: (obj['native_tip'] as String? ?? '').trim(),
    );
  } catch (_) {
    return null;
  }
}

/// 12 题专项「语态与焦点转换练兵场」（独立于 240 题 BIPA 精选库，专攻中国学生最难句法点）：
/// · 一/二人称零前缀被动（Pasif Tipe II）与否定/助动词前置
/// · yang 关系化受事被动化限制
/// · di- 有意被动 vs ter- 状态/无意被动
/// · 施用后缀 -kan vs -i 论元焦点转换
const List<TranslationItem> kVoiceFocusDrills = [
  TranslationItem(
    id: 'tr-vf-01',
    level: TranslateLevel.intermediate,
    topic: '一二人称被动 · belum 前置',
    zh: '那封电子邮件我还没发。',
    idFormal: 'Surel itu belum saya kirim.',
    idAlts: ['Email itu belum saya kirim.', 'Surel tersebut belum saya kirimkan.'],
    hints: ['surel：电子邮件', 'belum 置于 saya 之前', 'kirim 去掉 meng-'],
    keyTokensId: ['surel', 'belum', 'saya', 'kirim'],
    keyTokensZh: ['电子邮件', '没发'],
    chunks: ['Surel itu', 'belum', 'saya kirim.'],
    grammarPoint: '一/二人称被动（Pasif Tipe II）：受事主语 + belum + saya + 光杆动词 kirim（不可写 *saya belum kirim 或 *belum saya mengirim）。',
  ),
  TranslationItem(
    id: 'tr-vf-02',
    level: TranslateLevel.intermediate,
    topic: '一二人称被动 · akan 前置',
    zh: '这份合同我们明天再讨论。',
    idFormal: 'Kontrak ini akan kami bahas besok.',
    idAlts: ['Kontrak ini besok akan kami bahas.'],
    hints: ['kontrak：合同', 'akan 置于 kami 前', 'bahas 去掉 mem-'],
    keyTokensId: ['kontrak', 'akan', 'kami', 'bahas', 'besok'],
    keyTokensZh: ['合同', '明天', '讨论'],
    chunks: ['Kontrak ini', 'akan kami', 'bahas besok.'],
    grammarPoint: '助动词 akan 紧贴施事代词 kami 之前，动词用光杆 bahas。',
  ),
  TranslationItem(
    id: 'tr-vf-03',
    level: TranslateLevel.advanced,
    topic: '一二人称被动 · Anda 与保留 -i',
    zh: '这项计划您不必立刻批准。',
    idFormal: 'Rencana ini tidak perlu Anda setujui segera.',
    idAlts: ['Rencana ini tidak harus Anda setujui segera.'],
    hints: ['Anda 首字母恒大写', 'setujui 去掉 meny- 但保留后缀 -i'],
    keyTokensId: ['rencana', 'tidak', 'perlu', 'Anda', 'setujui', 'segera'],
    keyTokensZh: ['计划', '不必', '立刻', '批准'],
    chunks: ['Rencana ini', 'tidak perlu', 'Anda setujui', 'segera.'],
    grammarPoint: '二型被动去 meN- 但必须保留后缀 -i / -kan（menyetujui → setujui）。',
  ),
  TranslationItem(
    id: 'tr-vf-04',
    level: TranslateLevel.intermediate,
    topic: '前附着被动 · ku- 连写',
    zh: '那张发票我已经放进抽屉里了。',
    idFormal: 'Faktur itu sudah kumasukkan ke laci.',
    idAlts: ['Faktur itu sudah saya masukkan ke dalam laci.'],
    hints: ['faktur：发票', 'ku- 与光杆动词连写：kumasukkan', 'ke laci 介词分写'],
    keyTokensId: ['faktur', 'sudah', 'kumasukkan', 'laci'],
    keyTokensZh: ['发票', '放进', '抽屉'],
    chunks: ['Faktur itu', 'sudah', 'kumasukkan', 'ke laci.'],
    grammarPoint: '前附着代词 ku- / kau- 须与光杆动词连写（kumasukkan），助动词 sudah 仍位于 ku- 之前。',
  ),
  TranslationItem(
    id: 'tr-vf-05',
    level: TranslateLevel.intermediate,
    topic: 'yang 关系化 · 一人称受事',
    zh: '我昨天见到的那位医生非常和蔼。',
    idFormal: 'Dokter yang saya temui kemarin sangat ramah.',
    idAlts: ['Dokter yang kemarin saya temui sangat ramah.'],
    hints: ['yang 后接受事必须被动化', 'saya temui（严禁写 *saya menemui）'],
    keyTokensId: ['dokter', 'yang', 'saya', 'temui', 'ramah'],
    keyTokensZh: ['医生', '昨天', '和蔼'],
    chunks: ['Dokter yang', 'saya temui', 'kemarin', 'sangat ramah.'],
    grammarPoint: 'yang 只能关系化主语；dokter 是「见」的宾语，从句必须用被动结构 yang saya temui。',
  ),
  TranslationItem(
    id: 'tr-vf-06',
    level: TranslateLevel.intermediate,
    topic: 'yang 关系化 · 第三人称 di- 被动',
    zh: '弟弟买的那辆自行车坏了。',
    idFormal: 'Sepeda yang dibeli adik itu rusak.',
    idAlts: ['Sepeda yang dibeli oleh adik itu rusak.'],
    hints: ['sepeda：自行车', '第三人称施事 adik 在 yang 从句中用 dibeli adik'],
    keyTokensId: ['sepeda', 'yang', 'dibeli', 'adik', 'rusak'],
    keyTokensZh: ['弟弟', '自行车', '坏了'],
    chunks: ['Sepeda yang', 'dibeli adik', 'itu rusak.'],
    grammarPoint: '关系化第三人称动作的宾语时，必须用 yang + di- 动词 + 施事（不可写 *Sepeda yang adik membeli）。',
  ),
  TranslationItem(
    id: 'tr-vf-07',
    level: TranslateLevel.intermediate,
    topic: 'yang 关系化 · 二人称否定被动',
    zh: '你还没回复的那条消息非常重要。',
    idFormal: 'Pesan yang belum kamu balas itu sangat penting.',
    idAlts: ['Pesan yang belum Anda balas itu sangat penting.'],
    hints: ['pesan：消息', 'belum 放在 kamu 之前，动词去掉 mem-：balas'],
    keyTokensId: ['pesan', 'yang', 'belum', 'kamu', 'balas', 'penting'],
    keyTokensZh: ['消息', '回复', '重要'],
    chunks: ['Pesan yang', 'belum kamu', 'balas itu', 'sangat penting.'],
    grammarPoint: '结合 yang 关系化受事与二型被动否定前置：yang belum kamu balas。',
  ),
  TranslationItem(
    id: 'tr-vf-08',
    level: TranslateLevel.advanced,
    topic: 'yang 关系化 · 进行体被动',
    zh: '我们正在讨论的问题相当复杂。',
    idFormal: 'Masalah yang sedang kami bahas cukup rumit.',
    idAlts: ['Masalah yang sedang kita bahas cukup rumit.'],
    hints: ['masalah：问题', 'sedang 位于 kami 之前，去 mem-：bahas'],
    keyTokensId: ['masalah', 'yang', 'sedang', 'kami', 'bahas', 'rumit'],
    keyTokensZh: ['讨论', '问题', '复杂'],
    chunks: ['Masalah yang', 'sedang kami', 'bahas', 'cukup rumit.'],
    grammarPoint: '进行体 sedang 在二型被动关系从句中同样置前：yang sedang kami bahas。',
  ),
  TranslationItem(
    id: 'tr-vf-09',
    level: TranslateLevel.intermediate,
    topic: 'di- 有意被动 · 施事动作',
    zh: '那间屋子的门是被工作人员故意锁上的。',
    idFormal: 'Pintu ruangan itu sengaja dikunci oleh petugas.',
    idAlts: ['Pintu ruang itu sengaja dikunci petugas.'],
    hints: ['sengaja：故意', '有人有意施动用 di-：dikunci'],
    keyTokensId: ['pintu', 'sengaja', 'dikunci', 'petugas'],
    keyTokensZh: ['门', '工作人员', '故意', '锁上'],
    chunks: ['Pintu ruangan itu', 'sengaja dikunci', 'oleh petugas.'],
    grammarPoint: '强调明确施事者（petugas）有意实施的动作，用 di- 被动而非状态前缀 ter-。',
  ),
  TranslationItem(
    id: 'tr-vf-10',
    level: TranslateLevel.intermediate,
    topic: 'ter- 无意/结果状态被动',
    zh: '我的房间钥匙不小心落在桌子上了。',
    idFormal: 'Kunci kamar saya tertinggal di atas meja.',
    idAlts: ['Kunci kamar saya tidak sengaja tertinggal di meja.'],
    hints: ['tertinggal：无意落下/遗忘在某处', 'di atas meja 介词分写'],
    keyTokensId: ['kunci', 'kamar', 'tertinggal', 'meja'],
    keyTokensZh: ['钥匙', '落在', '桌子上'],
    chunks: ['Kunci kamar saya', 'tertinggal', 'di atas meja.'],
    grammarPoint: '非刻意发生或呈现结果状态用 ter-（tertinggal），不同于有意留下（ditinggalkan）。',
  ),
  TranslationItem(
    id: 'tr-vf-11',
    level: TranslateLevel.advanced,
    topic: '-i vs -kan · 收件人焦点',
    zh: '丽娜给奶奶寄了一箱玛琅水果。',
    idFormal: 'Rina mengirimi neneknya sekotak buah dari Malang.',
    idAlts: ['Rina mengirimkan sekotak buah dari Malang kepada neneknya.'],
    hints: ['紧跟动词后是收件人 neneknya → 用 -i（mengirimi）', '附着词 -nya 连写'],
    keyTokensId: ['mengirimi', 'neneknya', 'buah', 'Malang'],
    keyTokensZh: ['奶奶', '水果', '玛琅'],
    chunks: ['Rina mengirimi', 'neneknya', 'sekotak buah', 'dari Malang.'],
    grammarPoint: '焦点在收件人直接作宾语用 mengirimi + 人 + 物；焦点在物品移动用 mengirimkan + 物 + kepada + 人。',
  ),
  TranslationItem(
    id: 'tr-vf-12',
    level: TranslateLevel.advanced,
    topic: '-i vs -kan · 处所对象焦点',
    zh: '无资格的乘客不得占用爱心专座。',
    idFormal: 'Penumpang yang tidak berhak dilarang menduduki kursi prioritas.',
    idAlts: ['Penumpang yang tidak berhak tidak boleh menduduki kursi prioritas.'],
    hints: ['menduduki：占用/坐上（处所对象）', 'mendudukkan 是致使「让某人坐下」'],
    keyTokensId: ['penumpang', 'dilarang', 'menduduki', 'kursi', 'prioritas'],
    keyTokensZh: ['乘客', '占用', '专座'],
    chunks: ['Penumpang yang tidak berhak', 'dilarang menduduki', 'kursi prioritas.'],
    grammarPoint: 'kursi 是「坐」的处所与目标对象，必须用 -i（menduduki）；致使他人坐下才用 mendudukkan。',
  ),
];
