/// 研究级学习记录导出（零 schema 改动 · 纯 Dart · 隐私优先）。
///
/// 面向 7 / 21 / 30 天纵向测试与二语习得（SLA）/ FSRS-6 记忆研究：
/// - 严格区分「新学（全历史首次曝光）」与「复习」，并区分「当日首次作答」与「当日重学重试」，
///   避免重学刷次数与幸存者偏差污染保留率指标；
/// - 产出完整 21 天连续面板（零学习日补 0）、按实际复习间隔分档的回忆率曲线、
///   词汇分层 / 词性分布、24 小时学习时段直方图、逐事件丰富明细与窗口内词卡 SRS 快照；
/// - 脱敏保护：永不导出 `ai_key`、同步码、AI 对话原文、写作草稿全文、个人助记/改写文本、
///   搜索词原文；自建词（`user_word=1`）ID 一律做确定性哈希伪匿名化（`custom_<8hex>`），
///   不含自建词词面与释义。
///
/// 仅依赖 `sqflite`，可直接在 Flutter / 单元测试（`sqflite_common_ffi`）中使用；
/// 不使用 SQLite 窗口函数与 `UPSERT`（兼容 Android 8/9 自带 SQLite 3.19–3.22）。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import 'fsrs.dart' show Fsrs;
import 'listening_studio.dart' show ListeningProgress;
import 'speaking_studio.dart' show SpeakingProgress;
import 'translation_studio.dart' show TranslationProgress;
import 'writing_studio.dart' show WritingProgress;

const String kResearchExportFormat = 'katamemo-research';
const int kResearchExportVersion = 1;
const int kResearchGapCapMs = 60000;

/// 支持的导出窗口选项（`null` 代表全部历史）。
enum ResearchWindow {
  days7(7, '7d', '近 7 天'),
  days21(21, '21d', '近 21 天'),
  days30(30, '30d', '近 30 天'),
  all(null, 'all', '全部历史');

  final int? days;
  final String slug;
  final String label;
  const ResearchWindow(this.days, this.slug, this.label);
}

/// 导出文件格式。
enum ResearchExportKind {
  jsonBundle('json', '研究数据包（JSON，推荐）'),
  enrichedCsv('csv', '研究明细表（CSV · Excel/SPSS/R）'),
  fsrsCsv('csv', 'FSRS 复习记录（CSV · 4 列）');

  final String ext;
  final String label;
  const ResearchExportKind(this.ext, this.label);
}

/// 导出结果（供 UI 展示摘要 / 复制到剪贴板 / 写文件）。
class ResearchExportBundle {
  final Map<String, Object?> data;
  final List<_EnrichedEvent> _events;
  final ResearchWindow window;
  final String participantId;

  ResearchExportBundle._({
    required this.data,
    required List<_EnrichedEvent> events,
    required this.window,
    required this.participantId,
  }) : _events = events;

  int get totalAnswers => _events.length;

  int get activeDays =>
      (data['summary'] as Map<String, Object?>)['activeDays'] as int;

  int get uniqueWords =>
      (data['summary'] as Map<String, Object?>)['uniqueWordsTouched'] as int;

  int get totalStudySeconds =>
      (data['summary'] as Map<String, Object?>)['totalStudySeconds'] as int;

  /// 生成可读的微信/群聊打卡研究摘要（可直接粘贴发给组织者）。
  String formatHumanSummary() {
    final meta = data['meta'] as Map<String, Object?>;
    final s = data['summary'] as Map<String, Object?>;
    final mm = data['multimodal'] as Map<String, Object?>;
    final g = mm['grammar'] as Map<String, Object?>;
    final ws = mm['workshops'] as Map<String, Object?>;
    final mins = (totalStudySeconds / 60).toStringAsFixed(1);
    final recall = s['firstOfDayReviewRecallRate'];
    final recallStr =
        recall is num ? '${(recall * 100).toStringAsFixed(1)}%' : '暂无复习样本';
    final tag = participantId.isEmpty ? '未填写' : participantId;
    final start = '${meta['windowStartDate']}';
    final end = '${meta['windowEndDate']}';
    return [
      '【KataMemo 学习研究摘要】',
      '编号：$tag｜范围：${window.label}（$start ~ $end）',
      '活跃天数：${s['activeDays']} 天（打卡 ${s['checkinDays']} 天）｜最长连续：${s['bestStreakDays']} 天',
      '作答总数：${s['totalAnswers']} 次｜触达词数：${s['uniqueWordsTouched']} 词（新学 ${s['newWordsIntroduced']} / 复习 ${s['reviewWords']}）',
      '有效学习时长：$mins 分钟（相邻作答 ≤60s 计入）',
      '复习首答回忆率：$recallStr（当日每词首次作答口径，已排除新学与当日重学）',
      '语法进度：已读 ${g['pagesSeen']} 页，答题 ${g['drillOk']}/${g['drillTotal']}',
      '工坊已掌握：听 ${(ws['listening'] as Map)['doneCount']} / 说 ${(ws['speaking'] as Map)['doneCount']} / 写 ${(ws['writing'] as Map)['doneCount']} / 译 ${(ws['translation'] as Map)['doneCount']}',
      '隐私说明：已自动剔除 API Key、同步码、写作草稿、对话记录与自建词内容。',
    ].join('\n');
  }

