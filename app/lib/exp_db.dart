/// 21 天印尼语 FSRS-6 2×2 实验沙盒独立存储层（`katamemo_exp_v1.db`）。
///
/// 架构铁律：
/// 1. **彻底物理隔离**：使用独立 SQLite 文件 `katamemo_exp_v1.db`，**绝不写主 App 的
///    `katamemo.db`**，不占主 App 每日额度，不碰主 App `srs`/`study_log`/`plan`/`user_edit`。
/// 2. **只读协变量采集**：入组/导出时仅以只读方式统计主 App 既有学习记录
///    （`priorAppUser`、`priorMainSrsReps`、`mainAppOverlapCount`），供论文分层控制。
/// 3. **Anki V3 非破坏性答题触发埋葬（`buried_until_day`）**：打开仪表盘只读预览，
///    绝不改写 `due_day` 或提前递增 `buried_count`；仅当用户实际作答同根 `DB` 卡时，
///    在同一次 SQLite 事务中原子落盘 `buried_until_day = todayDay`（次日 04:00 自动解埋）。
/// 4. **Android + Web 双端兼容 · 知情同意 · 双轨可控提交**：
///    - 统一走 `platform/io_shim.dart` 与 `ensureWebDatabaseFactory()`，支持 Android APK
///      与 Web 浏览器（iOS/macOS/PC）；
///    - 入组一键纯随机分配拉丁方分臂（零个人输入、零 PII）；
///    - 绝不后台偷传：仅在用户主动点击「手动发送」或「保存/下载本地 JSON」时才导出。
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'exp_crypto.dart';
import 'exp_scheduler.dart';
import 'platform/io_shim.dart';
import 'version.dart';

const String kExpDbFileName = 'katamemo_exp_v1.db';
const String kExpCorpusAssetPath = 'assets/data/exp_corpus_v1.json';
const String kExpExportFormat = 'katamemo-exp-v1';
const int kExpExportSchemaVersion = 1;
const int kExpTargetDays = 21;
const String kExpDefaultSubmitUrl = 'https://katamemo.com/api/research/submit';

/// 单张实验卡的静态内容（自包含于 `exp_corpus_v1.json`，不受主库用户编辑干扰）。
class ExpCardContent {
  final String id;
  final String word;
  final String pos;
  final String zh;
  final String audio;
  final String tier;
  final int? rank;
  final String rootId;
  final int setIndex; // 0..3；filler 为 -1
  final String affixCat; // 'root' / 'meN-kan' / ... / 'filler'
  final String affixHint; // 仅本卡自身词缀拆解说明（绝不列出同族其他派生词）
  final String exI;
  final String exZ;
  final bool isFiller;

  const ExpCardContent({
    required this.id,
    required this.word,
    required this.pos,
    required this.zh,
    required this.audio,
    required this.tier,
    required this.rank,
    required this.rootId,
    required this.setIndex,
    required this.affixCat,
    required this.affixHint,
    required this.exI,
    required this.exZ,
    required this.isFiller,
  });

  String get posZh {
    switch (pos.trim().toLowerCase()) {
      case 'v':
        return '动词';
      case 'n':
        return '名词';
      case 'a':
      case 'adj':
        return '形容词';
      case 'adv':
        return '副词';
      default:
        return pos.trim();
    }
  }
}

/// 120 词实验语料库（24 词族 × 4 词 = 96 实验卡 + 24 孤立填充词）。
class ExpCorpus {
  final int version;
  final String design;
  final List<ExpRootFamily> families;
  final List<String> fillerIds;
  final Map<String, ExpCardContent> cardsById;

  const ExpCorpus({
    required this.version,
    required this.design,
    required this.families,
    required this.fillerIds,
    required this.cardsById,
  });

  int get totalCards => cardsById.length;

  static ExpCorpus? _cachedCorpus;

  static Future<ExpCorpus> loadFromAssets() async {
    final cached = _cachedCorpus;
    if (cached != null) return cached;
    final raw = await rootBundle.loadString(kExpCorpusAssetPath, cache: false);
    final parsed = ExpCorpus.fromJsonString(raw);
    _cachedCorpus = parsed;
    return parsed;
  }

  factory ExpCorpus.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final version = (map['version'] as num?)?.toInt() ?? 1;
    final design = (map['design'] as String?) ?? '';
    final families = <ExpRootFamily>[];
    final cardsById = <String, ExpCardContent>{};

    for (final fRaw in (map['families'] as List<dynamic>? ?? const [])) {
      final f = fRaw as Map<String, dynamic>;
      final rootId = f['rootId'] as String;
      final setIndex = (f['setIndex'] as num).toInt();
      final ids = <String>[];
      for (final cRaw in (f['cards'] as List<dynamic>)) {
        final c = cRaw as Map<String, dynamic>;
        final id = c['id'] as String;
        ids.add(id);
        cardsById[id] = ExpCardContent(
          id: id,
          word: (c['word'] as String?) ?? id,
          pos: (c['pos'] as String?) ?? '',
          zh: (c['zh'] as String?) ?? '',
          audio: (c['audio'] as String?) ?? '',
          tier: (c['tier'] as String?) ?? '',
          rank: (c['rank'] as num?)?.toInt(),
          rootId: rootId,
          setIndex: setIndex,
          affixCat: (c['affixCat'] as String?) ?? '',
          affixHint: (c['affixHint'] as String?) ?? '',
          exI: (c['exI'] as String?) ?? '',
          exZ: (c['exZ'] as String?) ?? '',
          isFiller: false,
        );
      }
      families.add(
        ExpRootFamily(rootId: rootId, setIndex: setIndex, cardIds: ids),
      );
    }

