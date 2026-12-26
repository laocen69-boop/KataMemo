import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart';
import '../ai_polish_rag.dart';
import '../ai_tts.dart' show AiTtsPlayer, kDefaultTtsEndpoint;
import '../app_state.dart';
import '../db.dart' show AppDb;
import '../grammar/grammar_edit.dart' show kGScopeWriting;
import '../studio_progress.dart'
    show
        kStudioResumeMetaKey,
        mergeStudioResumeSection,
        parseStudioResumeSection;
import '../theme/k_colors.dart';
import '../widgets/segmented_pill_bar.dart';
import '../widgets/studio_shell.dart';
import '../widgets/tappable_text.dart';
import '../writing_studio.dart';
import 'ai_settings_screen.dart';
import 'grammar/grammar_edits_screen.dart';
import 'grammar/grammar_hub_screen.dart';
import 'word_detail_screen.dart';

class WritingLabScreen extends StatefulWidget {
  const WritingLabScreen({super.key});

  @override
  State<WritingLabScreen> createState() => _WritingLabScreenState();
}

class _WritingLabScreenState extends State<WritingLabScreen> {
  static const _metaKey = 'writing_progress_v1';
  static const _draftsMetaKey = 'writing_drafts_v1';

  int _tab = 0; // 0: 分级实战, 1: 自由审校
  int _stage = 1; // BIPA 1..7
  int _taskIdx = 0;
  bool _dueOnly = false;
  bool _wrongOnly = false;

  final _inputCtrl = TextEditingController();
  final _freeCtrl = TextEditingController();
  final _guidedScrollCtrl = ScrollController();
  final _freeScrollCtrl = ScrollController();
  final Map<String, String> _drafts = {};

  WritingGenre _freeGenre = WritingGenre.email;
  String _freeRegister = 'formal';
  String _freeSignOffKind = 'none';

  WritingEvalReport? _guidedReport;
  WritingEvalReport? _freeReport;

  AiWritingEval? _guidedAiEval;
  AiWritingEval? _freeAiEval;
  String? _aiRawError;
  bool _aiBusy = false;
  StreamSubscription<String>? _aiSub;
  int _aiReqId = 0;

  WritingProgress _progress = const WritingProgress();
  final AiTtsPlayer _aiTts = AiTtsPlayer();
  AppDb? _db;
  bool _resumeReady = false;
  String _lastSavedResume = '';

  void _saveResumeNow() {
    final db = _db;
    if (db == null || !_resumeReady || db.isClosed) return;
    final key = '$_stage|$_taskIdx';
    if (key == _lastSavedResume) return;
    _lastSavedResume = key;
    final snapshot = <String, Object?>{
      'stage': _stage,
      'idx': _taskIdx,
    };
    unawaited(() async {
      try {
        final raw = await db.metaGet(kStudioResumeMetaKey);
        final next = mergeStudioResumeSection(raw, 'write', snapshot);
        await db.metaSet(kStudioResumeMetaKey, next);
      } catch (_) {}
    }());
  }

  @override
  void initState() {
    super.initState();
    _aiTts.addListener(_onTtsChanged);
    _loadProgress();
  }

