/// 难词 + 近期词「微情景串烧」工坊（Android + Web 通用）。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart';
import '../ai_polish_rag.dart'
    show buildLocalPolishContext, kMicroStorySystemPrompt;
import '../ai_tts.dart' show AiTtsPlayer, kDefaultTtsEndpoint;
import '../app_state.dart';
import '../micro_story.dart';
import '../models.dart';
import '../theme/k_colors.dart';
import '../widgets/segmented_pill_bar.dart';
import '../widgets/studio_shell.dart';
import '../widgets/tappable_text.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'word_detail_screen.dart';

enum MicroStorySource { hard, recent }

const String _kStoryCacheHard = 'micro_story_last_hard_v1';
const String _kStoryCacheRecent = 'micro_story_last_recent_v1';

class MicroStoryScreen extends StatefulWidget {
  final MicroStorySource initialSource;

  const MicroStoryScreen({
    super.key,
    this.initialSource = MicroStorySource.hard,
  });

  @override
  State<MicroStoryScreen> createState() => _MicroStoryScreenState();
}

class _MicroStoryScreenState extends State<MicroStoryScreen> {
  final AiTtsPlayer _aiTts = AiTtsPlayer();
  final List<TextEditingController> _blankCtls = [];
  final Map<int, bool?> _blankOk = {};
  final Set<String> _excludedHard = {};
  final Set<String> _excludedRecent = {};
  final Map<MicroStorySource, MicroStoryResult?> _cachedStory = {};

  late MicroStorySource _source;
  List<WordCard> _hardCards = const [];
  List<WordCard> _recentCards = const [];
  MicroStoryResult _story = buildOfflineDemoMicroStory();
  bool _loadingWords = true;
  bool _generating = false;
  bool _showZh = false;
  bool _showTargets = false;
  bool _clozeMaskText = true;
  String? _genError;
  StreamSubscription<String>? _aiSub;
  int _reqId = 0;

  @override
  void initState() {
    super.initState();
    _source = widget.initialSource;
    _aiTts.addListener(_onTts);
    unawaited(_loadWordsAndCache());
  }

