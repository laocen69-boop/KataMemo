/// 分级口语陪练工坊（BIPA 1–7 情景跟读 + AI 语音情景陪练，Android + Web 通用）。
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_asr.dart' show transcribeAudioBytes;
import '../ai_roleplay.dart'
    show AiRoleplayScenario, aiRoleplayContext, kAiRoleplayScenarios;
import '../ai_tts.dart' show AiTtsPlayer, kDefaultTtsEndpoint;
import '../app_state.dart';
import '../audio_picker.dart' show pickAudioFile;
import '../platform/io_shim.dart';
import '../platform/web_speech.dart';
import '../speaking_studio.dart';
import '../theme/k_colors.dart';
import '../translation_studio.dart' show TranslationStage, kBipaStagesFull;
import '../vocab_recycle.dart';
import '../widgets/ai_chat_sheet.dart' show showAiChat;
import '../widgets/segmented_pill_bar.dart';
import '../widgets/tappable_text.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'word_detail_screen.dart';

class SpeakingLabScreen extends StatefulWidget {
  final int initialTab;

  const SpeakingLabScreen({super.key, this.initialTab = 0});

  @override
  State<SpeakingLabScreen> createState() => _SpeakingLabScreenState();
}

class _SpeakingLabScreenState extends State<SpeakingLabScreen> {
  int _tab = 0; // 0: 情景跟读, 1: AI 语音陪练
  SpeakingProgress _progress = const SpeakingProgress();
  int? _stageFilter;
  bool _dueOnly = false;
  bool _wrongOnly = false;
  bool _recentOnly = false;
  bool _pragmaticOnly = false;
  RecentVocabMatcher _recentMatcher = RecentVocabMatcher.empty;
  int _index = 0;
  bool _showRef = true;
  bool _asrBusy = false;
  String _roleplayFilter = 'all'; // 'all' | 'daily' | 'workplace'

