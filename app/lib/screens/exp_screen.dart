/// 21 天印尼语 FSRS-6 2×2 实验沙盒界面（极简防干扰 · 单盲设计 · 独立存储）。
///
/// 设计铁律：
/// 1. **单盲隔离**：界面上绝不暴露 `CE/DE/CI/DB` 实验条件标签，避免被试预期偏差；
/// 2. **零干扰卡面**：正面仅显示词头 + 词性 + 发音（测纯净 `flip_ms`）；背面仅显示
///    简洁中文释义 + 1 句无同族泄漏例句 + 仅本卡自身词缀说明（彻底隐藏派生词表、
///    KBBI、AI 助教、编辑、助记、近义词与额度横幅）；
/// 3. **极简无歧义锚点（防 Hard 误用与 Easy 滥点）**：新学首见保留 `已掌握 / 认识 / 不认识`
///    （`16:42:42`，首见点「已掌握」自动打 `prior_known = 1` 基线标记）；复习/重学阶段
///    严格收敛为二元 `记得 / 再记`（`50:50`），彻底杜绝 `Hard` 误用与 `Easy` 拉偏间隔，
///    同时在评分行上方明示「忘了/只眼熟必按 Again」，保护 RQ2 的二元校准真值；
/// 4. **Android + Web 双端兼容 · 知情同意 · 双轨可控提交**：
///    - 统一走 `platform/io_shim.dart`，同时支持 Android APK 与 Web 浏览器（iOS/macOS/PC）；
///    - 一键知情同意 + 本地纯随机分臂（零个人输入、零 PII）；
///    - 绝不后台自动上传：将「下载/保存本地 JSON」与「手动发送匿名数据」完全交由用户决定。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../audio.dart';
import '../exp_db.dart';
import '../exp_scheduler.dart';
import '../platform/io_shim.dart';
import '../ratings.dart' show kRatingEasy, kRatingForget, kRatingKnow;
import '../theme/k_colors.dart';
import '../version.dart' show kOpenStudyLayout;

typedef ExpSubmitCallback = Future<ExpUploadResult> Function(
  Map<String, Object?> payload,
);

class ExpScreen extends StatefulWidget {
  const ExpScreen({
    super.key,
    this.debugExpDb,
    this.debugCorpus,
    this.nowProvider,
    this.debugExportDir,
    this.submitter,
    this.debugArm,
  });

  /// 仅供测试注入内存沙盒库，不传时打开独立文件 `katamemo_exp_v1.db`。
  final ExpDb? debugExpDb;

  /// 仅供测试注入静态词表，不传时从 `assets/data/exp_corpus_v1.json` 加载。
  final ExpCorpus? debugCorpus;

  /// 仅供测试注入时间源。
  final DateTime Function()? nowProvider;

  /// 仅供测试注入本地导出目录，不传时使用系统外部/应用文档目录（Web 触发浏览器下载）。
  final Directory? debugExportDir;

  /// 仅供测试拦截手动发送回调。
  final ExpSubmitCallback? submitter;

  /// 仅供测试固定随机分臂。
  final int? debugArm;

  @override
  State<ExpScreen> createState() => _ExpScreenState();
}

class _ExpScreenState extends State<ExpScreen> with WidgetsBindingObserver {
  ExpDb? _expDb;
  bool _ownsDb = false;
  ExpCorpus? _corpus;
  ExpEnrollmentMeta? _meta;
  ExpProgressSummary? _summary;
  ExpTodayQueue? _todayQueue;
  Map<String, ExpCardState> _states = const {};

  bool _loading = true;
  String _loadingText = '正在准备实验沙盒…';
  String? _loadError;
  bool _savingFile = false;
  bool _uploading = false;
  String? _lastSavedPath;
  bool _hideAgainHint = false;

