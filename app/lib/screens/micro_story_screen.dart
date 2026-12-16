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

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final app = context.watch<AppState>();
    final activeTts = _aiTts.isActive('micro-story');
    final activeCards = _activeCards;
    final pairs = _targetPairs();

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const Text('微情景串烧'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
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
                SegmentedPillBar(
                  compact: true,
                  padding: EdgeInsets.zero,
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        activeCards.isNotEmpty
                            ? (_source == MicroStorySource.recent
                                ? '近期在学词（${activeCards.length} 词，跨语境复现）'
                                : '我的 FSRS 顽固词（${activeCards.length} 词）')
                            : (_source == MicroStorySource.recent
                                ? '示例核心词（背词后自动拉取近期新学与复习词）'
                                : '示例核心词（背词出现遗忘后自动替换）'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: k.text,
                        ),
                      ),
                    ),
                    if (_loadingWords)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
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
                              builder: (_) => WordDetailScreen(cardId: c.id),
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
                if (app.aiMemoryEnabled && app.learnerMemory.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    '已结合你的 ${app.learnerMemory.facts.length} 项认知薄弱点定制语境',
                    style: TextStyle(fontSize: 12, color: k.deep),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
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
                      label: Text(_generating ? '生成中…' : 'AI 生成专属短文'),
                    ),
                    OutlinedButton.icon(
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
                      ),
                    ),
                  ],
                ),
                if (_genError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _genError!,
                    style: TextStyle(fontSize: 12, color: k.danger),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _story.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: k.text,
                        ),
                      ),
                    ),
                    if (_story.isDemo)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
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
                  style: TextStyle(fontSize: 15, height: 1.65, color: k.text),
                  onOpenDetail: (id) => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => WordDetailScreen(cardId: id)),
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
                    style: TextStyle(fontSize: 13.5, height: 1.55, color: k.t2),
                  ),
              ],
            ),
          ),
          if (_story.clozeBlanks.isNotEmpty) ...[
            const SizedBox(height: 12),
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
                            decoration: InputDecoration(
                              hintText: _story.clozeBlanks[i].hint,
                              hintStyle: TextStyle(color: k.faint, fontSize: 12.5),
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
                        FilledButton.tonal(
                          key: ValueKey('ms-check-$i'),
                          onPressed: () {
                            final got = i < _blankCtls.length
                                ? _blankCtls[i].text.trim().toLowerCase()
                                : '';
                            final ans =
                                _story.clozeBlanks[i].answer.trim().toLowerCase();
                            setState(() => _blankOk[i] = got == ans);
                          },
                          child: const Text('核对'),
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
    );
  }
}