  final _ctl = TextEditingController();
  SpeakingEvalReport? _report;
  final AiTtsPlayer _aiTts = AiTtsPlayer();

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    _aiTts.addListener(_onTtsChanged);
    unawaited(_loadProgress());
  }

  void _onTtsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _aiTts.removeListener(_onTtsChanged);
    _aiTts.dispose();
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    final db = context.read<AppState>().db;
    final raw = await db.metaGet('speaking_progress_v1');
    var matcher = RecentVocabMatcher.empty;
    try {
      final recent = await db.recentStudiedCards(days: 7, limit: 80);
      matcher = RecentVocabMatcher.fromCards(recent);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _progress = SpeakingProgress.fromJsonString(raw);
      _recentMatcher = matcher;
    });
  }

  Future<void> _saveProgress(SpeakingProgress next) async {
    setState(() => _progress = next);
    await context
        .read<AppState>()
        .db
        .metaSet('speaking_progress_v1', next.toJsonString());
  }

  List<SpeakingDrillItem> _allDrills() =>
      const [...kSpeakingDrills, ...kPragmaticSpeakingDrills];

  List<SpeakingDrillItem> _filtered() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_pragmaticOnly) {
      return kPragmaticSpeakingDrills;
    }
    if (_dueOnly) {
      return _allDrills()
          .where((e) => _progress.isDueReview(e.id, now))
          .toList();
    }
    if (_wrongOnly) {
      return _allDrills()
          .where((e) => _progress.wrongIds.contains(e.id))
          .toList();
    }
    if (_recentOnly) {
      return _allDrills()
          .where((e) => _recentMatcher.hasMatch(e.idModel))
          .toList();
    }
    if (_stageFilter != null) {
      return kSpeakingDrills.where((e) => e.stage == _stageFilter).toList();
    }
    return kSpeakingDrills;
  }

  void _resetCard() {
    _ctl.clear();
    _report = null;
    unawaited(_aiTts.stop());
  }

  Future<void> _playModel(SpeakingDrillItem item) async {
    final app = context.read<AppState>();
    if (!app.aiTtsConfigured &&
        (kDefaultTtsEndpoint.isEmpty ||
            kDefaultTtsEndpoint.toLowerCase() == 'off')) {
      await openAiSettings(context);
      return;
    }
    final err = await _aiTts.toggleSpeak(
      key: 'speaking-${item.id}',
      rawText: item.idModel,
      config: app.aiTtsConfig,
      fallbackApiKey: app.aiConfig.apiKey,
    );
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _pickAndTranscribeAsr() async {
    if (_asrBusy || kIsWeb) return;
    final app = context.read<AppState>();
    if (!app.aiAsrConfigured) {
      await openAiSettings(context);
      return;
    }
    setState(() => _asrBusy = true);
    try {
      final path = await pickAudioFile();
      if (path == null || !mounted) return;
      final bytes = await File(path).readAsBytes();
      final name = path.split(RegExp(r'[/\\]')).last;
      final res = await transcribeAudioBytes(
        bytes: bytes,
        filename: name,
        config: app.aiAsrConfig,
        fallbackApiKey: app.aiConfig.apiKey,
      );
      if (!mounted) return;
      if (res.error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(res.error!)));
        return;
      }
      final txt = (res.text ?? '').trim();
      if (txt.isNotEmpty) {
        _ctl.text = txt;
        _ctl.selection = TextSelection.collapsed(offset: txt.length);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('语音转写失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _asrBusy = false);
    }
  }

  Future<void> _listenWebSpeech(SpeakingDrillItem item) async {
    if (_asrBusy || !kIsWeb) return;
    setState(() => _asrBusy = true);
    try {
      final res = await recognizeIndonesianWebSpeech();
      if (!mounted) return;
      if (res.text != null && res.text!.trim().isNotEmpty) {
        _ctl.text = res.text!.trim();
        _evaluate(item);
      } else if (res.error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(res.error!)));
      }
    } finally {
      if (mounted) setState(() => _asrBusy = false);
    }
  }

  void _evaluate(SpeakingDrillItem item) {
    FocusScope.of(context).unfocus();
    final rep = evaluateSpeakingTranscript(item, _ctl.text);
    setState(() {
      _report = rep;
      _showRef = true;
    });
    final signals = <String>[
      for (final e in rep.eydIssues) '${e.rule}: ${e.matched}',
      ...rep.stemVoiceHints,
      if (rep.polarityMismatch) '否定极性偏差',
      if (rep.missedPhrases.isNotEmpty)
        '遗漏关键表达：${rep.missedPhrases.take(2).join("、")}',
    ];
    if (signals.isNotEmpty) {
      unawaited(
        context
            .read<AppState>()
            .recordLearnerSignals(signals, source: 'speaking'),
      );
    }
  }

  Future<void> _markResult(
      SpeakingDrillItem item, bool mastered, int total) async {
    if (mastered) {
      final rep = _report;
      if (rep == null || rep.polarityMismatch || rep.score < 60) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先完成评估且得分 ≥ 60 分、无极性反转后再记为「已掌握」')),
        );
        return;
      }
    }
    final removedFromFilter = (_dueOnly || _wrongOnly) && mastered;
    await _saveProgress(_progress.recordResult(item.id, mastered: mastered));
    if (!mounted) return;
    setState(() {
      _resetCard();
      final nextList = _filtered();
      if (nextList.isEmpty) {
        _index = 0;
      } else if (removedFromFilter) {
        _index = _index.clamp(0, nextList.length - 1);
      } else if (nextList.length > 1) {
        _index = (_index + 1) % nextList.length;
      } else {
        _index = 0;
      }
    });
  }

  Future<void> _quickEnableDeepSeekSpeech(AppState app) async {
    final dsCfg = app.aiConfigFor('deepseek');
    final key = dsCfg.apiKey.trim();
    if (key.isEmpty) {
      await openAiSettings(context);
      return;
    }
    await app.saveAiSpeech(
      isAsr: false,
      enabled: true,
      endpoint: 'https://api.deepseek.com/v1/tools/tts',
      model: 'stella',
      apiKey: key,
    );
    await app.saveAiSpeech(
      isAsr: true,
      enabled: true,
      endpoint: 'https://api.deepseek.com/v1/tools/asr',
      model: 'deepseek-asr',
      apiKey: key,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已一键启用 DeepSeek 语音合成（stella）与识别（ASR）')),
    );
  }

  Future<void> _openScenario(AiRoleplayScenario s) async {
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    List<String> targets = const [];
    try {
      final mistakes = await app.db.recentMistakeCards(days: 7, limit: 5);
      targets = mistakes.map((c) => c.word).toList();
    } catch (_) {}
    if (!mounted) return;
    await showAiChat(
      context,
      aiRoleplayContext(s, targetWords: targets),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        title: const Text('分级口语陪练工坊'),
        titleTextStyle: mainAppBarTitleStyle(context),
      ),
      body: Column(
        children: [
          SegmentedPillBar(
            labels: const ['情景跟读', 'AI 语音陪练'],
            activeIndex: _tab,
            itemKeys: const [
              ValueKey('sp-tab-drill'),
              ValueKey('sp-tab-roleplay'),
            ],
            onChanged: (i) {
              FocusScope.of(context).unfocus();
              unawaited(_aiTts.stop());
              setState(() => _tab = i);
            },
          ),
          Expanded(
            child: _tab == 0 ? _buildDrillTab(k) : _buildRoleplayTab(k),
          ),
        ],
      ),
    );
  }

  Widget _buildDrillTab(KColors k) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final allDrills = _allDrills();
    final drillIds = allDrills.map((e) => e.id).toSet();
    final dueCount = _progress.dueReviewCount(drillIds, now);
    final wrongCount = _progress.wrongIds.where(drillIds.contains).length;
    final recentCount = _recentMatcher.isEmpty
        ? 0
        : allDrills.where((e) => _recentMatcher.hasMatch(e.idModel)).length;
    final list = _filtered();
    final safeIdx = list.isEmpty ? 0 : _index.clamp(0, list.length - 1);
    final item = list.isEmpty ? null : list[safeIdx];

    final TranslationStage? activeStage =
        _stageFilter == null || _dueOnly || _wrongOnly || _recentOnly || _pragmaticOnly
            ? null
            : kBipaStagesFull.firstWhere((s) => s.number == _stageFilter);
    final stageItems = activeStage == null
        ? const <SpeakingDrillItem>[]
        : kSpeakingDrills.where((e) => e.stage == activeStage.number).toList();
    final stageDone =
        stageItems.where((e) => _progress.doneIds.contains(e.id)).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'BIPA 1–7 情景口语 · ${kSpeakingDrills.length} 句',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600, color: k.t2),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '已掌握 ${_progress.doneIds.length}/${kSpeakingDrills.length}',
              key: const ValueKey('sp-mastered-count'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: k.deep,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(
                  k,
                  '全部',
                  !_dueOnly &&
                      !_wrongOnly &&
                      !_recentOnly &&
                      !_pragmaticOnly &&
                      _stageFilter == null,
                  () {
                setState(() {
                  _dueOnly = false;
                  _wrongOnly = false;
                  _recentOnly = false;
                  _pragmaticOnly = false;
                  _stageFilter = null;
                  _index = 0;
                  _resetCard();
                });
              }),
              const SizedBox(width: 6),
              _chip(
                k,
                '真实语用 (${kPragmaticSpeakingDrills.length})',
                _pragmaticOnly,
                () {
                  setState(() {
                    _pragmaticOnly = !_pragmaticOnly;
                    if (_pragmaticOnly) {
                      _dueOnly = false;
                      _wrongOnly = false;
                      _recentOnly = false;
                      _stageFilter = null;
                    }
                    _index = 0;
                    _resetCard();
                  });
                },
              ),
              const SizedBox(width: 6),
              for (final st in kBipaStagesFull) ...[
                _chip(
                  k,
                  st.bipaCode,
                  !_dueOnly &&
                      !_wrongOnly &&
                      !_recentOnly &&
                      !_pragmaticOnly &&
                      _stageFilter == st.number,
                  () {
                    setState(() {
                      _dueOnly = false;
                      _wrongOnly = false;
                      _recentOnly = false;
                      _pragmaticOnly = false;
                      _stageFilter = st.number;
                      _index = 0;
                      _resetCard();
                    });
                  },
                ),
                const SizedBox(width: 6),
              ],
              _chip(k, '待复习 ($dueCount)', _dueOnly, () {
                setState(() {
                  _dueOnly = !_dueOnly;
                  if (_dueOnly) {
                    _wrongOnly = false;
                    _recentOnly = false;
                    _pragmaticOnly = false;
                  }
                  _index = 0;
                  _resetCard();
                });
              }),
              const SizedBox(width: 6),
              _chip(k, '错题本 ($wrongCount)', _wrongOnly, () {
                setState(() {
                  _wrongOnly = !_wrongOnly;
                  if (_wrongOnly) {
                    _dueOnly = false;
                    _recentOnly = false;
                    _pragmaticOnly = false;
                  }
                  _index = 0;
                  _resetCard();
                });
              }),
              if (recentCount > 0) ...[
                const SizedBox(width: 6),
                _chip(k, '含在学词 ($recentCount)', _recentOnly, () {
                  setState(() {
                    _recentOnly = !_recentOnly;
                    if (_recentOnly) {
                      _dueOnly = false;
                      _wrongOnly = false;
                      _pragmaticOnly = false;
                    }
                    _index = 0;
                    _resetCard();
                  });
                }),
              ],
            ],
          ),
        ),
        if (activeStage != null) ...[
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('sp-stage-card'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: k.tint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: k.brand.withValues(alpha: 0.28)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${activeStage.bipaCode} · CEFR ${activeStage.cefr} · ${activeStage.title}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: k.deep),
                  ),
                ),
                Text(
                  '$stageDone/${stageItems.length}',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: k.deep),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (item == null)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: k.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: k.border, width: 0.6),
            ),
            child: Center(
              child: Text('当前筛选下暂无口语练习', style: TextStyle(color: k.t2)),
            ),
          )
        else ...[
          _buildPromptCard(k, item, safeIdx, list.length),
          const SizedBox(height: 12),
          _buildPracticeCard(k, item, list.length),
        ],
      ],
    );
  }

  Widget _buildPromptCard(
      KColors k, SpeakingDrillItem item, int idx, int total) {
    final ttsKey = 'speaking-${item.id}';
    final active = _aiTts.isActive(ttsKey);
    final regLabel = switch (item.register) {
      'casual' => '日常口语',
      'formal' => '正式规范',
      _ => '通用交际',
    };
    final matched = _recentMatcher.matchedWords(item.idModel, maxHits: 2);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.border, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (matched.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                _showRef
                    ? '复现近期在学词：${matched.join('、')}'
                    : '含 ${matched.length} 个近期在学词',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: k.deep,
                ),
              ),
            ),
          Row(
            children: [
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: k.tint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'BIPA ${item.stage} · ${item.topic} · $regLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: k.deep),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left, size: 20),
                onPressed: total > 1
                    ? () => setState(() {
                          _index = (idx - 1 + total) % total;
                          _resetCard();
                        })
                    : null,
              ),
              Text('${idx + 1}/$total',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: k.text)),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right, size: 20),
                onPressed: total > 1
                    ? () => setState(() {
                          _index = (idx + 1) % total;
                          _resetCard();
                        })
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.zhPrompt,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: k.text),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton.icon(
                key: const ValueKey('sp-tts-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: k.brand,
                  foregroundColor: k.onbrand,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _playModel(item),
                icon: Icon(active ? Icons.stop : Icons.volume_up_outlined,
                    size: 18),
                label: Text(_aiTts.loading && active
                    ? '合成中…'
                    : (active
                        ? '停止示范'
                        : (context.watch<AppState>().aiTtsConfigured
                            ? 'AI 示范朗读'
                            : '示范朗读'))),
              ),
              const SizedBox(width: 8),
              ActionChip(
                label: Text('${_aiTts.speed == 0.75 ? '0.75' : '1.0'}×'),
                onPressed: _aiTts.toggleSpeed,
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(() => _showRef = !_showRef),
                child: Text(_showRef ? '隐藏参考' : '显示参考'),
              ),
            ],
          ),
          if (_showRef) ...[
            const SizedBox(height: 6),
            TappableIdText(
              text: item.idModel,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: k.text,
                height: 1.5,
              ),
              onOpenDetail: (id) => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
              ),
            ),
            if (item.idAlt.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('地道替换：${item.idAlt}',
                  style: TextStyle(fontSize: 12.5, color: k.t2)),
            ],
            if (item.idBaku.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: k.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: k.border, width: 0.6),
                ),
                child: Text(
                  '标准书面（baku）对照：${item.idBaku}',
                  style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.45),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: k.tint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '💡 发音与语调：${item.pronunciationTip}',
                style: TextStyle(fontSize: 12, color: k.deep),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPracticeCard(KColors k, SpeakingDrillItem item, int total) {
    final rep = _report;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.border, width: 0.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '复述 / 口语转写评估',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: k.text),
              ),
              const Spacer(),
              if (!kIsWeb)
                TextButton.icon(
                  onPressed: _asrBusy ? null : _pickAndTranscribeAsr,
                  icon: const Icon(Icons.mic_none, size: 17),
                  label: Text(_asrBusy ? '识别中…' : '导入录音转写'),
                )
              else
                TextButton.icon(
                  key: const ValueKey('sp-web-mic'),
                  onPressed: _asrBusy ? null : () => _listenWebSpeech(item),
                  icon: Icon(
                    _asrBusy ? Icons.graphic_eq : Icons.mic_none,
                    size: 17,
                  ),
                  label: Text(_asrBusy ? '正在聆听…' : '语音口述（免费）'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            key: const ValueKey('sp-input'),
            controller: _ctl,
            minLines: 2,
            maxLines: 4,
            onTapOutside: (_) {},
            decoration: InputDecoration(
              hintText: '用语音输入法说出或输入你的印尼语口语表达…',
              hintStyle: TextStyle(fontSize: 13, color: k.faint),
              filled: true,
              fillColor: k.bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: k.border, width: 0.6),
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('sp-eval-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: k.brand,
              foregroundColor: k.onbrand,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _evaluate(item),
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('评估口语表达'),
          ),
          if (rep != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text('表达完整度',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: k.text)),
                const Spacer(),
                Text('${rep.score.round()} 分',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: k.deep)),
              ],
            ),
            const SizedBox(height: 6),
            Text(rep.coachingTip,
                style: TextStyle(fontSize: 12.5, color: k.deep)),
            if (rep.diffs.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final seg in rep.diffs)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: switch (seg.type) {
                          'del' => k.danger.withValues(alpha: 0.12),
                          'add' => k.tint,
                          _ => Colors.transparent,
                        },
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        seg.text,
                        style: TextStyle(
                          fontSize: 13,
                          decoration: seg.type == 'del'
                              ? TextDecoration.lineThrough
                              : null,
                          color: switch (seg.type) {
                            'del' => k.danger,
                            'add' => k.deep,
                            _ => k.text,
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (rep.hitPhrases.isNotEmpty || rep.missedPhrases.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final h in rep.hitPhrases)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: k.tint,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('✓ $h',
                          style: TextStyle(fontSize: 11.5, color: k.deep)),
                    ),
                  for (final m in rep.missedPhrases)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: k.danger.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('✗ $m',
                          style: TextStyle(fontSize: 11.5, color: k.danger)),
                    ),
                ],
              ),
            ],
            if (rep.stemVoiceHints.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final h in rep.stemVoiceHints)
                Text('• $h',
                    style: TextStyle(fontSize: 12, color: k.mFair)),
            ],
            if (rep.eydIssues.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final e in rep.eydIssues)
                Text('• [${e.rule}] ${e.matched} → ${e.suggestion}',
                    style: TextStyle(fontSize: 12, color: k.mFair)),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _markResult(item, false, total),
                  child: const Text('加入错题 · 下一句'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('sp-mastered-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: k.brand,
                    foregroundColor: k.onbrand,
                  ),
                  onPressed: () => _markResult(item, true, total),
                  child: const Text('已掌握 · 下一句'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRoleplayTab(KColors k) {
    final app = context.watch<AppState>();
    final hasDsKey = app.aiConfigFor('deepseek').apiKey.trim().isNotEmpty;
    final scenarios = kAiRoleplayScenarios.where((s) {
      if (_roleplayFilter == 'all') return true;
      return s.category == _roleplayFilter;
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.border, width: 0.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DeepSeek TTS / ASR 语音陪练通道',
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700, color: k.text),
              ),
              const SizedBox(height: 4),
              Text(
                '开启后，情景对话里的 AI 回复可直接用 stella 女声朗读，并支持上传录音转写，零安装包体积增量。',
                style: TextStyle(fontSize: 12, color: k.t2),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('sp-ds-quick'),
                      style: FilledButton.styleFrom(
                        backgroundColor: k.brand,
                        foregroundColor: k.onbrand,
                      ),
                      onPressed: () => _quickEnableDeepSeekSpeech(app),
                      icon: const Icon(Icons.bolt, size: 18),
                      label: Text(hasDsKey
                          ? (app.aiTtsConfigured && app.aiAsrConfigured
                              ? '重设 DeepSeek 语音默认参数'
                              : '一键启用 DeepSeek TTS + ASR')
                          : '前往配置 AI / 语音 Key'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => openAiSettings(context),
                    child: const Text('AI 设置'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          children: [
            _chip(k, '全部场景 (${kAiRoleplayScenarios.length})',
                _roleplayFilter == 'all', () {
              setState(() => _roleplayFilter = 'all');
            }),
            _chip(k, '日常生活与校园', _roleplayFilter == 'daily', () {
              setState(() => _roleplayFilter = 'daily');
            }),
            _chip(k, '中资出海职场', _roleplayFilter == 'workplace', () {
              setState(() => _roleplayFilter = 'workplace');
            }),
          ],
        ),
        const SizedBox(height: 10),
        for (final s in scenarios)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: k.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: k.border, width: 0.6),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text(
                  '${s.title} · BIPA ${s.level}',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: k.text),
                ),
                subtitle: Text(
                  '任务：${s.userGoal}\n重点词：${s.defaultTargets.join(" · ")}',
                  style: TextStyle(fontSize: 12, color: k.t2, height: 1.4),
                ),
                trailing: Icon(Icons.forum_outlined, color: k.brand),
                onTap: () => _openScenario(s),
              ),
            ),
          ),
      ],
    );
  }

  Widget _chip(KColors k, String label, bool active, VoidCallback onTap) {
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
}
