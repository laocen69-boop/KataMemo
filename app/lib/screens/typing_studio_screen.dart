library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../audio.dart';
import '../cloze.dart' show maskTargetWordInGloss;
import '../learner_memory.dart';
import '../models.dart';
import '../ratings.dart';
import '../theme/k_colors.dart';
import '../typing_studio.dart';
import '../widgets/k_polish.dart';
import '../widgets/speak_button.dart';
import '../widgets/studio_shell.dart';

enum TypingSource {
  t1,
  t2,
  formal,
  workplace,
  due,
  leeches,
  mistakes,
  favorites,
}

extension _TypingSourceLabel on TypingSource {
  String get label => switch (this) {
        TypingSource.t1 => '核心 T1',
        TypingSource.t2 => '高频 T2',
        TypingSource.formal => '正式书面',
        TypingSource.workplace => '赴印职场',
        TypingSource.due => '待复习',
        TypingSource.leeches => '顽固词',
        TypingSource.mistakes => '近期错词',
        TypingSource.favorites => '我的收藏',
      };
}

class TypingStudioScreen extends StatefulWidget {
  final List<WordCard>? initialCards;
  final TypingSource initialSource;

  const TypingStudioScreen({
    super.key,
    this.initialCards,
    this.initialSource = TypingSource.t1,
  });

  @override
  State<TypingStudioScreen> createState() => _TypingStudioScreenState();
}