    final fillerIds = <String>[];
    for (final cRaw in (map['fillers'] as List<dynamic>? ?? const [])) {
      final c = cRaw as Map<String, dynamic>;
      final id = c['id'] as String;
      fillerIds.add(id);
      cardsById[id] = ExpCardContent(
        id: id,
        word: (c['word'] as String?) ?? id,
        pos: (c['pos'] as String?) ?? '',
        zh: (c['zh'] as String?) ?? '',
        audio: (c['audio'] as String?) ?? '',
        tier: (c['tier'] as String?) ?? '',
        rank: (c['rank'] as num?)?.toInt(),
        rootId: 'filler:$id',
        setIndex: -1,
        affixCat: 'filler',
        affixHint: '',
        exI: (c['exI'] as String?) ?? '',
        exZ: (c['exZ'] as String?) ?? '',
        isFiller: true,
      );
    }

    return ExpCorpus(
      version: version,
      design: design,
      families: families,
      fillerIds: fillerIds,
      cardsById: cardsById,
    );
  }
}

/// 主 App 既有学习背景的只读协变量（零写操作，用于区分老用户/新用户）。
class ExpMainAppCovariates {
  final bool priorAppUser;
  final int priorMainSrsReps;
  final int mainAppOverlapCount;

  const ExpMainAppCovariates({
    this.priorAppUser = false,
    this.priorMainSrsReps = 0,
    this.mainAppOverlapCount = 0,
  });

  /// 只读查询主 App `katamemo.db`（容错：任何异常均安全降级为 0）。
  static Future<ExpMainAppCovariates> snapshotFromMainDb(
    Database? mainDb,
    Iterable<String> expCardIds,
  ) async {
    if (mainDb == null || !mainDb.isOpen) {
      return const ExpMainAppCovariates();
    }
    try {
      final repRows = await mainDb.rawQuery(
        'SELECT COALESCE(SUM(reps), 0) AS total_reps, COUNT(*) AS cnt FROM srs WHERE reps > 0',
      );
      final totalReps = (repRows.first['total_reps'] as num?)?.toInt() ?? 0;
      final srsCnt = (repRows.first['cnt'] as num?)?.toInt() ?? 0;

      final ids = expCardIds.toList();
      var overlap = 0;
      if (ids.isNotEmpty) {
        final ph = List.filled(ids.length, '?').join(',');
        final ovRows = await mainDb.rawQuery(
          'SELECT COUNT(*) AS cnt FROM srs WHERE reps > 0 AND card_id IN ($ph)',
          ids,
        );
        overlap = (ovRows.first['cnt'] as num?)?.toInt() ?? 0;
      }

      return ExpMainAppCovariates(
        priorAppUser: srsCnt > 0 || totalReps > 0,
        priorMainSrsReps: totalReps,
        mainAppOverlapCount: overlap,
      );
    } catch (_) {
      return const ExpMainAppCovariates();
    }
  }
}

/// 实验入组元数据与宏观进度快照。
class ExpEnrollmentMeta {
  final String participantId;
  final int arm;
  final int enrolledAtMs;
  final int enrolledDay;
  final int corpusVersion;
  final ExpMainAppCovariates covariates;
  final int? lastUploadedAtMs;
  final String? lastUploadReceipt;

  const ExpEnrollmentMeta({
    required this.participantId,
    required this.arm,
    required this.enrolledAtMs,
    required this.enrolledDay,
    required this.corpusVersion,
    required this.covariates,
    this.lastUploadedAtMs,
    this.lastUploadReceipt,
  });

  /// 当前处于实验第几天（1-indexed，入组当天为 Day 1）。
  int expDayAt(DateTime now) {
    final d = ExpFsrsMath.dayIndexLocal(now) - enrolledDay + 1;
    return d < 1 ? 1 : d;
  }
}

/// 沙盒仪表盘进度摘要。
class ExpProgressSummary {
  final int expDay;
  final int activeDays;
  final int totalCards;
  final int learnedCards;
  final int dueReviewCount;
  final int todayNewCount;
  final int todayDoneCount;
  final int completedEncodingSessions;
  final int totalLogs;
  final int priorKnownCount;
  final int totalBuriedCount;

  const ExpProgressSummary({
    required this.expDay,
    required this.activeDays,
    required this.totalCards,
    required this.learnedCards,
    required this.dueReviewCount,
    required this.todayNewCount,
    required this.todayDoneCount,
    required this.completedEncodingSessions,
    required this.totalLogs,
    required this.priorKnownCount,
    required this.totalBuriedCount,
  });

  bool get todayAllDone => dueReviewCount == 0 && todayNewCount == 0;
  bool get allNewSessionsFinished => completedEncodingSessions >= 12;
}

/// 当日待学队列（复习优先，随后最多 1 个对称新学会话 = 10 新词）。
class ExpTodayQueue {
  final List<String> reviewCardIds;
  final List<String> newCardIds;
  final int? activeSessionIdx; // 0..11；纯复习期为 null
  final int buriedTodayCount;