  void _onTtsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _saveResumeNow();
    if (_drafts.values.any((v) => v.trim().isNotEmpty)) {
      _persistDraftsNow();
    }
    _aiReqId++;
    unawaited(_aiSub?.cancel());
    _aiTts.removeListener(_onTtsChanged);
    _aiTts.dispose();
    _inputCtrl.dispose();
    _freeCtrl.dispose();
    _guidedScrollCtrl.dispose();
    _freeScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _playModelEssay(WritingTask task) async {
    final app = context.read<AppState>();
    if (!app.aiTtsConfigured &&
        (kDefaultTtsEndpoint.isEmpty ||
            kDefaultTtsEndpoint.toLowerCase() == 'off')) {
      await openAiSettings(context);
      return;
    }
    final err = await _aiTts.toggleSpeak(
      key: 'writing-${task.id}',
      rawText: task.modelId,
      config: app.aiTtsConfig,
      fallbackApiKey: app.aiConfig.apiKey,
    );
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _loadProgress() async {
    final db = context.read<AppState>().db;
    _db = db;
    String? raw;
    String? draftsRaw;
    String? resumeRaw;
    try {
      final res = await Future.wait([
        db.metaGet(_metaKey),
        db.metaGet(_draftsMetaKey),
        db.metaGet(kStudioResumeMetaKey),
      ]);
      raw = res[0];
      draftsRaw = res[1];
      resumeRaw = res[2];
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final loadedDrafts = <String, String>{};
    if (draftsRaw != null && draftsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(draftsRaw);
        if (decoded is Map) {
          for (final e in decoded.entries) {
            if (e.value is String && (e.value as String).isNotEmpty) {
              loadedDrafts[e.key.toString()] = e.value as String;
            }
          }
        }
      } catch (_) {}
    }
    final resume = parseStudioResumeSection(resumeRaw, 'write');
    final savedStage = (resume['stage'] as num?)?.toInt();
    final savedIdx = (resume['idx'] as num?)?.toInt() ?? 0;
    setState(() {
      _progress = WritingProgress.fromJsonString(raw);
      _drafts.addAll(loadedDrafts);
      if (savedStage != null && savedStage >= 1 && savedStage <= 7) {
        _stage = savedStage;
      }
      _taskIdx = savedIdx < 0 ? 0 : savedIdx;
      _lastSavedResume = '$_stage|$_taskIdx';
      _resumeReady = true;
      _restoreDraftForCurrentTask();
    });
  }

  void _persistDraftsNow() {
    final db = _db;
    if (db == null || db.isClosed) return;
    final clean = <String, String>{
      for (final e in _drafts.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value,
    };
    try {
      unawaited(
        db
            .metaSet(_draftsMetaKey, jsonEncode(clean))
            .catchError((_) {}),
      );
    } catch (_) {}
  }

  Future<void> _saveProgress(WritingProgress next) async {
    setState(() => _progress = next);
    await context.read<AppState>().db.metaSet(_metaKey, next.toJsonString());
  }

  List<WritingTask> get _stageTasks {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_dueOnly) {
      return kWritingTasks
          .where((t) => _progress.isDueReview(t.id, nowMs))
          .toList(growable: false);
    }
    if (_wrongOnly) {
      return kWritingTasks
          .where((t) => _progress.wrongIds.contains(t.id))
          .toList(growable: false);
    }
    return kWritingTasks.where((t) => t.stage == _stage).toList(growable: false);
  }

  ({int words, int paras}) _countStats(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return (words: 0, paras: 0);
    final wc = t
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9à-ÿ\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final pc = t
        .split(RegExp(r'\n\s*\n+'))
        .where((p) => p.trim().isNotEmpty)
        .length;
    return (words: wc, paras: pc < 1 ? 1 : pc);
  }

  void _restoreDraftForCurrentTask() {
    final tasks = _stageTasks;
    final draft = tasks.isEmpty ? '' : (_drafts[_currentTask.id] ?? '');
    _inputCtrl.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
  }

  WritingTask get _currentTask {
    final list = _stageTasks;
    if (list.isEmpty) return kWritingTasks.first;
    return list[_taskIdx.clamp(0, list.length - 1)];
  }

  String _genreLabel(WritingGenre g) => switch (g) {
        WritingGenre.note => '便条 / 卡片',
        WritingGenre.narrative => '记叙 / 经历',
        WritingGenre.email => '商务邮件',
        WritingGenre.letter => '正式公函',
        WritingGenre.essay => '议论文',
        WritingGenre.report => '分析报告',
      };

  String _registerLabel(String r) => switch (r) {
        'formal' => '正式公文',
        'semi_formal' => '半正式',
        _ => '日常口语',
      };

  void _selectStage(int s) {
    _aiReqId++;
    unawaited(_aiSub?.cancel());
    _persistDraftsNow();
    setState(() {
      _dueOnly = false;
      _wrongOnly = false;
      _stage = s;
      _taskIdx = 0;
      _guidedReport = null;
      _guidedAiEval = null;
      _aiBusy = false;
      _aiRawError = null;
      _restoreDraftForCurrentTask();
    });
    _saveResumeNow();
  }

  void _selectTask(int idx) {
    _aiReqId++;
    unawaited(_aiSub?.cancel());
    _persistDraftsNow();
    setState(() {
      _taskIdx = idx;
      _guidedReport = null;
      _guidedAiEval = null;
      _aiBusy = false;
      _aiRawError = null;
      _restoreDraftForCurrentTask();
    });
    _saveResumeNow();
  }

  void _insertPhrase(String phrase) {
    final cur = _inputCtrl.text;
    final clean = phrase.replaceAll('...', '').trim();
    final sep = cur.isEmpty || cur.endsWith(' ') || cur.endsWith('\n') ? '' : ' ';
    final next = '$cur$sep$clean ';
    _inputCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    if (_stageTasks.isNotEmpty) {
      _drafts[_currentTask.id] = next;
      _persistDraftsNow();
    }
    setState(() {});
  }

  void _runGuidedOfflineEval() {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入印尼语作文内容再评估')),
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final report = evaluateWritingOffline(text, task: _currentTask);
    setState(() => _guidedReport = report);
    _recordWritingSignals(report);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _guidedScrollCtrl.hasClients) {
        final target =
            _guidedScrollCtrl.position.maxScrollExtent.clamp(0.0, 320.0);
        _guidedScrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _recordWritingSignals(WritingEvalReport report) {
    final signals = <String>[
      for (final e in report.eydIssues) '${e.rule}: ${e.matched}',
      for (final n in report.normIssues) '${n.rule}: ${n.matched}',
      ...report.integrityFlags,
    ];
    if (signals.isNotEmpty) {
      unawaited(
        context.read<AppState>().recordLearnerSignals(signals, source: 'writing'),
      );
    }
  }

  void _runFreeOfflineEval() {
    final text = _freeCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入要审校的印尼语文本')),
      );
      return;
    }
    final signOff = (_freeGenre == WritingGenre.letter ||
            _freeGenre == WritingGenre.email)
        ? _freeSignOffKind
        : 'none';
    FocusManager.instance.primaryFocus?.unfocus();
    final report = evaluateWritingOffline(
      text,
      freeGenre: _freeGenre,
      freeRegister: _freeRegister,
      freeSignOffKind: signOff,
    );
    setState(() => _freeReport = report);
    _recordWritingSignals(report);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _freeScrollCtrl.hasClients) {
        final target =
            _freeScrollCtrl.position.maxScrollExtent.clamp(0.0, 320.0);
        _freeScrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _runAiPolish({required bool isFree}) async {
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    final text = (isFree ? _freeCtrl.text : _inputCtrl.text).trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入印尼语文本再请求 AI 深度润色')),
      );
      return;
    }