class _TypingStudioScreenState extends State<TypingStudioScreen>
    with SingleTickerProviderStateMixin {
  TypingSource _source = TypingSource.t1;
  TypingSession? _session;
  bool _loading = true;
  bool _blindMode = true;
  int _hintedUpTo = -1;
  bool _autoPlay = true;
  bool _wrongFlash = false;
  bool _peekedZh = false;
  bool _justCompleted = false;
  bool _memorySyncedForSession = false;
  bool _weakPlanned = false;
  String? _emptyHint;

  final _inputCtl = TextEditingController();
  final _focusNode = FocusNode();
  late final AnimationController _shakeCtl;
  Timer? _flashTimer;
  Timer? _advanceTimer;

  @override
  void initState() {
    super.initState();
    _source = widget.initialSource;
    _shakeCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    if (widget.initialCards != null) {
      _startWithCards(widget.initialCards!, shuffle: false);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadSource(_source, showLoading: false));
      });
    }
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _advanceTimer?.cancel();
    _shakeCtl.dispose();
    _inputCtl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadSource(TypingSource src, {bool showLoading = true}) async {
    _flashTimer?.cancel();
    _advanceTimer?.cancel();
    if (showLoading || _source != src || !_loading) {
      setState(() {
        _source = src;
        _loading = true;
        _emptyHint = null;
        _wrongFlash = false;
      });
    }

    final db = context.read<AppState>().db;
    var cards = <WordCard>[];
    String? fallbackNote;

    try {
      switch (src) {
        case TypingSource.t1:
          cards = await db.wordsByFilter({'tier': ['t1']}, limit: 80);
        case TypingSource.t2:
          cards = await db.wordsByFilter({'tier': ['t2']}, limit: 80);
        case TypingSource.formal:
          cards = await db.wordsByFilter(
            {'topicsAny': ['正式书面']},
            limit: 80,
          );
          if (cards.isEmpty) {
            cards = await db.wordsByFilter({'tier': ['t4']}, limit: 80);
            fallbackNote = '当前词库未加载「正式书面」专题，已自动切换为高频 T4';
          }
        case TypingSource.workplace:
          cards = await db.wordsByFilter(
            {
              'topicsAny': [
                '赴印求职面试',
                '印尼办公管理',
                '印企合规财税',
                '工厂矿业K3',
                '印尼跨境电商',
              ],
            },
            limit: 80,
          );
          if (cards.isEmpty) {
            cards = await db.wordsByFilter({'tier': ['t3']}, limit: 80);
            fallbackNote = '当前词库未加载「赴印职场」专题，已自动切换为常用 T3';
          }
        case TypingSource.due:
          cards = await db.dueCards(limit: 80);
          if (cards.isEmpty) {
            cards = await db.wordsByFilter({'tier': ['t1']}, limit: 80);
            fallbackNote = '当前没有到期复习卡，已自动切换为核心 T1 词汇';
          }
        case TypingSource.leeches:
          cards = await db.leechCards(minLapses: 2, limit: 60);
          if (cards.isEmpty) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _session = TypingSession(const []);
              _emptyHint = '目前还没有多次遗忘的顽固词（lapses ≥ 2），保持得不错！';
            });
            return;
          }
        case TypingSource.mistakes:
          cards = await db.recentMistakeCards(days: 7, limit: 60);
          if (cards.isEmpty) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _session = TypingSession(const []);
              _emptyHint = '近 7 天暂无错词记录（评分再记/吃力），继续保持！';
            });
            return;
          }
        case TypingSource.favorites:
          cards = await db.favorites();
          if (cards.isEmpty) {
            if (!mounted) return;
            setState(() {
              _loading = false;
              _session = TypingSession(const []);
              _emptyHint = '还没有收藏任何单词，先去词卡详情页点星标收藏吧';
            });
            return;
          }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _session = TypingSession(const []);
        _emptyHint = '加载词库失败：$e';
      });
      return;
    }

    if (!mounted) return;
    _startWithCards(cards, shuffle: true, note: fallbackNote);
  }

  void _refocusInput() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !(_session?.finished ?? true)) {
        _focusNode.requestFocus();
      }
    });
  }

  void _startWithCards(
    List<WordCard> raw, {
    required bool shuffle,
    String? note,
  }) {
    final filtered = [
      for (final c in raw)
        if (c.word.trim().isNotEmpty && c.word.trim().length <= 24) c,
    ];
    if (shuffle) {
      filtered.shuffle(math.Random());
    }
    final picked = filtered.take(20).toList();
    setState(() {
      _loading = false;
      _emptyHint = picked.isEmpty ? '当前词源暂无可练习词条' : note;
      _session = TypingSession(picked);
      _wrongFlash = false;
      _peekedZh = false;
      _hintedUpTo = -1;
      _justCompleted = false;
      _memorySyncedForSession = false;
      _weakPlanned = false;
    });
    _inputCtl.clear();
    _refocusInput();
    if (_autoPlay) {
      _playCurrentCard(refocus: false);
    }
  }

  void _playCurrentCard({bool refocus = true}) {
    final card = _session?.current;
    if (card == null) return;
    unawaited(
      AudioService.instance.playCard(
        audio: card.audio,
        parts: card.audioParts,
        word: card.word,
      ),
    );
    if (refocus) _refocusInput();
  }

  Future<void> _planWeakCards(List<WordCard> weak) async {
    if (weak.isEmpty || _weakPlanned) return;
    final app = context.read<AppState>();
    final ids = [for (final c in weak) c.id];
    final existing = await app.db.plannedIds(ids);
    final toAdd = [
      for (final id in ids)
        if (!existing.contains(id)) id,
    ];
    if (toAdd.isNotEmpty) {
      await app.db.planWord(toAdd);
      app.bumpPlan();
    }
    if (!mounted) return;
    setState(() => _weakPlanned = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          toAdd.isNotEmpty
              ? '已将 ${toAdd.length} 个错词加入记忆计划'
              : '这 ${ids.length} 个错词已在记忆计划中',
        ),
      ),
    );
  }

  void _maybeSyncConfusions(TypingSession session) {
    if (_memorySyncedForSession) return;
    _memorySyncedForSession = true;
    final top = session.topConfusions(minCount: 3, limit: 2);
    if (top.isEmpty) return;
    final db = context.read<AppState>().db;
    unawaited(() async {
      try {
        final raw = await db.metaGet(kLearnerMemoryMetaKey);
        var mem = LearnerMemory.fromJsonString(raw);
        for (final c in top) {
          mem = mem.recordFact(
            id: 'typing_${c.expected}_${c.typed}',
            category: 'spelling',
            summary: '听音盲打易把字母 ${c.expected} 误打为 ${c.typed}',
          );
        }
        await db.metaSet(kLearnerMemoryMetaKey, mem.toJsonString());
      } catch (_) {
        // 静默忽略，不影响盲打结算流程
      }
    }());
  }

  void _advanceAfterWord() {
    final session = _session;
    if (!mounted || session == null || !_justCompleted) return;
    _advanceTimer?.cancel();
    setState(() {
      session.nextWord();
      _wrongFlash = false;
      _peekedZh = false;
      _hintedUpTo = -1;
      _justCompleted = false;
    });
    if (session.finished) {
      _maybeSyncConfusions(session);
    }
    _refocusInput();
    if (_autoPlay && !session.finished) {
      _playCurrentCard(refocus: false);
    }
  }

  void _handleInputChanged(String value) {
    final session = _session;
    if (session == null || session.finished || value.isEmpty) {
      _inputCtl.clear();
      return;
    }
    if (_justCompleted) {
      _inputCtl.clear();
      if (value.contains(' ') || value.contains('\n')) {
        _advanceAfterWord();
      }
      return;
    }

    var playNext = false;
    var triggeredWrong = false;

    for (var i = 0; i < value.length; i++) {
      final res = session.feedChar(value[i]);
      if (res == TypingKeyResult.wordCompleted) {
        _advanceTimer?.cancel();
        _advanceTimer =
            Timer(const Duration(milliseconds: 1150), _advanceAfterWord);
        playNext = true;
        break;
      } else if (res == TypingKeyResult.wrong) {
        triggeredWrong = true;
      }
    }

    _inputCtl.clear();

    if (triggeredWrong && !playNext) {
      unawaited(HapticFeedback.lightImpact());
      if (!MediaQuery.disableAnimationsOf(context)) {
        _shakeCtl.forward(from: 0);
      }
      _flashTimer?.cancel();
      _flashTimer = Timer(const Duration(milliseconds: 280), () {
        if (mounted) setState(() => _wrongFlash = false);
      });
    }

    setState(() {
      if (playNext) {
        _justCompleted = true;
        _wrongFlash = false;
      } else if (triggeredWrong) {
        _wrongFlash = true;
      }
    });
  }

  void _skipCurrent() {
    final session = _session;
    if (session == null || session.finished) return;
    _advanceTimer?.cancel();
    setState(() {
      session.skipWord();
      _wrongFlash = false;
      _peekedZh = false;
      _hintedUpTo = -1;
      _justCompleted = false;
    });
    if (session.finished) {
      _maybeSyncConfusions(session);
    }
    _inputCtl.clear();
    _refocusInput();
    if (_autoPlay && !session.finished) {
      _playCurrentCard(refocus: false);
    }
  }

  void _revealOneLetter() {
    final session = _session;
    if (session == null || session.finished || _justCompleted) return;
    final target = session.targetWord;
    if (session.cursor >= target.length) return;
    setState(() {
      final nextIdx = math.max(session.cursor, _hintedUpTo + 1);
      if (nextIdx < target.length) {
        _hintedUpTo = nextIdx;
      }
      session.combo = 0;
      final cur = session.current;
      if (cur != null && !session.weakCards.any((w) => w.id == cur.id)) {
        session.weakCards.add(cur);
      }
    });
    _refocusInput();
  }

  Future<void> _showSourceSheet(KColors k) async {
    await showStudioBottomSheet<void>(
      context: context,
      title: '选择盲打词源',
      subtitle: '支持分级核心词、真实语料专题（正式书面/赴印职场）、待复习与错词',
      builder: (ctx) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final src in TypingSource.values)
            ChoiceChip(
              key: ValueKey('typing-src-${src.name}'),
              label: Text(src.label),
              selected: _source == src,
              showCheckmark: false,
              selectedColor: k.tint,
              labelStyle: TextStyle(
                fontSize: 13,
                fontWeight: _source == src ? FontWeight.w700 : FontWeight.w500,
                color: _source == src ? k.deep : k.t2,
              ),
              onSelected: (_) {
                Navigator.pop(ctx);
                _loadSource(src);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final session = _session;

    return Scaffold(
      backgroundColor: k.nBg,
      appBar: AppBar(
        title: const StudioAppBarTitle('Qwerty 听音盲打'),
        titleTextStyle: mainAppBarTitleStyle(context),
        actions: [
          IconButton(
            tooltip: _autoPlay ? '关闭切词自动播音' : '开启切词自动播音',
            icon: Icon(
              _autoPlay ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              color: _autoPlay ? k.brand : k.t3,
            ),
            onPressed: () {
              setState(() => _autoPlay = !_autoPlay);
              _refocusInput();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.initialCards == null)
            StudioFilterBar(
              filterLabel: '词源：${_source.label}',
              isFiltered: _source != TypingSource.t1,
              onOpenFilter: () => _showSourceSheet(k),
            ),

          if (_emptyHint != null && session != null && !session.finished)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
              child: Text(
                _emptyHint!,
                style: TextStyle(fontSize: 12, color: k.t3),
              ),
            ),

          Expanded(
            child: _loading
                ? const KSkeletonPage(key: Key('typing.skeleton'))
                : (session == null || session.cards.isEmpty)
                    ? _buildEmptyState(k)
                    : (session.finished
                        ? _buildSummary(k, session)
                        : _buildArena(k, session)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(KColors k) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.keyboard_alt_outlined, size: 48, color: k.t3),
            const SizedBox(height: 12),
            Text(
              _emptyHint ?? '暂无可练习词汇',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: k.t2),
            ),
            const SizedBox(height: 14),
            FilledButton.tonal(
              onPressed: () => _loadSource(TypingSource.t1),
              child: const Text('切换到核心 T1'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArena(KColors k, TypingSession session) {
    final card = session.current!;
    final target = session.targetWord;
    final wpm = session.wpm().round();
    final acc = session.accuracyPct.toStringAsFixed(0);
    final kbOpen = StudioKeyboardScope.of(context);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => _focusNode.requestFocus(),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, kbOpen ? 4 : 8, 16, kbOpen ? 10 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: kbOpen ? 6 : 10,
              ),
              decoration: BoxDecoration(
                color: k.surface,
                borderRadius: BorderRadius.circular(14),
                border:
                    Border.all(color: k.line.withValues(alpha: 0.7), width: 0.7),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _HudStat(
                    label: '进度',
                    value: '${session.index + 1}/${session.cards.length}',
                    color: k.text,
                  ),
                  AnimatedScale(
                    scale: session.combo >= 3 ? 1.06 : 1.0,
                    duration: const Duration(milliseconds: 160),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: session.combo > 0 ? k.tint : k.bg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: session.combo > 0 ? k.brand : k.border,
                        ),
                      ),
                      child: Text(
                        'Combo ${session.combo}x',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: session.combo > 0 ? k.deep : k.t3,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  _HudStat(label: 'WPM', value: '$wpm', color: k.deep),
                  _HudStat(label: '准确率', value: '$acc%', color: k.text),
                ],
              ),
            ),

            SizedBox(height: kbOpen ? 8 : 14),

            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                kbOpen ? 12 : 18,
                16,
                kbOpen ? 10 : 16,
              ),
              decoration: BoxDecoration(
                color: k.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _wrongFlash
                      ? kRatingForget.withValues(alpha: 0.8)
                      : k.line.withValues(alpha: 0.75),
                  width: _wrongFlash ? 1.2 : 0.7,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if ((card.wordClass ?? '').trim().isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: k.tint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            card.wordClass!.trim(),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: k.deep,
                            ),
                          ),
                        ),
                      SpeakButton(card: card, iconSize: 28, filled: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: (_justCompleted || _peekedZh)
                        ? Text(
                            () {
                              final raw = (card.zhClean ?? card.zh ?? '').trim();
                              if (raw.isEmpty) return '（无中文释义）';
                              return _justCompleted
                                  ? raw
                                  : maskTargetWordInGloss(
                                      raw,
                                      cardId: card.id,
                                      cardWord: card.word,
                                    );
                            }(),
                            key: ValueKey('zh-${card.id}-shown'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w700,
                              color: _justCompleted ? k.brand : k.text,
                              height: 1.4,
                            ),
                          )
                        : Text(
                            '听音拼写 · 拼完自动揭晓释义',
                            key: ValueKey('zh-${card.id}-hidden'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: k.t3,
                            ),
                          ),
                  ),
                  const SizedBox(height: 22),

                  AnimatedBuilder(
                    animation: _shakeCtl,
                    builder: (context, child) {
                      final t = _shakeCtl.value;
                      final dx = t == 0
                          ? 0.0
                          : math.sin(t * math.pi * 6) * (1 - t) * 8.0;
                      return Transform.translate(offset: Offset(dx, 0), child: child);
                    },
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 5,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < target.length; i++)
                          _CharSlot(
                            char: target[i],
                            typed: i < session.cursor,
                            hinted: i <= _hintedUpTo,
                            isCursor: i == session.cursor,
                            wrongFlash: _wrongFlash && i == session.cursor,
                            blindMode: _blindMode,
                          ),
                      ],
                    ),
                  ),

                  SizedBox(height: kbOpen ? 10 : 18),

                  SizedBox(
                    width: 240,
                    child: TextField(
                      key: const ValueKey('typing-input'),
                      controller: _inputCtl,
                      focusNode: _focusNode,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      textAlign: TextAlign.center,
                      onChanged: _handleInputChanged,
                      style: TextStyle(fontSize: 14, color: k.text),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '直接键入印尼语字母…',
                        hintStyle: TextStyle(fontSize: 13, color: k.t3),
                        filled: true,
                        fillColor: k.bg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: k.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: k.border),
                        ),
                      ),
                    ),
                  ),

                  SizedBox(height: kbOpen ? 6 : 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _playCurrentCard,
                        icon: const Icon(Icons.replay_rounded, size: 17),
                        label: const Text('重播发音'),
                      ),
                      TextButton.icon(
                        key: const ValueKey('typing-peek-zh'),
                        onPressed: () {
                          setState(() => _peekedZh = !_peekedZh);
                          _refocusInput();
                        },
                        icon: Icon(
                          _peekedZh
                              ? Icons.translate_rounded
                              : Icons.help_outline_rounded,
                          size: 17,
                        ),
                        label: Text(_peekedZh ? '隐藏释义' : '看释义'),
                      ),
                      if (_blindMode)
                        TextButton.icon(
                          key: const ValueKey('typing-hint-letter'),
                          onPressed: _revealOneLetter,
                          icon: const Icon(Icons.lightbulb_outline_rounded,
                              size: 17),
                          label: const Text('提示1字母'),
                        ),
                      TextButton.icon(
                        key: const ValueKey('typing-toggle-blind'),
                        onPressed: () {
                          setState(() => _blindMode = !_blindMode);
                          _refocusInput();
                        },
                        icon: Icon(
                          _blindMode
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 17,
                        ),
                        label: Text(_blindMode ? '显示字母' : '盲听遮罩'),
                      ),
                      TextButton.icon(
                        key: const ValueKey('typing-skip'),
                        onPressed: _skipCurrent,
                        icon: const Icon(Icons.skip_next_rounded, size: 17),
                        label: const Text('跳过'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(KColors k, TypingSession session) {
    final wpm = session.wpm().round();
    final acc = session.accuracyPct.toStringAsFixed(1);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.emoji_events_outlined, size: 44, color: k.brand),
              const SizedBox(height: 10),
              Text(
                '本轮盲打完成',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _HudStat(
                    label: '完成词数',
                    value: '${session.completedWords}/${session.cards.length}',
                    color: k.text,
                  ),
                  _HudStat(
                    label: '最高连击',
                    value: '${session.maxCombo}x',
                    color: k.brand,
                  ),
                  _HudStat(label: 'WPM', value: '$wpm', color: k.deep),
                  _HudStat(label: '准确率', value: '$acc%', color: k.text),
                ],
              ),
              Builder(builder: (context) {
                final confs = session.topConfusions(minCount: 2, limit: 4);
                final missed = confs.isEmpty
                    ? session.topMissedChars(minCount: 2, limit: 5)
                    : const <({String char, int count})>[];
                if (confs.isEmpty && missed.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  key: const ValueKey('typing-confusion-chips'),
                  padding: const EdgeInsets.only(top: 14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: k.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: k.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '本轮易错拼写',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: k.t2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (confs.isNotEmpty)
                              for (final c in confs)
                                Chip(
                                  label: Text(
                                    '${c.expected} → ${c.typed} ×${c.count}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: k.text,
                                    ),
                                  ),
                                  backgroundColor:
                                      kRatingForget.withValues(alpha: 0.10),
                                  side: BorderSide(
                                      color: kRatingForget.withValues(alpha: 0.3)),
                                  visualDensity: VisualDensity.compact,
                                )
                            else
                              for (final m in missed)
                                Chip(
                                  label: Text(
                                    '字母 ${m.char} ×${m.count}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: k.text,
                                    ),
                                  ),
                                  backgroundColor:
                                      kRatingForget.withValues(alpha: 0.10),
                                  side: BorderSide(
                                      color: kRatingForget.withValues(alpha: 0.3)),
                                  visualDensity: VisualDensity.compact,
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
              if (session.weakCards.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 180),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: k.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k.line),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '本轮错词 / 跳过（${session.weakCards.length} 个）',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: k.t2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final w in session.weakCards)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${w.word}${(w.zhClean ?? '').isNotEmpty ? ' · ${w.zhClean}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        TextStyle(fontSize: 12.5, color: k.text),
                                  ),
                                ),
                                SpeakButton(card: w, iconSize: 18),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (session.weakCards.isNotEmpty) ...[
                    OutlinedButton.icon(
                      key: const ValueKey('typing-retry-weak'),
                      onPressed: () => _startWithCards(
                        List<WordCard>.from(session.weakCards),
                        shuffle: false,
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 17),
                      label: Text('只练这 ${session.weakCards.length} 个错词'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('typing-plan-weak'),
                      onPressed: _weakPlanned
                          ? null
                          : () => _planWeakCards(session.weakCards),
                      icon: Icon(
                        _weakPlanned
                            ? Icons.check_rounded
                            : Icons.playlist_add_rounded,
                        size: 17,
                      ),
                      label: Text(_weakPlanned ? '已加入记忆计划' : '加入记忆计划'),
                    ),
                  ],
                  FilledButton.icon(
                    key: const ValueKey('typing-restart'),
                    onPressed: () {
                      if (widget.initialCards != null) {
                        _startWithCards(widget.initialCards!, shuffle: false);
                      } else {
                        unawaited(_loadSource(_source));
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('再来一轮'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HudStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _HudStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: TextStyle(fontSize: 11, color: k.t3)),
      ],
    );
  }
}

class _CharSlot extends StatelessWidget {
  final String char;
  final bool typed;
  final bool hinted;
  final bool isCursor;
  final bool wrongFlash;
  final bool blindMode;

  const _CharSlot({
    required this.char,
    required this.typed,
    this.hinted = false,
    required this.isCursor,
    required this.wrongFlash,
    required this.blindMode,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final isSpace = char == ' ';
    final display = isSpace
        ? '␣'
        : (typed || hinted ? char : (blindMode ? '•' : char));

    final Color bg;
    final Color border;
    final Color fg;

    if (wrongFlash) {
      bg = kRatingForget.withValues(alpha: 0.16);
      border = kRatingForget;
      fg = kRatingForget;
    } else if (typed) {
      bg = k.tint;
      border = k.brand;
      fg = k.brand;
    } else if (isCursor) {
      bg = k.bg;
      border = k.deep;
      fg = k.text;
    } else {
      bg = k.bg;
      border = k.border;
      fg = k.t3.withValues(alpha: 0.65);
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: isSpace ? 20 : 28,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: border,
          width: isCursor || wrongFlash ? 1.5 : 0.9,
        ),
      ),
      child: Text(
        display,
        style: TextStyle(
          fontSize: 17,
          fontWeight: typed ? FontWeight.w800 : FontWeight.w600,
          fontFamily: 'monospace',
          color: fg,
        ),
      ),
    );
  }
}