  const ExpTodayQueue({
    required this.reviewCardIds,
    required this.newCardIds,
    required this.activeSessionIdx,
    required this.buriedTodayCount,
  });

  List<String> get combinedCardIds => [...reviewCardIds, ...newCardIds];
  bool get isEmpty => reviewCardIds.isEmpty && newCardIds.isEmpty;
}

/// 独立实验沙盒 SQLite 存储。
class ExpDb {
  final Database _db;
  ExpDb._(this._db);

  bool get isOpen => _db.isOpen;

  /// 打开独立数据库 `katamemo_exp_v1.db`（兼容 Android / Web；测试可传 `inMemoryDatabasePath`）。
  static Future<ExpDb> open({String? pathOverride}) async {
    ensureWebDatabaseFactory();
    final dbPath = pathOverride ??
        (kIsWeb
            ? kExpDbFileName
            : p.join(await getDatabasesPath(), kExpDbFileName));
    final db = await openDatabase(
      dbPath,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE exp_meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE exp_srs (
            card_id TEXT PRIMARY KEY,
            root_id TEXT NOT NULL,
            cond TEXT NOT NULL,
            phase INTEGER NOT NULL,
            stability REAL NOT NULL,
            difficulty REAL NOT NULL,
            reps INTEGER NOT NULL,
            lapses INTEGER NOT NULL,
            first_seen_day INTEGER,
            last_review_day INTEGER,
            last_review_ts INTEGER,
            due_day INTEGER,
            buried_until_day INTEGER,
            buried_count INTEGER NOT NULL DEFAULT 0,
            total_buried_count INTEGER NOT NULL DEFAULT 0,
            prior_known INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE exp_schedule (
            session_idx INTEGER NOT NULL,
            pos_idx INTEGER NOT NULL,
            card_id TEXT NOT NULL,
            PRIMARY KEY (session_idx, pos_idx)
          )
        ''');
        await db.execute('''
          CREATE TABLE exp_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            ts_ms INTEGER NOT NULL,
            local_date TEXT NOT NULL,
            day_index INTEGER NOT NULL,
            exp_day INTEGER NOT NULL,
            session_idx INTEGER,
            card_id TEXT NOT NULL,
            root_id TEXT NOT NULL,
            cond TEXT NOT NULL,
            is_new INTEGER NOT NULL,
            is_intraday INTEGER NOT NULL,
            rating INTEGER NOT NULL,
            anki_rating INTEGER NOT NULL,
            flip_ms INTEGER NOT NULL,
            back_ms INTEGER NOT NULL,
            rt_ms INTEGER NOT NULL,
            elapsed_days REAL NOT NULL,
            r_pred_before REAL NOT NULL,
            s_before REAL NOT NULL,
            d_before REAL NOT NULL,
            s_after REAL NOT NULL,
            d_after REAL NOT NULL,
            raw_ivl REAL NOT NULL,
            sched_ivl INTEGER NOT NULL,
            fuzz_min INTEGER NOT NULL,
            fuzz_max INTEGER NOT NULL,
            dispersed_by_fuzz INTEGER NOT NULL,
            buried_before INTEGER NOT NULL,
            prior_known_marked INTEGER NOT NULL,
            audio_plays INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
            'CREATE INDEX idx_exp_log_day ON exp_log(day_index, card_id)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE exp_srs ADD COLUMN buried_until_day INTEGER',
          );
        }
      },
    );
    return ExpDb._(db);
  }

  Future<void> close() => _db.close();

  Future<String?> _getMeta(String key) async {
    final rows =
        await _db.query('exp_meta', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> _setMeta(String key, String value) async {
    await _db.insert(
      'exp_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, String>> loadAllMeta() async {
    final rows = await _db.query('exp_meta');
    return {
      for (final r in rows) r['key'] as String: r['value'] as String,
    };
  }

  /// 是否已入组。
  Future<ExpEnrollmentMeta?> getEnrollment({
    Map<String, String>? preloadedMeta,
  }) async {
    final meta = preloadedMeta ?? await loadAllMeta();
    final pid = meta['participant_id'];
    if (pid == null || pid.isEmpty) return null;
    final arm = int.tryParse(meta['arm'] ?? '') ?? 0;
    final enrolledAtMs = int.tryParse(meta['enrolled_at_ms'] ?? '') ?? 0;
    final enrolledDay = int.tryParse(meta['enrolled_day'] ?? '') ?? 0;
    final corpusVersion = int.tryParse(meta['corpus_version'] ?? '') ?? 1;
    final priorUser = meta['prior_app_user'] == '1';
    final priorReps = int.tryParse(meta['prior_main_srs_reps'] ?? '') ?? 0;
    final overlap = int.tryParse(meta['main_app_overlap_count'] ?? '') ?? 0;
    final lastUp = int.tryParse(meta['last_uploaded_at_ms'] ?? '');
    final lastReceipt = meta['last_upload_receipt'];

    return ExpEnrollmentMeta(
      participantId: pid,
      arm: arm,
      enrolledAtMs: enrolledAtMs,
      enrolledDay: enrolledDay,
      corpusVersion: corpusVersion,
      covariates: ExpMainAppCovariates(
        priorAppUser: priorUser,
        priorMainSrsReps: priorReps,
        mainAppOverlapCount: overlap,
      ),
      lastUploadedAtMs: lastUp,
      lastUploadReceipt: lastReceipt,
    );
  }

  /// 生成匿名随机编号（当用户未输入组织者编号时兜底）。
  static String generateAnonymousId({DateTime? now}) {
    final t = (now ?? DateTime.now()).microsecondsSinceEpoch;
    final r = math.Random.secure().nextInt(0x7fffffff);
    final hex = sha256Hex('katamemo-exp:$t:$r').substring(0, 8).toUpperCase();
    return 'ANON-$hex';
  }

  /// 清理编号字符（仅留安全 ASCII 字母/数字/短横/下划线，防 PII 或注入）。
  static String sanitizeParticipantId(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');
    if (cleaned.isEmpty) return '';
    return cleaned.length > 32 ? cleaned.substring(0, 32) : cleaned;
  }

  /// 检测当前运行端（记录在导出 `meta.platform` 中供反应时分层检验，不含任何设备标识）。
  static String currentPlatformSlug() {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'other';
  }

  /// 一键纯随机匿名入组：零输入、零隐私，本地 `Random.secure()` 均匀抽取拉丁方分臂 `0..3`。
  Future<ExpEnrollmentMeta> enrollRandomAnonymous({
    required ExpCorpus corpus,
    required DateTime now,
    ExpMainAppCovariates covariates = const ExpMainAppCovariates(),
    int? debugArm,
  }) async {
    final arm = debugArm != null
        ? (debugArm.abs() % 4)
        : math.Random.secure().nextInt(4);
    final t = now.microsecondsSinceEpoch;
    final r = math.Random.secure().nextInt(0x7fffffff);
    final hex = sha256Hex('km-rand-exp:$arm:$t:$r')
        .substring(0, 6)
        .toUpperCase();
    final anonPid = 'EXP-A$arm-$hex';
    return enroll(
      rawParticipantId: anonPid,
      corpus: corpus,
      now: now,
      covariates: covariates,
      armOverride: arm,
    );
  }

  /// 首次入组：确定性拉丁方分臂 + 生成 12×10 对称排课 + 初始化 120 张 `exp_srs` 卡。
  Future<ExpEnrollmentMeta> enroll({
    required String rawParticipantId,
    required ExpCorpus corpus,
    required DateTime now,
    ExpMainAppCovariates covariates = const ExpMainAppCovariates(),
    int? armOverride,
  }) async {
    final existing = await getEnrollment();
    if (existing != null) return existing;

    final pid = sanitizeParticipantId(rawParticipantId).isNotEmpty
        ? sanitizeParticipantId(rawParticipantId)
        : generateAnonymousId(now: now);
    final arm = armOverride != null
        ? (armOverride.abs() % 4)
        : ExpScheduler.armForParticipant(pid);
    final enrolledDay = ExpFsrsMath.dayIndexLocal(now);
    final enrolledAtMs = now.millisecondsSinceEpoch;

    final states = ExpScheduler.initializeCards(
      corpus.families,
      arm: arm,
      fillerCardIds: corpus.fillerIds,
    );
    final sessions = ExpScheduler.buildSymmetricEncodingSchedule(
      corpus.families,
      arm: arm,
      fillerCardIds: corpus.fillerIds,
    );

    final metas = <String, String>{
      'participant_id': pid,
      'arm': '$arm',
      'enrolled_at_ms': '$enrolledAtMs',
      'enrolled_day': '$enrolledDay',
      'corpus_version': '${corpus.version}',
      'prior_app_user': covariates.priorAppUser ? '1' : '0',
      'prior_main_srs_reps': '${covariates.priorMainSrsReps}',
      'main_app_overlap_count': '${covariates.mainAppOverlapCount}',
    };
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final e in metas.entries) {
        batch.insert(
          'exp_meta',
          {'key': e.key, 'value': e.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final st in states.values) {
        batch.insert(
          'exp_srs',
          _stateToRow(st),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (var s = 0; s < sessions.length; s++) {
        final cards = sessions[s];
        for (var i = 0; i < cards.length; i++) {
          batch.insert(
            'exp_schedule',
            {'session_idx': s, 'pos_idx': i, 'card_id': cards[i]},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await batch.commit(noResult: true);
    });

    return (await getEnrollment(preloadedMeta: metas))!;
  }

  /// 读取全部 120 张实验卡当前状态。
  Future<Map<String, ExpCardState>> loadAllStates() async {
    final rows = await _db.query('exp_srs');
    final out = <String, ExpCardState>{};
    for (final r in rows) {
      final st = _rowToState(r);
      out[st.cardId] = st;
    }
    return out;
  }

  /// 读取持久化排课表（12 × 10）。
  Future<List<List<String>>> loadSchedule() async {
    final rows = await _db.query(
      'exp_schedule',
      orderBy: 'session_idx ASC, pos_idx ASC',
    );
    final bySession = <int, List<String>>{};
    for (final r in rows) {
      final s = (r['session_idx'] as num).toInt();
      bySession.putIfAbsent(s, () => <String>[]).add(r['card_id'] as String);
    }
    final maxS = bySession.keys.isEmpty
        ? -1
        : bySession.keys.reduce((a, b) => a > b ? a : b);
    return [
      for (var s = 0; s <= maxS; s++) bySession[s] ?? const <String>[],
    ];
  }

  /// 加载今日待学队列（先定今日新词会话，再幂等触发当日同根被动顺延，
  /// 彻底消除 `DE×DB` 旧卡复习与今日同根新词的同日撞车）。
  Future<ExpTodayQueue> loadTodayQueue(
    DateTime now, {
    Map<String, String>? preloadedMeta,
    Map<String, ExpCardState>? preloadedStates,
    List<List<String>>? preloadedSchedule,
  }) async {
    final todayDay = ExpFsrsMath.dayIndexLocal(now);
    final allStates = preloadedStates ?? await loadAllStates();
    final schedule = preloadedSchedule ?? await loadSchedule();
    final metaMap = preloadedMeta ?? await loadAllMeta();

    // 1. 先确定今日新学队列（严格每天至多 1 个对称会话 = 10 张，保持 CE 4 词无缝相邻）
    final activeDay = int.tryParse(metaMap['active_new_session_day'] ?? '');
    final activeIdx = int.tryParse(metaMap['active_new_session_idx'] ?? '');

    int? chosenSessionIdx;
    List<String> newIds = const [];

    if (activeDay == todayDay &&
        activeIdx != null &&
        activeIdx >= 0 &&
        activeIdx < schedule.length) {
      chosenSessionIdx = activeIdx;
      newIds = [
        for (final cid in schedule[activeIdx])
          if (allStates[cid]?.phase == ExpCardPhase.newCard) cid,
      ];
    } else {
      for (var s = 0; s < schedule.length; s++) {
        final rem = [
          for (final cid in schedule[s])
            if (allStates[cid]?.phase == ExpCardPhase.newCard) cid,
        ];
        if (rem.isNotEmpty) {
          chosenSessionIdx = s;
          newIds = rem;
          await _setMeta('active_new_session_day', '$todayDay');
          await _setMeta('active_new_session_idx', '$s');
          break;
        }
      }
    }

    // 今日新词里所有 DB 词根：避免 DE×DB 昨日到期复习卡与今日同根新词撞在同一天
    final blockedDbRootsToday = <String>{
      for (final cid in newIds)
        if (allStates[cid]?.condition.dispersedReview == true)
          allStates[cid]!.rootId,
    };

    // 2. 到期复习（全量放行，绝不设总额度截断；纯只读收集，绝不改写 exp_srs！）
    //    同根 DB 冲突卡仅在此处暂缓展示，待用户实际作答同根卡时由 recordReview
    //    原子写入 `buried_until_day = todayDay`（不篡改原 `due_day`）。
    final gather = ExpScheduler.gatherDailyReviews(
      allStates,
      todayDay: todayDay,
      blockedDbRootsToday: blockedDbRootsToday,
    );

    return ExpTodayQueue(
      reviewCardIds: gather.dueCardIds,
      newCardIds: newIds,
      activeSessionIdx: chosenSessionIdx,
      buriedTodayCount: gather.totalHiddenTodayCount,
    );
  }

  /// 提交单次评分：执行纯 FSRS-6 + 合法 Fuzz/Disperse，并原子落盘 `exp_srs` 与 `exp_log`。
  Future<ExpReviewOutcome> recordReview({
    required String cardId,
    required int rating,
    required int flipMs,
    required int backMs,
    required int audioPlays,
    required DateTime now,
    int? sessionIdx,
  }) async {
    final meta = await getEnrollment();
    if (meta == null) {
      throw StateError('Experiment not enrolled');
    }
    final allStates = await loadAllStates();
    final current = allStates[cardId];
    if (current == null) {
      throw ArgumentError('Unknown experiment cardId: $cardId');
    }

    final isNew = current.phase == ExpCardPhase.newCard;
    final isIntraday = current.isIntradayStep;
    final outcome = ExpScheduler.applyReview(
      current: current,
      rating: rating,
      now: now,
      allStates: allStates,
      fuzzSeedPrefix: meta.participantId,
    );

    final todayDay = ExpFsrsMath.dayIndexLocal(now);
    final expDay = meta.expDayAt(now);
    final safeFlip = flipMs.clamp(0, 300000);
    final safeBack = backMs.clamp(0, 300000);
    final rtMs = safeFlip + safeBack;
    final markedPriorKnown = isNew && rating == 3;

    await _db.transaction((txn) async {
      await txn.insert(
        'exp_srs',
        _stateToRow(outcome.nextState),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      // Anki V3 非破坏性答题触发埋葬：与本次评分同一事务原子落盘，绝不改原 due_day
      for (final buried in outcome.buriedSiblings) {
        await txn.insert(
          'exp_srs',
          _stateToRow(buried),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.insert('exp_log', {
        'ts_ms': now.millisecondsSinceEpoch,
        'local_date': ExpFsrsMath.studyDateLocal(now),
        'day_index': todayDay,
        'exp_day': expDay,
        'session_idx': isNew ? sessionIdx : null,
        'card_id': cardId,
        'root_id': current.rootId,
        'cond': current.condition.code,
        'is_new': isNew ? 1 : 0,
        'is_intraday': isIntraday ? 1 : 0,
        'rating': rating.clamp(0, 3),
        'anki_rating': rating.clamp(0, 3) + 1,
        'flip_ms': safeFlip,
        'back_ms': safeBack,
        'rt_ms': rtMs,
        'elapsed_days': outcome.elapsedDays,
        'r_pred_before': outcome.rPredBefore,
        's_before': current.stability,
        'd_before': current.difficulty,
        's_after': outcome.nextState.stability,
        'd_after': outcome.nextState.difficulty,
        'raw_ivl': outcome.rawIntervalDays,
        'sched_ivl': outcome.scheduledIntervalDays,
        'fuzz_min': outcome.fuzzMinIvl,
        'fuzz_max': outcome.fuzzMaxIvl,
        'dispersed_by_fuzz': outcome.dispersedByFuzz ? 1 : 0,
        'buried_before': outcome.buriedCountBefore,
        'prior_known_marked': markedPriorKnown ? 1 : 0,
        'audio_plays': audioPlays < 0 ? 0 : audioPlays,
      });
    });

    return outcome;
  }

  /// 查询仪表盘宏观进度（不修改任何数据库状态）。
  Future<ExpProgressSummary> loadProgressSummary(
    DateTime now, {
    ExpEnrollmentMeta? preloadedMeta,
    Map<String, ExpCardState>? preloadedStates,
    List<List<String>>? preloadedSchedule,
    ExpTodayQueue? preloadedQueue,
  }) async {
    final meta = preloadedMeta ?? await getEnrollment();
    final todayDay = ExpFsrsMath.dayIndexLocal(now);
    final allStates = preloadedStates ?? await loadAllStates();
    final schedule = preloadedSchedule ?? await loadSchedule();
    final queue = preloadedQueue ??
        await loadTodayQueue(
          now,
          preloadedStates: allStates,
          preloadedSchedule: schedule,
        );

    final logRows = await _db.rawQuery(
      'SELECT COUNT(*) AS total, '
      'COUNT(DISTINCT day_index) AS active_days, '
      'SUM(CASE WHEN day_index = ? THEN 1 ELSE 0 END) AS today_done '
      'FROM exp_log',
      [todayDay],
    );
    final totalLogs = (logRows.first['total'] as num?)?.toInt() ?? 0;
    final activeDays = (logRows.first['active_days'] as num?)?.toInt() ?? 0;
    final todayDone = (logRows.first['today_done'] as num?)?.toInt() ?? 0;

    var learned = 0;
    var priorKnown = 0;
    var totalBuried = 0;
    for (final st in allStates.values) {
      if (st.phase != ExpCardPhase.newCard) learned++;
      if (st.priorKnown) priorKnown++;
      totalBuried += st.totalBuriedCount;
    }

    var completedSessions = 0;
    for (final sess in schedule) {
      if (sess.isNotEmpty &&
          sess.every((cid) => allStates[cid]?.phase != ExpCardPhase.newCard)) {
        completedSessions++;
      }
    }

    return ExpProgressSummary(
      expDay: meta?.expDayAt(now) ?? 1,
      activeDays: activeDays,
      totalCards: allStates.length,
      learnedCards: learned,
      dueReviewCount: queue.reviewCardIds.length,
      todayNewCount: queue.newCardIds.length,
      todayDoneCount: todayDone,
      completedEncodingSessions: completedSessions,
      totalLogs: totalLogs,
      priorKnownCount: priorKnown,
      totalBuriedCount: totalBuried,
    );
  }

  Future<bool> getHideAgainHint() async =>
      (await _getMeta('hide_again_hint')) == '1';

  Future<void> setHideAgainHint(bool hide) =>
      _setMeta('hide_again_hint', hide ? '1' : '0');

  /// 记录最近一次匿名上传成功回执。
  Future<void> markUploaded({
    required DateTime now,
    required String receiptId,
  }) async {
    await _setMeta('last_uploaded_at_ms', '${now.millisecondsSinceEpoch}');
    await _setMeta('last_upload_receipt', receiptId);
  }

  /// 构造零 PII 的完整匿名研究导出包（同时用于匿名上传与本地备份）。
  Future<Map<String, Object?>> buildExportPayload({
    required DateTime now,
    ExpMainAppCovariates? refreshedCovariates,
  }) async {
    final meta = await getEnrollment();
    if (meta == null) {
      throw StateError('Experiment not enrolled');
    }
    final cov = refreshedCovariates ?? meta.covariates;
    final srsRows = await _db.query('exp_srs', orderBy: 'card_id ASC');
    final logRows = await _db.query('exp_log', orderBy: 'id ASC');

    // 按条件统计当日首次复习回忆率（排除新学与当日重学，零幸存者偏差）
    final seenDayCard = <String>{};
    final condRecall = <String, ({int ok, int total})>{};
    var activeDaySet = <int>{};

    for (final row in logRows) {
      final dayIdx = (row['day_index'] as num).toInt();
      activeDaySet.add(dayIdx);
      final isNew = (row['is_new'] as num).toInt() == 1;
      final isIntraday = (row['is_intraday'] as num).toInt() == 1;
      final cardId = row['card_id'] as String;
      final key = '$dayIdx:$cardId';
      final isFirstOfDay = seenDayCard.add(key);
      if (!isNew && !isIntraday && isFirstOfDay) {
        final cond = row['cond'] as String;
        final rating = (row['rating'] as num).toInt();
        final cur = condRecall[cond] ?? (ok: 0, total: 0);
        condRecall[cond] = (
          ok: cur.ok + (rating >= 1 ? 1 : 0),
          total: cur.total + 1,
        );
      }
    }

    final recallSummary = <String, Object?>{};
    for (final e in condRecall.entries) {
      recallSummary[e.key] = {
        'ok': e.value.ok,
        'total': e.value.total,
        'rate': e.value.total == 0
            ? null
            : double.parse((e.value.ok / e.value.total).toStringAsFixed(4)),
      };
    }

    var learnedCount = 0;
    var priorKnownCount = 0;
    var totalBuried = 0;
    for (final r in srsRows) {
      if ((r['phase'] as num).toInt() != 0) learnedCount++;
      if ((r['prior_known'] as num).toInt() == 1) priorKnownCount++;
      totalBuried += (r['total_buried_count'] as num).toInt();
    }

    return {
      'format': kExpExportFormat,
      'schemaVersion': kExpExportSchemaVersion,
      'exportedAt': now.toUtc().toIso8601String(),
      'meta': {
        'participantId': meta.participantId,
        'arm': meta.arm,
        'enrolledAtMs': meta.enrolledAtMs,
        'enrolledDay': meta.enrolledDay,
        'expDayAtExport': meta.expDayAt(now),
        'corpusVersion': meta.corpusVersion,
        'platform': currentPlatformSlug(),
        'appVersion': kAppVersion,
        'buildNumber': kBuildNumber,
        'retentionTarget': kExpDefaultRetention,
        'maxConsecutiveBuries': kMaxConsecutiveBuries,
        'priorAppUser': cov.priorAppUser,
        'priorMainSrsReps': cov.priorMainSrsReps,
        'mainAppOverlapCount': cov.mainAppOverlapCount,
      },
      'summary': {
        'activeDays': activeDaySet.length,
        'totalCards': srsRows.length,
        'learnedCards': learnedCount,
        'totalLogs': logRows.length,
        'priorKnownCount': priorKnownCount,
        'totalBuriedCount': totalBuried,
        'firstOfDayReviewRecallByCond': recallSummary,
      },
      'srs': srsRows,
      'logs': logRows,
    };
  }

  /// 生成可读的纯文本进度摘要（便于微信发给实验组织者核对打卡）。
  Future<String> formatProgressSummaryText(DateTime now) async {
    final meta = await getEnrollment();
    final sum = await loadProgressSummary(now);
    final pid = meta?.participantId ?? '未入组';
    final arm = meta?.arm ?? -1;
    final receipt = meta?.lastUploadReceipt;
    return [
      '【KataMemo 21 天实验沙盒进度】',
      '代号：$pid（分臂 A$arm · ${currentPlatformSlug()}）｜第 ${sum.expDay}/$kExpTargetDays 天',
      '活跃天数：${sum.activeDays} 天｜已学：${sum.learnedCards}/${sum.totalCards} 词（新学会话 ${sum.completedEncodingSessions}/12）',
      '累计作答：${sum.totalLogs} 次｜首见已认识：${sum.priorKnownCount} 词｜同根顺延累计：${sum.totalBuriedCount} 次',
      if (receipt != null && receipt.isNotEmpty) '最近发送回执：$receipt',
      '隐私声明：仅含匿名代号与 120 词沙盒作答日志，不含个人身份或主 App 私人笔记。',
    ].join('\n');
  }

  /// 重置沙盒（仅限调试或用户主动确认清空实验数据，绝不动主库）。
  Future<void> resetSandbox() async {
    await _db.transaction((txn) async {
      await txn.delete('exp_meta');
      await txn.delete('exp_srs');
      await txn.delete('exp_schedule');
      await txn.delete('exp_log');
    });
  }

  static Map<String, Object?> _stateToRow(ExpCardState st) => {
        'card_id': st.cardId,
        'root_id': st.rootId,
        'cond': st.condition.code,
        'phase': st.phase.code,
        'stability': st.stability,
        'difficulty': st.difficulty,
        'reps': st.reps,
        'lapses': st.lapses,
        'first_seen_day': st.firstSeenDay,
        'last_review_day': st.lastReviewDay,
        'last_review_ts': st.lastReviewTs,
        'due_day': st.dueDay,
        'buried_until_day': st.buriedUntilDay,
        'buried_count': st.buriedCount,
        'total_buried_count': st.totalBuriedCount,
        'prior_known': st.priorKnown ? 1 : 0,
      };

  static ExpCardState _rowToState(Map<String, Object?> r) => ExpCardState(
        cardId: r['card_id'] as String,
        rootId: r['root_id'] as String,
        condition: ExpCondition.fromCode(r['cond'] as String),
        phase: ExpCardPhase.fromCode((r['phase'] as num).toInt()),
        stability: (r['stability'] as num).toDouble(),
        difficulty: (r['difficulty'] as num).toDouble(),
        reps: (r['reps'] as num).toInt(),
        lapses: (r['lapses'] as num).toInt(),
        firstSeenDay: (r['first_seen_day'] as num?)?.toInt(),
        lastReviewDay: (r['last_review_day'] as num?)?.toInt(),
        lastReviewTs: (r['last_review_ts'] as num?)?.toInt(),
        dueDay: (r['due_day'] as num?)?.toInt(),
        buriedUntilDay: (r['buried_until_day'] as num?)?.toInt(),
        buriedCount: (r['buried_count'] as num?)?.toInt() ?? 0,
        totalBuriedCount: (r['total_buried_count'] as num?)?.toInt() ?? 0,
        priorKnown: ((r['prior_known'] as num?)?.toInt() ?? 0) == 1,
      );

  /// 推荐本地导出文件名：以 `katamemo-` 开头以兼容 Web 浏览器自动触发下载。
  static String exportFileName(String participantId, DateTime now) {
    final pid = sanitizeParticipantId(participantId);
    final date = ExpFsrsMath.studyDateLocal(now).replaceAll('-', '');
    return 'katamemo-exp-${pid.isEmpty ? "ANON" : pid}-$date.json';
  }
}

/// 手动匿名发送结果。
class ExpUploadResult {
  final bool ok;
  final String? receiptId;
  final String message;
  final int statusCode;

  const ExpUploadResult({
    required this.ok,
    this.receiptId,
    required this.message,
    this.statusCode = 0,
  });
}

/// 跨端（Android + Web）手动匿名发送客户端（仅用户主动点击时调用，绝不后台静默发送）。
class ExpUploader {
  ExpUploader._();

  static Future<ExpUploadResult> submitPayload(
    Map<String, Object?> payload, {
    String endpointUrl = kExpDefaultSubmitUrl,
    Duration timeout = const Duration(seconds: 15),
    bool encrypt = true,
  }) async {
    final uri = Uri.tryParse(endpointUrl);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'https' &&
            uri.host != '127.0.0.1' &&
            uri.host != 'localhost')) {
      return const ExpUploadResult(
        ok: false,
        message: '提交地址不合法（仅允许 HTTPS）',
      );
    }

    final wireObj = encrypt ? encryptExpPayload(payload) : payload;
    final payloadJson = jsonEncode(wireObj);
    final checksum = sha256Hex(payloadJson);
    final bodyBytes = utf8.encode(payloadJson);

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.postUrl(uri).timeout(timeout);
      req.headers.contentType = ContentType.json;
      req.headers.set('X-KataMemo-Sha256', checksum);
      req.add(bodyBytes);
      final resp = await req.close().timeout(timeout);
      final respText =
          await resp.transform(utf8.decoder).join().timeout(timeout);

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        String? receipt;
        try {
          final dec = jsonDecode(respText);
          if (dec is Map<String, dynamic>) {
            receipt = dec['receiptId']?.toString() ?? dec['id']?.toString();
          }
        } catch (_) {}
        return ExpUploadResult(
          ok: true,
          receiptId: receipt ?? checksum.substring(0, 12),
          message: '匿名实验数据已发送成功',
          statusCode: resp.statusCode,
        );
      }

      var errDetail = '服务器返回 ${resp.statusCode}';
      try {
        final dec = jsonDecode(respText);
        if (dec is Map<String, dynamic> && dec['error'] != null) {
          errDetail = '${dec['error']}（${resp.statusCode}）';
        }
      } catch (_) {}
      return ExpUploadResult(
        ok: false,
        message: errDetail,
        statusCode: resp.statusCode,
      );
    } on SocketException {
      return const ExpUploadResult(
        ok: false,
        message: '当前网络不通，请先点上方「保存/下载本地匿名 JSON 文件」发给发起人',
      );
    } catch (e) {
      return ExpUploadResult(
        ok: false,
        message: '发送失败（可改用本地 JSON 文件备份）：$e',
      );
    } finally {
      client.close(force: true);
    }
  }
}

// ============================================================================
// 纯 Dart FIPS 180-4 SHA-256（零外部依赖，用于数据完整性校验与匿名 ID 生成）
// ============================================================================

const List<int> _kSha256K = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

int _rotr32(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

/// 标准 SHA-256 十六进制小写摘要（与 Python `hashlib.sha256` 逐字节一致）。
String sha256Hex(String input) {
  final msg = utf8.encode(input);
  final bitLen = msg.length * 8;
  final padLen = ((msg.length + 9 + 63) ~/ 64) * 64;
  final data = Uint8List(padLen);
  data.setAll(0, msg);
  data[msg.length] = 0x80;
  final bd = ByteData.sublistView(data);
  bd.setUint32(padLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
  bd.setUint32(padLen - 4, bitLen & 0xffffffff, Endian.big);

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  for (var off = 0; off < padLen; off += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(off + i * 4, Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr32(w[i - 15], 7) ^ _rotr32(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = _rotr32(w[i - 2], 17) ^ _rotr32(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    var f = h5;
    var g = h6;
    var h = h7;

    for (var i = 0; i < 64; i++) {
      final s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (h + s1 + ch + _kSha256K[i] + w[i]) & 0xffffffff;
      final s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
    h5 = (h5 + f) & 0xffffffff;
    h6 = (h6 + g) & 0xffffffff;
    h7 = (h7 + h) & 0xffffffff;
  }

  final out = StringBuffer();
  for (final v in [h0, h1, h2, h3, h4, h5, h6, h7]) {
    out.write(v.toRadixString(16).padLeft(8, '0'));
  }
  return out.toString();
}
