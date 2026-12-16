/// 分级听力与听写工坊（BIPA 1–6 真人精听 + BIPA 1–7 AI 自由练习，Android + Web 通用）。
library;

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart' show AiMessage, aiChatStream;
import '../ai_tts.dart' show AiTtsPlayer;
import '../app_state.dart';
import '../listening_studio.dart';
import '../theme/k_colors.dart';
import '../translation_studio.dart' show EydIssue, TranslationStage, kBipaStages, kBipaStagesFull;
import '../vocab_recycle.dart';
import '../widgets/segmented_pill_bar.dart';
import '../widgets/tappable_text.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'word_detail_screen.dart';

class ListeningLabScreen extends StatefulWidget {
  final int initialTab;

  const ListeningLabScreen({super.key, this.initialTab = 0});

  @override
  State<ListeningLabScreen> createState() => _ListeningLabScreenState();
}

class _ListeningLabScreenState extends State<ListeningLabScreen> {
  int _tab = 0; // 0: 真人精听, 1: 自由练习
  bool _loading = true;
  List<ListeningItem> _bank = const [];
  ListeningProgress _progress = const ListeningProgress();

  // Tab 1: 真人精听状态
  int? _stageFilter; // null = 全部, 1..6 = BIPA 1..6
  bool _dueOnly = false;
  bool _wrongOnly = false;
  bool _recentOnly = false;
  RecentVocabMatcher _recentMatcher = RecentVocabMatcher.empty;
  int _index = 0;
  ListeningMode _mode = ListeningMode.comprehension;
  int? _selectedOption;
  bool _showTranscript = false;

  final _inputCtl = TextEditingController();
  ListeningClozeResult? _clozeResult;
  ListeningDictationReport? _dictationReport;

  // 音频播放器（Tab 1）
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  bool _looping = false;
  double _speed = 1.0;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  // Tab 2: 自由练习状态
  int _freeStage = 2;
  String _freeTopic = '日常对话';
  bool _useLearnedWords = true;
  bool _freeGenerating = false;
  String? _freeError;
  FreeListeningSession? _freeSession;
  final Map<int, int> _freeAnswers = {};
  bool _freeShowTranscript = false;
  final AiTtsPlayer _aiTts = AiTtsPlayer();

