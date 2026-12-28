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

import 'dart:async' show Timer, unawaited;
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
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
  bool _autoAudio = true;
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
    final sw = Stopwatch()..start();
    var phase = '正在加载实验词表';
    Timer? slowTimer;
    slowTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_loading) {
        slowTimer?.cancel();
        return;
      }
      final sec = sw.elapsed.inSeconds;
      if (sec >= 2) {
        setState(() => _loadingText = '$phase（已等待 ${sec}s）…');
      }
    });
    try {
      phase = '正在加载实验词表';
      final corpus = widget.debugCorpus ?? await ExpCorpus.loadFromAssets();
      final tCorpus = sw.elapsedMilliseconds;
      phase = '正在打开实验数据库';
      final db = widget.debugExpDb ?? await ExpDb.open();
      final tDb = sw.elapsedMilliseconds;
      _ownsDb = widget.debugExpDb == null;
      _corpus = corpus;
      _expDb = db;
      phase = '正在读取实验进度';
      await _refreshDashboard();
      final tDash = sw.elapsedMilliseconds;
      debugPrint(
        '[ExpScreen] init corpus=${tCorpus}ms open=${tDb - tCorpus}ms '
        'dash=${tDash - tDb}ms total=${tDash}ms',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = '实验沙盒初始化失败：$e';
      });
    } finally {
      slowTimer.cancel();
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

  void _safePlayCard(ExpCardContent? card) {
    if (card == null || card.audio.isEmpty) return;
    unawaited(
      AudioService.instance
          .playCard(audio: card.audio, word: card.word)
          .catchError((_) => PlayOutcome.none),
    );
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
    if (_autoAudio && _activeQueue.isNotEmpty) {
      _safePlayCard(_corpus?.cardsById[_activeQueue.first]);
    }
  }

  void _playCurrentAudio() {
    if (_activeQueue.isEmpty) return;
    final card = _corpus?.cardsById[_activeQueue.first];
    if (card == null) return;
    _audioPlays++;
    _safePlayCard(card);
  }

  void _flipCard() {
    if (_flipped) return;
    _flipMs = _cardClock.elapsedMilliseconds;
    _cardClock
      ..stop()
      ..reset()
      ..start();
    setState(() => _flipped = true);
    if (_autoAudio && _activeQueue.isNotEmpty) {
      _safePlayCard(_corpus?.cardsById[_activeQueue.first]);
    }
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

  Future<bool> _confirmAnonymousUpload(Map<String, Object?> payload) async {
    final meta = (payload['meta'] as Map?)?.cast<String, Object?>() ?? const {};
    final srsCount = (payload['srs'] as List?)?.length ?? 0;
    final logCount = (payload['logs'] as List?)?.length ?? 0;
    final pid = '${meta['participantId'] ?? '未填写'}';
    final prettyJson = const JsonEncoder.withIndent('  ').convert(payload);
    var agreed = false;
    var showRaw = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final k = ctx.k;
          return AlertDialog(
            key: const Key('exp.uploadConsentDialog'),
            backgroundColor: k.surface,
            surfaceTintColor: Colors.transparent,
            title: const Text(
              '发送前核对与加密说明',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '本次仅上传以下匿名研究数据，不含 IP、账号、手机号、API Key、笔记或自建词：',
                            style: TextStyle(fontSize: 12.5, height: 1.45, color: k.t2),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: k.alt,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '• 匿名编号：$pid\n'
                              '• 卡片排期：$srsCount 条\n'
                              '• 复习日志：$logCount 条\n'
                              '• 加密方式：客户端 RSA-OAEP-2048 公钥端到端加密 + HMAC-SHA256 完整性校验\n'
                              '• 服务器权限：仅接收并保存密文信封，无法解密（私钥仅研究者本地持有）',
                              style: TextStyle(fontSize: 12, height: 1.5, color: k.text),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            key: const Key('exp.toggleRawPreviewBtn'),
                            onPressed: () => setModal(() => showRaw = !showRaw),
                            icon: Icon(
                              showRaw ? Icons.expand_less : Icons.code_rounded,
                              size: 16,
                            ),
                            label: Text(
                              showRaw ? '收起完整明文 JSON' : '查看完整明文 JSON',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          if (showRaw)
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(maxHeight: 160),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: k.bg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: k.border, width: 0.8),
                              ),
                              child: SingleChildScrollView(
                                child: SelectableText(
                                  prettyJson,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10.5,
                                    height: 1.35,
                                    color: k.text,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    key: const Key('exp.uploadConsentCheckbox'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: agreed,
                    onChanged: (v) => setModal(() => agreed = v ?? false),
                    title: Text(
                      '我已核对以上发送内容与端到端加密方式，自愿匿名提交',
                      style: TextStyle(fontSize: 12.5, height: 1.35, color: k.text),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                key: const Key('exp.confirmUploadBtn'),
                onPressed: agreed ? () => Navigator.of(ctx).pop(true) : null,
                child: const Text('加密并发送'),
              ),
            ],
          );
        },
      ),
    );
    return confirmed == true;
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
      if (!mounted) return;
      final ok = await _confirmAnonymousUpload(payload);
      if (!ok || !mounted) return;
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _ExpCard(
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: k.brand.withValues(alpha: 0.25),
                    width: 0.8,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.science_outlined, color: k.deep, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '21 天印尼语词缀记忆研究',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: k.text,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '精选 $total 个实用 B1+ 词卡 · 每天约 5 分钟',
                      style: TextStyle(fontSize: 12.5, color: k.nT2),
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
              _InfoFeatureRow(
                icon: Icons.layers_outlined,
                title: '完全独立沙盒',
                body: '使用单独本地数据库，不占日常额度、不改动主 App / 网页原有进度。',
              ),
              SizedBox(height: 14),
              _InfoFeatureRow(
                icon: Icons.schedule_rounded,
                title: '科学 21 天节奏',
                body: '前 12 天每天新学 10 个实用 B1+ 词并复习到期词，后 9 天纯复习巩固。',
              ),
              SizedBox(height: 14),
              _InfoFeatureRow(
                icon: Icons.verified_user_outlined,
                title: '知情与隐私保障',
                body:
                    '不收集姓名、学号、手机号或设备号，自动生成纯随机匿名代号；绝不在后台自动上传，仅在你主动点击「发送」或「下载导出」时输出 120 词沙盒作答记录。',
              ),
              if (kIsWeb) ...[
                SizedBox(height: 14),
                _InfoFeatureRow(
                  icon: Icons.info_outline_rounded,
                  title: '网页端小贴士',
                  body: '请使用常规浏览器标签（勿用无痕模式或清除网站数据），避免缓存被自动回收。',
                ),
              ],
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
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '点击下方按钮即表示你知晓本实验仅用于印尼语词汇记忆学术研究，'
                '可随时退出或重置，数据发送权完全由你自己掌握。',
                style: TextStyle(fontSize: 13, height: 1.5, color: k.nT2),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    '第 ${sum.expDay} / $kExpTargetDays 天',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: k.text,
                      letterSpacing: -0.4,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: k.tint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '匿名代号 ${meta.participantId}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: k.deep,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progressRatio.clamp(0.0, 1.0),
                  minHeight: 7,
                  backgroundColor: k.nBg,
                  valueColor: AlwaysStoppedAnimation<Color>(k.brand),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '已学 ${sum.learnedCards}/${sum.totalCards} 词',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: k.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '活跃 ${sum.activeDays} 天 · 累计 ${sum.totalLogs} 次作答',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: k.nT2,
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
                  style: TextStyle(fontSize: 12, color: k.nT2),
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
                    color: k.mntint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k.brand.withValues(alpha: 0.32)),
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
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '匿名实验数据发送与导出',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '所有作答默认仅保存在本机，绝不会在后台自动上传。满 21 天（或中途核对进度）时，'
                '你可自行点击下方按钮将 120 词匿名记录发送给研究者，或下载本地 JSON 文件手动发微信。',
                style: TextStyle(fontSize: 12.5, height: 1.5, color: k.nT2),
              ),
              if (meta.lastUploadReceipt != null &&
                  meta.lastUploadReceipt!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              const SizedBox(height: 14),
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

    final dark = Theme.of(context).brightness == Brightness.dark;
    final hintInk = HSLColor.fromColor(kRatingForget)
        .withLightness(dark ? 0.82 : 0.34)
        .toColor();

    return Scaffold(
      backgroundColor: k.nBg,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              k.bandGradTop,
              k.bandGradBottom,
              k.bg,
            ],
            stops: const [0, 0.28, 0.52],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildStudyHeader(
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
              AnimatedSize(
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
                              Padding(
                                padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                                child: Container(
                                  key: const Key('exp.againHint'),
                                  padding:
                                      const EdgeInsets.fromLTRB(10, 3.5, 4, 3.5),
                                  decoration: BoxDecoration(
                                    color: kRatingForget.withValues(
                                        alpha: dark ? 0.14 : 0.09),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: kRatingForget.withValues(
                                          alpha: 0.25),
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
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: hintInk,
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
                                            color: hintInk.withValues(
                                                alpha: 0.78),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            _buildRatingRow(context, isNew: isNew),
                          ],
                        ),
                      )
                    : GestureDetector(
                        key: const Key('exp.showAnswerBtn'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _flipCard,
                        child: const SizedBox(
                          height: 34,
                          width: double.infinity,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 逐字对齐开源主学习页（study_header.dart）顶部布局与配色令牌。
  Widget _buildStudyHeader(
    BuildContext context, {
    required ExpCardContent card,
    required bool isNew,
    required int total,
    required double progressVal,
  }) {
    final k = context.k;
    return Container(
      key: const Key('exp.studyBand'),
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ① 返回 + 进度计数 + 语料排名 + 自动发音开关
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
            child: Row(
              children: [
                IconButton(
                  key: const Key('exp.exitStudyBtn'),
                  tooltip: '返回实验面板',
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 17,
                    color: k.bandInk,
                  ),
                  onPressed: _exitStudy,
                  visualDensity: VisualDensity.compact,
                ),
                Text(
                  '${isNew ? "新学" : "复习"} $_sessionCompleted/$total',
                  style: TextStyle(
                    fontSize: 11,
                    color: k.bandText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '剩余 ${_activeQueue.length}',
                  style: TextStyle(
                    fontSize: 11,
                    color: k.bandText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                if (card.rank != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      '语料排名 #${card.rank}',
                      style: TextStyle(
                        fontSize: 11,
                        color: k.bandText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: _autoAudio ? '自动发音：开（点此关闭）' : '自动发音：关（点此开启）',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _autoAudio = !_autoAudio);
                    _showSnack(_autoAudio ? '已开启自动发音' : '已关闭自动发音');
                  },
                  icon: Icon(
                    _autoAudio
                        ? Icons.volume_up_outlined
                        : Icons.volume_off_outlined,
                    size: 19,
                    color: _autoAudio ? k.bandText : k.bandFaint,
                  ),
                ),
              ],
            ),
          ),
          // ② 极简进度条（对齐 _planBar）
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
          // ③ 词性 chip 行 + 单词大字 + 发音短线（正背面完全同坐标）
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 29)
                .copyWith(top: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      if (card.posZh.isNotEmpty)
                        Container(
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            color: k.bandChipBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Align(
                            widthFactor: 1,
                            child: Text(
                              card.posZh,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.0,
                                color: k.bandChipText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      const Spacer(),
                      GestureDetector(
                        key: Key(
                            _flipped ? 'exp.backAudioBtn' : 'exp.audioBtn'),
                        behavior: HitTestBehavior.opaque,
                        onTap: _playCurrentAudio,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            Icons.volume_up_rounded,
                            size: 19,
                            color: k.bandText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _ExpSpeakWord(
                  word: card.word,
                  wordKey: Key(_flipped ? 'exp.backWord' : 'exp.frontWord'),
                  fontSize: 30,
                  onTap: _playCurrentAudio,
                ),
              ],
            ),
          ),
          // ④ 背面：无缝衔接单词的中文释义条（对齐 study_header.dart _meaningStrip）
          if (_flipped)
            Container(
              key: const Key('exp.backZh'),
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.fromLTRB(18, 9, 18, 9),
              child: Text(
                card.zh,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                  height: 1.3,
                ),
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildFrontFace(BuildContext context, ExpCardContent card) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _flipCard,
      child: Center(
        child: Text(
          '点一下，看答案',
          style: TextStyle(
            fontSize: 14.5,
            color: context.k.nFaint2,
          ),
        ),
      ),
    );
  }

  /// 逐字对齐开源主学习页（study_faces.dart + study_sections.dart）通栏发丝线分节。
  Widget _buildBackFace(BuildContext context, ExpCardContent card) {
    final k = context.k;
    final hasAffix = card.affixHint.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 20),
      children: [
        if (card.exI.isNotEmpty)
          Container(
            key: const Key('exp.exampleBox'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(15, 0, 15, 4),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: k.line, width: 0.6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 7),
                  child: Text(
                    '例句',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: k.sec,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 11, right: 11, bottom: 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: _highlightedExampleSpans(
                            card.exI,
                            card.word,
                            baseColor: k.ink3,
                            hlColor: k.hl,
                          ),
                        ),
                        style: const TextStyle(
                          fontSize: 15.5,
                          height: 1.5,
                        ),
                      ),
                      if (card.exZ.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            card.exZ,
                            style: TextStyle(
                              fontSize: 15,
                              color: k.ink3,
                              height: 1.45,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (hasAffix)
          Container(
            key: const Key('exp.affixHint'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(15, 0, 15, 14),
            decoration: BoxDecoration(
              color: k.mntint,
              border: Border(
                top: BorderSide(color: k.line, width: 0.6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 7),
                  child: Text(
                    '词缀拆解',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: k.sec,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 11, right: 11),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.account_tree_outlined,
                          size: 16,
                          color: k.deep,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          card.affixHint,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 14, 15, 6),
          child: Center(
            child: Text(
              hasAffix
                  ? '实验纯净卡面 · 仅展示释义、例句与词缀拆解'
                  : '实验纯净卡面 · 仅展示释义与例句',
              style: TextStyle(fontSize: 11, color: k.faint),
            ),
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
              icon: Icons.bolt,
              color: kRatingEasy,
              flex: 16,
            ),
            (
              rating: 2,
              title: '认识',
              sub: '正常排期',
              icon: Icons.check,
              color: kRatingKnow,
              flex: 42,
            ),
            (
              rating: 0,
              title: '不认识',
              sub: '没记住·重学',
              icon: Icons.refresh_rounded,
              color: kRatingForget,
              flex: 42,
            ),
          ]
        : const [
            (
              rating: 2,
              title: '记得',
              sub: '正常想起',
              icon: Icons.check,
              color: kRatingKnow,
              flex: 50,
            ),
            (
              rating: 0,
              title: '再记',
              sub: '没想起·重学',
              icon: Icons.refresh_rounded,
              color: kRatingForget,
              flex: 50,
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
              icon: labels[i].icon,
              color: labels[i].color,
              onTap: () => _rateCard(labels[i].rating),
            ),
          ),
        ],
      ],
    );
  }
}

/// 词头 + 发音短线（逐字对齐 study_header.dart `_SpeakWord`）。
class _ExpSpeakWord extends StatefulWidget {
  final String word;
  final Key wordKey;
  final double fontSize;
  final VoidCallback onTap;

  const _ExpSpeakWord({
    required this.word,
    required this.wordKey,
    this.fontSize = 30,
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
      duration: const Duration(milliseconds: 700),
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
              height: 38,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.word,
                    key: widget.wordKey,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: k.bandInk,
                      letterSpacing: -0.7,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 22,
              child: Column(
                children: [
                  const SizedBox(height: 3),
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, __) {
                      final t = math.sin(_pulse.value * math.pi);
                      return Container(
                        width: 22 + 30 * t,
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
          ],
        ),
      ),
    );
  }
}

/// 逐字对齐开源主学习页（study_screen.dart `_RateButton`）。
class _RatingButton extends StatefulWidget {
  final String title;
  final String sub;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _RatingButton({
    super.key,
    required this.title,
    required this.sub,
    required this.icon,
    required this.color,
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
    final ink = hsl.withLightness(dark ? 0.84 : 0.28).toColor();
    final baseAlpha = dark ? 0.26 : 0.20;
    final downAlpha = dark ? 0.44 : 0.36;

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
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: _down ? downAlpha : baseAlpha),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.color.withValues(alpha: 0.85),
              width: 1.4,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.icon, color: widget.color, size: 15),
                    const SizedBox(width: 3),
                    Text(
                      widget.title,
                      maxLines: 1,
                      style: TextStyle(
                        color: ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                widget.sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink.withValues(alpha: 0.72),
                  fontSize: 10,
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
    final k = context.k;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: k.line.withValues(alpha: dark ? 0.65 : 0.85),
          width: 0.85,
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0F2920).withValues(alpha: 0.035),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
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
          color: k.nBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: k.line.withValues(alpha: 0.7), width: 0.7),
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
            Text(label, style: TextStyle(fontSize: 11, color: k.nT2)),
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
    final k = context.k;
    final disabled = onTap == null;
    final bg = outlined
        ? k.surface
        : (disabled ? k.brand.withValues(alpha: 0.45) : k.brand);
    final fg = outlined ? k.deep : k.onbrand;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
          alignment: Alignment.center,
          decoration: outlined
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: k.brand.withValues(alpha: 0.55)),
                )
              : null,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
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
    final k = context.k;
    return Material(
      color: k.nBg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: k.line.withValues(alpha: 0.85)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: k.nT1,
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoFeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _InfoFeatureRow({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: k.tint,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 17, color: k.deep),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: k.nT2,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