  /// 生成完整 JSON 文本。
  String toJsonString({bool pretty = false}) => pretty
      ? const JsonEncoder.withIndent('  ').convert(data)
      : jsonEncode(data);

  /// 生成研究明细 CSV（带 UTF-8 BOM，Excel 打开中文零乱码）。
  String toEnrichedCsv() {
    final sb = StringBuffer('\uFEFF');
    sb.writeln(
      'participant_id,log_id,local_date,local_hour,ts_ms,card_id,is_custom,'
      'rating,anki_rating,is_new,is_first_of_day,elapsed_days,prev_rating,'
      'attempt_seq,gap_ms,tier,phrase_tier,word_class,rank,no_freq,has_affix,'
      'srs_state,srs_stability,srs_difficulty,srs_reps,srs_lapses',
    );
    final pid = _csvCell(participantId);
    for (final e in _events) {
      final snap = e.snapshot;
      sb.writeln([
        pid,
        e.id,
        e.localDate,
        e.localHour,
        e.ts,
        _csvCell(e.exportCardId),
        e.isCustom ? 1 : 0,
        e.rating,
        e.rating + 1,
        e.isNew ? 1 : 0,
        e.isFirstOfDay ? 1 : 0,
        e.elapsedDays == null ? '' : e.elapsedDays!.toStringAsFixed(3),
        e.prevRating ?? '',
        e.attemptSeqOnCard,
        e.inSessionGapMs ?? '',
        _csvCell(e.tier),
        _csvCell(e.phraseTier),
        _csvCell(e.wordClass),
        e.rank ?? '',
        e.noFreq ? 1 : 0,
        e.hasAffix ? 1 : 0,
        snap?['state'] ?? '',
        _fmtDouble(snap?['stability']),
        _fmtDouble(snap?['difficulty']),
        snap?['reps'] ?? '',
        snap?['lapses'] ?? '',
      ].join(','));
    }
    return sb.toString();
  }

  /// 生成窗口内 4 列 FSRS-6 优化器 CSV（兼容 `fsrs-optimizer` / Anki）。
  String toFsrsCsv() {
    final sb = StringBuffer('card_id,review_time,review_rating,review_state\n');
    for (final e in _events) {
      sb.writeln('${e.exportCardId},${e.ts},${e.rating + 1},');
    }
    return sb.toString();
  }
}

class _RawLog {
  final int id;
  final String cardId;
  final int rating;
  final int ts;
  const _RawLog(this.id, this.cardId, this.rating, this.ts);
}

class _WordMeta {
  final bool isCustom;
  final String tier;
  final String phraseTier;
  final String phraseKind;
  final String wordClass;
  final int? rank;
  final bool noFreq;
  final bool hasAffix;
  final List<String> topics;

  const _WordMeta({
    this.isCustom = false,
    this.tier = 'unknown',
    this.phraseTier = '',
    this.phraseKind = '',
    this.wordClass = '',
    this.rank,
    this.noFreq = false,
    this.hasAffix = false,
    this.topics = const [],
  });
}

class _EnrichedEvent {
  final int id;
  final String exportCardId;
  final int ts;
  final String localDate;
  final int localHour;
  final int rating;
  final bool isNew;
  final bool isFirstOfDay;
  final int? prevReviewTs;
  final double? elapsedDays;
  final int? prevRating;
  final int attemptSeqOnCard;
  final int? inSessionGapMs;
  final bool isCustom;
  final String tier;
  final String phraseTier;
  final String phraseKind;
  final String wordClass;
  final int? rank;
  final bool noFreq;
  final bool hasAffix;
  final List<String> topics;
  final Map<String, Object?>? snapshot;

  const _EnrichedEvent({
    required this.id,
    required this.exportCardId,
    required this.ts,
    required this.localDate,
    required this.localHour,
    required this.rating,
    required this.isNew,
    required this.isFirstOfDay,
    required this.prevReviewTs,
    required this.elapsedDays,
    required this.prevRating,
    required this.attemptSeqOnCard,
    required this.inSessionGapMs,
    required this.isCustom,
    required this.tier,
    required this.phraseTier,
    required this.phraseKind,
    required this.wordClass,
    required this.rank,
    required this.noFreq,
    required this.hasAffix,
    required this.topics,
    required this.snapshot,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'cardId': exportCardId,
        'ts': ts,
        'localDate': localDate,
        'localHour': localHour,
        'rating': rating,
        'ankiRating': rating + 1,
        'isNew': isNew,
        'isFirstOfDay': isFirstOfDay,
        'prevReviewTs': prevReviewTs,
        'elapsedDays': elapsedDays == null
            ? null
            : double.parse(elapsedDays!.toStringAsFixed(3)),
        'prevRating': prevRating,
        'attemptSeqOnCard': attemptSeqOnCard,
        'inSessionGapMs': inSessionGapMs,
        'isCustom': isCustom,
        'tier': tier,
        if (phraseTier.isNotEmpty) 'phraseTier': phraseTier,
        if (phraseKind.isNotEmpty) 'phraseKind': phraseKind,
        if (wordClass.isNotEmpty) 'wordClass': wordClass,
        'rank': rank,
        'noFreq': noFreq,
        'hasAffix': hasAffix,
        if (topics.isNotEmpty) 'topics': topics,
      };
}

class ResearchExporter {
  ResearchExporter._();