  static const List<String> _freeTopics = [
    '日常对话',
    '点餐购物',
    '旅行交通',
    '职场沟通',
    '新闻播报',
    '商务会议',
  ];

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() => _isPlaying = s == PlayerState.playing);
    });
    _posSub = _player.onPositionChanged.listen((d) {
      if (!mounted) return;
      setState(() => _pos = d);
    });
    _durSub = _player.onDurationChanged.listen((d) {
      if (!mounted) return;
      setState(() => _dur = d);
    });
    _aiTts.addListener(_onTtsChanged);
    unawaited(_initData());
  }

  void _onTtsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    _aiTts.removeListener(_onTtsChanged);
    _aiTts.dispose();
    _inputCtl.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    final db = context.read<AppState>().db;
    final items = await loadListeningBank();
    final progRaw = await db.metaGet('listening_progress_v1');
    var matcher = RecentVocabMatcher.empty;
    try {
      final recent = await db.recentStudiedCards(days: 7, limit: 80);
      matcher = RecentVocabMatcher.fromCards(recent);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _bank = items;
      _progress = ListeningProgress.fromJsonString(progRaw);
      _recentMatcher = matcher;
      _loading = false;
    });
  }

  Future<void> _saveProgress(ListeningProgress next) async {
    setState(() => _progress = next);
    await context
        .read<AppState>()
        .db
        .metaSet('listening_progress_v1', next.toJsonString());
  }

  List<ListeningItem> _filteredItems() {
    final now = DateTime.now().millisecondsSinceEpoch;
    var list = _bank;
    if (_dueOnly) {
      list = list.where((e) => _progress.isDueReview(e.id, now)).toList();
    } else if (_wrongOnly) {
      list = list.where((e) => _progress.wrongIds.contains(e.id)).toList();
    } else if (_recentOnly) {
      list = list.where((e) => _recentMatcher.hasMatch(e.idText)).toList();
    } else if (_stageFilter != null) {
      list = list.where((e) => e.stage == _stageFilter).toList();
    }
    return list;
  }

  void _resetCurrentCard({bool stopAudio = true}) {
    if (stopAudio) {
      unawaited(_player.stop());
    }
    _selectedOption = null;
    _showTranscript = false;
    _clozeResult = null;
    _dictationReport = null;
    _inputCtl.clear();
    _pos = Duration.zero;
    _dur = Duration.zero;
  }

  Future<void> _togglePlay(ListeningItem item) async {
    try {
      if (_isPlaying) {
        await _player.pause();
        return;
      }
      await _player.setReleaseMode(
          _looping ? ReleaseMode.loop : ReleaseMode.release);
      if (_player.state == PlayerState.paused) {
        await _player.resume();
      } else {
        await _player.play(AssetSource(item.audioAsset));
      }
      await _player.setPlaybackRate(_speed).catchError((_) {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('音频播放失败：$e')),
      );
    }
  }

  Future<void> _replay(ListeningItem item) async {
    try {
      await _player.stop();
      await _player.setReleaseMode(
          _looping ? ReleaseMode.loop : ReleaseMode.release);
      await _player.play(AssetSource(item.audioAsset));
      await _player.setPlaybackRate(_speed).catchError((_) {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重播失败：$e')),
      );
    }
  }

  Future<void> _toggleSpeed() async {
    final next = (_speed - 0.75).abs() < 0.05 ? 1.0 : 0.75;
    setState(() => _speed = next);
    try {
      await _player.setPlaybackRate(next);
    } catch (_) {}
  }

  Future<void> _toggleLoop() async {
    final next = !_looping;
    setState(() => _looping = next);
    try {
      await _player
          .setReleaseMode(next ? ReleaseMode.loop : ReleaseMode.release);
    } catch (_) {}
  }

  void _checkClozeOrDictation(ListeningItem item) {
    final text = _inputCtl.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      if (_mode == ListeningMode.cloze) {
        _clozeResult = evaluateListeningCloze(item, text);
      } else {
        _dictationReport = evaluateListeningDictation(item, text);
      }
      _showTranscript = true;
    });
  }

  Future<void> _markResult(
      ListeningItem item, bool mastered, int listLen) async {
    if (mastered) {
      final hasAttempt = _selectedOption != null ||
          _clozeResult != null ||
          _dictationReport != null;
      if (!hasAttempt) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请先完成本题练习后再记为「已掌握」')),
        );
        return;
      }
    }
    final removedFromFilter =
        (_dueOnly || _wrongOnly) && mastered;
    await _saveProgress(_progress.recordResult(item.id, mastered: mastered));
    if (!mounted) return;
    setState(() {
      _resetCurrentCard();
      final nextList = _filteredItems();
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

  Future<void> _generateFreeSession() async {
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    setState(() {
      _freeGenerating = true;
      _freeError = null;
      _freeAnswers.clear();
      _freeShowTranscript = false;
    });
    unawaited(_aiTts.stop());

    List<String> learnedWords = const [];
    if (_useLearnedWords) {
      try {
        final cards = await app.db.learnedCardsWithExamples(limit: 20);
        learnedWords = cards
            .map((c) => c.word.trim())
            .where((w) => w.isNotEmpty && !w.contains(' '))
            .toList();
      } catch (_) {}
    }

    final prompt = buildFreeListeningPrompt(
      bipaStage: _freeStage,
      topic: _freeTopic,
      learnedWords: learnedWords,
    );
    final buf = StringBuffer();
    try {
      await for (final chunk in aiChatStream(
        config: app.aiConfig,
        system: '你是印尼语 BIPA 听力命题专家，只输出合法 JSON 对象。',
        history: [AiMessage('user', prompt)],
      )) {
        if (!mounted) return;
        buf.write(chunk);
      }
      final parsed = parseFreeListeningResponse(
        buf.toString(),
        bipaStage: _freeStage,
        topic: _freeTopic,
      );
      if (!mounted) return;
      setState(() {
        _freeGenerating = false;
        if (parsed != null) {
          _freeSession = parsed;
        } else {
          _freeError = '生成内容解析失败，请重试。';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _freeGenerating = false;
        _freeError = '生成失败：$e';
      });
    }
  }

  Future<void> _playFreeTts(FreeListeningSession s) async {
    final app = context.read<AppState>();
    if (!app.aiTtsConfigured) {
      await openAiSettings(context);
      return;
    }
    final err = await _aiTts.toggleSpeak(
      key: 'free-listening-${s.title.hashCode}',
      rawText: s.idPassage,
      config: app.aiTtsConfig,
      fallbackApiKey: app.aiConfig.apiKey,
    );
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        title: const Text('分级听力与听写工坊'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          if (_tab == 0 && _bank.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: k.tint,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '已掌握 ${_progress.doneIds.length}/${_bank.length}',
                key: const ValueKey('ls-mastered-count'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: k.deep,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          SegmentedPillBar(
            labels: const ['真人精听', '自由练习'],
            activeIndex: _tab,
            itemKeys: const [
              ValueKey('ls-tab-curated'),
              ValueKey('ls-tab-free'),
            ],
            onChanged: (i) {
              FocusScope.of(context).unfocus();
              unawaited(_player.stop());
              unawaited(_aiTts.stop());
              setState(() => _tab = i);
            },
          ),
          Expanded(
            child: _tab == 0 ? _buildCuratedTab(k) : _buildFreeTab(k),
          ),
        ],
      ),
    );
  }

  Widget _buildCuratedTab(KColors k) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_bank.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('未找到听力题库资源（assets/data/listening_bank.json）',
              style: TextStyle(color: k.t2)),
        ),
      );
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final bankIds = _bank.map((e) => e.id).toSet();
    final dueCount = _progress.dueReviewCount(bankIds, now);
    final wrongCount =
        _progress.wrongIds.where(bankIds.contains).length;
    final recentCount = _recentMatcher.isEmpty
        ? 0
        : _bank.where((e) => _recentMatcher.hasMatch(e.idText)).length;
    final list = _filteredItems();
    final safeIdx = list.isEmpty ? 0 : _index.clamp(0, list.length - 1);
    final item = list.isEmpty ? null : list[safeIdx];

    final TranslationStage? activeStage =
        _stageFilter == null || _dueOnly || _wrongOnly || _recentOnly
        ? null
        : kBipaStages.firstWhere((s) => s.number == _stageFilter);
    final stageItems = activeStage == null
        ? const <ListeningItem>[]
        : _bank.where((e) => e.stage == activeStage.number).toList();
    final stageDone =
        stageItems.where((e) => _progress.doneIds.contains(e.id)).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(
                  k,
                  '全部',
                  !_dueOnly && !_wrongOnly && !_recentOnly && _stageFilter == null,
                  () {
                setState(() {
                  _dueOnly = false;
                  _wrongOnly = false;
                  _recentOnly = false;
                  _stageFilter = null;
                  _index = 0;
                  _resetCurrentCard();
                });
              }),
              const SizedBox(width: 6),
              for (final st in kBipaStages) ...[
                _chip(
                  k,
                  st.bipaCode,
                  !_dueOnly &&
                      !_wrongOnly &&
                      !_recentOnly &&
                      _stageFilter == st.number,
                  () {
                    setState(() {
                      _dueOnly = false;
                      _wrongOnly = false;
                      _recentOnly = false;
                      _stageFilter = st.number;
                      _index = 0;
                      _resetCurrentCard();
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
                  }
                  _index = 0;
                  _resetCurrentCard();
                });
              }),
              const SizedBox(width: 6),
              _chip(k, '错题本 ($wrongCount)', _wrongOnly, () {
                setState(() {
                  _wrongOnly = !_wrongOnly;
                  if (_wrongOnly) {
                    _dueOnly = false;
                    _recentOnly = false;
                  }
                  _index = 0;
                  _resetCurrentCard();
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
                    }
                    _index = 0;
                    _resetCurrentCard();
                  });
                }),
              ],
            ],
          ),
        ),
        if (activeStage != null) ...[
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('ls-stage-card'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: k.tint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: k.brand.withValues(alpha: 0.28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${activeStage.bipaCode} · CEFR ${activeStage.cefr} · ${activeStage.title}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: k.deep),
                    ),
                    const Spacer(),
                    Text(
                      '$stageDone/${stageItems.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: k.deep,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: stageItems.isEmpty
                        ? 0
                        : stageDone / stageItems.length,
                    minHeight: 4,
                    backgroundColor: k.border.withValues(alpha: 0.4),
                    valueColor: AlwaysStoppedAnimation<Color>(k.brand),
                  ),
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
              child: Text(
                _dueOnly ? '当前暂无到期待复习题目' : '当前筛选下暂无题目',
                style: TextStyle(color: k.t2),
              ),
            ),
          )
        else ...[
          _buildPlayerCard(k, item, safeIdx, list.length),
          const SizedBox(height: 12),
          _buildModeSelector(k),
          const SizedBox(height: 12),
          if (_mode == ListeningMode.comprehension)
            _buildComprehensionCard(k, item)
          else if (_mode == ListeningMode.cloze)
            _buildClozeCard(k, item)
          else
            _buildDictationCard(k, item),
          const SizedBox(height: 12),
          _buildTranscriptCard(k, item, list.length),
        ],
        const SizedBox(height: 18),
        Center(
          child: Text(
            '示范音频来源：Google FLEURS (CC-BY 4.0) · Tatoeba (CC-BY / CC0)',
            style: TextStyle(fontSize: 11, color: k.t3),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerCard(
      KColors k, ListeningItem item, int idx, int total) {
    final totalMs =
        (_dur.inMilliseconds > 0 ? _dur.inMilliseconds : (item.durationSec * 1000).round())
            .clamp(1, 600000);
    final posMs = _pos.inMilliseconds.clamp(0, totalMs);
    final genderText = switch (item.speakerGender) {
      'female' => '女声',
      'male' => '男声',
      _ => '母语者',
    };
    final matched = _recentMatcher.matchedWords(item.idText, maxHits: 2);
    final canRevealMatched = _showTranscript ||
        _selectedOption != null ||
        _clozeResult != null ||
        _dictationReport != null;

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
                canRevealMatched
                    ? '复现近期在学词：${matched.join('、')}'
                    : '含 ${matched.length} 个近期在学词（作答后揭晓）',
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
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'BIPA ${item.stage} · ${item.topic}',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: k.deep),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$genderText · ${item.durationSec.toStringAsFixed(1)}s',
                style: TextStyle(fontSize: 11.5, color: k.t3),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left, size: 20),
                onPressed: total > 1
                    ? () => setState(() {
                          _index = (idx - 1 + total) % total;
                          _resetCurrentCard();
                        })
                    : null,
              ),
              Text(
                '${idx + 1}/$total',
                key: const ValueKey('ls-item-counter'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right, size: 20),
                onPressed: total > 1
                    ? () => setState(() {
                          _index = (idx + 1) % total;
                          _resetCurrentCard();
                        })
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: posMs / totalMs,
              minHeight: 5,
              backgroundColor: k.border.withValues(alpha: 0.45),
              valueColor: AlwaysStoppedAnimation<Color>(k.brand),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton.icon(
                key: const ValueKey('ls-play-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: k.brand,
                  foregroundColor: k.onbrand,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _togglePlay(item),
                icon: Icon(
                  _isPlaying ? Icons.stop_outlined : Icons.volume_up_outlined,
                  size: 18,
                ),
                label: Text(
                  _isPlaying ? '暂停' : '播放录音',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: k.text,
                  side: BorderSide(color: k.border),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _replay(item),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('重听', style: TextStyle(fontSize: 13)),
              ),
              const Spacer(),
              _chip(
                k,
                '${_speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×',
                _speed != 1.0,
                _toggleSpeed,
                key: const ValueKey('ls-speed-btn'),
              ),
              const SizedBox(width: 6),
              _chip(
                k,
                '循环',
                _looping,
                _toggleLoop,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '出处：${item.attribution}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: k.t3),
          ),
        ],
      ),
    );
  }

  Widget _buildModeSelector(KColors k) {
    return SegmentedPillBar(
      compact: true,
      padding: EdgeInsets.zero,
      labels: const ['盲听选义', '听写填空', '全句听写'],
      activeIndex: _mode.index,
      itemKeys: const [
        ValueKey('ls-mode-comprehension'),
        ValueKey('ls-mode-cloze'),
        ValueKey('ls-mode-dictation'),
      ],
      onChanged: (i) {
        setState(() {
          _mode = ListeningMode.values[i];
          if (_mode == ListeningMode.comprehension) {
            _selectedOption = null;
          } else if (_mode == ListeningMode.cloze) {
            _clozeResult = null;
            _inputCtl.clear();
          } else {
            _dictationReport = null;
            _inputCtl.clear();
          }
        });
      },
    );
  }

  Widget _buildComprehensionCard(KColors k, ListeningItem item) {
    final shuffled = shuffledListeningOptions(item);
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
          Text(
            '听录音，选择最符合原意的中文翻译：',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: k.text),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < shuffled.options.length; i++) ...[
            Builder(builder: (_) {
              final answered = _selectedOption != null;
              final isChosen = _selectedOption == i;
              final isRight = i == shuffled.correctIndex;
              Color border = k.border;
              Color bg = k.bg;
              if (answered) {
                if (isRight) {
                  border = k.brand;
                  bg = k.tint;
                } else if (isChosen) {
                  border = k.danger;
                  bg = k.danger.withValues(alpha: 0.12);
                }
              }
              return InkWell(
                key: ValueKey('ls-opt-$i'),
                borderRadius: BorderRadius.circular(12),
                onTap: answered
                    ? null
                    : () => setState(() {
                          _selectedOption = i;
                          _showTranscript = true;
                        }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border, width: 0.9),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${String.fromCharCode(65 + i)}. ',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, color: k.deep),
                      ),
                      Expanded(
                        child: Text(
                          shuffled.options[i],
                          style: TextStyle(fontSize: 13.5, color: k.text),
                        ),
                      ),
                      if (answered && isRight)
                        Icon(Icons.check_circle, size: 18, color: k.brand),
                      if (answered && isChosen && !isRight)
                        Icon(Icons.cancel, size: 18, color: k.danger),
                    ],
                  ),
                ),
              );
            }),
            if (i < shuffled.options.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildClozeCard(KColors k, ListeningItem item) {
    final masked = buildClozeSentence(item);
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
          Text(
            '听录音，补全句中空缺的关键词：',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: k.text),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: k.bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              masked,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: k.text,
                  height: 1.45),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('ls-input'),
            controller: _inputCtl,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _checkClozeOrDictation(item),
            onTapOutside: (_) {},
            decoration: InputDecoration(
              hintText: '输入听到的印尼语单词…',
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
            key: const ValueKey('ls-check-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: k.brand,
              foregroundColor: k.onbrand,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _checkClozeOrDictation(item),
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('核对填空'),
          ),
          if (_clozeResult != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _clozeResult!.correct
                    ? k.tint
                    : k.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _clozeResult!.correct
                    ? '✓ 拼写正确：${_clozeResult!.expected}'
                    : '✗ 参考答案：${_clozeResult!.expected}（你写了：${_clozeResult!.userAnswer}）',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _clozeResult!.correct ? k.deep : k.danger,
                ),
              ),
            ),
            if (_clozeResult!.eydIssues.isNotEmpty) ...[
              const SizedBox(height: 8),
              _eydBox(k, _clozeResult!.eydIssues),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildDictationCard(KColors k, ListeningItem item) {
    final rep = _dictationReport;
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
          Text(
            '听录音，完整听写印尼语原句（自动做词级 Diff + EYD V 体检）：',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: k.text),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('ls-input'),
            controller: _inputCtl,
            minLines: 2,
            maxLines: 4,
            onTapOutside: (_) {},
            decoration: InputDecoration(
              hintText: '输入你听到的完整印尼语句子…',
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
            key: const ValueKey('ls-check-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: k.brand,
              foregroundColor: k.onbrand,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _checkClozeOrDictation(item),
            icon: const Icon(Icons.fact_check_outlined, size: 18),
            label: const Text('核对听写'),
          ),
          if (rep != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '听写准确率（chrF++）',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: k.text),
                ),
                const Spacer(),
                Text(
                  '${rep.chrfScore.round()} 分',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: k.deep),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final seg in rep.diffs)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
            if (rep.polarityMismatch) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: k.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: k.danger.withValues(alpha: 0.45)),
                ),
                child: Text(
                  '⚠ 检测到漏听或误写否定词（如 tidak / bukan / belum / jangan），语义与原句相反，得分已封顶。',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: k.danger),
                ),
              ),
            ],
            if (rep.eydIssues.isNotEmpty) ...[
              const SizedBox(height: 8),
              _eydBox(k, rep.eydIssues),
            ],
            if (rep.stemVoiceHints.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final h in rep.stemVoiceHints)
                      Text('• $h',
                          style: TextStyle(fontSize: 12, color: k.deep)),
                  ],
                ),
              ),
            ],
            if (rep.formatHints.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '书写细节：${rep.formatHints.join('；')}',
                style: TextStyle(fontSize: 11.5, color: k.t2),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _eydBox(KColors k, List<EydIssue> issues) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: k.gWarnBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: k.gWarn.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EYD V 拼写体检提示：',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: k.gWarn),
          ),
          const SizedBox(height: 4),
          for (final e in issues)
            Text(
              '• [${e.rule}] ${e.matched} → ${e.suggestion}（${e.explanation}）',
              style: TextStyle(fontSize: 12, color: k.text),
            ),
        ],
      ),
    );
  }

  Widget _buildTranscriptCard(KColors k, ListeningItem item, int total) {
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
                '原文精解（点词可查词/听读音）',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: k.text),
              ),
              const Spacer(),
              TextButton(
                onPressed: () =>
                    setState(() => _showTranscript = !_showTranscript),
                child: Text(_showTranscript ? '收起原文' : '查看原文'),
              ),
            ],
          ),
          if (_showTranscript) ...[
            const SizedBox(height: 6),
            TappableIdText(
              text: item.idText,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: k.text,
                height: 1.5,
              ),
              onOpenDetail: (id) => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.zh,
              style: TextStyle(fontSize: 13.5, color: k.t2, height: 1.45),
            ),
            if (item.grammarNote.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: k.tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '💡 ${item.grammarNote}',
                  style: TextStyle(fontSize: 12.5, color: k.deep),
                ),
              ),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _markResult(item, false, total),
                  child: const Text('加入错题 · 下一题'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('ls-mastered-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: k.brand,
                    foregroundColor: k.onbrand,
                  ),
                  onPressed: () => _markResult(item, true, total),
                  child: const Text('已掌握 · 下一题'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFreeTab(KColors k) {
    final app = context.watch<AppState>();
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'AI 实时生成全新听力（不占安装包体积）',
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: k.text),
              ),
              const SizedBox(height: 4),
              Text(
                '每次生成全新印尼语短文 + 3 道理解题，并调用你在「AI 设置」配置的语音接口实时朗读。',
                style: TextStyle(fontSize: 12, color: k.t2),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final st in kBipaStagesFull)
                    _chip(k, st.bipaCode, _freeStage == st.number, () {
                      setState(() => _freeStage = st.number);
                    }),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in _freeTopics)
                    _chip(k, t, _freeTopic == t, () {
                      setState(() => _freeTopic = t);
                    }),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('优先融入我的 SRS 已学词',
                    style: TextStyle(fontSize: 13)),
                value: _useLearnedWords,
                onChanged: (v) => setState(() => _useLearnedWords = v),
              ),
              if (!app.aiReady || !app.aiTtsConfigured) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: k.tint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          !app.aiReady
                              ? '尚未配置 AI 对话模型，请先前往设置。'
                              : '尚未配置 AI 语音合成（如 DeepSeek TTS / OpenAI TTS），可先配置后朗读。',
                          style: TextStyle(fontSize: 12, color: k.deep),
                        ),
                      ),
                      TextButton(
                        onPressed: () => openAiSettings(context),
                        child: const Text('AI 设置'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton.icon(
                key: const ValueKey('ls-free-generate'),
                style: FilledButton.styleFrom(
                  backgroundColor: k.brand,
                  foregroundColor: k.onbrand,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _freeGenerating ? null : _generateFreeSession,
                icon: _freeGenerating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(_freeGenerating ? '正在生成全新听力…' : '生成全新听力'),
              ),
              if (_freeError != null) ...[
                const SizedBox(height: 8),
                Text(_freeError!,
                    style: TextStyle(fontSize: 12.5, color: k.danger)),
              ],
            ],
          ),
        ),
        if (_freeSession != null) ...[
          const SizedBox(height: 12),
          _buildFreeSessionCard(k, _freeSession!),
        ],
      ],
    );
  }

  Widget _buildFreeSessionCard(KColors k, FreeListeningSession s) {
    final ttsKey = 'free-listening-${s.title.hashCode}';
    final active = _aiTts.isActive(ttsKey);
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
              Expanded(
                child: Text(
                  s.title,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: k.text),
                ),
              ),
              ActionChip(
                label: Text('${_aiTts.speed == 0.75 ? '0.75' : '1.0'}×'),
                onPressed: _aiTts.toggleSpeed,
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const ValueKey('ls-free-play'),
            style: FilledButton.styleFrom(
              backgroundColor: k.brand,
              foregroundColor: k.onbrand,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _playFreeTts(s),
            icon: Icon(active ? Icons.stop : Icons.volume_up_outlined),
            label: Text(
              _aiTts.loading && active
                  ? '正在合成语音…'
                  : (active ? '停止朗读' : 'AI 实时朗读全文'),
            ),
          ),
          const SizedBox(height: 12),
          for (var qi = 0; qi < s.questions.length; qi++) ...[
            Builder(builder: (_) {
              final q = s.questions[qi];
              final chosen = _freeAnswers[qi];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: k.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${qi + 1}. ${q.promptZh}',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: k.text)),
                    const SizedBox(height: 6),
                    for (var oi = 0; oi < q.optionsZh.length; oi++)
                      InkWell(
                        onTap: chosen != null
                            ? null
                            : () => setState(() => _freeAnswers[qi] = oi),
                        child: Container(
                          margin: const EdgeInsets.only(top: 5),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: chosen == null
                                ? k.surface
                                : (oi == q.correctIndex
                                    ? k.tint
                                    : (chosen == oi
                                        ? k.danger.withValues(alpha: 0.12)
                                        : k.surface)),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: chosen != null && oi == q.correctIndex
                                  ? k.brand
                                  : k.border,
                              width: 0.7,
                            ),
                          ),
                          child: Text(
                            '${String.fromCharCode(65 + oi)}. ${q.optionsZh[oi]}',
                            style: TextStyle(fontSize: 12.5, color: k.text),
                          ),
                        ),
                      ),
                    if (chosen != null && q.explanationZh.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('解析：${q.explanationZh}',
                          style: TextStyle(fontSize: 12, color: k.deep)),
                    ],
                  ],
                ),
              );
            }),
          ],
          TextButton(
            onPressed: () =>
                setState(() => _freeShowTranscript = !_freeShowTranscript),
            child: Text(_freeShowTranscript ? '收起原文与译文' : '查看原文与译文'),
          ),
          if (_freeShowTranscript) ...[
            TappableIdText(
              text: s.idPassage,
              style: TextStyle(fontSize: 14.5, color: k.text, height: 1.5),
              onOpenDetail: (id) => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
              ),
            ),
            const SizedBox(height: 8),
            Text(s.zhTranslation,
                style: TextStyle(fontSize: 13, color: k.t2, height: 1.45)),
            if (s.vocabNotes.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final v in s.vocabNotes)
                Text('• $v', style: TextStyle(fontSize: 12, color: k.deep)),
            ],
          ],
        ],
      ),
    );
  }

  Widget _chip(
    KColors k,
    String label,
    bool active,
    VoidCallback onTap, {
    Key? key,
  }) {
    return GestureDetector(
      key: key,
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
