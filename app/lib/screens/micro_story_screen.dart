/// 难词 + 薄弱语法「微情景串烧」工坊（Android + Web 通用）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai_chat.dart';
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

  late MicroStorySource _source;
  List<WordCard> _hardCards = const [];
  List<WordCard> _recentCards = const [];
  MicroStoryResult _story = buildOfflineDemoMicroStory();
  bool _loadingWords = true;
  bool _generating = false;
  bool _showZh = false;
  bool _showTargets = false;
  String? _genError;
  StreamSubscription<String>? _aiSub;
  int _reqId = 0;

  @override
  void initState() {
    super.initState();
    _source = widget.initialSource;
    _aiTts.addListener(_onTts);
    unawaited(_loadWords());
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
  }

  List<WordCard> get _activeCards =>
      _source == MicroStorySource.recent ? _recentCards : _hardCards;

  Future<void> _loadWords() async {
    final db = context.read<AppState>().db;
    final leeches = await db.leechCards(minLapses: 1, limit: 7);
    final ids = <String>{for (final c in leeches) c.id};
    final hardOut = <WordCard>[...leeches];
    if (hardOut.length < 7) {
      final recentMistakes = await db.recentMistakeCards(limit: 7);
      for (final c in recentMistakes) {
        if (ids.add(c.id)) {
          hardOut.add(c);
          if (hardOut.length >= 7) break;
        }
      }
    }
    final studiedRaw = await db.recentStudiedCards(days: 7, limit: 20);
    final recentOut = <WordCard>[];
    for (final c in studiedRaw) {
      if (c.word.contains(' ')) continue;
      recentOut.add(c);
      if (recentOut.length >= 7) break;
    }
    if (recentOut.isEmpty) {
      recentOut.addAll(studiedRaw.take(7));
    }
    if (!mounted) return;
    setState(() {
      _hardCards = hardOut;
      _recentCards = recentOut;
      _loadingWords = false;
      _resetBlankControllers(_story.clozeBlanks.length);
    });
  }

  List<({String word, String zh})> _targetPairs() {
    final cards = _activeCards;
    if (cards.isNotEmpty) {
      return [
        for (final c in cards) (word: c.word, zh: c.zh ?? ''),
      ];
    }
    return const [
      (word: 'rencana', zh: '计划'),
      (word: 'mengunjungi', zh: '拜访；参观'),
      (word: 'berangkat', zh: '出发'),
      (word: 'cuaca', zh: '天气'),
      (word: 'menikmati', zh: '享用；享受'),
      (word: 'pulang', zh: '回家'),
    ];
  }

  Future<void> _generateStory() async {
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    final pairs = _targetPairs();
    final weakSpots =
        app.aiMemoryEnabled ? app.learnerMemory.toPromptBlock() : '';
    final prompt = buildMicroStoryPrompt(
      targetWords: pairs,
      learnerWeakSpots: weakSpots,
      sourceLabel: _source == MicroStorySource.recent
          ? '近期刚刚新学与复习'
          : '最容易遗忘',
    );

    final rid = ++_reqId;
    unawaited(_aiSub?.cancel());
    setState(() {
      _generating = true;
      _genError = null;
    });

    final buf = StringBuffer();
    final completer = Completer<void>();
    _aiSub = aiChatStream(
      config: app.aiConfig,
      system: '你是严谨的印尼语教学专家，严格遵守 EYD V 与 KBBI VI 规范，只输出合法 JSON。',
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
        [for (final p in pairs) p.word],
      );
      if (parsed == null) {
        setState(() {
          _generating = false;
          _genError = 'AI 返回格式未通过 JSON 解析，请重试。';
        });
        return;
      }
      unawaited(_aiTts.stop());
      setState(() {
        _generating = false;
        _story = parsed;
        _showZh = false;
        _resetBlankControllers(parsed.clozeBlanks.length);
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
    final got =
        i < _blankCtls.length ? _blankCtls[i].text.trim().toLowerCase() : '';
    final ans = _story.clozeBlanks[i].answer.trim().toLowerCase();
    setState(() => _blankOk[i] = got == ans);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final app = context.watch<AppState>();
    final activeTts = _aiTts.isActive('micro-story');
    final activeCards = _activeCards;
    final pairs = _targetPairs();
    final targetCount =
        activeCards.isNotEmpty ? activeCards.length : pairs.length;
    final targetPreview = activeCards.isNotEmpty
        ? activeCards.take(4).map((c) => c.word).join(' · ')
        : pairs.take(4).map((p) => p.word).join(' · ');

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const Text('微情景串烧'),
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
            onChanged: (i) {
              setState(() {
                _source = i == 0
                    ? MicroStorySource.hard
                    : MicroStorySource.recent;
              });
            },
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
              children: [
                // Compact expandable target-words summary (story starts immediately below!)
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
                                              ? '近期在学词（$targetCount 词）'
                                              : '我的 FSRS 顽固词（$targetCount 词）')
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
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (activeCards.isNotEmpty)
                              for (final c in activeCards)
                                ActionChip(
                                  label: Text(c.word),
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          WordDetailScreen(cardId: c.id),
                                    ),
                                  ),
                                )
                            else
                              for (final p in pairs)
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
                            '已结合你的 ${app.learnerMemory.facts.length} 项认知薄弱点定制语境',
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
                      const SizedBox(height: 10),
                      TappableIdText(
                        text: _story.idText,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.65,
                          color: k.text,
                        ),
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
                      TextButton.icon(
                        onPressed: () => setState(() => _showZh = !_showZh),
                        icon: Icon(
                          _showZh ? Icons.visibility_off : Icons.translate,
                          size: 16,
                        ),
                        label: Text(_showZh ? '隐藏中文译文' : '查看中文译文'),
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
                : (activeTts ? '停止朗读' : '免费朗读'),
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