  /// 清理测试者编号：仅保留安全字符、限长 24，避免混入隐私文本。
  static String sanitizeParticipantId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final cleaned = trimmed.replaceAll(RegExp(r'[^A-Za-z0-9_\-.]'), '');
    return cleaned.length > 24 ? cleaned.substring(0, 24) : cleaned;
  }

  /// 确定性 32 位 FNV-1a 哈希（用于自建词 ID 脱敏，不依赖外部加密包）。
  static String _pseudonymizeCustomId(String cardId) {
    var h = 0x811c9dc5;
    for (final b in utf8.encode('km-custom-v1:$cardId')) {
      h ^= b;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return 'custom_${h.toRadixString(16).padLeft(8, '0')}';
  }

  static String _localDayKey(DateTime dt) {
    final s = dt.subtract(const Duration(hours: Fsrs.kRolloverHour));
    return '${s.year.toString().padLeft(4, '0')}-'
        '${s.month.toString().padLeft(2, '0')}-'
        '${s.day.toString().padLeft(2, '0')}';
  }

  static DateTime _dayStart(DateTime dt) {
    final s = dt.subtract(const Duration(hours: Fsrs.kRolloverHour));
    return DateTime(s.year, s.month, s.day, Fsrs.kRolloverHour);
  }

  /// 规范的导出文件名（`katamemo-*` 前缀保证 Web 端自动触发浏览器下载）。
  static String fileName({
    required ResearchWindow window,
    required ResearchExportKind kind,
    String participantId = '',
    DateTime? now,
  }) {
    final n = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${n.year}${two(n.month)}${two(n.day)}-'
        '${two(n.hour)}${two(n.minute)}${two(n.second)}';
    final pid = sanitizeParticipantId(participantId);
    final pidPart = pid.isEmpty ? '' : '$pid-';
    final prefix = kind == ResearchExportKind.fsrsCsv
        ? 'katamemo-reviews'
        : 'katamemo-research';
    return '$prefix-${window.slug}-$pidPart$stamp.${kind.ext}';
  }

  /// 从 SQLite 构建研究导出数据包（单次读取 + 纯 Dart 计算，零写入、零 schema 改动）。
  static Future<ResearchExportBundle> build(
    DatabaseExecutor db, {
    ResearchWindow window = ResearchWindow.days21,
    String participantId = '',
    String appVersion = '',
    String buildNumber = '',
    String edition = '',
    String platform = '',
    String timezoneName = '',
    int schemaVersion = 0,
    int dataVersion = 0,
    DateTime? now,
  }) async {
    final refNow = now ?? DateTime.now();
    final refNowMs = refNow.millisecondsSinceEpoch;
    final cleanPid = sanitizeParticipantId(participantId);
    final endDay = _dayStart(refNow);
    final endExclusiveMs = endDay.add(const Duration(days: 1)).millisecondsSinceEpoch;

    // 1) 全历史作答流（只拉 4 列，按 ts, id 稳定排序）
    final rawRows = await db.rawQuery(
      'SELECT id, card_id, rating, ts FROM study_log ORDER BY ts ASC, id ASC',
    );
    final allLogs = <_RawLog>[
      for (final r in rawRows)
        if (r['card_id'] != null && r['ts'] != null && r['rating'] != null)
          _RawLog(
            (r['id'] as num).toInt(),
            r['card_id'] as String,
            (r['rating'] as num).toInt(),
            (r['ts'] as num).toInt(),
          ),
    ];

    // 2) 确定时间窗口（包含今天在内的完整 N 个本地日历日）
    final DateTime startDay;
    if (window.days != null) {
      startDay = endDay.subtract(Duration(days: window.days! - 1));
    } else if (allLogs.isNotEmpty) {
      startDay = _dayStart(DateTime.fromMillisecondsSinceEpoch(allLogs.first.ts));
    } else {
      startDay = endDay;
    }
    final startMs = startDay.millisecondsSinceEpoch;
    final panelDayCount =
        math.max(1, endDay.difference(startDay).inDays + 1);

    // 3) 第一遍扫描全历史：建立基线 & 追踪窗口内每张卡的前序历史
    var priorTotalAnswers = 0;
    final priorUniqueWords = <String>{};
    final priorActiveDays = <String>{};
    int? earliestLogTs;

    final lastCardTs = <String, int>{};
    final lastCardRating = <String, int>{};
    final cardSeq = <String, int>{};
    final firstDaySeen = <String, Set<String>>{}; // cardId -> localDates already seen
    int? prevEventTs;

    final windowRaw = <_RawLog>[];
    final windowCardIds = <String>{};
    final prevMetaByLogId = <int, ({
      bool isNew,
      bool isFirstOfDay,
      int? prevTs,
      int? prevRating,
      int seq,
      int? gapMs,
      String localDate,
      int localHour,
    })>{};

    for (final ev in allLogs) {
      earliestLogTs ??= ev.ts;
      final dt = DateTime.fromMillisecondsSinceEpoch(ev.ts);
      final dayKey = _localDayKey(dt);
      final seq = (cardSeq[ev.cardId] ?? 0) + 1;
      cardSeq[ev.cardId] = seq;
      final prevTs = lastCardTs[ev.cardId];
      final prevRating = lastCardRating[ev.cardId];
      final seenDays = firstDaySeen.putIfAbsent(ev.cardId, () => <String>{});
      final isFirstOfDay = seenDays.add(dayKey);
      final isNew = prevTs == null;
      final rawGap = prevEventTs == null ? null : (ev.ts - prevEventTs);
      final inSessionGap = (rawGap != null && rawGap > 0 && rawGap <= kResearchGapCapMs)
          ? rawGap
          : null;

      if (ev.ts < startMs) {
        priorTotalAnswers++;
        priorUniqueWords.add(ev.cardId);
        priorActiveDays.add(dayKey);
      } else if (ev.ts < endExclusiveMs) {
        windowRaw.add(ev);
        windowCardIds.add(ev.cardId);
        prevMetaByLogId[ev.id] = (
          isNew: isNew,
          isFirstOfDay: isFirstOfDay,
          prevTs: prevTs,
          prevRating: prevRating,
          seq: seq,
          gapMs: inSessionGap,
          localDate: dayKey,
          localHour: dt.hour,
        );
      }

      lastCardTs[ev.cardId] = ev.ts;
      lastCardRating[ev.cardId] = ev.rating;
      prevEventTs = ev.ts;
    }

    // 4) 分批拉取窗口内词卡的元数据与 SRS 快照（每批 <=400，规避 SQLite 999 变量上限）
    final wordMetas = <String, _WordMeta>{};
    final srsMap = <String, Map<String, Object?>>{};
    final idList = windowCardIds.toList();
    for (var i = 0; i < idList.length; i += 400) {
      final chunk = idList.sublist(i, math.min(i + 400, idList.length));
      final placeholders = List.filled(chunk.length, '?').join(',');
      final wRows = await db.rawQuery(
        'SELECT id, tier, phrase_tier, phrase_kind, word_class, rank, '
        'no_freq, affixes, topics, user_word FROM words WHERE id IN ($placeholders)',
        chunk,
      );
      for (final r in wRows) {
        final id = r['id'] as String;
        final isCustom = ((r['user_word'] as num?)?.toInt() ?? 0) == 1;
        final topicsRaw = (r['topics'] as String? ?? '').trim();
        final topics = isCustom || topicsRaw.isEmpty
            ? const <String>[]
            : topicsRaw
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .take(3)
                .toList();
        final ax = (r['affixes'] as String? ?? '').trim();
        wordMetas[id] = _WordMeta(
          isCustom: isCustom,
          tier: isCustom ? 'custom' : ((r['tier'] as String?)?.trim().isNotEmpty == true ? (r['tier'] as String).trim() : 'unknown'),
          phraseTier: isCustom ? '' : (r['phrase_tier'] as String? ?? '').trim(),
          phraseKind: isCustom ? '' : (r['phrase_kind'] as String? ?? '').trim(),
          wordClass: isCustom ? '' : (r['word_class'] as String? ?? '').trim(),
          rank: isCustom ? null : (r['rank'] as num?)?.toInt(),
          noFreq: !isCustom && (((r['no_freq'] as num?)?.toInt() ?? 0) == 1),
          hasAffix: !isCustom && ax.isNotEmpty && ax != '[]',
          topics: topics,
        );
      }

      final sRows = await db.rawQuery(
        'SELECT card_id, stability, difficulty, due, last_review, reps, '
        'lapses, state, first_seen FROM srs WHERE card_id IN ($placeholders)',
        chunk,
      );
      for (final r in sRows) {
        srsMap[r['card_id'] as String] = Map<String, Object?>.from(r);
      }
    }

    // 5) 读取 meta（只读取白名单键值，严禁碰 ai_key / 同步码 / 对话原文）
    final metaRows = await db.query('meta');
    final metaMap = <String, String>{
      for (final r in metaRows)
        if (r['k'] is String && r['v'] != null)
          r['k'] as String: r['v'].toString(),
    };

    final checkinKeys = <String>{
      for (final k in metaMap.keys)
        if (k.startsWith('checkin:')) k.substring('checkin:'.length),
    };
    final windowCheckinDays = _countCheckinsInRange(checkinKeys, startDay, endDay);
    final streakStats = _computeStreaks(checkinKeys, endDay);

    // 6) 组装脱敏事件流与聚合统计
    final events = <_EnrichedEvent>[];
    final hourHistogram = List<int>.filled(24, 0);
    final ratingAll = <int>[0, 0, 0, 0];
    final ratingFirstOfDay = <int>[0, 0, 0, 0];
    final gaps = <int>[];
    var totalStudyMs = 0;
    var sameDayRelearnEvents = 0;
    var reviewFirstOk = 0;
    var reviewFirstTotal = 0;

    final windowWords = <String>{};
    final windowNewWords = <String>{};
    final windowCardAnswers = <String, int>{};
    final windowCardLapses = <String, int>{};

    // 面板日桶
    final dayAnswers = <String, int>{};
    final dayWords = <String, Set<String>>{};
    final dayNewWords = <String, Set<String>>{};
    final dayStudyMs = <String, int>{};
    final dayFirst = <String, List<int>>{};
    final dayAll = <String, List<int>>{};
    final dayRevFirstOk = <String, int>{};
    final dayRevFirstTotal = <String, int>{};

    // 间隔保留率分档（基于「当日首次作答且非新学」消除重学与幸存者偏差）
    final intervalBuckets = <String, List<int>>{
      '0d': [0, 0],
      '1d': [0, 0],
      '2-3d': [0, 0],
      '4-7d': [0, 0],
      '8-14d': [0, 0],
      '15-21d': [0, 0],
      '22+d': [0, 0],
    };

    // 分层与词性统计（触达词数 & 复习首答正确率）
    final tierWords = <String, Set<String>>{};
    final tierRevStats = <String, List<int>>{}; // [ok, total]
    final posWords = <String, Set<String>>{};
    final posRevStats = <String, List<int>>{};

    for (final ev in windowRaw) {
      final pm = prevMetaByLogId[ev.id]!;
      final wm = wordMetas[ev.cardId] ?? const _WordMeta();
      final exportId =
          wm.isCustom ? _pseudonymizeCustomId(ev.cardId) : ev.cardId;
      final elapsedDays = pm.prevTs == null
          ? null
          : Fsrs.elapsedDaysSince(
              DateTime.fromMillisecondsSinceEpoch(pm.prevTs!),
              DateTime.fromMillisecondsSinceEpoch(ev.ts),
            );
      final snap = srsMap[ev.cardId];

      final e = _EnrichedEvent(
        id: ev.id,
        exportCardId: exportId,
        ts: ev.ts,
        localDate: pm.localDate,
        localHour: pm.localHour,
        rating: ev.rating,
        isNew: pm.isNew,
        isFirstOfDay: pm.isFirstOfDay,
        prevReviewTs: pm.prevTs,
        elapsedDays: elapsedDays,
        prevRating: pm.prevRating,
        attemptSeqOnCard: pm.seq,
        inSessionGapMs: pm.gapMs,
        isCustom: wm.isCustom,
        tier: wm.tier,
        phraseTier: wm.phraseTier,
        phraseKind: wm.phraseKind,
        wordClass: wm.wordClass,
        rank: wm.rank,
        noFreq: wm.noFreq,
        hasAffix: wm.hasAffix,
        topics: wm.topics,
        snapshot: snap,
      );
      events.add(e);

      final rIdx = ev.rating.clamp(0, 3);
      final recalled = ev.rating >= 2;
      ratingAll[rIdx]++;
      hourHistogram[pm.localHour]++;
      if (pm.gapMs != null) {
        totalStudyMs += pm.gapMs!;
        gaps.add(pm.gapMs!);
        dayStudyMs[pm.localDate] = (dayStudyMs[pm.localDate] ?? 0) + pm.gapMs!;
      }

      windowWords.add(ev.cardId);
      if (pm.isNew) windowNewWords.add(ev.cardId);
      windowCardAnswers[ev.cardId] = (windowCardAnswers[ev.cardId] ?? 0) + 1;
      if (ev.rating == 0) {
        windowCardLapses[ev.cardId] = (windowCardLapses[ev.cardId] ?? 0) + 1;
      }

      dayAnswers[pm.localDate] = (dayAnswers[pm.localDate] ?? 0) + 1;
      (dayWords[pm.localDate] ??= <String>{}).add(ev.cardId);
      if (pm.isNew) {
        (dayNewWords[pm.localDate] ??= <String>{}).add(ev.cardId);
      }
      final da = dayAll.putIfAbsent(pm.localDate, () => [0, 0, 0, 0]);
      da[rIdx]++;

      final tierKey = wm.tier;
      (tierWords[tierKey] ??= <String>{}).add(ev.cardId);
      final posKey = wm.wordClass.isEmpty
          ? (wm.isCustom ? 'custom' : (wm.tier == 'phrase' ? 'phrase' : 'unspecified'))
          : wm.wordClass;
      (posWords[posKey] ??= <String>{}).add(ev.cardId);

      if (pm.isFirstOfDay) {
        ratingFirstOfDay[rIdx]++;
        final df = dayFirst.putIfAbsent(pm.localDate, () => [0, 0, 0, 0]);
        df[rIdx]++;
        if (!pm.isNew) {
          reviewFirstTotal++;
          if (recalled) reviewFirstOk++;
          dayRevFirstTotal[pm.localDate] = (dayRevFirstTotal[pm.localDate] ?? 0) + 1;
          if (recalled) {
            dayRevFirstOk[pm.localDate] = (dayRevFirstOk[pm.localDate] ?? 0) + 1;
          }
          final bucket = _intervalBucket(elapsedDays ?? 0);
          intervalBuckets[bucket]![1]++;
          if (recalled) intervalBuckets[bucket]![0]++;
          final tsBucket = tierRevStats.putIfAbsent(tierKey, () => [0, 0]);
          tsBucket[1]++;
          if (recalled) tsBucket[0]++;
          final psBucket = posRevStats.putIfAbsent(posKey, () => [0, 0]);
          psBucket[1]++;
          if (recalled) psBucket[0]++;
        }
      } else {
        sameDayRelearnEvents++;
      }
    }

    // 7) 连续日期面板（无学习的日期也补 0，便于直接画图 / 算留存率）
    final dailyPanel = <Map<String, Object?>>[];
    var activeDays = 0;
    for (var i = 0; i < panelDayCount; i++) {
      final d = startDay.add(Duration(days: i));
      final dk = _localDayKey(d);
      final ans = dayAnswers[dk] ?? 0;
      if (ans > 0) activeDays++;
      final uniq = dayWords[dk]?.length ?? 0;
      final newW = dayNewWords[dk]?.length ?? 0;
      final df = dayFirst[dk] ?? const [0, 0, 0, 0];
      final da = dayAll[dk] ?? const [0, 0, 0, 0];
      final rTot = dayRevFirstTotal[dk] ?? 0;
      final rOk = dayRevFirstOk[dk] ?? 0;
      dailyPanel.add({
        'date': dk,
        'dayIndex': i + 1,
        'checkin': checkinKeys.contains(dk),
        'answers': ans,
        'uniqueWords': uniq,
        'newWords': newW,
        'reviewWords': math.max(0, uniq - newW),
        'studySeconds': ((dayStudyMs[dk] ?? 0) / 1000).round(),
        'firstOfDay': {
          'again': df[0],
          'hard': df[1],
          'good': df[2],
          'easy': df[3],
        },
        'allAttempts': {
          'again': da[0],
          'hard': da[1],
          'good': da[2],
          'easy': da[3],
        },
        'reviewFirstRecallRate':
            rTot == 0 ? null : double.parse((rOk / rTot).toStringAsFixed(4)),
      });
    }

    // 8) 窗口内词卡 SRS 快照（仅元数据 + FSRS 参数）
    final cardSnapshots = <Map<String, Object?>>[];
    for (final id in idList..sort()) {
      final wm = wordMetas[id] ?? const _WordMeta();
      final snap = srsMap[id];
      cardSnapshots.add({
        'cardId': wm.isCustom ? _pseudonymizeCustomId(id) : id,
        'isCustom': wm.isCustom,
        'tier': wm.tier,
        if (wm.phraseTier.isNotEmpty) 'phraseTier': wm.phraseTier,
        if (wm.wordClass.isNotEmpty) 'wordClass': wm.wordClass,
        'rank': wm.rank,
        'windowAnswers': windowCardAnswers[id] ?? 0,
        'windowLapses': windowCardLapses[id] ?? 0,
        'firstSeenTs': snap?['first_seen'],
        'lastReviewTs': snap?['last_review'],
        'reps': snap?['reps'],
        'lapses': snap?['lapses'],
        'state': snap?['state'],
        'stability': _roundOpt(snap?['stability'], 4),
        'difficulty': _roundOpt(snap?['difficulty'], 4),
        'dueTs': snap?['due'],
      });
    }

    // 9) 语法 / 四大工坊 / 阅读 / 自建与编辑计数（严格脱敏，不含文本内容）
    final gpRows = await db.rawQuery(
      'SELECT COUNT(*) AS seen, '
      'SUM(CASE WHEN COALESCE(starred,0)=1 THEN 1 ELSE 0 END) AS starred, '
      'SUM(COALESCE(drill_ok,0)) AS ok, '
      'SUM(COALESCE(drill_total,0)) AS tot '
      'FROM grammar_progress',
    );
    final gp = gpRows.first;
    final drillOk = (gp['ok'] as num?)?.toInt() ?? 0;
    final drillTot = (gp['tot'] as num?)?.toInt() ?? 0;

    final gwStats = _countGrammarWrongInWindow(
      metaMap['log.grammar_wrong'],
      startMs,
      endExclusiveMs,
    );
    final searchCountInWindow = _countTsItemsInWindow(
      metaMap['log.search'],
      startMs,
      endExclusiveMs,
    );

    final listen = ListeningProgress.fromJsonString(metaMap['listening_progress_v1']);
    final speak = SpeakingProgress.fromJsonString(metaMap['speaking_progress_v1']);
    final write = WritingProgress.fromJsonString(metaMap['writing_progress_v1']);
    final trans = TranslationProgress.fromJsonString(metaMap['translation_progress_v1']);

    final customWordsCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM words WHERE COALESCE(user_word,0)=1'),
        ) ??
        0;
    final userEditsCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM user_edit'),
        ) ??
        0;
    final wordListsCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM word_list'),
        ) ??
        0;
    final planCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM plan'),
        ) ??
        0;

    // 10) 响应间隔分位数（<=60s 内的代理思考耗时）
    gaps.sort();
    final medianGapMs = _percentile(gaps, 0.50);
    final p90GapMs = _percentile(gaps, 0.90);

    final data = <String, Object?>{
      'format': kResearchExportFormat,
      'formatVersion': kResearchExportVersion,
      'meta': {
        'participantId': cleanPid,
        'exportedAt': refNow.toIso8601String(),
        'exportedAtMs': refNowMs,
        'windowSlug': window.slug,
        'windowDays': window.days,
        'windowStartDate': _localDayKey(startDay),
        'windowEndDate': _localDayKey(endDay),
        'panelDayCount': panelDayCount,
        'timezone': timezoneName.isEmpty ? refNow.timeZoneName : timezoneName,
        'timezoneOffsetMin': refNow.timeZoneOffset.inMinutes,
        'dayBoundaryHour': 0,
        'appVersion': appVersion,
        'buildNumber': buildNumber,
        'edition': edition,
        'platform': platform,
        'schemaVersion': schemaVersion,
        'dataVersion': dataVersion,
        'studyConfig': {
          'newQuota': int.tryParse(metaMap['new_quota'] ?? ''),
          'targetRetention': double.tryParse(metaMap['retention'] ?? ''),
          'studyMode': metaMap['study_mode'],
          'currentBook': metaMap['current_book'],
          'fsrsLoadBalance': metaMap['fsrs_load_balance'],
          'fsrsPersonalized': (metaMap['fsrs_w'] ?? '').trim().isNotEmpty,
          'fsrsWeightsUpdatedAt': int.tryParse(metaMap['fsrs_w_ts'] ?? ''),
          'enrolledPlanCount': planCount,
        },
        'privacy': {
          'excludedSecrets': [
            'ai_key',
            'cloud_sync_code',
            'ai_chat',
            'writing_drafts_text',
            'user_edit_text',
            'learner_memory_text',
            'search_query_text',
            'custom_word_text',
          ],
          'customCardIdHashing': 'fnv1a-32',
        },
      },
      'baseline': {
        'earliestLogTs': earliestLogTs,
        'priorTotalAnswers': priorTotalAnswers,
        'priorUniqueWords': priorUniqueWords.length,
        'priorActiveDays': priorActiveDays.length,
        'startedFromZeroInWindow': priorTotalAnswers == 0,
      },
      'summary': {
        'activeDays': activeDays,
        'checkinDays': windowCheckinDays,
        'currentStreakDays': streakStats.current,
        'bestStreakDays': streakStats.best,
        'totalAnswers': windowRaw.length,
        'uniqueWordsTouched': windowWords.length,
        'newWordsIntroduced': windowNewWords.length,
        'reviewWords': math.max(0, windowWords.length - windowNewWords.length),
        'sameDayRelearnEvents': sameDayRelearnEvents,
        'totalStudySeconds': (totalStudyMs / 1000).round(),
        'medianInterAnswerMs': medianGapMs,
        'p90InterAnswerMs': p90GapMs,
        'ratingCountsAll': {
          'again': ratingAll[0],
          'hard': ratingAll[1],
          'good': ratingAll[2],
          'easy': ratingAll[3],
        },
        'ratingCountsFirstOfDay': {
          'again': ratingFirstOfDay[0],
          'hard': ratingFirstOfDay[1],
          'good': ratingFirstOfDay[2],
          'easy': ratingFirstOfDay[3],
        },
        'firstOfDayReviewTotal': reviewFirstTotal,
        'firstOfDayReviewRecalled': reviewFirstOk,
        'firstOfDayReviewRecallRate': reviewFirstTotal == 0
            ? null
            : double.parse((reviewFirstOk / reviewFirstTotal).toStringAsFixed(4)),
        'retentionByInterval': [
          for (final entry in intervalBuckets.entries)
            {
              'bin': entry.key,
              'recalled': entry.value[0],
              'total': entry.value[1],
              'recallRate': entry.value[1] == 0
                  ? null
                  : double.parse((entry.value[0] / entry.value[1]).toStringAsFixed(4)),
            },
        ],
        'tierBreakdown': _formatBreakdown(tierWords, tierRevStats),
        'wordClassBreakdown': _formatBreakdown(posWords, posRevStats),
        'studyHourHistogram24': hourHistogram,
      },
      'dailyPanel': dailyPanel,
      'events': [for (final e in events) e.toJson()],
      'cardSnapshots': cardSnapshots,
      'multimodal': {
        'grammar': {
          'pagesSeen': (gp['seen'] as num?)?.toInt() ?? 0,
          'pagesStarred': (gp['starred'] as num?)?.toInt() ?? 0,
          'drillOk': drillOk,
          'drillTotal': drillTot,
          'drillAccuracy': drillTot == 0
              ? null
              : double.parse((drillOk / drillTot).toStringAsFixed(4)),
          'wrongCountInWindow': gwStats.count,
          'wrongPagesInWindow': gwStats.byPage,
        },
        'searchCountInWindow': searchCountInWindow,
        'workshops': {
          'listening': {
            'doneCount': listen.doneIds.length,
            'wrongCount': listen.wrongIds.length,
            'dueCount': _countDue(listen.nextReviewMs.values, refNowMs),
          },
          'speaking': {
            'doneCount': speak.doneIds.length,
            'wrongCount': speak.wrongIds.length,
            'dueCount': _countDue(speak.nextReviewMs.values, refNowMs),
          },
          'writing': {
            'doneCount': write.doneIds.length,
            'wrongCount': write.wrongIds.length,
            'dueCount': _countDue(write.nextReviewMs.values, refNowMs),
            'draftCount': _jsonListLength(metaMap['writing_drafts_v1']),
          },
          'translation': {
            'doneCount': trans.done.length,
            'wrongCount': trans.wrong.length,
            'dueCount': _countDue(trans.nextReviewAt.values, refNowMs),
            'zh2idCount': trans.zh2idCount,
            'id2zhCount': trans.id2zhCount,
            'recordedAttempts': trans.history.values
                .fold<int>(0, (acc, list) => acc + list.length),
          },
          'reading': {
            'articlesReadCount': _jsonListLength(metaMap['reader_history_v1']),
          },
        },
        'userAssetsCountsOnly': {
          'customWordsCount': customWordsCount,
          'userEditsCount': userEditsCount,
          'wordListsCount': wordListsCount,
        },
      },
      'dataDictionary': {
        'ratingScale': {
          '0': 'again (再记 / 不认识)',
          '1': 'hard (吃力 / 勉强)',
          '2': 'good (记得 / 认识)',
          '3': 'easy (轻松 / 已掌握)',
        },
        'ankiRatingScale': 'rating + 1 (1..4, directly compatible with fsrs-optimizer)',
        'firstOfDayReviewRecallRate':
            '(good + easy) / total on first attempt per card per local day, excluding brand-new cards (isNew=true)',
        'inSessionGapMs':
            'ms elapsed since previous study_log event when 0 < gap <= 60000; null otherwise (session break)',
        'totalStudySeconds':
            'sum of inSessionGapMs / 1000 (consistent with app Statistics page)',
      },
    };

    return ResearchExportBundle._(
      data: data,
      events: events,
      window: window,
      participantId: cleanPid,
    );
  }

  static String _intervalBucket(double days) {
    if (days < 1.0) return '0d';
    if (days < 2.0) return '1d';
    if (days < 4.0) return '2-3d';
    if (days < 8.0) return '4-7d';
    if (days < 15.0) return '8-14d';
    if (days < 22.0) return '15-21d';
    return '22+d';
  }

  static int _countDue(Iterable<int> tsList, int nowMs) {
    var n = 0;
    for (final ts in tsList) {
      if (ts <= nowMs) n++;
    }
    return n;
  }

  static int _countCheckinsInRange(
    Set<String> checkinKeys,
    DateTime startDay,
    DateTime endDay,
  ) {
    final startKey = _localDayKey(startDay);
    final endKey = _localDayKey(endDay);
    var n = 0;
    for (final k in checkinKeys) {
      if (k.compareTo(startKey) >= 0 && k.compareTo(endKey) <= 0) n++;
    }
    return n;
  }

  static ({int current, int best}) _computeStreaks(
    Set<String> checkinKeys,
    DateTime today,
  ) {
    if (checkinKeys.isEmpty) return (current: 0, best: 0);
    final sorted = checkinKeys.toList()..sort();
    var best = 1;
    var run = 1;
    DateTime? prev;
    for (final k in sorted) {
      final dt = DateTime.tryParse(k);
      if (dt == null) continue;
      if (prev != null && dt.difference(prev).inDays == 1) {
        run++;
        if (run > best) best = run;
      } else if (prev == null || dt.difference(prev).inDays > 1) {
        run = 1;
      }
      prev = dt;
    }

    var cur = 0;
    var d = _dayStart(today);
    if (!checkinKeys.contains(_localDayKey(d))) {
      d = d.subtract(const Duration(days: 1));
    }
    while (checkinKeys.contains(_localDayKey(d))) {
      cur++;
      d = d.subtract(const Duration(days: 1));
    }
    return (current: cur, best: best);
  }

  static ({int count, Map<String, int> byPage}) _countGrammarWrongInWindow(
    String? raw,
    int startMs,
    int endExclusiveMs,
  ) {
    if (raw == null || raw.isEmpty) return (count: 0, byPage: const {});
    try {
      final list = jsonDecode(raw);
      if (list is! List) return (count: 0, byPage: const {});
      var count = 0;
      final byPage = <String, int>{};
      for (final item in list) {
        if (item is! Map) continue;
        final ts = (item['ts'] as num?)?.toInt() ?? 0;
        if (ts < startMs || ts >= endExclusiveMs) continue;
        count++;
        final page = (item['page'] ?? 'unknown').toString();
        byPage[page] = (byPage[page] ?? 0) + 1;
      }
      return (count: count, byPage: byPage);
    } catch (_) {
      return (count: 0, byPage: const {});
    }
  }

  static int _countTsItemsInWindow(
    String? raw,
    int startMs,
    int endExclusiveMs,
  ) {
    if (raw == null || raw.isEmpty) return 0;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return 0;
      var count = 0;
      for (final item in list) {
        if (item is! Map) continue;
        final ts = (item['ts'] as num?)?.toInt() ?? 0;
        if (ts >= startMs && ts < endExclusiveMs) count++;
      }
      return count;
    } catch (_) {
      return 0;
    }
  }

  static int _jsonListLength(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 0;
    try {
      final obj = jsonDecode(raw);
      return obj is List ? obj.length : 0;
    } catch (_) {
      return 0;
    }
  }

  static int? _percentile(List<int> sorted, double q) {
    if (sorted.isEmpty) return null;
    final idx = ((sorted.length - 1) * q).round().clamp(0, sorted.length - 1);
    return sorted[idx];
  }

  static List<Map<String, Object?>> _formatBreakdown(
    Map<String, Set<String>> wordsByKey,
    Map<String, List<int>> revByKey,
  ) {
    final keys = wordsByKey.keys.toList()
      ..sort((a, b) => wordsByKey[b]!.length.compareTo(wordsByKey[a]!.length));
    return [
      for (final k in keys)
        () {
          final rev = revByKey[k] ?? const [0, 0];
          return <String, Object?>{
            'key': k,
            'uniqueWords': wordsByKey[k]!.length,
            'reviewFirstOk': rev[0],
            'reviewFirstTotal': rev[1],
            'reviewFirstRecallRate': rev[1] == 0
                ? null
                : double.parse((rev[0] / rev[1]).toStringAsFixed(4)),
          };
        }(),
    ];
  }

  static double? _roundOpt(Object? v, int decimals) {
    if (v is! num) return null;
    final f = v.toDouble();
    if (!f.isFinite) return null;
    final p = math.pow(10, decimals);
    return (f * p).round() / p;
  }
}

String _fmtDouble(Object? v) {
  if (v is! num) return '';
  final f = v.toDouble();
  return f.isFinite ? f.toStringAsFixed(4) : '';
}

String _csvCell(String s) {
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}