  // 刷卡态
  bool _studying = false;
  final List<String> _activeQueue = <String>[];
  int _sessionTotalInitial = 0;
  int _sessionCompleted = 0;
  bool _flipped = false;
  int _audioPlays = 0;
  int _flipMs = 0;
  final Stopwatch _cardClock = Stopwatch();
  bool _submittingRating = false;

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cardClock.stop();
    if (_ownsDb) {
      _expDb?.close();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_studying) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _cardClock.stop();
    } else if (state == AppLifecycleState.resumed && !_submittingRating) {
      _cardClock.start();
    }
  }

  Future<void> _init() async {
    try {
      final corpus = widget.debugCorpus ?? await ExpCorpus.loadFromAssets();
      final db = widget.debugExpDb ?? await ExpDb.open();
      _ownsDb = widget.debugExpDb == null;
      _corpus = corpus;
      _expDb = db;
      await _refreshDashboard();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = '实验沙盒初始化失败：$e';
      });
    }
  }

  Future<void> _refreshDashboard() async {
    final db = _expDb;
    if (db == null) return;
    final now = _now();
    final metaMap = await db.loadAllMeta();
    final meta = await db.getEnrollment(preloadedMeta: metaMap);
    final hideHint = metaMap['hide_again_hint'] == '1';
    ExpProgressSummary? summary;
    ExpTodayQueue? queue;
    Map<String, ExpCardState> states = const {};
    if (meta != null) {
      states = await db.loadAllStates();
      final schedule = await db.loadSchedule();
      queue = await db.loadTodayQueue(
        now,
        preloadedMeta: metaMap,
        preloadedStates: states,
        preloadedSchedule: schedule,
      );
      summary = await db.loadProgressSummary(
        now,
        preloadedMeta: meta,
        preloadedStates: states,
        preloadedSchedule: schedule,
        preloadedQueue: queue,
      );
    }
    if (!mounted) return;
    setState(() {
      _meta = meta;
      _hideAgainHint = hideHint;
      _summary = summary;
      _todayQueue = queue;
      _states = states;
      _loading = false;
      _loadError = null;
    });
  }

  Future<ExpMainAppCovariates> _readMainAppCovariates() async {
    final corpus = _corpus;
    if (corpus == null) return const ExpMainAppCovariates();
    try {
      final app = context.read<AppState>();
      if (app.db.isClosed) return const ExpMainAppCovariates();
      final rawMainDb = await app.db.db;
      return ExpMainAppCovariates.snapshotFromMainDb(
        rawMainDb,
        corpus.cardsById.keys,
      );
    } catch (_) {
      return const ExpMainAppCovariates();
    }
  }

  Future<void> _enroll() async {
    final db = _expDb;
    final corpus = _corpus;
    if (db == null || corpus == null) return;
    setState(() {
      _loading = true;
      _loadingText = '正在初始化实验分组…';
    });
    final cov = await _readMainAppCovariates();
    await db.enrollRandomAnonymous(
      corpus: corpus,
      now: _now(),
      covariates: cov,
      debugArm: widget.debugArm,
    );
    await _refreshDashboard();
  }

  void _startTodaySession() {
    final queue = _todayQueue;
    final corpus = _corpus;
    if (queue == null || queue.isEmpty || corpus == null) return;
    // 防语料版本升级换词后旧 schedule 引用已替换 ID 导致空指针崩溃
    final cards = [
      for (final cid in queue.combinedCardIds)
        if (corpus.cardsById.containsKey(cid)) cid,
    ];
    if (cards.isEmpty) return;
    setState(() {
      _studying = true;
      _activeQueue
        ..clear()
        ..addAll(cards);
      _sessionTotalInitial = cards.length;
      _sessionCompleted = 0;
    });
    _prepareCurrentCard();
  }

  void _prepareCurrentCard() {
    _cardClock
      ..stop()
      ..reset()
      ..start();
    setState(() {
      _flipped = false;
      _flipMs = 0;
      _audioPlays = 0;
    });
    if (_activeQueue.isNotEmpty) {
      final card = _corpus?.cardsById[_activeQueue.first];
      if (card != null && card.audio.isNotEmpty) {
        AudioService.instance.playCard(audio: card.audio, word: card.word);
      }
    }
  }

  void _playCurrentAudio() {
    if (_activeQueue.isEmpty) return;
    final card = _corpus?.cardsById[_activeQueue.first];
    if (card == null) return;
    _audioPlays++;
    AudioService.instance.playCard(audio: card.audio, word: card.word);
  }

  void _flipCard() {
    if (_flipped) return;
    _flipMs = _cardClock.elapsedMilliseconds;
    _cardClock
      ..stop()
      ..reset()
      ..start();
    setState(() => _flipped = true);
  }

  Future<void> _rateCard(int rating) async {
    if (_submittingRating || !_flipped || _activeQueue.isEmpty) return;
    final db = _expDb;
    if (db == null) return;
    _submittingRating = true;

    final backMs = _cardClock.elapsedMilliseconds;
    _cardClock.stop();
    final cardId = _activeQueue.removeAt(0);
    final now = _now();

    try {
      final outcome = await db.recordReview(
        cardId: cardId,
        rating: rating,
        flipMs: _flipMs,
        backMs: backMs,
        audioPlays: _audioPlays,
        now: now,
        sessionIdx: _todayQueue?.activeSessionIdx,
      );
      final nextStates = Map<String, ExpCardState>.from(_states)
        ..[cardId] = outcome.nextState;
      for (final b in outcome.buriedSiblings) {
        nextStates[b.cardId] = b;
        _activeQueue.remove(b.cardId);
      }
      _states = nextStates;

      if (outcome.requeueIntraday) {
        final insertAt = math.min(_activeQueue.length, kExpRelearnGap);
        _activeQueue.insert(insertAt, cardId);
      } else {
        _sessionCompleted++;
      }

      if (!mounted) return;
      if (_activeQueue.isEmpty) {
        setState(() => _studying = false);
        await _refreshDashboard();
        if (mounted) {
          _showSnack('今日实验任务已完成，感谢配合！');
        }
      } else {
        _prepareCurrentCard();
      }
    } finally {
      _submittingRating = false;
    }
  }

  Future<void> _exitStudy() async {
    _cardClock.stop();
    setState(() => _studying = false);
    await _refreshDashboard();
  }

  Future<void> _copySummary() async {
    final db = _expDb;
    if (db == null) return;
    final txt = await db.formatProgressSummaryText(_now());
    await Clipboard.setData(ClipboardData(text: txt));
    if (!mounted) return;
    _showSnack('已复制实验进度摘要，可直接发给组织者');
  }

  Future<Directory> _exportDir() async {
    if (widget.debugExportDir != null) return widget.debugExportDir!;
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}KataMemo');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _uploadAnonymous() async {
    final db = _expDb;
    if (db == null || _uploading) return;
    setState(() => _uploading = true);
    try {
      final now = _now();
      final cov = await _readMainAppCovariates();
      final payload = await db.buildExportPayload(
        now: now,
        refreshedCovariates: cov,
      );
      final submitFn = widget.submitter ?? ExpUploader.submitPayload;
      final res = await submitFn(payload);
      if (res.ok && res.receiptId != null) {
        await db.markUploaded(now: now, receiptId: res.receiptId!);
        await _refreshDashboard();
      }
      if (!mounted) return;
      _showSnack(
        res.ok
            ? '${res.message}（回执：${res.receiptId}）'
            : res.message,
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _saveLocalJsonFile() async {
    final db = _expDb;
    final meta = _meta;
    if (db == null || meta == null || _savingFile) return;
    setState(() => _savingFile = true);
    try {
      final now = _now();
      final cov = await _readMainAppCovariates();
      final payload = await db.buildExportPayload(
        now: now,
        refreshedCovariates: cov,
      );
      final raw = jsonEncode(payload);
      final dir = await _exportDir();
      final name = ExpDb.exportFileName(meta.participantId, now);
      final file = File('${dir.path}${Platform.pathSeparator}$name');
      await file.writeAsString(raw);
      if (!mounted) return;
      setState(() => _lastSavedPath = kIsWeb ? name : file.path);
      _showSnack(
        kIsWeb ? '浏览器已开始下载：$name' : '已保存本地匿名文件：$name',
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('本地导出失败：$e');
    } finally {
      if (mounted) setState(() => _savingFile = false);
    }
  }

  Future<void> _copyJsonBackup() async {
    final db = _expDb;
    if (db == null) return;
    final now = _now();
    final cov = await _readMainAppCovariates();
    final payload = await db.buildExportPayload(
      now: now,
      refreshedCovariates: cov,
    );
    final raw = jsonEncode(payload);
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    _showSnack('已复制完整匿名 JSON 备份（${(raw.length / 1024).toStringAsFixed(1)} KB）');
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重置实验沙盒？'),
        content: const Text(
          '这将清空本实验沙盒内的所有作答与排期，并允许重新输入编号。\n\n'
          '不会影响主 App 的词库、记忆进度、助记或打卡记录。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认重置'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _expDb?.resetSandbox();
    setState(() => _lastSavedPath = null);
    await _refreshDashboard();
    if (!mounted) return;
    _showSnack('实验沙盒已重置');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    if (_studying) {
      return _buildStudyScaffold(context);
    }
    return Scaffold(
      backgroundColor: context.k.nBg,
      appBar: AppBar(
        title: const Text('21 天词汇记忆实验'),
        actions: [
          if (_meta != null)
            PopupMenuButton<String>(
              key: const Key('exp.moreMenu'),
              onSelected: (v) {
                if (v == 'reset') _confirmReset();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'reset', child: Text('重置实验沙盒')),
              ],
            ),
        ],
      ),
      body: _loading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(height: 12),
                  Text(_loadingText),
                ],
              ),
            )
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_loadError!,
                        style: TextStyle(color: context.k.nT1)),
                  ),
                )
              : (_meta == null
                  ? _buildEnrollView(context)
                  : _buildDashboardView(context)),
    );
  }

  Widget _buildEnrollView(BuildContext context) {
    final k = context.k;
    final total = _corpus?.totalCards ?? 120;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [k.bandGradTop, k.bandGradBottom],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: k.bandLine, width: 0.8),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: k.brand.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.science_outlined, color: k.deep, size: 23),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '21 天印尼语词缀记忆研究',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: k.bandInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '精选 $total 个实用 B1+ 词卡 · 每天约 5 分钟',
                      style: TextStyle(fontSize: 12, color: k.bandText),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BulletLine(
                  '完全独立沙盒：使用单独本地数据库，不占日常额度、不改动主 App / 网页原有进度。'),
              _BulletLine(
                  '科学节奏：前 12 天每天新学 10 个实用 B1+ 词并复习到期词，后 9 天纯复习巩固（每天约 5 分钟）。'),
              _BulletLine(
                  '知情与隐私保障：不收集姓名、学号、手机号或设备号，系统自动生成纯随机匿名代号；绝不在后台自动上传，仅当你主动点击「发送」或「下载导出」时才会输出 120 词沙盒作答记录。'),
              if (kIsWeb)
                _BulletLine(
                    '网页端小贴士：请使用常规浏览器标签（勿用无痕模式或手动清除网站数据），并保持连续打卡，避免 Safari 长时间未访问自动清理缓存。'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '知情同意',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '点击下方按钮即表示你知晓本实验仅用于印尼语词汇记忆学术研究，'
                '可随时退出或重置，数据发送权完全由你自己掌握。',
                style: TextStyle(fontSize: 12.5, height: 1.5, color: k.nT2),
              ),
              const SizedBox(height: 16),
              _PrimaryBlockButton(
                key: const Key('exp.enrollBtn'),
                label: '我已知情同意，开始 21 天实验',
                onTap: _enroll,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDashboardView(BuildContext context) {
    final k = context.k;
    final meta = _meta!;
    final sum = _summary!;
    final queue = _todayQueue!;
    final dueTotal = sum.dueReviewCount + sum.todayNewCount;
    final progressRatio =
        sum.totalCards == 0 ? 0.0 : sum.learnedCards / sum.totalCards;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // 进度英雄卡（与主学习页薄荷色带一致）
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [k.bandGradTop, k.bandGradBottom],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: k.bandLine, width: 0.8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '第 ${sum.expDay} / $kExpTargetDays 天',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: k.bandInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: k.bandChipBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '匿名代号 ${meta.participantId}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: k.bandChipText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progressRatio.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: k.bandTrack,
                  valueColor: AlwaysStoppedAnimation<Color>(k.brand),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '已学 ${sum.learnedCards}/${sum.totalCards} 词',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: k.bandInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '活跃 ${sum.activeDays} 天 · 累计 ${sum.totalLogs} 次作答',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: k.bandText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _MiniMetric(label: '今日待复习', value: '${sum.dueReviewCount}'),
                  const SizedBox(width: 8),
                  _MiniMetric(label: '今日新词', value: '${sum.todayNewCount}'),
                  const SizedBox(width: 8),
                  _MiniMetric(label: '今日已答', value: '${sum.todayDoneCount}'),
                ],
              ),
              if (queue.buriedTodayCount > 0) ...[
                const SizedBox(height: 10),
                Text(
                  '系统已自动将 ${queue.buriedTodayCount} 张近形到期卡平缓顺延至明日。',
                  style: TextStyle(fontSize: 11.5, color: k.bandText),
                ),
              ],
              const SizedBox(height: 16),
              if (!sum.todayAllDone)
                _PrimaryBlockButton(
                  key: const Key('exp.startStudyBtn'),
                  label: '开始今日实验任务（共 $dueTotal 张）',
                  onTap: _startTodaySession,
                )
              else
                Container(
                  key: const Key('exp.allDoneBanner'),
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: k.surface.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k.brand.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: k.deep, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sum.expDay >= kExpTargetDays
                              ? '已完成 21 天实验周期！请点击下方「保存本地匿名 JSON 文件」发给组织者。'
                              : '今日实验任务已全部完成，明天再来巩固吧！',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: k.deep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 数据提交与导出卡（完全由用户手动触发，绝不后台静默发送）
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '匿名实验数据发送与导出',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '所有作答默认仅保存在本机，绝不会在后台自动上传。满 21 天（或中途核对进度）时，'
                '你可自行点击下方按钮将 120 词匿名记录发送给研究者，或下载本地 JSON 文件手动发微信。',
                style: TextStyle(fontSize: 12, height: 1.48, color: k.nT2),
              ),
              if (meta.lastUploadReceipt != null &&
                  meta.lastUploadReceipt!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: k.tint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '最近手动发送回执：${meta.lastUploadReceipt}',
                    key: const Key('exp.uploadReceipt'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: k.deep,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
              if (_lastSavedPath != null && _lastSavedPath!.isNotEmpty) ...[
                const SizedBox(height: 8),
                SelectableText(
                  kIsWeb ? '已触发下载：$_lastSavedPath' : '已保存至：$_lastSavedPath',
                  key: const Key('exp.savedFilePath'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: k.nT2,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _PrimaryBlockButton(
                key: const Key('exp.uploadBtn'),
                label: _uploading ? '正在发送…' : '我同意并手动发送匿名实验数据',
                outlined: true,
                onTap: _uploading ? null : _uploadAnonymous,
              ),
              const SizedBox(height: 8),
              _PrimaryBlockButton(
                key: const Key('exp.saveFileBtn'),
                label: _savingFile
                    ? '正在导出…'
                    : (kIsWeb ? '下载本地匿名 JSON 文件' : '保存本地匿名 JSON 文件'),
                outlined: true,
                onTap: _savingFile ? null : _saveLocalJsonFile,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _GhostSmallButton(
                      key: const Key('exp.copySummaryBtn'),
                      label: '复制进度摘要',
                      onTap: _copySummary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _GhostSmallButton(
                      key: const Key('exp.copyJsonBtn'),
                      label: '复制 JSON 文本',
                      onTap: _copyJsonBackup,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 刷卡界面：严格对齐主学习页（薄荷顶部色带 + 正背面单词同坐标 + 白卡/发丝线分节
  /// + 非等宽非惩戒四档评分按钮），同时严守单盲与零干扰实验纪律（隐藏编辑/KBBI/助记/
  /// 派生词表/AI 与条件标签）。
  Widget _buildStudyScaffold(BuildContext context) {
    if (_activeQueue.isEmpty) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final k = context.k;
    final cardId = _activeQueue.first;
    final card = _corpus!.cardsById[cardId];
    if (card == null) {
      return Scaffold(
        backgroundColor: k.nBg,
        appBar: AppBar(title: const Text('21 天词汇记忆实验')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '检测到词包已更新，当前词条无法读取（旧进度未被删除）。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: k.text),
                ),
                const SizedBox(height: 12),
                _PrimaryBlockButton(
                  label: '返回实验面板',
                  onTap: _exitStudy,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final st = _states[cardId];
    final isNew = st == null || st.phase == ExpCardPhase.newCard;
    final total =
        math.max(_sessionTotalInitial, _sessionCompleted + _activeQueue.length);
    final progressVal = total == 0 ? 0.0 : (_sessionCompleted / total).clamp(0.0, 1.0);

    final bodyContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStudyBand(
          context,
          card: card,
          isNew: isNew,
          total: total,
          progressVal: progressVal,
        ),
        Expanded(
          child: _flipped
              ? _buildBackFace(context, card)
              : _buildFrontFace(context, card),
        ),
        SafeArea(
          top: false,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _flipped
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_hideAgainHint)
                          Container(
                            key: const Key('exp.againHint'),
                            margin: const EdgeInsets.only(bottom: 7),
                            padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
                            decoration: BoxDecoration(
                              color: kRatingForget.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: kRatingForget.withValues(alpha: 0.28),
                                width: 0.7,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    isNew
                                        ? '没记住或只是眼熟，请必按「不认识」（本轮会再过一遍）'
                                        : '忘了或没自己想起来，请必按「再记」',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: HSLColor.fromColor(kRatingForget)
                                          .withLightness(
                                            Theme.of(context).brightness ==
                                                    Brightness.dark
                                                ? 0.80
                                                : 0.36,
                                          )
                                          .toColor(),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                GestureDetector(
                                  key: const Key('exp.againHintClose'),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    setState(() => _hideAgainHint = true);
                                    _expDb?.setHideAgainHint(true);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                      color: HSLColor.fromColor(kRatingForget)
                                          .withLightness(
                                            Theme.of(context).brightness ==
                                                    Brightness.dark
                                                ? 0.80
                                                : 0.36,
                                          )
                                          .toColor()
                                          .withValues(alpha: 0.78),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        _buildRatingRow(context, isNew: isNew),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                    child: _PrimaryBlockButton(
                      key: const Key('exp.showAnswerBtn'),
                      label: '显示答案',
                      onTap: _flipCard,
                    ),
                  ),
          ),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: kOpenStudyLayout ? Colors.transparent : k.nBg,
      body: kOpenStudyLayout
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [k.bandGradTop, k.bandGradBottom],
                ),
              ),
              child: bodyContent,
            )
          : bodyContent,
    );
  }

  Widget _buildStudyBand(
    BuildContext context, {
    required ExpCardContent card,
    required bool isNew,
    required int total,
    required double progressVal,
  }) {
    final k = context.k;
    return Container(
      key: const Key('exp.studyBand'),
      decoration: kOpenStudyLayout
          ? null
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [k.bandGradTop, k.bandGradBottom],
              ),
              border: Border(
                bottom: BorderSide(color: k.bandLine, width: 0.6),
              ),
            ),
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ① 返回 + 进度计数 + 语料排名（与主学习页顶行同构）
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 15, 0),
            child: Row(
              children: [
                IconButton(
                  key: const Key('exp.exitStudyBtn'),
                  tooltip: '返回实验面板',
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 18,
                    color: k.bandInk,
                  ),
                  onPressed: _exitStudy,
                  visualDensity: VisualDensity.compact,
                ),
                Text(
                  '${isNew ? "新学" : "复习"} $_sessionCompleted/$total',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: k.bandText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '剩余 ${_activeQueue.length} 张',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: k.bandText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                if (card.rank != null)
                  Text(
                    '语料排名 #${card.rank}',
                    style: TextStyle(
                      fontSize: 11,
                      color: k.bandText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
          // ② 极简进度条
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 2, 15, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progressVal,
                minHeight: 3.5,
                backgroundColor: k.bandTrack,
                valueColor: AlwaysStoppedAnimation<Color>(k.brand),
              ),
            ),
          ),
          // ③ 词性 chip + 居中单词 + 发音短线（正背面同坐标）
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 30,
                  child: Row(
                    children: [
                      if (card.posZh.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: k.bandChipBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            card.posZh,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: k.bandChipText,
                            ),
                          ),
                        ),
                      const Spacer(),
                      // 轻触发音小喇叭（与正面词头共用发音计数）
                      GestureDetector(
                        key: Key(_flipped ? 'exp.backAudioBtn' : 'exp.audioBtn'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _playCurrentAudio,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Icons.volume_up_rounded,
                            size: 19,
                            color: k.bandFaint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                _ExpSpeakWord(
                  word: card.word,
                  wordKey: Key(_flipped ? 'exp.backWord' : 'exp.frontWord'),
                  onTap: _playCurrentAudio,
                ),
              ],
            ),
          ),
          // ④ 背面：紧接单词的中文释义条（与主学习页同款视觉重心）
          if (_flipped)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Text(
                card.zh,
                key: const Key('exp.backZh'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
            )
          else
            const SizedBox(height: 14),
        ],
      ),
    );
  }

  Widget _buildFrontFace(BuildContext context, ExpCardContent card) {
    final k = context.k;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _flipCard,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '轻触屏幕，看答案',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: k.faint,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '先在心里回忆中文意思，再核对 · 点上方单词可重播发音',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: k.nT3),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBackFace(BuildContext context, ExpCardContent card) {
    final k = context.k;
    return ListView(
      padding: kOpenStudyLayout
          ? const EdgeInsets.fromLTRB(0, 4, 0, 16)
          : const EdgeInsets.fromLTRB(14, 12, 14, 16),
      children: [
        if (card.exI.isNotEmpty)
          _ExpBackSection(
            key: const Key('exp.exampleBox'),
            label: '例句',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: _highlightedExampleSpans(
                      card.exI,
                      card.word,
                      baseColor: k.text,
                      hlColor: k.deep,
                    ),
                  ),
                  style: const TextStyle(
                    fontSize: 15.5,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (card.exZ.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    card.exZ,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: k.t2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (card.affixHint.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ExpBackSection(
            key: const Key('exp.affixHint'),
            label: '词缀拆解',
            tint: k.mntint,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.account_tree_outlined,
                    size: 15,
                    color: k.deep,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    card.affixHint,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                      color: k.deep,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Center(
          child: Text(
            '实验纯净卡面 · 仅展示释义、例句与本词词缀',
            style: TextStyle(fontSize: 11, color: k.faint),
          ),
        ),
      ],
    );
  }

  /// 例句中高亮目标词本身（不泄露其他词），风格对齐主学习页。
  List<InlineSpan> _highlightedExampleSpans(
    String sentence,
    String targetWord, {
    required Color baseColor,
    required Color hlColor,
  }) {
    final clean = targetWord.trim();
    if (clean.isEmpty) {
      return [TextSpan(text: sentence, style: TextStyle(color: baseColor))];
    }
    final re = RegExp(
      '(?<![A-Za-z\\u00C0-\\u024F])${RegExp.escape(clean)}(?![A-Za-z\\u00C0-\\u024F])',
      caseSensitive: false,
    );
    final spans = <InlineSpan>[];
    var pos = 0;
    for (final m in re.allMatches(sentence)) {
      if (m.start > pos) {
        spans.add(TextSpan(
          text: sentence.substring(pos, m.start),
          style: TextStyle(color: baseColor),
        ));
      }
      spans.add(TextSpan(
        text: m.group(0),
        style: TextStyle(color: hlColor, fontWeight: FontWeight.w700),
      ));
      pos = m.end;
    }
    if (pos < sentence.length) {
      spans.add(TextSpan(
        text: sentence.substring(pos),
        style: TextStyle(color: baseColor),
      ));
    }
    return spans.isEmpty
        ? [TextSpan(text: sentence, style: TextStyle(color: baseColor))]
        : spans;
  }

  /// 实验沙盒评分行：
  /// - 新词首见（`isNew`）：`已掌握 (3) | 认识 (2) | 不认识 (0)`（`16 : 42 : 42`），
  ///   `已掌握` 仅作 D0 既有掌握词 `prior_known` 基线筛子；
  /// - 复习/重学（`!isNew`）：严格收敛为二元 `记得 (2) | 再记 (0)`（`50 : 50`），
  ///   彻底消除 `Hard` 误用与 `Easy` 滥点导致的间隔偏移。
  /// 底层仍运行 100% 满血 FSRS-6（`Fsrs.defaultW`），仅收窄主观输入接口。
  Widget _buildRatingRow(BuildContext context, {required bool isNew}) {
    final labels = isNew
        ? const [
            (
              rating: 3,
              title: '已掌握',
              sub: '完全熟识',
              color: kRatingEasy,
              flex: 16,
              subtle: true,
            ),
            (
              rating: 2,
              title: '认识',
              sub: '正常排期',
              color: kRatingKnow,
              flex: 42,
              subtle: false,
            ),
            (
              rating: 0,
              title: '不认识',
              sub: '没记住·重学',
              color: kRatingForget,
              flex: 42,
              subtle: false,
            ),
          ]
        : const [
            (
              rating: 2,
              title: '记得',
              sub: '正常想起',
              color: kRatingKnow,
              flex: 50,
              subtle: false,
            ),
            (
              rating: 0,
              title: '再记',
              sub: '没想起·重学',
              color: kRatingForget,
              flex: 50,
              subtle: false,
            ),
          ];

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 7),
          Expanded(
            flex: labels[i].flex,
            child: _RatingButton(
              key: Key('exp.rate.${labels[i].rating}'),
              title: labels[i].title,
              sub: labels[i].sub,
              color: labels[i].color,
              subtle: labels[i].subtle,
              onTap: () => _rateCard(labels[i].rating),
            ),
          ),
        ],
      ],
    );
  }
}

/// 词头 + 淡绿发音短线（复用主学习页 `_SpeakWord` 交互节奏）。
class _ExpSpeakWord extends StatefulWidget {
  final String word;
  final Key wordKey;
  final VoidCallback onTap;

  const _ExpSpeakWord({
    required this.word,
    required this.wordKey,
    required this.onTap,
  });

  @override
  State<_ExpSpeakWord> createState() => _ExpSpeakWordState();
}

class _ExpSpeakWordState extends State<_ExpSpeakWord>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (!MediaQuery.disableAnimationsOf(context)) {
      _pulse.forward(from: 0);
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Tooltip(
      message: '点单词发音',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 40,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.word,
                    key: widget.wordKey,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 31,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: k.bandInk,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) {
                final t = math.sin(_pulse.value * math.pi);
                return Container(
                  width: 24 + 28 * t,
                  height: 3,
                  decoration: BoxDecoration(
                    color: k.brand.withValues(alpha: 0.55 + 0.45 * t),
                    borderRadius: BorderRadius.circular(2),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// 卡背分节容器（Pro: 圆角白卡；Open: 发丝线通栏分节，与主学习页一致）。
class _ExpBackSection extends StatelessWidget {
  final String label;
  final Widget child;
  final Color? tint;

  const _ExpBackSection({
    super.key,
    required this.label,
    required this.child,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: k.sec,
          ),
        ),
        const SizedBox(height: 7),
        child,
      ],
    );
    if (kOpenStudyLayout) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
        decoration: BoxDecoration(
          color: tint ?? Colors.transparent,
          border: Border(
            top: BorderSide(color: k.bandLine, width: 0.6),
          ),
        ),
        child: content,
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 14),
      decoration: BoxDecoration(
        color: tint ?? k.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: k.line.withValues(alpha: 0.75),
          width: 0.7,
        ),
      ),
      child: content,
    );
  }
}

class _RatingButton extends StatefulWidget {
  final String title;
  final String sub;
  final Color color;
  final bool subtle;
  final VoidCallback onTap;

  const _RatingButton({
    super.key,
    required this.title,
    required this.sub,
    required this.color,
    this.subtle = false,
    required this.onTap,
  });

  @override
  State<_RatingButton> createState() => _RatingButtonState();
}

class _RatingButtonState extends State<_RatingButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(widget.color);
    final ink = widget.subtle
        ? hsl.withLightness(dark ? 0.78 : 0.36).toColor()
        : hsl.withLightness(dark ? 0.84 : 0.28).toColor();
    final baseAlpha = widget.subtle
        ? (dark ? 0.14 : 0.10)
        : (dark ? 0.26 : 0.19);
    final downAlpha = widget.subtle
        ? (dark ? 0.24 : 0.18)
        : (dark ? 0.42 : 0.34);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) {
        if (_down) setState(() => _down = false);
      },
      onTapCancel: () {
        if (_down) setState(() => _down = false);
      },
      child: AnimatedScale(
        scale: _down ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 70),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: _down ? downAlpha : baseAlpha),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.color.withValues(
                alpha: widget.subtle ? 0.45 : 0.78,
              ),
              width: widget.subtle ? 1.0 : 1.35,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: widget.subtle ? 11.5 : 14,
                    fontWeight:
                        widget.subtle ? FontWeight.w600 : FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.sub,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: widget.subtle ? 9.5 : 10,
                    color: ink.withValues(alpha: 0.75),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpCard extends StatelessWidget {
  final Widget child;
  const _ExpCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.k.line.withValues(alpha: 0.8),
          width: 0.8,
        ),
      ),
      child: child,
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  const _MiniMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: k.surface.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: k.bandLine, width: 0.7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: k.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: k.bandText)),
          ],
        ),
      ),
    );
  }
}

class _PrimaryBlockButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool outlined;
  const _PrimaryBlockButton({
    super.key,
    required this.label,
    required this.onTap,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    final bg = outlined
        ? Colors.transparent
        : (disabled
            ? context.k.brand.withValues(alpha: 0.4)
            : context.k.brand);
    final fg = outlined ? context.k.deep : context.k.onbrand;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: outlined
              ? Border.all(color: context.k.brand.withValues(alpha: 0.6))
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
              fontSize: 14.5, fontWeight: FontWeight.w700, color: fg),
        ),
      ),
    );
  }
}

class _GhostSmallButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _GhostSmallButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.k.nBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.k.line),
        ),
        child: Text(
          label,
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: context.k.nT1),
        ),
      ),
    );
  }
}

class _BulletLine extends StatelessWidget {
  final String text;
  const _BulletLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: context.k.brand,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style:
                  TextStyle(fontSize: 12.5, height: 1.5, color: context.k.nT1),
            ),
          ),
        ],
      ),
    );
  }
}