  void _onTts() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _reqId++;
    unawaited(_aiSub?.cancel());
    _aiTts.removeListener(_onTts);
    _aiTts.dispose();
    for (final c in _blankCtls) {
      c.dispose();
    }
    super.dispose();
  }

  void _resetBlankControllers(int count) {
    for (final c in _blankCtls) {
      c.dispose();
    }
    _blankCtls
      ..clear()
      ..addAll(List.generate(count, (_) => TextEditingController()));
    _blankOk.clear();
    _clozeMaskText = count > 0;
  }

  /// 完形防泄题：当下方仍有未答对的完形题且开启遮罩时，自动把短文里对应的
  /// 目标词替换为 `_____` 并撤掉绿色高亮，避免一抬眼直接抄答案。
  String _storyDisplayText() {
    if (!_clozeMaskText || _story.clozeBlanks.isEmpty) return _story.idText;
    var text = _story.idText;
    for (var i = 0; i < _story.clozeBlanks.length; i++) {
      if (_blankOk[i] == true) continue;
      final ans = _story.clozeBlanks[i].answer.trim();
      if (ans.isEmpty) continue;
      final re = RegExp(
        '(?<![A-Za-z\\u00C0-\\u024F])${RegExp.escape(ans)}(?![A-Za-z\\u00C0-\\u024F])',
        caseSensitive: false,
      );
      text = text.replaceAll(re, '_____');
    }
    return text;
  }

  Set<String> _storyDisplayHighlights() {
    if (!_clozeMaskText || _story.clozeBlanks.isEmpty) {
      return _story.highlightTokens;
    }
    final hidden = <String>{
      for (var i = 0; i < _story.clozeBlanks.length; i++)
        if (_blankOk[i] != true) _story.clozeBlanks[i].answer.trim().toLowerCase(),
    };
    return {
      for (final tok in _story.highlightTokens)
        if (!hidden.contains(tok.toLowerCase())) tok,
    };
  }

  List<WordCard> get _activeCards =>
      _source == MicroStorySource.recent ? _recentCards : _hardCards;

  Set<String> get _activeExcluded =>
      _source == MicroStorySource.recent ? _excludedRecent : _excludedHard;

  List<WordCard> get _selectedCards =>
      _activeCards.where((c) => !_activeExcluded.contains(c.id)).toList();

  String _cacheKey(MicroStorySource src) =>
      src == MicroStorySource.recent ? _kStoryCacheRecent : _kStoryCacheHard;

  Future<void> _loadWordsAndCache() async {
    final db = context.read<AppState>().db;
    final leeches = await db.leechCards(minLapses: 1, limit: 20);
    final ids = <String>{};
    final hardPool = <WordCard>[];
    for (final c in leeches) {
      if (ids.add(c.id)) hardPool.add(c);
    }
    if (hardPool.length < 14) {
      final recentMistakes = await db.recentMistakeCards(limit: 20);
      for (final c in recentMistakes) {
        if (ids.add(c.id)) hardPool.add(c);
      }
    }
    // 顽固难词也优先取单词（与近期在学词一致），单字不足 3 个时再放行短语。
    final hardSingle = hardPool.where((c) => !c.word.contains(' ')).toList();
    final hardOut = (hardSingle.length >= 3 ? hardSingle : hardPool)
        .take(7)
        .toList();

    final studiedRaw = await db.recentStudiedCards(days: 7, limit: 20);
    final recentSingle =
        studiedRaw.where((c) => !c.word.contains(' ')).toList();
    final recentOut = (recentSingle.length >= 3 ? recentSingle : studiedRaw)
        .take(7)
        .toList();

    final hardCache =
        MicroStoryResult.fromJsonString(await db.metaGet(_kStoryCacheHard));
    final recentCache =
        MicroStoryResult.fromJsonString(await db.metaGet(_kStoryCacheRecent));

    if (!mounted) return;
    setState(() {
      _hardCards = hardOut;
      _recentCards = recentOut;
      _cachedStory[MicroStorySource.hard] = hardCache;
      _cachedStory[MicroStorySource.recent] = recentCache;
      _story = _cachedStory[_source] ?? buildOfflineDemoMicroStory();
      _loadingWords = false;
      _resetBlankControllers(_story.clozeBlanks.length);
    });
  }

  ({
    List<({String word, String zh})> pairs,
    Map<String, String> meta,
    Map<String, String> bases,
  }) _targetBundle() {
    final cards = _selectedCards;
    if (cards.isNotEmpty) {
      final pairs = <({String word, String zh})>[];
      final meta = <String, String>{};
      final bases = <String, String>{};
      for (final c in cards) {
        final zh = c.zh ?? '';
        pairs.add((word: c.word, zh: zh));
        final notes = <String>[
          if ((c.wordClass ?? '').trim().isNotEmpty) '${c.wordClass!.trim()}.',
          if ((c.baseWord ?? '').trim().isNotEmpty &&
              c.baseWord!.trim().toLowerCase() != c.word.trim().toLowerCase())
            '词根 ${c.baseWord!.trim()}',
          if (isColloquialZh(zh)) '口语词，请置于引号对话中',
        ];
        if (notes.isNotEmpty) meta[c.word] = notes.join('；');
        if ((c.baseWord ?? '').trim().isNotEmpty) {
          bases[c.word] = c.baseWord!.trim();
        }
      }
      return (pairs: pairs, meta: meta, bases: bases);
    }
    return (
      pairs: const [
        (word: 'rencana', zh: '计划'),
        (word: 'mengunjungi', zh: '拜访；参观'),
        (word: 'berangkat', zh: '出发'),
        (word: 'cuaca', zh: '天气'),
        (word: 'menikmati', zh: '享用；享受'),
        (word: 'pulang', zh: '回家'),
      ],
      meta: const {
        'rencana': 'n.',
        'mengunjungi': 'v.；词根 kunjung',
        'berangkat': 'v.',
        'cuaca': 'n.',
        'menikmati': 'v.；词根 nikmat',
        'pulang': 'v.',
      },
      bases: const {
        'mengunjungi': 'kunjung',
        'menikmati': 'nikmat',
      },
    );
  }

  void _toggleTargetWord(WordCard card) {
    final excluded = _activeExcluded;
    setState(() {
      if (excluded.contains(card.id)) {
        excluded.remove(card.id);
      } else {
        if (_selectedCards.length <= 2) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('至少保留 2 个目标词才能串成短文。')),
          );
          return;
        }
        excluded.add(card.id);
      }
    });
  }

  Future<void> _generateStory() async {
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    final bundle = _targetBundle();
    final weakSpots =
        app.aiMemoryEnabled ? app.learnerMemory.toPromptBlock() : '';
    final bipaLevel = app.aiLevel == AiLevel.beginner ? 2 : 3;
    final refCtx = weakSpots.isEmpty
        ? ''
        : buildLocalPolishContext(
            queryText: weakSpots,
            extraSignals: const ['EYD', '语态'],
            maxChars: 650,
          );
    final prompt = buildMicroStoryPrompt(
      targetWords: bundle.pairs,
      wordMeta: bundle.meta,
      learnerWeakSpots: weakSpots,
      referenceContext: refCtx,
      bipaLevel: bipaLevel,
      sourceLabel: _source == MicroStorySource.recent
          ? '近期刚刚新学与复习'
          : '最容易遗忘',
    );
    final systemPrompt = '$kMicroStorySystemPrompt\n\n${aiLevelRule(app.aiLevel)}';

    final rid = ++_reqId;
    final srcAtReq = _source;
    unawaited(_aiSub?.cancel());
    setState(() {
      _generating = true;
      _genError = null;
    });

    final buf = StringBuffer();
    final completer = Completer<void>();
    _aiSub = aiChatStream(
      config: app.aiConfig,
      system: systemPrompt,
      history: [AiMessage('user', prompt)],
    ).listen(
      (chunk) {
        if (rid == _reqId) buf.write(chunk);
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
      if (!mounted || rid != _reqId) return;
      final parsed = parseMicroStoryJson(
        buf.toString(),
        [for (final p in bundle.pairs) p.word],
        targetBases: bundle.bases,
      );
      if (parsed == null) {
        setState(() {
          _generating = false;
          _genError = 'AI 返回格式未通过 JSON 解析，请重试。';
        });
        return;
      }
      _cachedStory[srcAtReq] = parsed;
      unawaited(
        app.db.metaSet(_cacheKey(srcAtReq), jsonEncode(parsed.toJson())),
      );
      unawaited(_aiTts.stop());
      setState(() {
        _generating = false;
        if (_source == srcAtReq) {
          _story = parsed;
          _showZh = false;
          _resetBlankControllers(parsed.clozeBlanks.length);
        }
      });
    } catch (e) {
      if (!mounted || rid != _reqId) return;
      setState(() {
        _generating = false;
        _genError = '生成失败：$e';
      });
    }
  }

  Future<void> _toggleSpeak() async {
    final app = context.read<AppState>();
    if (!app.aiTtsConfigured &&
        (kDefaultTtsEndpoint.isEmpty ||
            kDefaultTtsEndpoint.toLowerCase() == 'off')) {
      await openAiSettings(context);
      return;
    }
    final err = await _aiTts.toggleSpeak(
      key: 'micro-story',
      rawText: _story.idText,
      config: app.aiTtsConfig,
      fallbackApiKey: app.aiConfig.apiKey,
    );
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  void _checkBlank(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    final got = i < _blankCtls.length ? _blankCtls[i].text : '';
    final ans = _story.clozeBlanks[i].answer;
    setState(() => _blankOk[i] = isClozeCorrect(got, ans));
  }

  void _switchSource(int index) {
    final next = index == 0 ? MicroStorySource.hard : MicroStorySource.recent;
    if (next == _source) return;
    unawaited(_aiTts.stop());
    setState(() {
      _source = next;
      _genError = null;
      _showZh = false;
      _story = _cachedStory[next] ?? buildOfflineDemoMicroStory();
      _resetBlankControllers(_story.clozeBlanks.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final app = context.watch<AppState>();
    final activeTts = _aiTts.isActive('micro-story');
    final activeCards = _activeCards;
    final selectedCards = _selectedCards;
    final bundle = _targetBundle();
    final targetCount =
        activeCards.isNotEmpty ? selectedCards.length : bundle.pairs.length;
    final targetPreview = activeCards.isNotEmpty
        ? selectedCards.take(4).map((c) => c.word).join(' · ')
        : bundle.pairs.take(4).map((p) => p.word).join(' · ');
    final injectedWeakCount = math.min(app.learnerMemory.facts.length, 8);

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const StudioAppBarTitle('微情景串烧'),
        titleTextStyle: mainAppBarTitleStyle(context),
      ),
      body: Column(
        children: [
          SegmentedPillBar(
            labels: [
              '顽固难词 (${_hardCards.length})',
              '近期在学词 (${_recentCards.length})',
            ],
            activeIndex: _source == MicroStorySource.hard ? 0 : 1,
            itemKeys: const [
              ValueKey('ms-src-hard'),
              ValueKey('ms-src-recent'),
            ],
            onChanged: _switchSource,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              children: [
                StudioCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () =>
                            setState(() => _showTargets = !_showTargets),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 40),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      activeCards.isNotEmpty
                                          ? (_source == MicroStorySource.recent
                                              ? '近期在学词（已选 $targetCount/${activeCards.length} 词）'
                                              : '我的 FSRS 顽固词（已选 $targetCount/${activeCards.length} 词）')
                                          : '示例核心词（$targetCount 词）',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: k.text,
                                      ),
                                    ),
                                    if (!_showTargets &&
                                        targetPreview.isNotEmpty)
                                      Text(
                                        targetPreview,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: k.t3,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (_loadingWords)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              Icon(
                                _showTargets
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: k.t3,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_showTargets) ...[
                        const SizedBox(height: 6),
                        if (activeCards.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '点词可勾选/取消参与串烧，长按查看词卡详情',
                              style: TextStyle(fontSize: 11.5, color: k.t3),
                            ),
                          ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (activeCards.isNotEmpty)
                              for (final c in activeCards)
                                GestureDetector(
                                  onLongPress: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          WordDetailScreen(cardId: c.id),
                                    ),
                                  ),
                                  child: FilterChip(
                                    label: Text(c.word),
                                    selected: !_activeExcluded.contains(c.id),
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) => _toggleTargetWord(c),
                                  ),
                                )
                            else
                              for (final p in bundle.pairs)
                                Chip(
                                  label: Text('${p.word}（${p.zh}）'),
                                  visualDensity: VisualDensity.compact,
                                ),
                          ],
                        ),
                        if (app.aiMemoryEnabled &&
                            app.learnerMemory.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '已结合你的前 $injectedWeakCount 项认知薄弱点定制语境',
                            style: TextStyle(fontSize: 12, color: k.deep),
                          ),
                        ],
                      ],
                      if (_genError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _genError!,
                          style: TextStyle(fontSize: 12, color: k.danger),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                StudioCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _story.title,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: k.text,
                              ),
                            ),
                          ),
                          if (_story.targetWords.isNotEmpty)
                            Container(
                              key: const ValueKey('ms-coverage-badge'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              margin: EdgeInsets.only(
                                right: _story.isDemo ? 6 : 0,
                              ),
                              decoration: BoxDecoration(
                                color: _story.missingWords.isEmpty
                                    ? k.tint
                                    : k.danger.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '命中 ${_story.hitCount}/${_story.targetWords.length} 词',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _story.missingWords.isEmpty
                                      ? k.deep
                                      : k.danger,
                                ),
                              ),
                            ),
                          if (_story.isDemo)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: k.tint,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '示例短文',
                                style: TextStyle(fontSize: 11, color: k.deep),
                              ),
                            ),
                        ],
                      ),
                      if (_story.missingWords.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          '⚠ 本次短文未命中：${_story.missingWords.join('、')}，可点下方重新生成。',
                          style: TextStyle(fontSize: 12, color: k.danger),
                        ),
                      ],
                      const SizedBox(height: 10),
                      TappableIdText(
                        key: const ValueKey('ms-story-text'),
                        text: _storyDisplayText(),
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.65,
                          color: k.text,
                        ),
                        highlight: _storyDisplayHighlights(),
                        highlightColor: k.deep,
                        onOpenDetail: (id) => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => WordDetailScreen(cardId: id),
                          ),
                        ),
                      ),
                      if (_story.grammarFocus.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: k.tint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '💡 语法点拨：${_story.grammarFocus}',
                            style: TextStyle(fontSize: 12.5, color: k.deep),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        runSpacing: 0,
                        children: [
                          if (_story.clozeBlanks.isNotEmpty)
                            TextButton.icon(
                              key: const ValueKey('ms-toggle-cloze-mask'),
                              onPressed: () => setState(
                                () => _clozeMaskText = !_clozeMaskText,
                              ),
                              icon: Icon(
                                _clozeMaskText
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 16,
                              ),
                              label: Text(
                                _clozeMaskText ? '显示完形原词' : '遮盖完形答案',
                              ),
                            ),
                          TextButton.icon(
                            onPressed: () => setState(() => _showZh = !_showZh),
                            icon: Icon(
                              _showZh ? Icons.visibility_off : Icons.translate,
                              size: 16,
                            ),
                            label: Text(_showZh ? '隐藏中文译文' : '查看中文译文'),
                          ),
                        ],
                      ),
                      if (_showZh && _story.zhText.isNotEmpty)
                        Text(
                          _story.zhText,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.55,
                            color: k.t2,
                          ),
                        ),
                    ],
                  ),
                ),
                if (_story.clozeBlanks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  StudioCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '语境完形巩固',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: k.text,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < _story.clozeBlanks.length; i++) ...[
                          Text(
                            '${i + 1}. ${_story.clozeBlanks[i].sentence}',
                            style: TextStyle(fontSize: 13.5, color: k.text),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: ValueKey('ms-blank-$i'),
                                  controller: i < _blankCtls.length
                                      ? _blankCtls[i]
                                      : null,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _checkBlank(i),
                                  onTapOutside: (_) => FocusManager
                                      .instance.primaryFocus
                                      ?.unfocus(),
                                  decoration: InputDecoration(
                                    hintText: _story.clozeBlanks[i].hint,
                                    hintStyle: TextStyle(
                                      color: k.faint,
                                      fontSize: 12.5,
                                    ),
                                    isDense: true,
                                    filled: true,
                                    fillColor: k.bg,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 42,
                                child: FilledButton.tonal(
                                  key: ValueKey('ms-check-$i'),
                                  onPressed: () => _checkBlank(i),
                                  child: const Text('核对'),
                                ),
                              ),
                            ],
                          ),
                          if (_blankOk[i] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                _blankOk[i]!
                                    ? '✓ 正确：${_story.clozeBlanks[i].answer}'
                                    : '✗ 参考答案：${_story.clozeBlanks[i].answer}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _blankOk[i]! ? k.brand : k.danger,
                                ),
                              ),
                            ),
                          if (i + 1 < _story.clozeBlanks.length)
                            const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: StudioBottomActionBar(
        secondary: OutlinedButton.icon(
          key: const ValueKey('ms-tts-btn'),
          onPressed: _toggleSpeak,
          icon: Icon(
            activeTts
                ? Icons.stop_circle_outlined
                : Icons.volume_up_rounded,
            size: 18,
          ),
          label: Text(
            _aiTts.loading && activeTts
                ? '合成中…'
                : (activeTts ? '停止朗读' : '朗读短文'),
            maxLines: 1,
          ),
        ),
        primary: FilledButton.icon(
          key: const ValueKey('ms-gen-btn'),
          style: FilledButton.styleFrom(
            backgroundColor: k.brand,
            foregroundColor: k.onbrand,
          ),
          onPressed: _generating ? null : _generateStory,
          icon: Icon(
            _generating ? Icons.hourglass_top : Icons.auto_awesome,
            size: 18,
          ),
          label: Text(_generating ? '生成中…' : 'AI 生成专属短文', maxLines: 1),
        ),
        secondaryFlex: 2,
        primaryFlex: 3,
      ),
    );
  }
}