    final reqId = ++_aiReqId;
    unawaited(_aiSub?.cancel());
    setState(() {
      _aiBusy = true;
      _aiRawError = null;
    });

    final offlineReport = isFree ? _freeReport : _guidedReport;
    final genreLabel = isFree
        ? '${_genreLabel(_freeGenre)}（${_registerLabel(_freeRegister)}）'
        : _genreLabel(_currentTask.genre);
    final registerLabel = isFree
        ? _registerLabel(_freeRegister)
        : _registerLabel(_currentTask.register);
    await app.writing.ensureLoaded();
    if (!mounted || reqId != _aiReqId) return;

    final extraSignals = <String>[
      genreLabel,
      registerLabel,
      if (offlineReport != null) ...[
        for (final n in offlineReport.normIssues) n.rule,
        for (final e in offlineReport.eydIssues) e.rule,
      ],
      if (offlineReport == null ||
          (offlineReport.normIssues.isEmpty &&
              offlineReport.eydIssues.isEmpty)) ...[
        'kalimat efektif',
        'kata baku',
      ],
    ];
    final refCtx = buildLocalPolishContext(
      queryText: text,
      extraSignals: extraSignals,
      writingDoc: app.writing.ready ? app.writing.doc : null,
      genreHint: genreLabel,
    );

    final prompt = buildWritingAiPrompt(
      isFree ? null : _currentTask,
      text,
      genreLabel: genreLabel,
      offlineReport: offlineReport,
      learnerWeakSpots:
          app.aiMemoryEnabled ? app.learnerMemory.toPromptBlock() : '',
      referenceContext: refCtx,
    );

    final buf = StringBuffer();
    final completer = Completer<void>();
    _aiSub = aiChatStream(
      config: app.aiConfig,
      system: kWritingPolishSystemPrompt,
      history: [AiMessage('user', prompt)],
    ).listen(
      (chunk) {
        if (reqId == _aiReqId) buf.write(chunk);
      },
      onError: (Object e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );

    try {
      await completer.future;
      if (!mounted || reqId != _aiReqId) return;
      final parsed = parseWritingAiEval(buf.toString());
      setState(() {
        _aiBusy = false;
        if (parsed == null) {
          _aiRawError = 'AI 返回格式未通过 JSON 解析，请重试。';
        } else if (isFree) {
          _freeAiEval = parsed;
        } else {
          _guidedAiEval = parsed;
        }
      });
    } catch (e) {
      if (!mounted || reqId != _aiReqId) return;
      setState(() {
        _aiBusy = false;
        _aiRawError = 'AI 请求失败：$e';
      });
    }
  }

