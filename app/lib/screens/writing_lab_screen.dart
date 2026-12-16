import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart';
import '../ai_polish_rag.dart';
import '../ai_tts.dart' show AiTtsPlayer, kDefaultTtsEndpoint;
import '../app_state.dart';
import '../grammar/grammar_edit.dart' show kGScopeWriting;
import '../theme/k_colors.dart';
import '../widgets/segmented_pill_bar.dart';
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
  bool _showModel = false;
  bool _dueOnly = false;
  bool _wrongOnly = false;

  final _inputCtrl = TextEditingController();
  final _freeCtrl = TextEditingController();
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
    _aiReqId++;
    unawaited(_aiSub?.cancel());
    _aiTts.removeListener(_onTtsChanged);
    _aiTts.dispose();
    _inputCtrl.dispose();
    _freeCtrl.dispose();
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
    final app = context.read<AppState>();
    String? raw;
    String? draftsRaw;
    try {
      final res = await Future.wait([
        app.db.metaGet(_metaKey),
        app.db.metaGet(_draftsMetaKey),
      ]);
      raw = res[0];
      draftsRaw = res[1];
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
    setState(() {
      _progress = WritingProgress.fromJsonString(raw);
      _drafts.addAll(loadedDrafts);
      _restoreDraftForCurrentTask();
    });
  }

  void _persistDraftsNow() {
    if (!mounted) return;
    final clean = <String, String>{
      for (final e in _drafts.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value,
    };
    try {
      unawaited(
        context
            .read<AppState>()
            .db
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
      _showModel = false;
      _guidedReport = null;
      _guidedAiEval = null;
      _aiBusy = false;
      _aiRawError = null;
      _restoreDraftForCurrentTask();
    });
  }

  void _selectTask(int idx) {
    _aiReqId++;
    unawaited(_aiSub?.cancel());
    _persistDraftsNow();
    setState(() {
      _taskIdx = idx;
      _showModel = false;
      _guidedReport = null;
      _guidedAiEval = null;
      _aiBusy = false;
      _aiRawError = null;
      _restoreDraftForCurrentTask();
    });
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
    final report = evaluateWritingOffline(text, task: _currentTask);
    setState(() => _guidedReport = report);
    _recordWritingSignals(report);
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
    final report = evaluateWritingOffline(
      text,
      freeGenre: _freeGenre,
      freeRegister: _freeRegister,
      freeSignOffKind: signOff,
    );
    setState(() => _freeReport = report);
    _recordWritingSignals(report);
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
      backgroundColor: k.bg,
      appBar: AppBar(
        backgroundColor: k.bg,
        elevation: 0,
        title: const Text('应用文写作与评估工坊'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          if (_tab == 0)
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: k.tint,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '已掌握 ${_progress.doneIds.length}/${kWritingTasks.length}',
                key: const ValueKey('wr-mastered-count'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: k.deep,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedPillBar(
              labels: const ['分级实战', '自由审校', '写作指南'],
              activeIndex: _tab,
              itemKeys: const [
                ValueKey('wr-tab-guided'),
                ValueKey('wr-tab-free'),
                ValueKey('wr-tab-guide'),
              ],
              onChanged: (i) {
                setState(() {
                  _tab = i;
                  _aiRawError = null;
                });
                if (i == 2) {
                  unawaited(context.read<AppState>().writing.ensureLoaded());
                }
              },
            ),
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
    );
  }

  Widget _buildGuidedTab(KColors k) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final dueCount =
        _progress.dueReviewCount(kWritingTasks.map((t) => t.id), nowMs);
    final wrongCount = _progress.wrongIds.length;
    final tasks = _stageTasks;

    if (tasks.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _buildStageFilterBar(k, dueCount, wrongCount),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k.line),
            ),
            child: Column(
              children: [
                Text(
                  _dueOnly ? '当前暂无到期待复习的写作任务' : '错题本暂无记录',
                  style: TextStyle(fontSize: 14, color: k.t2),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => _selectStage(_stage),
                  child: const Text('返回全部 BIPA 分级'),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _buildStageFilterBar(k, dueCount, wrongCount),
        const SizedBox(height: 10),
        // Task prompt card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: k.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: k.text,
                      ),
                    ),
                  ),
                  if (tasks.length > 1) ...[
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.chevron_left, size: 19),
                      onPressed: () => _selectTask(
                        (safeIdx - 1 + tasks.length) % tasks.length,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showTaskPickerSheet(k, tasks),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: k.bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${safeIdx + 1}/${tasks.length}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: k.text,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.chevron_right, size: 19),
                      onPressed: () => _selectTask((safeIdx + 1) % tasks.length),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _badge(k, 'BIPA ${task.stage}', k.tint, k.deep),
                  const SizedBox(width: 6),
                  _badge(k, _genreLabel(task.genre), k.tint, k.brand),
                  const SizedBox(width: 6),
                  _badge(k, _registerLabel(task.register), k.bg, k.t2),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                task.zhPrompt,
                style: TextStyle(fontSize: 14, color: k.text, height: 1.45),
              ),
              const SizedBox(height: 8),
              Text(
                '字数建议 ${task.minWords}–${task.maxWords} 词 · 建议段落 ≥ ${task.minParagraphs} 段'
                '${isDone ? " · 已掌握" : ""}${isWrong ? " · 错题" : ""}',
                style: TextStyle(fontSize: 12, color: k.t3),
              ),
              const SizedBox(height: 8),
              Text(
                '要点提示：${task.writingTips}',
                style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.4),
              ),
              const SizedBox(height: 10),
              Text(
                '写作提纲：',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: k.t2),
              ),
              const SizedBox(height: 4),
              for (var i = 0; i < task.outlineSteps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '${i + 1}. ${task.outlineSteps[i]}',
                    style: TextStyle(fontSize: 12.5, color: k.t2),
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                '常用规范句式（点击插入）：',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: k.t2),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in task.usefulPhrases)
                    ActionChip(
                      label: Text(p, style: const TextStyle(fontSize: 12)),
                      onPressed: () => _insertPhrase(p),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Collapsible reference model
        Material(
          color: k.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: ValueKey('wr-model-${task.id}'),
            initiallyExpanded: _showModel,
            onExpansionChanged: (v) => setState(() => _showModel = v),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    '参考范文（点词查释义）',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: k.text),
                  ),
                ),
                TextButton.icon(
                  key: ValueKey('wr-tts-${task.id}'),
                  onPressed: () => _playModelEssay(task),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  ),
                  icon: Icon(
                    _aiTts.isActive('writing-${task.id}')
                        ? Icons.stop_circle_outlined
                        : Icons.volume_up_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _aiTts.isActive('writing-${task.id}') ? '停止' : '朗读范文',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            children: [
              TappableIdText(
                text: task.modelId,
                style: TextStyle(fontSize: 14, color: k.text, height: 1.55),
                onOpenDetail: _openWordDetail,
              ),
              const SizedBox(height: 8),
              Text(
                task.modelZh,
                style: TextStyle(fontSize: 13, color: k.t2, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Input box
        TextField(
          key: const ValueKey('wr-input'),
          controller: _inputCtrl,
          maxLines: 7,
          minLines: 5,
          onTapOutside: (_) {},
          onChanged: (v) {
            _drafts[task.id] = v;
            setState(() {});
          },
          decoration: InputDecoration(
            hintText: '在此用印尼语撰写（可点击上方句式快速插入）...',
            filled: true,
            fillColor: k.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: k.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: k.line),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '已写 ${live.words} 词（建议 ${task.minWords}–${task.maxWords} 词）· ${live.paras} 段',
          key: const ValueKey('wr-live-count'),
          style: TextStyle(fontSize: 12, color: k.t3),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('wr-eval-btn'),
                onPressed: _runGuidedOfflineEval,
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('离线五维评估'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('wr-ai-btn'),
                onPressed: _aiBusy ? null : () => _runAiPolish(isFree: false),
                icon: _aiBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('AI 深度润色'),
              ),
            ),
          ],
        ),
        if (_aiRawError != null) ...[
          const SizedBox(height: 10),
          Text(_aiRawError!, style: TextStyle(color: k.danger, fontSize: 13)),
        ],
        if (_guidedReport != null) ...[
          const SizedBox(height: 14),
          _buildEvalReportCard(k, _guidedReport!),
        ],
        if (_guidedAiEval != null) ...[
          const SizedBox(height: 14),
          _buildAiEvalCard(k, _guidedAiEval!),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _recordAndAdvance(mastered: false),
                child: const Text('加入错题 · 下一题'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () => _recordAndAdvance(mastered: true),
                child: const Text('已掌握 · 下一题'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStageFilterBar(KColors k, int dueCount, int wrongCount) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var s = 1; s <= 7; s++) ...[
            _pill(
              k,
              'BIPA $s',
              !_dueOnly && !_wrongOnly && _stage == s,
              () => _selectStage(s),
            ),
            const SizedBox(width: 6),
          ],
          _pill(
            k,
            '待复习 ($dueCount)',
            _dueOnly,
            () => setState(() {
              if (_dueOnly) {
                _dueOnly = false;
              } else {
                _dueOnly = true;
                _wrongOnly = false;
              }
              _taskIdx = 0;
              _guidedReport = null;
              _guidedAiEval = null;
              _restoreDraftForCurrentTask();
            }),
          ),
          const SizedBox(width: 6),
          _pill(
            k,
            '错题本 ($wrongCount)',
            _wrongOnly,
            () => setState(() {
              if (_wrongOnly) {
                _wrongOnly = false;
              } else {
                _wrongOnly = true;
                _dueOnly = false;
              }
              _taskIdx = 0;
              _guidedReport = null;
              _guidedAiEval = null;
              _restoreDraftForCurrentTask();
            }),
          ),
        ],
      ),
    );
  }

  Widget _pill(KColors k, String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active ? k.tint : k.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? k.brand : k.border,
            width: active ? 1.0 : 0.6,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? k.deep : k.t2,
          ),
        ),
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

  Widget _buildFreeTab(KColors k) {
    final freeLive = _countStats(_freeCtrl.text);
    final showSignOff = _freeGenre == WritingGenre.letter ||
        _freeGenre == WritingGenre.email;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Text(
          '选择文体与语域（按 Badan Bahasa / EYD V 规范审校）：',
          style: TextStyle(fontSize: 13, color: k.t2),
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
                onSelected: (_) => setState(() => _freeGenre = g),
              ),
          ],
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
                onSelected: (_) => setState(() => _freeRegister = r),
              ),
          ],
        ),
        if (showSignOff) ...[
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
                  onSelected: (_) =>
                      setState(() => _freeSignOffKind = opt.$1),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('wr-free-input'),
          controller: _freeCtrl,
          maxLines: 8,
          minLines: 6,
          onTapOutside: (_) {},
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: '粘贴或输入任意印尼语邮件、公函、报告或作文进行专业审校...',
            filled: true,
            fillColor: k.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: k.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: k.line),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '已写 ${freeLive.words} 词 · ${freeLive.paras} 段',
          key: const ValueKey('wr-free-live-count'),
          style: TextStyle(fontSize: 12, color: k.t3),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey('wr-free-eval-btn'),
                onPressed: _runFreeOfflineEval,
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('离线五维审校'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('wr-free-ai-btn'),
                onPressed: _aiBusy ? null : () => _runAiPolish(isFree: true),
                icon: _aiBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('AI 深度润色'),
              ),
            ),
          ],
        ),
        if (_aiRawError != null) ...[
          const SizedBox(height: 10),
          Text(_aiRawError!, style: TextStyle(color: k.danger, fontSize: 13)),
        ],
        if (_freeReport != null) ...[
          const SizedBox(height: 14),
          _buildEvalReportCard(k, _freeReport!),
        ],
        if (_freeAiEval != null) ...[
          const SizedBox(height: 14),
          _buildAiEvalCard(k, _freeAiEval!),
        ],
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
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: k.line),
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
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: k.brand.withValues(alpha: 0.35)),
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
