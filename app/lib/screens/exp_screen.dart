/// 21 天印尼语 FSRS-6 2×2 实验沙盒界面（极简防干扰 · 单盲设计 · 独立存储）。
///
/// 设计铁律：
/// 1. **单盲隔离**：界面上绝不暴露 `CE/DE/CI/DB` 实验条件标签，避免被试预期偏差；
/// 2. **零干扰卡面**：正面仅显示词头 + 词性 + 发音（测纯净 `flip_ms`）；背面仅显示
///    简洁中文释义 + 1 句无同族泄漏例句 + 仅本卡自身词缀说明（彻底隐藏派生词表、
///    KBBI、AI 助教、编辑、助记、近义词与额度横幅）；
/// 3. **四档无歧义锚点**：新学首见与复习态采用清晰中文语义标签，首见点「我已认识」
///    自动打 `prior_known = 1` 协变量标记；
/// 4. **一键匿名上传 + 本地兜底**：支持直连 `POST /api/research/submit` 匿名上传，
///    同时提供进度摘要与完整 JSON 剪贴板备份。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../audio.dart';
import '../exp_db.dart';
import '../exp_scheduler.dart';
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
    this.submitter,
  });

  /// 仅供测试注入内存沙盒库，不传时打开独立文件 `katamemo_exp_v1.db`。
  final ExpDb? debugExpDb;

  /// 仅供测试注入静态词表，不传时从 `assets/data/exp_corpus_v1.json` 加载。
  final ExpCorpus? debugCorpus;

  /// 仅供测试注入时间源。
  final DateTime Function()? nowProvider;

  /// 仅供测试拦截匿名上传回调。
  final ExpSubmitCallback? submitter;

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
  String? _loadError;
  bool _uploading = false;
  bool _savingFile = false;
  String? _pidError;
  String? _lastSavedPath;

  // 入组表单控制器
  final _pidController = TextEditingController();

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
    _pidController.dispose();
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
    final meta = await db.getEnrollment();
    ExpProgressSummary? summary;
    ExpTodayQueue? queue;
    Map<String, ExpCardState> states = const {};
    if (meta != null) {
      queue = await db.loadTodayQueue(now);
      summary = await db.loadProgressSummary(now);
      states = await db.loadAllStates();
    }
    if (!mounted) return;
    setState(() {
      _meta = meta;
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
    final sanitized = ExpDb.sanitizeParticipantId(_pidController.text);
    if (sanitized.isEmpty || !RegExp(r'\d+$').hasMatch(sanitized)) {
      setState(() {
        _pidError = '请输入组织者发给你的顺号编号（如 P01、P02），末尾需带数字以确保 4 组拉丁方均衡';
      });
      return;
    }
    setState(() {
      _pidError = null;
      _loading = true;
    });
    final cov = await _readMainAppCovariates();
    await db.enroll(
      rawParticipantId: sanitized,
      corpus: corpus,
      now: _now(),
      covariates: cov,
    );
    await _refreshDashboard();
  }

  void _startTodaySession() {
    final queue = _todayQueue;
    if (queue == null || queue.isEmpty) return;
    final cards = queue.combinedCardIds;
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
      _states = Map<String, ExpCardState>.from(_states)
        ..[cardId] = outcome.nextState;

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

  Future<void> _copySummary() async {
    final db = _expDb;
    if (db == null) return;
    final txt = await db.formatProgressSummaryText(_now());
    await Clipboard.setData(ClipboardData(text: txt));
    if (!mounted) return;
    _showSnack('已复制实验进度摘要，可直接发给组织者');
  }

  Future<Directory> _exportDir() async {
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}KataMemo');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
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
      setState(() => _lastSavedPath = file.path);
      _showSnack('已保存本地文件：$name（可直接发给组织者）');
    } catch (e) {
      if (!mounted) return;
      _showSnack('本地保存失败：$e');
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
    _pidController.clear();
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
          ? const Center(child: Text('正在准备实验沙盒…'))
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
    final total = _corpus?.totalCards ?? 120;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.k.brand.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.science_outlined,
                        color: context.k.deep, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('21 天印尼语词缀记忆研究',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text('精选 $total 个实用 B1+ 词卡 · 每天约 5 分钟',
                            style:
                                TextStyle(fontSize: 12, color: context.k.nT3)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _BulletLine(
                  '完全独立沙盒：使用单独数据库，不占日常额度、不改动主 App 进度与词库。'),
              const _BulletLine(
                  '科学节奏：前 12 天每天新学 10 词并复习到期词，后 9 天纯复习巩固。'),
              const _BulletLine(
                  '严格隐私保护：仅记录匿名编号与沙盒作答日志，不含姓名、手机号或任何个人笔记。'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('匿名实验编号（必填）',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('请填写组织者按顺序分配的编号（如 P01、P02），切勿填写真实姓名或学号；顺号用于离线严格配平实验组别。',
                  style: TextStyle(
                      fontSize: 12, height: 1.45, color: context.k.nT2)),
              const SizedBox(height: 12),
              TextField(
                key: const Key('exp.pidField'),
                controller: _pidController,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_pidError != null) setState(() => _pidError = null);
                },
                decoration: InputDecoration(
                  hintText: '例如 P01（必填）',
                  errorText: _pidError,
                  filled: true,
                  fillColor: context.k.nBg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: context.k.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: context.k.line),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 16),
              _PrimaryBlockButton(
                key: const Key('exp.enrollBtn'),
                label: '开始 21 天词汇实验',
                onTap: _enroll,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDashboardView(BuildContext context) {
    final meta = _meta!;
    final sum = _summary!;
    final queue = _todayQueue!;
    final dueTotal = sum.dueReviewCount + sum.todayNewCount;
    final progressRatio =
        sum.totalCards == 0 ? 0.0 : sum.learnedCards / sum.totalCards;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // 进度英雄卡
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('第 ${sum.expDay} / $kExpTargetDays 天',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: context.k.deep)),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: context.k.brand.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('编号 ${meta.participantId}',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: context.k.deep)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progressRatio.clamp(0.0, 1.0),
                  minHeight: 7,
                  backgroundColor: context.k.line.withValues(alpha: 0.5),
                  valueColor: AlwaysStoppedAnimation<Color>(context.k.brand),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('已学 ${sum.learnedCards}/${sum.totalCards} 词',
                      style: TextStyle(fontSize: 12, color: context.k.nT1)),
                  const Spacer(),
                  Text('活跃 ${sum.activeDays} 天 · 累计 ${sum.totalLogs} 次作答',
                      style: TextStyle(fontSize: 12, color: context.k.nT3)),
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
                Text('系统已自动将 ${queue.buriedTodayCount} 张近形到期卡平缓顺延至明日。',
                    style: TextStyle(fontSize: 11.5, color: context.k.nT3)),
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
                    color: context.k.brand.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.k.brand.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded,
                          color: context.k.deep, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sum.expDay >= kExpTargetDays
                              ? '已完成 21 天实验周期！请点击下方「一键匿名上传」提交数据。'
                              : '今日实验任务已全部完成，明天再来巩固吧！',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.k.deep),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 匿名数据提交与本地备份卡
        _ExpCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('匿名数据提交与备份',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                '实验满 21 天（或中途需要核对进度）时可一键匿名上传至只写研究服务器；'
                '若当前离线，也可复制备份发送给组织者。',
                style:
                    TextStyle(fontSize: 12, height: 1.45, color: context.k.nT2),
              ),
              if (meta.lastUploadReceipt != null &&
                  meta.lastUploadReceipt!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('最近上传成功回执：${meta.lastUploadReceipt}',
                    key: const Key('exp.uploadReceipt'),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.k.deep)),
              ],
              if (_lastSavedPath != null && _lastSavedPath!.isNotEmpty) ...[
                const SizedBox(height: 8),
                SelectableText('本地文件已保存：$_lastSavedPath',
                    key: const Key('exp.savedFilePath'),
                    style: TextStyle(fontSize: 11.5, color: context.k.nT2)),
              ],
              const SizedBox(height: 12),
              _PrimaryBlockButton(
                key: const Key('exp.saveFileBtn'),
                label: _savingFile ? '正在保存…' : '保存本地匿名 JSON 文件（推荐·纯离线）',
                outlined: true,
                onTap: _savingFile ? null : _saveLocalJsonFile,
              ),
              const SizedBox(height: 8),
              _PrimaryBlockButton(
                key: const Key('exp.uploadBtn'),
                label: _uploading ? '正在上传…' : '一键匿名上传到研究服务器',
                outlined: true,
                onTap: _uploading ? null : _uploadAnonymous,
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

  Widget _buildStudyScaffold(BuildContext context) {
    if (_activeQueue.isEmpty) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final cardId = _activeQueue.first;
    final card = _corpus!.cardsById[cardId]!;
    final st = _states[cardId];
    final isNew = st == null || st.phase == ExpCardPhase.newCard;
    final total = math.max(_sessionTotalInitial, _sessionCompleted + _activeQueue.length);

    return Scaffold(
      backgroundColor: context.k.nBg,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('exp.exitStudyBtn'),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
          onPressed: _exitStudy,
        ),
        title: Text(
          '${isNew ? "新学" : "复习"} · 剩余 ${_activeQueue.length} 张',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: LinearProgressIndicator(
            value: total == 0 ? 0.0 : (_sessionCompleted / total).clamp(0.0, 1.0),
            minHeight: 3,
            backgroundColor: context.k.line.withValues(alpha: 0.4),
            valueColor: AlwaysStoppedAnimation<Color>(context.k.brand),
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            children: [
              Expanded(
                child: _flipped
                    ? _buildBackFace(context, card)
                    : _buildFrontFace(context, card),
              ),
              const SizedBox(height: 14),
              if (!_flipped)
                _PrimaryBlockButton(
                  key: const Key('exp.showAnswerBtn'),
                  label: '显示答案',
                  onTap: _flipCard,
                )
              else
                _buildRatingRow(context, isNew: isNew),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrontFace(BuildContext context, ExpCardContent card) {
    return _ExpCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (card.posZh.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: context.k.brand.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(card.posZh,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.k.deep)),
            ),
          const SizedBox(height: 18),
          Text(
            card.word,
            key: const Key('exp.frontWord'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
              color: context.k.text,
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            key: const Key('exp.audioBtn'),
            behavior: HitTestBehavior.opaque,
            onTap: _playCurrentAudio,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: context.k.nBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: context.k.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.volume_up_rounded,
                      size: 19, color: context.k.deep),
                  const SizedBox(width: 6),
                  Text('朗读发音',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.k.deep)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text('先在心里回忆中文意思，再点击「显示答案」',
              style: TextStyle(fontSize: 12.5, color: context.k.nT3)),
        ],
      ),
    );
  }

  Widget _buildBackFace(BuildContext context, ExpCardContent card) {
    return _ExpCard(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.word,
                        key: const Key('exp.backWord'),
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: context.k.text,
                        ),
                      ),
                      if (card.posZh.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(card.posZh,
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: context.k.deep)),
                      ],
                    ],
                  ),
                ),
                GestureDetector(
                  key: const Key('exp.backAudioBtn'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _playCurrentAudio,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.k.brand.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.volume_up_rounded,
                        size: 20, color: context.k.deep),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: context.k.line.withValues(alpha: 0.7)),
            const SizedBox(height: 16),
            Text(
              card.zh,
              key: const Key('exp.backZh'),
              style: TextStyle(
                fontSize: 19,
                height: 1.45,
                fontWeight: FontWeight.w700,
                color: context.k.text,
              ),
            ),
            if (card.affixHint.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('exp.affixHint'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: context.k.brand.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: context.k.brand.withValues(alpha: 0.22)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.account_tree_outlined,
                        size: 14, color: context.k.deep),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        card.affixHint,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.k.deep),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (card.exI.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                key: const Key('exp.exampleBox'),
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.k.nBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: context.k.line.withValues(alpha: 0.7), width: 0.7),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('例句',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: context.k.nT3)),
                    const SizedBox(height: 6),
                    Text(card.exI,
                        style: TextStyle(
                            fontSize: 14.5,
                            height: 1.5,
                            fontWeight: FontWeight.w500,
                            color: context.k.text)),
                    if (card.exZ.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(card.exZ,
                          style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: context.k.nT2)),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRatingRow(BuildContext context, {required bool isNew}) {
    final labels = isNew
        ? const [
            (rating: 0, title: '完全陌生', sub: '稍后再看', tone: _RateTone.red),
            (rating: 1, title: '吃力看懂', sub: '明天巩固', tone: _RateTone.amber),
            (rating: 2, title: '看懂了', sub: '正常排期', tone: _RateTone.green),
            (rating: 3, title: '我已认识', sub: '本来就会', tone: _RateTone.blue),
          ]
        : const [
            (rating: 0, title: '忘了', sub: '稍后重学', tone: _RateTone.red),
            (rating: 1, title: '吃力想起', sub: '缩短间隔', tone: _RateTone.amber),
            (rating: 2, title: '正常想起', sub: '按期复习', tone: _RateTone.green),
            (rating: 3, title: '秒答', sub: '拉长间隔', tone: _RateTone.blue),
          ];

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 7),
          Expanded(
            child: _RatingButton(
              key: Key('exp.rate.${labels[i].rating}'),
              title: labels[i].title,
              sub: labels[i].sub,
              tone: labels[i].tone,
              onTap: () => _rateCard(labels[i].rating),
            ),
          ),
        ],
      ],
    );
  }
}

enum _RateTone { red, amber, green, blue }

class _RatingButton extends StatelessWidget {
  final String title;
  final String sub;
  final _RateTone tone;
  final VoidCallback onTap;

  const _RatingButton({
    super.key,
    required this.title,
    required this.sub,
    required this.tone,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color fg;
    final Color bg;
    switch (tone) {
      case _RateTone.red:
        fg = const Color(0xFFB42318);
        bg = const Color(0xFFFEF3F2);
      case _RateTone.amber:
        fg = const Color(0xFFB54708);
        bg = const Color(0xFFFFFAEB);
      case _RateTone.green:
        fg = context.k.deep;
        bg = context.k.brand.withValues(alpha: 0.14);
      case _RateTone.blue:
        fg = const Color(0xFF175CD3);
        bg = const Color(0xFFEFF8FF);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: fg.withValues(alpha: 0.28), width: 0.9),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: fg),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: fg.withValues(alpha: 0.8)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  const _ExpCard({required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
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
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: context.k.nBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.k.line.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: context.k.nT3)),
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