  Future<void> _recordAndAdvance({required bool mastered}) async {
    if (mastered) {
      final r = _guidedReport;
      if (r == null || r.integrityFlags.isNotEmpty || r.totalScore < 60) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('请先完成离线评估且得分 ≥ 60 分、无异常标记后再记为「已掌握」'),
          ),
        );
        return;
      }
    }
    final task = _currentTask;
    final removedFromFilter = _dueOnly || (_wrongOnly && mastered);
    if (mastered) {
      _drafts.remove(task.id);
      _persistDraftsNow();
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final next = _progress.recordResult(
      task.id,
      mastered: mastered,
      nowMs: nowMs,
    );
    await _saveProgress(next);
    if (!mounted) return;
    final tasks = _stageTasks;
    if (removedFromFilter) {
      _selectTask(tasks.isEmpty ? 0 : _taskIdx.clamp(0, tasks.length - 1));
    } else if (_taskIdx + 1 < tasks.length) {
      _selectTask(_taskIdx + 1);
    } else if (!_dueOnly && !_wrongOnly && _stage < 7) {
      _selectStage(_stage + 1);
    } else {
      _selectTask(0);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mastered ? '已记录「掌握」并安排 FSRS 复习' : '已加入错题本，稍后优先复习'),
      ),
    );
  }

  void _openWordDetail(String id) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const StudioAppBarTitle('应用文写作与评估工坊'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          if (_tab == 0)
            StudioMasteryBadge(
              done: _progress.doneIds.length,
              total: kWritingTasks.length,
              badgeKey: const ValueKey('wr-mastered-count'),
            )
          else if (_tab == 2)
            IconButton(
              key: const ValueKey('wr-guide-edits'),
              tooltip: '我的写作笔记',
              icon: Icon(Icons.edit_note_outlined, size: 22, color: k.deep),
              onPressed: () {
                final app = context.read<AppState>();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GrammarEditsScreen(
                      repo: app.writing,
                      scope: kGScopeWriting,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      body: Column(
        children: [
          SegmentedPillBar(
            labels: const ['分级实战', '自由审校', '写作指南'],
            activeIndex: _tab,
            itemKeys: const [
              ValueKey('wr-tab-guided'),
              ValueKey('wr-tab-free'),
              ValueKey('wr-tab-guide'),
            ],
            onChanged: (i) {
              FocusManager.instance.primaryFocus?.unfocus();
              setState(() {
                _tab = i;
                _aiRawError = null;
              });
              if (i == 2) {
                unawaited(context.read<AppState>().writing.ensureLoaded());
              }
            },
          ),
          Expanded(
            child: _tab == 0
                ? _buildGuidedTab(k)
                : _tab == 1
                    ? _buildFreeTab(k)
                    : const GrammarHubScreen(writing: true, embedded: true),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomActionBar(k),
    );
  }

  Widget? _buildBottomActionBar(KColors k) {
    if (_tab == 2) return null;
    if (_tab == 0) {
      final tasks = _stageTasks;
      if (tasks.isEmpty) return null;
      if (_guidedReport != null) {
        return StudioBottomActionBar(
          leading: SizedBox(
            width: 46,
            height: 46,
            child: IconButton.outlined(
              key: const ValueKey('wr-eval-btn'),
              tooltip: '重新离线评估',
              onPressed: _runGuidedOfflineEval,
              icon: const Icon(Icons.fact_check_outlined, size: 20),
            ),
          ),
          secondary: OutlinedButton(
            onPressed: () => _recordAndAdvance(mastered: false),
            child: const Text('加入错题', maxLines: 1),
          ),
          primary: FilledButton(
            onPressed: () => _recordAndAdvance(mastered: true),
            child: const Text('已掌握 · 下一题', maxLines: 1),
          ),
          secondaryFlex: 2,
          primaryFlex: 3,
        );
      }
      return StudioBottomActionBar(
        secondary: OutlinedButton.icon(
          key: const ValueKey('wr-ai-btn'),
          onPressed: _aiBusy ? null : () => _runAiPolish(isFree: false),
          icon: _aiBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome_outlined, size: 18),
          label: const Text('AI 润色', maxLines: 1),
        ),
        primary: FilledButton.icon(
          key: const ValueKey('wr-eval-btn'),
          onPressed: _runGuidedOfflineEval,
          icon: const Icon(Icons.fact_check_outlined, size: 18),
          label: const Text('离线五维评估', maxLines: 1),
        ),
        secondaryFlex: 2,
        primaryFlex: 3,
      );
    }

    // Tab 1: 自由审校
    return StudioBottomActionBar(
      secondary: OutlinedButton.icon(
        key: const ValueKey('wr-free-ai-btn'),
        onPressed: _aiBusy ? null : () => _runAiPolish(isFree: true),
        icon: _aiBusy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome_outlined, size: 18),
        label: const Text('AI 润色', maxLines: 1),
      ),
      primary: FilledButton.icon(
        key: const ValueKey('wr-free-eval-btn'),
        onPressed: _runFreeOfflineEval,
        icon: const Icon(Icons.fact_check_outlined, size: 18),
        label: const Text('离线五维审校', maxLines: 1),
      ),
      secondaryFlex: 2,
      primaryFlex: 3,
    );
  }

  String _guidedFilterLabel(int dueCount, int wrongCount) {
    if (_dueOnly) return '待复习 ($dueCount)';
    if (_wrongOnly) return '错题本 ($wrongCount)';
    return 'BIPA $_stage';
  }

  Widget _buildGuidedTab(KColors k) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final dueCount =
        _progress.dueReviewCount(kWritingTasks.map((t) => t.id), nowMs);
    final wrongCount = _progress.wrongIds.length;
    final tasks = _stageTasks;

    if (tasks.isEmpty) {
      return Column(
        children: [
          StudioFilterBar(
            filterLabel: _guidedFilterLabel(dueCount, wrongCount),
            isFiltered: _dueOnly || _wrongOnly,
            onOpenFilter: () => _showStageFilterSheet(k, dueCount, wrongCount),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                StudioCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        _dueOnly ? '当前暂无到期待复习的写作任务' : '错题本暂无记录',
                        style: TextStyle(fontSize: 14, color: k.t2),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => _selectStage(_stage),
                        child: const Text('返回全部 BIPA 分级'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final task = _currentTask;
    final safeIdx = _taskIdx.clamp(0, tasks.length - 1);
    final isDone = _progress.doneIds.contains(task.id);
    final isWrong = _progress.wrongIds.contains(task.id);
    final live = _countStats(_inputCtrl.text);

    return Column(
      children: [
        StudioFilterBar(
          filterLabel: _guidedFilterLabel(dueCount, wrongCount),
          isFiltered: _dueOnly || _wrongOnly,
          onOpenFilter: () => _showStageFilterSheet(k, dueCount, wrongCount),
          currentIndex: safeIdx,
          totalCount: tasks.length,
          onPrev: () => _selectTask(safeIdx - 1),
          onNext: () => _selectTask(safeIdx + 1),
          onJump: () => _showTaskPickerSheet(k, tasks),
        ),
        Expanded(
          child: ListView(
            controller: _guidedScrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              // Compact Task Prompt Card (outline, phrases, and model open cleanly in sheets)
              StudioCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task.title,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: k.text,
                            ),
                          ),
                        ),
                        if (isDone)
                          _badge(k, '已掌握', k.tint, k.deep)
                        else if (isWrong)
                          _badge(k, '错题', k.orange2.withValues(alpha: 0.14), k.orange2),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _badge(k, 'BIPA ${task.stage}', k.tint, k.deep),
                        _badge(k, _genreLabel(task.genre), k.tint, k.brand),
                        _badge(k, _registerLabel(task.register), k.bg, k.t2),
                        _badge(
                          k,
                          '${task.minWords}–${task.maxWords} 词 · ≥${task.minParagraphs} 段',
                          k.bg,
                          k.t3,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      task.zhPrompt,
                      style: TextStyle(fontSize: 14, color: k.text, height: 1.45),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          StudioTapPill(
                            icon: Icons.format_list_numbered_rounded,
                            label: '要点与提纲',
                            onTap: () => _showOutlineSheet(k, task),
                          ),
                          const SizedBox(width: 6),
                          StudioTapPill(
                            icon: Icons.auto_fix_high_outlined,
                            label: '常用句式 (${task.usefulPhrases.length})',
                            onTap: () => _showPhrasesSheet(k, task),
                          ),
                          const SizedBox(width: 6),
                          StudioTapPill(
                            icon: Icons.menu_book_outlined,
                            label: '参考范文',
                            onTap: () => _showModelSheet(k, task),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Primary Writing Input Card (now visible in upper-middle of first screen!)
              StudioCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const ValueKey('wr-input'),
                      controller: _inputCtrl,
                      maxLines: 7,
                      minLines: 4,
                      onTapOutside: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      onChanged: (v) {
                        _drafts[task.id] = v;
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: '在此用印尼语撰写（点上方「常用句式」可快速插入）...',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintStyle: TextStyle(fontSize: 13.5, color: k.t3),
                      ),
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.5,
                        color: k.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '已写 ${live.words} 词（建议 ${task.minWords}–${task.maxWords} 词）· ${live.paras} 段',
                            key: const ValueKey('wr-live-count'),
                            style: TextStyle(fontSize: 12, color: k.t3),
                          ),
                        ),
                        if (_guidedReport != null)
                          TextButton.icon(
                            key: const ValueKey('wr-ai-btn'),
                            onPressed: _aiBusy
                                ? null
                                : () => _runAiPolish(isFree: false),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: const Size(44, 36),
                            ),
                            icon: _aiBusy
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.auto_awesome_outlined,
                                    size: 16,
                                  ),
                            label: const Text(
                              'AI 润色',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_aiRawError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _aiRawError!,
                  style: TextStyle(color: k.danger, fontSize: 13),
                ),
              ],
              if (_guidedReport != null) ...[
                const SizedBox(height: 12),
                _buildEvalReportCard(k, _guidedReport!),
              ],
              if (_guidedAiEval != null) ...[
                const SizedBox(height: 12),
                _buildAiEvalCard(k, _guidedAiEval!),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showStageFilterSheet(
      KColors k, int dueCount, int wrongCount) async {
    await showStudioBottomSheet<void>(
      context: context,
      title: '筛选写作任务',
      subtitle: '按 BIPA 1–7 分级或复习队列筛选',
      builder: (ctx) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '复习队列',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: k.t2,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text('待复习 ($dueCount)'),
                  selected: _dueOnly,
                  onSelected: (_) {
                    Navigator.pop(ctx);
                    setState(() {
                      _dueOnly = !_dueOnly;
                      _wrongOnly = false;
                      _taskIdx = 0;
                      _guidedReport = null;
                      _guidedAiEval = null;
                      _restoreDraftForCurrentTask();
                    });
                  },
                ),
                ChoiceChip(
                  label: Text('错题本 ($wrongCount)'),
                  selected: _wrongOnly,
                  onSelected: (_) {
                    Navigator.pop(ctx);
                    setState(() {
                      _wrongOnly = !_wrongOnly;
                      _dueOnly = false;
                      _taskIdx = 0;
                      _guidedReport = null;
                      _guidedAiEval = null;
                      _restoreDraftForCurrentTask();
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'BIPA 分级（共 ${kWritingTasks.length} 题）',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: k.t2,
              ),
            ),
            const SizedBox(height: 8),
            for (var s = 1; s <= 7; s++) ...[
              Builder(
                builder: (_) {
                  final stageList =
                      kWritingTasks.where((t) => t.stage == s).toList();
                  final doneCnt = stageList
                      .where((t) => _progress.doneIds.contains(t.id))
                      .length;
                  final active = !_dueOnly && !_wrongOnly && _stage == s;
                  return ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    tileColor: active ? k.tint : null,
                    title: Text(
                      'BIPA $s',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                        color: active ? k.deep : k.text,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: stageList.isEmpty
                              ? 0
                              : doneCnt / stageList.length,
                          minHeight: 4,
                          backgroundColor: k.line,
                          color: k.brand,
                        ),
                      ),
                    ),
                    trailing: Text(
                      '$doneCnt/${stageList.length}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active ? k.deep : k.t3,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _selectStage(s);
                    },
                  );
                },
              ),
              const SizedBox(height: 4),
            ],
          ],
        );
      },
    );
  }

  Future<void> _showOutlineSheet(KColors k, WritingTask task) async {
    await showStudioBottomSheet<void>(
      context: context,
      title: '要点提示与写作提纲',
      subtitle: task.title,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: k.tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '要点提示：${task.writingTips}',
              style: TextStyle(fontSize: 13, color: k.deep, height: 1.45),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '建议写作提纲',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: k.text,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < task.outlineSteps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: k.tint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: k.deep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      task.outlineSteps[i],
                      style: TextStyle(
                        fontSize: 13.5,
                        color: k.text,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showPhrasesSheet(KColors k, WritingTask task) async {
    await showStudioBottomSheet<void>(
      context: context,
      title: '常用规范句式',
      subtitle: '点击即可插入到写作输入框',
      builder: (ctx) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in task.usefulPhrases)
            ActionChip(
              label: Text(p, style: const TextStyle(fontSize: 13)),
              onPressed: () {
                _insertPhrase(p);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _showModelSheet(KColors k, WritingTask task) async {
    await showStudioBottomSheet<void>(
      context: context,
      title: '参考范文',
      subtitle: '点句中任意印尼语词可查释义',
      builder: (_) => AnimatedBuilder(
        animation: _aiTts,
        builder: (_, __) {
          final playing = _aiTts.isActive('writing-${task.id}');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 44,
                child: FilledButton.tonalIcon(
                  key: ValueKey('wr-tts-${task.id}'),
                  onPressed: () => _playModelEssay(task),
                  icon: Icon(
                    playing
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_rounded,
                    size: 18,
                  ),
                  label: Text(playing ? '停止朗读' : '朗读范文'),
                ),
              ),
              const SizedBox(height: 12),
              TappableIdText(
                text: task.modelId,
                style: TextStyle(fontSize: 14.5, color: k.text, height: 1.6),
                onOpenDetail: _openWordDetail,
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: k.line),
              const SizedBox(height: 10),
              Text(
                task.modelZh,
                style: TextStyle(fontSize: 13.5, color: k.t2, height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showTaskPickerSheet(KColors k, List<WritingTask> tasks) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: k.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          itemCount: tasks.length,
          separatorBuilder: (_, __) => Divider(height: 1, color: k.line),
          itemBuilder: (_, i) {
            final t = tasks[i];
            final selected = i == _taskIdx;
            final done = _progress.doneIds.contains(t.id);
            final wrong = _progress.wrongIds.contains(t.id);
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${i + 1}. ${t.title}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? k.deep : k.text,
                ),
              ),
              subtitle: Text(
                'BIPA ${t.stage} · ${_genreLabel(t.genre)}',
                style: TextStyle(fontSize: 12, color: k.t3),
              ),
              trailing: done
                  ? Icon(Icons.check_circle, size: 18, color: k.brand)
                  : wrong
                      ? Icon(Icons.error_outline, size: 18, color: k.orange)
                      : null,
              onTap: () {
                Navigator.pop(ctx);
                _selectTask(i);
              },
            );
          },
        ),
      ),
    );
  }

  String get _freeSignOffShortLabel => switch (_freeSignOffKind) {
        'personal' => '个人落款',
        'org' => '机构落款',
        _ => '落款不限',
      };

  Future<void> _showFreeConfigSheet(KColors k) async {
    await showStudioBottomSheet<void>(
      context: context,
      title: '审校文体与语域设置',
      subtitle: '按 Badan Bahasa / EYD V 规范执行审校',
      builder: (ctx) => StatefulBuilder(
        builder: (_, setModalState) {
          final showSignOff = _freeGenre == WritingGenre.letter ||
              _freeGenre == WritingGenre.email;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '文体类型',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: k.t2,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final g in WritingGenre.values)
                    ChoiceChip(
                      label: Text(_genreLabel(g)),
                      selected: _freeGenre == g,
                      onSelected: (_) {
                        setState(() => _freeGenre = g);
                        setModalState(() {});
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '语域要求',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: k.t2,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in const ['formal', 'semi_formal', 'informal'])
                    ChoiceChip(
                      label: Text(_registerLabel(r)),
                      selected: _freeRegister == r,
                      onSelected: (_) {
                        setState(() => _freeRegister = r);
                        setModalState(() {});
                      },
                    ),
                ],
              ),
              if (showSignOff) ...[
                const SizedBox(height: 14),
                Text(
                  '信函/邮件落款规范',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: k.t2,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final opt in const [
                      ('none', '落款：不限'),
                      ('personal', '个人 (Hormat saya)'),
                      ('org', '机构 (Hormat kami)'),
                    ])
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: _freeSignOffKind == opt.$1,
                        onSelected: (_) {
                          setState(() => _freeSignOffKind = opt.$1);
                          setModalState(() {});
                        },
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildFreeTab(KColors k) {
    final freeLive = _countStats(_freeCtrl.text);
    final showSignOff = _freeGenre == WritingGenre.letter ||
        _freeGenre == WritingGenre.email;
    final cfgLabel =
        '${_genreLabel(_freeGenre)} · ${_registerLabel(_freeRegister)}'
        '${showSignOff ? ' · $_freeSignOffShortLabel' : ''}';
    return Column(
      children: [
        StudioFilterBar(
          filterLabel: cfgLabel,
          isFiltered: true,
          onOpenFilter: () => _showFreeConfigSheet(k),
        ),
        Expanded(
          child: ListView(
            controller: _freeScrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              StudioCard(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const ValueKey('wr-free-input'),
                      controller: _freeCtrl,
                      maxLines: 9,
                      minLines: 6,
                      onTapOutside: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: '粘贴或输入任意印尼语邮件、公函、报告或作文进行专业审校...',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        hintStyle: TextStyle(fontSize: 13.5, color: k.t3),
                      ),
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.5,
                        color: k.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '已写 ${freeLive.words} 词 · ${freeLive.paras} 段',
                      key: const ValueKey('wr-free-live-count'),
                      style: TextStyle(fontSize: 12, color: k.t3),
                    ),
                  ],
                ),
              ),
              if (_aiRawError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _aiRawError!,
                  style: TextStyle(color: k.danger, fontSize: 13),
                ),
              ],
              if (_freeReport != null) ...[
                const SizedBox(height: 12),
                _buildEvalReportCard(k, _freeReport!),
              ],
              if (_freeAiEval != null) ...[
                const SizedBox(height: 12),
                _buildAiEvalCard(k, _freeAiEval!),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEvalReportCard(KColors k, WritingEvalReport r) {
    final scoreColor = r.totalScore >= 80
        ? k.brand
        : (r.totalScore >= 60 ? k.mFair : k.danger);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: k.line.withValues(alpha: 0.75),
          width: 0.7,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${r.totalScore} 分',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: scoreColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '参考档位：${r.band}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: k.text,
                  ),
                ),
              ),
              Text(
                '${r.wordCount} 词 · ${r.paragraphCount} 段',
                style: TextStyle(fontSize: 12, color: k.t3),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '离线规则估算，仅供练习参考，非 UKBI 等官方考试成绩。',
            key: const ValueKey('wr-disclaimer'),
            style: TextStyle(fontSize: 11.5, color: k.t3),
          ),
          if (r.integrityFlags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final flag in r.integrityFlags)
                  _badge(
                    k,
                    switch (flag) {
                      'keyword_stuffing' => '⚠ 关键词堆砌',
                      'model_copy' => '⚠ 与范文雷同',
                      'model_near_copy' => '⚠ 与范文较相似',
                      'cjk_mixed' => '⚠ 混入中文',
                      'english_mixed' => '⚠ 英语混写',
                      'non_indonesian' => '⚠ 非有效印尼语',
                      _ => '⚠ $flag',
                    },
                    k.danger.withValues(alpha: 0.12),
                    k.danger,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (r.isFreeMode) ...[
            _dimRow(k, '连贯衔接 (25%)', r.cohesionScore),
            _dimRow(k, '语域与用词 (30%)', r.registerLexisScore),
            _dimRow(k, '句法复杂度 (20%)', r.grammarScore),
            _dimRow(k, 'EYD V 与格式 (25%)', r.mechanicsScore),
          ] else ...[
            _dimRow(k, '内容切题 (30%)', r.contentScore),
            _dimRow(k, '连贯衔接 (20%)', r.cohesionScore),
            _dimRow(k, '语域与用词 (20%)', r.registerLexisScore),
            _dimRow(k, '句法复杂度 (15%)', r.grammarScore),
            _dimRow(k, 'EYD V 与格式 (15%)', r.mechanicsScore),
          ],
          if (r.hitCheckpoints.isNotEmpty || r.missedCheckpoints.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final h in r.hitCheckpoints)
                  _badge(k, '✓ $h', k.tint, k.brand),
                for (final m in r.missedCheckpoints)
                  _badge(k, '✗ 缺 $m', k.danger.withValues(alpha: 0.12), k.danger),
              ],
            ),
          ],
          if (r.normIssues.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Badan Bahasa 公文 / Kalimat Efektif 诊断 (${r.normIssues.length})',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: k.text),
            ),
            const SizedBox(height: 4),
            for (final issue in r.normIssues)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• [${issue.rule}] "${issue.matched}" → 建议改为 "${issue.suggestion}"（${issue.explanation}）',
                  style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.4),
                ),
              ),
          ],
          if (r.eydIssues.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'EYD V 拼写与标点诊断 (${r.eydIssues.length})',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: k.text),
            ),
            const SizedBox(height: 4),
            for (final e in r.eydIssues)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• [${e.rule}] "${e.matched}" → "${e.suggestion}"（${e.explanation}）',
                  style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.4),
                ),
              ),
          ],
          if (r.summaryTips.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '改进建议：',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: k.text),
            ),
            for (final tip in r.summaryTips)
              Text('• $tip', style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.4)),
          ],
        ],
      ),
    );
  }

  Widget _buildAiEvalCard(KColors k, AiWritingEval ai) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.brand.withValues(alpha: 0.35), width: 0.7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'AI 深度润色 · ${ai.totalScore} 分',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: k.brand,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: '复制润色全文',
                icon: const Icon(Icons.copy_outlined, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: ai.improvedText));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已复制 AI 润色全文')),
                  );
                },
              ),
            ],
          ),
          for (final n in ai.notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $n', style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.4)),
            ),
          const SizedBox(height: 8),
          Text(
            '润色改写版（点词查释义）：',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: k.text),
          ),
          const SizedBox(height: 6),
          TappableIdText(
            text: ai.improvedText,
            style: TextStyle(fontSize: 14, color: k.text, height: 1.55),
            onOpenDetail: _openWordDetail,
          ),
        ],
      ),
    );
  }

  Widget _dimRow(KColors k, String label, int score) {
    final barColor = score >= 80
        ? k.brand
        : (score >= 60 ? k.mFair : k.danger);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 132,
            child: Text(label, style: TextStyle(fontSize: 12, color: k.t2)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (score / 100.0).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: k.line,
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 30,
            child: Text(
              '$score',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: k.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(KColors k, String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
