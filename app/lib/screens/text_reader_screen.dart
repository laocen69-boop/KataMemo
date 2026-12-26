library;

import 'dart:async' show Completer, StreamSubscription, unawaited;
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:provider/provider.dart';

import '../ai_chat.dart'
    show
        AiChatContext,
        AiMessage,
        aiChatStream,
        aiReadingContext,
        kAiReadingExplainParagraphPrompt,
        kAiReadingTranslateParagraphPrompt;
import '../ai_polish_rag.dart' show kReaderIPlusOneSystemPrompt;
import '../ai_tts.dart' show AiTtsPlayer, kDefaultTtsEndpoint;
import '../app_state.dart';
import '../db.dart' show AppDb;
import '../dict_import/dict_store.dart';
import '../models.dart';
import '../open_url.dart';
import '../reader_articles.dart';
import '../telemetry.dart' show TelemetryService, kTranslateEndpoint;
import '../text_reader.dart';
import '../theme/k_colors.dart';
import '../widgets/kata_coach_tour.dart';
import '../widgets/segmented_pill_bar.dart';
import '../version.dart' show kAiChat;
import '../widgets/ai_chat_sheet.dart' show showAiChat;
import '../widgets/ai_widgets.dart' show AiContextHub;
import '../widgets/quota_dialog.dart';
import '../widgets/studio_shell.dart' show StudioAppBarTitle;
import '../widgets/tappable_text.dart' show isTappableId;
import '../widgets/word_search.dart' show SrsLevelMap, loadLevels, strengthOf;
import '../widgets/word_sheet.dart';
import '../widgets/word_tile.dart';
import 'ai_settings_screen.dart' show openAiSettings;
import 'my_words_screen.dart' show openUserWordForm;
import 'search_screen.dart';
import 'select_screen.dart' show wordEnrolled;
import 'word_detail_screen.dart';

const String _kReaderHistoryKey = 'reader_history_v1';
const String _kReaderFontSizeKey = 'reader_font_size_v1';
const String _kReaderPaperTintKey = 'reader_paper_tint_v1';
const String _kReaderIgnoredKey = 'reader_ignored_words_v1';
const int _kMaxHistoryItems = 20;
const List<double> _kFontSizes = [13.5, 14.8, 16.2, 18.0];

enum _HighlightMode { all, unknownOnly, clean }

enum _PaperTint { normal, sage, cream }

class _ReaderHistoryItem {
  final String id;
  final String title;
  final String text;
  final int savedAtMs;
  final int wordCount;
  final double coveragePct;
  final int unknownCount;
  final String? articleId;
  final int chapterIdx;

  const _ReaderHistoryItem({
    required this.id,
    required this.title,
    required this.text,
    required this.savedAtMs,
    required this.wordCount,
    required this.coveragePct,
    required this.unknownCount,
    this.articleId,
    this.chapterIdx = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        'savedAtMs': savedAtMs,
        'wordCount': wordCount,
        'coveragePct': coveragePct,
        'unknownCount': unknownCount,
        if (articleId != null) 'articleId': articleId,
        if (chapterIdx != 0) 'chapterIdx': chapterIdx,
      };

  static _ReaderHistoryItem? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final text = (raw['text'] as String? ?? '').trim();
    if (text.isEmpty) return null;
    return _ReaderHistoryItem(
      id: raw['id'] as String? ?? _hashText(text),
      title: raw['title'] as String? ?? _extractTitle(text),
      text: text,
      savedAtMs: (raw['savedAtMs'] as num?)?.toInt() ?? 0,
      wordCount: (raw['wordCount'] as num?)?.toInt() ?? 0,
      coveragePct: (raw['coveragePct'] as num?)?.toDouble() ?? 0.0,
      unknownCount: (raw['unknownCount'] as num?)?.toInt() ?? 0,
      articleId: raw['articleId'] as String?,
      chapterIdx: (raw['chapterIdx'] as num?)?.toInt() ?? 0,
    );
  }
}

String extractSentenceForToken(String paragraph, String tokenRaw) {
  final cleanPara = paragraph.trim();
  if (cleanPara.isEmpty) return '';
  final needle = tokenRaw.trim().toLowerCase();
  final parts = cleanPara
      .split(RegExp(r'(?<=[.!?。！？\n])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty);
  if (needle.isNotEmpty) {
    for (final s in parts) {
      if (s.toLowerCase().contains(needle)) {
        return s.length > 240 ? '${s.substring(0, 240)}…' : s;
      }
    }
  }
  return cleanPara.length > 240 ? '${cleanPara.substring(0, 240)}…' : cleanPara;
}

String _hashText(String text) {
  var h = 0x811c9dc5;
  for (final code in text.codeUnits) {
    h ^= code;
    h = (h * 0x01000193) & 0x7fffffff;
  }
  return h.toRadixString(16);
}

String _extractTitle(String text) {
  final cues = parseSubtitles(text);
  if (cues != null && cues.isNotEmpty) {
    final first = cues.first.text.trim();
    if (first.isNotEmpty) {
      final joined = '字幕 · $first';
      return joined.length <= 42 ? joined : '${joined.substring(0, 42)}…';
    }
  }
  for (final line in text.split('\n')) {
    final t = line.trim();
    if (t.isEmpty) continue;
    return t.length <= 42 ? t : '${t.substring(0, 42)}…';
  }
  return '印尼语文章';
}

class TextReaderScreen extends StatefulWidget {
  final String? initialText;

  const TextReaderScreen({super.key, this.initialText});

  @override
  State<TextReaderScreen> createState() => _TextReaderScreenState();
}

class _TextReaderScreenState extends State<TextReaderScreen> {
  final _ctl = TextEditingController();
  final _readerScrollCtl = ScrollController();
  bool _analyzing = false;
  TextReaderResult? _result;
  SrsLevelMap _levels = const {};
  Set<String> _planned = const {};
  final Set<String> _sel = {};

  int _hubTab = 0;

  int _viewTab = 0;

  String _listFilter = 'unknown';

  _HighlightMode _highlightMode = _HighlightMode.all;
  bool _softStyle = true;
  bool _headerCollapsed = false;
  double _fontSize = 14.8;
  _PaperTint _paperTint = _PaperTint.normal;
  Set<String> _ignoredWords = {};
  List<_ReaderHistoryItem> _history = const [];
  ArticleCategory? _categoryFilter;
  ReadingLevel? _levelFilter;
  BuiltInArticle? _activeArticle;
  int _activeChapterIdx = 0;
  bool _showTranslation = false;
  final Map<int, String> _inlineZh = {};
  final Set<int> _translatingIdx = {};
  final AiTtsPlayer _aiTts = AiTtsPlayer();
  StreamSubscription<String>? _iPlusOneSub;
  bool _iPlusOneDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _aiTts.addListener(_onTtsChanged);
    if (kAiChat) AiContextHub.push(this, _aiContext);
    unawaited(_loadPrefs());
    final init = widget.initialText?.trim();
    if (init != null && init.isNotEmpty) {
      _ctl.text = init;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _analyze();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) CoachTourController.maybeStart(context, 'reader');
      });
    }
  }

  void _onTtsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _toggleReadAloud() async {
    final text = _ctl.text.trim();
    if (text.isEmpty) return;
    final app = context.read<AppState>();
    if (!app.aiTtsConfigured &&
        (kDefaultTtsEndpoint.isEmpty ||
            kDefaultTtsEndpoint.toLowerCase() == 'off')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先在 AI 设置里配置语音接口')),
      );
      return;
    }
    final err = await _aiTts.toggleSpeak(
      key: 'reader-article',
      rawText: text,
      config: app.aiTtsConfig,
      fallbackApiKey: app.aiConfig.apiKey,
    );
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _runIPlusOneSimplify() async {
    final res = _result;
    final article = _ctl.text.trim();
    if (res == null || article.isEmpty) return;
    final app = context.read<AppState>();
    if (!app.aiReady) {
      await openAiSettings(context);
      return;
    }
    final unknownWords = [
      for (final c in res.uniqueCards)
        if (res.statusById[c.id] == ReaderWordStatus.unknown &&
            !_ignoredWords.contains(c.id))
          c.word,
    ];
    final prompt = buildReaderIPlusOnePrompt(
      articleText: article,
      unknownWords: unknownWords,
    );

    if (!mounted) return;
    _iPlusOneDialogOpen = true;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text('正在按你的个人生词表生成 i+1 降维版…')),
          ],
        ),
      ),
    ).whenComplete(() => _iPlusOneDialogOpen = false));

    final buf = StringBuffer();
    final completer = Completer<void>();
    unawaited(_iPlusOneSub?.cancel());
    final sub = aiChatStream(
      config: app.aiConfig,
      system: kReaderIPlusOneSystemPrompt,
      history: [AiMessage('user', prompt)],
    ).listen(
      buf.write,
      onError: (Object e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );
    _iPlusOneSub = sub;

    try {
      await completer.future.timeout(const Duration(seconds: 45));
      if (!mounted) return;
      if (_iPlusOneDialogOpen) {
        _iPlusOneDialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      final parsed = parseReaderIPlusOneJson(buf.toString());
      if (parsed == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('i+1 改写返回格式异常，请重试')),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'i+1 个人词库降维版',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: context.k.text,
                    ),
                  ),
                  if (parsed.summaryZh.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      parsed.summaryZh,
                      style: TextStyle(fontSize: 12.5, color: context.k.t2),
                    ),
                  ],
                  if (parsed.keptTargets.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final w in parsed.keptTargets)
                          Chip(
                            label: Text(w, style: const TextStyle(fontSize: 12)),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  SelectableText(
                    parsed.simplifiedId,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.6,
                      color: context.k.text,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _ctl.text = parsed.simplifiedId;
                            _analyze();
                          },
                          icon: const Icon(Icons.analytics_outlined, size: 18),
                          label: const Text('载入阅读器重算生词率'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      await sub.cancel();
      if (!mounted) return;
      if (_iPlusOneDialogOpen) {
        _iPlusOneDialogOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('i+1 改写失败：$e')),
      );
    }
  }

  @override
  void dispose() {
    if (kAiChat) AiContextHub.pop(this);
    unawaited(_iPlusOneSub?.cancel());
    _iPlusOneSub = null;
    _aiTts.removeListener(_onTtsChanged);
    _aiTts.dispose();
    _ctl.dispose();
    _readerScrollCtl.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final db = context.read<AppState>().db;
    final fontRaw = await db.metaGet(_kReaderFontSizeKey);
    final parsedFont = double.tryParse(fontRaw ?? '');
    final tintRaw = await db.metaGet(_kReaderPaperTintKey);
    final parsedTint = _PaperTint.values.where((t) => t.name == tintRaw).firstOrNull;
    final ignoredRaw = await db.metaGet(_kReaderIgnoredKey);
    final ignored = <String>{};
    if (ignoredRaw != null && ignoredRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(ignoredRaw);
        if (decoded is List) {
          for (final e in decoded) {
            final s = e.toString().trim();
            if (s.isNotEmpty) ignored.add(s);
          }
        }
      } catch (_) {}
    }
    final histRaw = await db.metaGet(_kReaderHistoryKey);
    final items = <_ReaderHistoryItem>[];
    if (histRaw != null && histRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(histRaw);
        if (decoded is List) {
          for (final e in decoded) {
            final item = _ReaderHistoryItem.fromJson(e);
            if (item != null) items.add(item);
          }
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      if (parsedFont != null && _kFontSizes.contains(parsedFont)) {
        _fontSize = parsedFont;
      }
      if (parsedTint != null) {
        _paperTint = parsedTint;
      }
      _ignoredWords = ignored;
      _history = items;
    });
  }

  Future<void> _saveHistory(List<_ReaderHistoryItem> items) async {
    final db = context.read<AppState>().db;
    await db.metaSet(
      _kReaderHistoryKey,
      jsonEncode([for (final item in items) item.toJson()]),
    );
  }

  Future<void> _recordHistory(String text, TextReaderResult res) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final id = _hashText(trimmed);
    final article = _activeArticle;
    final item = _ReaderHistoryItem(
      id: id,
      title: article?.title ?? _extractTitle(trimmed),
      text: trimmed,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
      wordCount: res.totalWords,
      coveragePct: res.coveragePct,
      unknownCount: res.unknownCount,
      articleId: article?.id,
      chapterIdx: article?.isMultiChapter == true ? _activeChapterIdx : 0,
    );
    final next = [
      item,
      for (final h in _history)
        if (h.id != id) h,
    ].take(_kMaxHistoryItems).toList();
    if (mounted) setState(() => _history = next);
    await _saveHistory(next);
  }

  Future<void> _deleteHistory(String id) async {
    final next = [
      for (final h in _history)
        if (h.id != id) h,
    ];
    setState(() => _history = next);
    await _saveHistory(next);
  }

  Future<void> _clearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空阅读历史'),
        content: const Text('确定清空本地保存的最近阅读记录吗？（不会影响你的词库和记忆进度）'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _history = const []);
    await _saveHistory(const []);
  }

  Future<void> _stepFontSize(int delta) async {
    final idx = _kFontSizes.indexOf(_fontSize);
    final cur = idx < 0 ? 1 : idx;
    final nextIdx = (cur + delta).clamp(0, _kFontSizes.length - 1);
    final next = _kFontSizes[nextIdx];
    if (next == _fontSize) return;
    setState(() => _fontSize = next);
    await context.read<AppState>().db.metaSet(
          _kReaderFontSizeKey,
          next.toString(),
        );
  }

  List<(String, String)> _glossesFor(List<WordCard> cards) {
    final res = _result;
    final ordered = [...cards];
    if (res != null) {
      ordered.sort((a, b) {
        final sa = res.statusById[a.id] ?? ReaderWordStatus.unknown;
        final sb = res.statusById[b.id] ?? ReaderWordStatus.unknown;
        final ua = sa == ReaderWordStatus.unknown ? 0 : 1;
        final ub = sb == ReaderWordStatus.unknown ? 0 : 1;
        return ua.compareTo(ub);
      });
    }
    final seen = <String>{};
    final out = <(String, String)>[];
    for (final c in ordered) {
      final zh = (c.zh ?? '').trim();
      if (zh.isEmpty) continue;
      if (!seen.add(c.word.toLowerCase())) continue;
      out.add((c.word, zh));
      if (out.length >= 25) break;
    }
    return out;
  }

  AiChatContext _aiContext() {
    final txt = _ctl.text.trim();
    final res = _result;
    final unknownWords = res == null
        ? const <String>[]
        : [
            for (final c in res.uniqueCards)
              if ((res.statusById[c.id] ?? ReaderWordStatus.unknown) ==
                  ReaderWordStatus.unknown)
                c.word,
          ];
    final coveragePct = res?.coveragePct.round();
    final art = _activeArticle;
    final chap = (art != null && art.isMultiChapter)
        ? art.chapters[_activeChapterIdx]
        : null;
    return aiReadingContext(
      text: txt.isEmpty ? '（尚未粘贴文章）' : txt,
      unknownWords: unknownWords,
      vocabGlosses: res == null ? const [] : _glossesFor(res.uniqueCards),
      coveragePct: coveragePct,
      articleTitle: art == null ? null : '${art.title}（${art.titleZh}）',
      chapterTitle: chap == null ? null : '${chap.title}（${chap.titleZh}）',
      articleRegion: art?.region,
      characters: art?.characters ?? const [],
      culturalNote: art?.culturalNote,
      historicalNote: art?.historicalNote,
      moral: art?.moral,
      keyExpressions: art?.keyExpressions ?? const [],
      languageTip: art?.tip,
    );
  }

  Future<void> _loadSampleSubtitle() async {
    _activeArticle = null;
    _showTranslation = false;
    _ctl.text = '''1
00:00:02,000 --> 00:00:05,500
Selamat pagi, cuaca hari ini sangat cerah di Jakarta.

2
00:00:06,000 --> 00:00:09,800
Saya mau berangkat ke kantor naik kereta api.''';
    await _analyze();
  }

  Future<void> _pasteFromClipboard() async {
    String txt = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      txt = data?.text?.trim() ?? '';
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(kIsWeb
                ? '浏览器限制读取剪贴板，请直接在输入框内粘贴'
                : '无法读取剪贴板，请直接在输入框内长按粘贴')),
      );
      return;
    }
    if (!mounted) return;
    if (txt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('剪贴板里没有文本')),
      );
      return;
    }
    _activeArticle = null;
    _showTranslation = false;
    _ctl.text = txt;
    await _analyze();
  }

  Future<void> _openBuiltInArticle(BuiltInArticle article,
      {int chapterIdx = 0}) async {
    _activeArticle = article;
    _activeChapterIdx = article.isMultiChapter
        ? chapterIdx.clamp(0, article.chapters.length - 1)
        : 0;
    _showTranslation = false;
    _ctl.text = article.isMultiChapter
        ? article.chapters[_activeChapterIdx].paragraphs.join('\n\n')
        : article.fullText;
    await _analyze();
  }

  Future<void> _analyze() async {
    final text = _ctl.text.trim();
    if (text.isEmpty || _analyzing) return;
    final db = context.read<AppState>().db;
    setState(() {
      _analyzing = true;
      _sel.clear();
      _inlineZh.clear();
      _translatingIdx.clear();
    });
    try {
      final res = await analyzeReadingText(
        db,
        text,
        ignoredIds: _ignoredWords,
      );
      final ids = res.uniqueCards.map((c) => c.id).toList();
      final levels = await loadLevels(db, res.uniqueCards);
      final planned = await db.plannedIds(ids);
      if (!mounted) return;
      setState(() {
        _result = res;
        _levels = levels;
        _planned = planned;
        _analyzing = false;
      });
      if (_readerScrollCtl.hasClients) {
        _readerScrollCtl.jumpTo(0);
      }
      await _recordHistory(text, res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _analyzing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('分析失败：$e')),
      );
    }
  }

  Future<void> _refreshStatus() async {
    final res = _result;
    if (res == null) return;
    final db = context.read<AppState>().db;
    final ids = res.uniqueCards.map((c) => c.id).toList();
    final levels = await loadLevels(db, res.uniqueCards);
    final planned = await db.plannedIds(ids);
    if (!mounted) return;
    final statusById = <String, ReaderWordStatus>{
      for (final id in ids) id: readerStatusOf(id, levels, planned),
    };
    var totalWords = 0;
    var known = 0;
    var learning = 0;
    var unknown = 0;
    final paras = <List<ReaderToken>>[];
    for (final p in res.paragraphs) {
      final nextP = <ReaderToken>[];
      for (final tok in p) {
        if (tok.card == null) {
          if (RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ]').hasMatch(tok.raw) &&
              tok.raw.trim().length >= 2) {
            totalWords++;
            unknown++;
          }
          nextP.add(tok);
        } else {
          final st = statusById[tok.card!.id] ?? ReaderWordStatus.unknown;
          if (!_ignoredWords.contains(tok.card!.id)) {
            totalWords++;
            switch (st) {
              case ReaderWordStatus.known:
                known++;
              case ReaderWordStatus.learning:
                learning++;
              case ReaderWordStatus.unknown:
                unknown++;
              case ReaderWordStatus.plain:
                break;
            }
          }
          nextP.add(ReaderToken(tok.raw, card: tok.card, status: st));
        }
      }
      paras.add(nextP);
    }
    final sortedCards = [...res.uniqueCards]..sort((a, b) {
        final sa = statusById[a.id] ?? ReaderWordStatus.unknown;
        final sb = statusById[b.id] ?? ReaderWordStatus.unknown;
        final cmp = sa.index.compareTo(sb.index);
        return cmp != 0 ? cmp : (a.rank ?? 999999).compareTo(b.rank ?? 999999);
      });
    final updated = TextReaderResult(
      paragraphs: paras,
      uniqueCards: sortedCards,
      statusById: statusById,
      totalWords: totalWords,
      knownCount: known,
      learningCount: learning,
      unknownCount: unknown,
      cueTimestamps: res.cueTimestamps,
    );
    setState(() {
      _levels = levels;
      _planned = planned;
      _result = updated;
    });
    await _recordHistory(_ctl.text, updated);
  }

  bool _enrolledOf(WordCard w) =>
      wordEnrolled(w.id, w.enabled, planned: _planned, levels: _levels);

  List<WordCard> _unenrolledUnknownCards(TextReaderResult res) {
    final list = [
      for (final c in res.uniqueCards)
        if (!_enrolledOf(c) &&
            !_ignoredWords.contains(c.id) &&
            (res.statusById[c.id] ?? ReaderWordStatus.unknown) ==
                ReaderWordStatus.unknown)
          c,
    ]..sort((a, b) => (a.rank ?? 999999).compareTo(b.rank ?? 999999));
    return list;
  }

  Future<void> _cyclePaperTint() async {
    final next = _PaperTint
        .values[(_paperTint.index + 1) % _PaperTint.values.length];
    setState(() => _paperTint = next);
    await context.read<AppState>().db.metaSet(_kReaderPaperTintKey, next.name);
  }

  Color _paperBg(KColors k, bool dark) => switch (_paperTint) {
        _PaperTint.normal => k.surface,
        _PaperTint.sage =>
          dark ? const Color(0xFF16211C) : const Color(0xFFF1F7F3),
        _PaperTint.cream =>
          dark ? const Color(0xFF1E1B16) : const Color(0xFFFAF6EE),
      };

  String get _paperTintLabel => switch (_paperTint) {
        _PaperTint.normal => '纸色',
        _PaperTint.sage => '护眼',
        _PaperTint.cream => '柔纸',
      };

  Future<void> _setWordIgnored(String cardId, bool ignored) async {
    final next = {..._ignoredWords};
    if (ignored) {
      next.add(cardId);
      _sel.remove(cardId);
    } else {
      next.remove(cardId);
    }
    setState(() => _ignoredWords = next);
    await context
        .read<AppState>()
        .db
        .metaSet(_kReaderIgnoredKey, jsonEncode(next.toList()..sort()));
    await _refreshStatus();
  }

  Future<void> _clearAllIgnored() async {
    setState(() => _ignoredWords = {});
    await context.read<AppState>().db.metaSet(_kReaderIgnoredKey, '[]');
    await _refreshStatus();
  }

  Future<void> _showTokenActions(
    ReaderToken tok, {
    required String paragraphText,
    String? paragraphZh,
  }) async {
    final card = tok.card;
    if (card == null) return;
    final ignored = _ignoredWords.contains(card.id);
    final sentence = extractSentenceForToken(paragraphText, tok.raw);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: Text('查看「${tok.raw}」词卡'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_openWord(card, query: tok.raw));
              },
            ),
            if (sentence.isNotEmpty)
              ListTile(
                key: const ValueKey('reader-save-sentence'),
                leading: const Icon(Icons.bookmark_add_outlined),
                title: Text('将本句存入「${card.word}」例句'),
                subtitle: Text(
                  sentence,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  unawaited(_saveSentenceToCard(card, sentence, paragraphZh));
                },
              ),
            ListTile(
              key: const ValueKey('reader-ignore-toggle'),
              leading: Icon(ignored
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
              title: Text(ignored
                  ? '取消忽略「${tok.raw}」'
                  : '阅读中忽略「${tok.raw}」（不再标为生词）'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(_setWordIgnored(card.id, !ignored));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveSentenceToCard(
    WordCard card,
    String sentence,
    String? paragraphZh,
  ) async {
    final db = context.read<AppState>().db;
    final latest = await db.getWord(card.id) ?? card;
    final norm = sentence.trim().toLowerCase();
    final exists = latest.examples
        .any((e) => e.text.trim().toLowerCase() == norm);
    if (exists) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('「${latest.word}」里已有这句例句')),
        );
      }
      return;
    }
    final next = [
      ...latest.examples,
      WordExample(text: sentence, zh: (paragraphZh ?? '').trim()),
    ];
    await db.saveExamples(latest.id, next);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将本句存入「${latest.word}」例句')),
      );
    }
  }

  Future<void> _showUnmatchedWordSheet(
    String rawWord,
    String paragraphText,
    String? paragraphZh,
  ) async {
    final clean = rawWord.trim();
    if (clean.isEmpty) return;
    final db = context.read<AppState>().db;
    var localHits = <DictHit>[];
    try {
      localHits = (await db.dictLookup(AppDb.fold(clean))).take(3).toList();
    } catch (_) {}
    if (!mounted) return;
    final sentence = extractSentenceForToken(paragraphText, clean);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                clean,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '主词库未直接收录该词形，可检索本地导入词典或自建卡片。',
                style: TextStyle(fontSize: 12.5, color: context.k.t2),
              ),
              if (localHits.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '本地导入词典',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.k.deep,
                  ),
                ),
                const SizedBox(height: 6),
                for (final hit in localHits)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.k.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: context.k.border, width: 0.7),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                hit.entry.lemma,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            Text(
                              hit.sourceName,
                              style: TextStyle(
                                  fontSize: 11, color: context.k.t3),
                            ),
                          ],
                        ),
                        if (hit.entry.senses.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            hit.entry.senses.first.definition,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: context.k.t2),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
              if (sentence.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '当前原句：$sentence',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.k.t3),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('全库搜词'),
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SearchScreen(initialQuery: clean),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add_card_rounded, size: 18),
                      label: const Text('自建卡片'),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        final created = await openUserWordForm(
                          context,
                          initialWord: clean,
                        );
                        if (created != null && mounted) {
                          unawaited(_analyze());
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showIgnoredWordsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final list = _ignoredWords.toList()..sort();
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(
                    children: [
                      Text('阅读已忽略词（${list.length}）',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (list.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            unawaited(_clearAllIgnored());
                          },
                          child: const Text('全部恢复'),
                        ),
                    ],
                  ),
                ),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('暂无已忽略的词'),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final id = list[i];
                        return ListTile(
                          dense: true,
                          title: Text(id),
                          trailing: TextButton(
                            onPressed: () async {
                              await _setWordIgnored(id, false);
                              if (ctx.mounted) setSheetState(() {});
                            },
                            child: const Text('恢复'),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _quickSelectTopUnknowns(
    int count, {
    List<WordCard>? source,
    bool switchToList = false,
  }) {
    final res = _result;
    if (res == null) return;
    final pool = source ?? _unenrolledUnknownCards(res);
    if (pool.isEmpty) return;
    setState(() {
      _sel
        ..clear()
        ..addAll(pool.take(count).map((c) => c.id));
      if (switchToList) {
        _listFilter = 'unknown';
        _viewTab = 1;
      }
    });
  }

  Future<void> _openWord(WordCard card, {String? query}) async {
    await showWordSheet(
      context,
      (query != null && query.trim().isNotEmpty) ? query.trim() : card.id,
      onOpenDetail: (id) async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WordDetailScreen(cardId: id)),
        );
      },
    );
    if (mounted) await _refreshStatus();
  }

  Future<void> _openExternalTranslate(String url) async {
    final ok = await openExternalUrl(url, popup: true);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法打开翻译浮窗')),
      );
    }
  }

  Future<void> _showInAppTranslateSheet({
    required String text,
    List<WordCard> cards = const [],
  }) async {
    final clipped = text.length > 1800 ? text.substring(0, 1800) : text;
    final encoded = Uri.encodeComponent(clipped);
    final bingUrl =
        'https://cn.bing.com/translator?from=id&to=zh-Hans&text=$encoded';
    final baiduUrl = 'https://fanyi.baidu.com/#id/zh/$encoded';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.k.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final k = sheetCtx.k;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.78,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: k.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.translate_rounded, size: 19, color: k.deep),
                    const SizedBox(width: 8),
                    Text(
                      '译文与词库速查',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: k.text,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: k.deep,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (!sheetCtx.mounted) return;
                        ScaffoldMessenger.of(sheetCtx).showSnackBar(
                          const SnackBar(content: Text('已复制印尼语原文')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('复制原文'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: k.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: k.border),
                  ),
                  child: Text(
                    text.length > 360 ? '${text.substring(0, 360)}…' : text,
                    style: TextStyle(fontSize: 13.5, height: 1.55, color: k.text),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  cards.isEmpty
                      ? '本段暂无词库命中词（可在下方配置 AI 获取整句自然翻译）'
                      : '逐词离线速查（${cards.length} 词，点词看详情）',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: k.t2,
                  ),
                ),
                if (cards.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in cards.take(24))
                        ActionChip(
                          backgroundColor: k.bg,
                          side: BorderSide(color: k.border),
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '${c.word} · ${(c.zh ?? '').isNotEmpty ? c.zh! : '点击查词'}',
                            style: TextStyle(fontSize: 12, color: k.text),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            unawaited(_openWord(c));
                          },
                        ),
                    ],
                  ),
                ],
                if (kAiChat) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.brand,
                        foregroundColor: k.onbrand,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        unawaited(openAiSettings(context));
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text(
                        '配置 AI 助手 · 获取整句自然翻译',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () => _openExternalTranslate(bingUrl),
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('必应翻译（小浮窗）',
                          style: TextStyle(fontSize: 12)),
                    ),
                    Text('·', style: TextStyle(color: k.t3)),
                    TextButton.icon(
                      onPressed: () => _openExternalTranslate(baiduUrl),
                      icon: const Icon(Icons.open_in_new_rounded, size: 14),
                      label: const Text('百度翻译（小浮窗）',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _translateText(
    String text, {
    List<String> unknownWords = const [],
    List<WordCard> cards = const [],
    bool paragraphMode = false,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final aiReady = context.read<AppState>().aiReady;
    if (kAiChat && aiReady) {
      await showAiChat(
        context,
        aiReadingContext(
          text: trimmed,
          unknownWords: unknownWords,
          vocabGlosses: _glossesFor(cards),
          paragraphMode: paragraphMode,
        ),
        draft: kAiReadingTranslateParagraphPrompt,
      );
      return;
    }
    await _showInAppTranslateSheet(text: trimmed, cards: cards);
  }

  Future<void> _translateParagraphInline(
    int paraIdx,
    String paraText, {
    List<String> unknownWords = const [],
    List<WordCard> cards = const [],
  }) async {
    if (_inlineZh.containsKey(paraIdx)) {
      setState(() => _inlineZh.remove(paraIdx));
      return;
    }
    if (kTranslateEndpoint.isNotEmpty) {
      if (_translatingIdx.contains(paraIdx)) return;
      setState(() => _translatingIdx.add(paraIdx));
      final zh = await TelemetryService.translateViaServer(paraText);
      if (!mounted) return;
      setState(() {
        _translatingIdx.remove(paraIdx);
        if (zh != null && zh.isNotEmpty) {
          _inlineZh[paraIdx] = zh;
        }
      });
      if (zh != null && zh.isNotEmpty) return;
    }
    await _translateText(
      paraText,
      unknownWords: unknownWords,
      cards: cards,
      paragraphMode: true,
    );
  }

  Future<void> _explainParagraph(
    String paraText,
    List<String> paraUnknowns,
    List<WordCard> paraCards,
  ) async {
    final art = _activeArticle;
    final chap = (art != null && art.isMultiChapter)
        ? art.chapters[_activeChapterIdx]
        : null;
    await showAiChat(
      context,
      aiReadingContext(
        text: paraText,
        unknownWords: paraUnknowns,
        vocabGlosses: _glossesFor(paraCards),
        paragraphMode: true,
        articleTitle: art == null ? null : '${art.title}（${art.titleZh}）',
        chapterTitle: chap == null ? null : '${chap.title}（${chap.titleZh}）',
        articleRegion: art?.region,
        characters: art?.characters ?? const [],
        culturalNote: art?.culturalNote,
        historicalNote: art?.historicalNote,
        moral: art?.moral,
        keyExpressions: art?.keyExpressions ?? const [],
        languageTip: art?.tip,
      ),
      draft: kAiReadingExplainParagraphPrompt,
    );
  }

  Future<void> _explainArticleCulture(BuiltInArticle art) async {
    final res = _result;
    final unknownWords = res == null
        ? const <String>[]
        : [
            for (final c in res.uniqueCards)
              if ((res.statusById[c.id] ?? ReaderWordStatus.unknown) ==
                  ReaderWordStatus.unknown)
                c.word,
          ];
    await showAiChat(
      context,
      _aiContext(),
      draft: '请结合这篇《${art.titleZh}》的印尼地域与文化典故，串讲故事里的 ${math.min(5, math.max(2, unknownWords.length))} 个核心词或词缀变化，并给一个好记的文化联想。',
    );
  }

  Future<void> _enrollSelected() async {
    if (_sel.isEmpty) return;
    final app = context.read<AppState>();
    final ids = _sel.toList();
    await app.remember(ids);
    _sel.clear();
    await _refreshStatus();
    if (!mounted) return;
    final plan = await app.db.todayPlan(dailyQuota: app.dailyQuota);
    if (!mounted) return;
    if (plan.newPlan == 0 && plan.taskLeft == 0) {
      await showQuotaDialog(context, app);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已将 ${ids.length} 个词加入记忆计划')),
      );
    }
  }

  void _exitReadingView() {
    if (_analyzing) return;
    unawaited(_aiTts.stop());
    setState(() {
      _result = null;
      _sel.clear();
      _inlineZh.clear();
      _translatingIdx.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return PopScope(
      canPop: _result == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _result != null) _exitReadingView();
      },
      child: Scaffold(
        backgroundColor: k.nBg,
        appBar: AppBar(
          leading: _result != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: '返回阅读列表',
                  onPressed: _exitReadingView,
                )
              : null,
          title: StudioAppBarTitle(_result == null ? '生词高亮阅读' : '文章精读'),
          titleTextStyle: mainAppBarTitleStyle(context),
        ),
        body: _analyzing
            ? const Center(child: CircularProgressIndicator())
            : _result == null
                ? _buildInputBody(k)
                : _buildReadingBody(k, _result!),
        bottomNavigationBar: _buildReaderBottomBar(k),
      ),
    );
  }

  Widget? _buildReaderBottomBar(KColors k) {
    if (_result == null) return null;
    if (_viewTab == 1 && _sel.isNotEmpty) {
      return SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: k.surface,
            border: Border(
              top: BorderSide(color: k.line.withValues(alpha: 0.85), width: 0.7),
            ),
          ),
          child: SizedBox(
            height: 46,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: k.brand,
                foregroundColor: k.onbrand,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _enrollSelected,
              child: Text('加入记忆（已选 ${_sel.length} 个）'),
            ),
          ),
        ),
      );
    }
    if (_viewTab != 0) return null;
    final playing = _aiTts.isActive('reader-article');
    return Container(
      decoration: BoxDecoration(
        color: k.surface,
        border: Border(
          top: BorderSide(color: k.line.withValues(alpha: 0.85), width: 0.7),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              _readerBottomAction(
                k,
                key: const ValueKey('reader-tts-btn'),
                icon: playing
                    ? Icons.stop_circle_outlined
                    : Icons.volume_up_rounded,
                label: playing ? '停止朗读' : '朗读文章',
                active: playing,
                onTap: _toggleReadAloud,
              ),
              _readerBottomAction(
                k,
                icon: Icons.translate_rounded,
                label: '翻译全文',
                onTap: () => _translateText(
                  _ctl.text.trim(),
                  cards: _result!.uniqueCards,
                ),
              ),
              _readerBottomAction(
                k,
                key: const ValueKey('reader-iplus1-btn'),
                icon: Icons.auto_fix_high_rounded,
                label: 'i+1 改写',
                onTap: _runIPlusOneSimplify,
              ),
              if (kAiChat)
                _readerBottomAction(
                  k,
                  icon: Icons.auto_awesome_rounded,
                  label: '问 AI',
                  onTap: () => showAiChat(context, _aiContext()),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _readerBottomAction(
    KColors k, {
    Key? key,
    required IconData icon,
    required String label,
    bool active = false,
    required VoidCallback onTap,
  }) {
    final fg = active ? k.brand : k.t2;
    return Expanded(
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputBody(KColors k) {
    final historyByArticleId = <String, _ReaderHistoryItem>{
      for (final h in _history)
        if (h.articleId != null && h.articleId!.isNotEmpty) h.articleId!: h,
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: CoachAnchor(
            id: 'reader.tabs',
            child: SegmentedPillBar(
              padding: EdgeInsets.zero,
              activeIndex: _hubTab,
              onChanged: (i) => setState(() => _hubTab = i),
              labels: const ['精读库', '自由粘贴', '最近阅读'],
              icons: const [
                Icons.menu_book_rounded,
                Icons.content_paste_go_rounded,
                Icons.history_rounded,
              ],
              badgeTexts: [
                null,
                null,
                _history.isEmpty ? null : '${_history.length}',
              ],
            ),
          ),
        ),
        Expanded(
          child: CoachAnchor(
            id: 'reader.articles',
            child: switch (_hubTab) {
              0 => _buildLibraryTab(k, historyByArticleId),
              1 => _buildPasteTab(k),
              _ => _buildHistoryTab(k),
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLibraryTab(
    KColors k,
    Map<String, _ReaderHistoryItem> historyByArticleId,
  ) {
    final filteredArticles = [
      for (final a in kBuiltInArticles)
        if ((_categoryFilter == null || a.category == _categoryFilter) &&
            (_levelFilter == null || a.level == _levelFilter))
          a,
    ];
    final folkloreCount = kBuiltInArticles
        .where((a) => a.category == ArticleCategory.folklore)
        .length;
    final dailyCount = kBuiltInArticles
        .where((a) => a.category == ArticleCategory.daily)
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _ModeChip(
                label: '全部 ${kBuiltInArticles.length}',
                selected: _categoryFilter == null,
                onTap: () => setState(() => _categoryFilter = null),
              ),
              const SizedBox(width: 6),
              _ModeChip(
                label: '神话寓言 $folkloreCount',
                selected: _categoryFilter == ArticleCategory.folklore,
                onTap: () => setState(
                    () => _categoryFilter = ArticleCategory.folklore),
              ),
              const SizedBox(width: 6),
              _ModeChip(
                label: '实用场景 $dailyCount',
                selected: _categoryFilter == ArticleCategory.daily,
                onTap: () =>
                    setState(() => _categoryFilter = ArticleCategory.daily),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _ModeChip(
                      label: '全难度',
                      selected: _levelFilter == null,
                      onTap: () => setState(() => _levelFilter = null),
                    ),
                    const SizedBox(width: 6),
                    for (final lv in ReadingLevel.values) ...[
                      _ModeChip(
                        label: lv.label,
                        selected: _levelFilter == lv,
                        onTap: () => setState(() => _levelFilter = lv),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
            Text(
              '原创 · 中印对照',
              style: TextStyle(fontSize: 11, color: k.t3),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final article in filteredArticles)
          _buildLibraryCard(k, article, historyByArticleId[article.id]),
      ],
    );
  }

  Widget _buildLibraryCard(
    KColors k,
    BuiltInArticle article,
    _ReaderHistoryItem? readItem,
  ) {
    final levelColor = switch (article.level) {
      ReadingLevel.beginner => k.brand,
      ReadingLevel.intermediate => k.deep,
      ReadingLevel.advanced => k.mFair,
    };
    final wordEst = article.totalWordEst;
    final minEst = math.max(1, (wordEst / 110).ceil());
    final preview = article.isMultiChapter
        ? (article.chapters.first.paragraphs.isNotEmpty
            ? article.chapters.first.paragraphs.first
            : '')
        : (article.paragraphs.isNotEmpty ? article.paragraphs.first : '');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('article-${article.id}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openBuiltInArticle(article),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: levelColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${article.level.label} · ${article.topic}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: levelColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (article.region != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: k.tint,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          article.region!,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: k.deep,
                          ),
                        ),
                      ),
                    ] else
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: k.bg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: k.border),
                        ),
                        child: Text(
                          '中印对照',
                          style: TextStyle(fontSize: 10.5, color: k.t2),
                        ),
                      ),
                    const Spacer(),
                    if (readItem != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: k.tint,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '已读 · ${readItem.coveragePct.round()}%',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: k.deep,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  article.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: k.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  article.titleZh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: k.t2,
                  ),
                ),
                if (preview.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: k.t3),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      article.isMultiChapter
                          ? '长篇 · ${article.chapters.length} 章 · 约 $wordEst 词 · $minEst 分钟'
                          : '${article.paragraphs.length} 段 · 约 $wordEst 词 · $minEst 分钟',
                      style: TextStyle(fontSize: 11.5, color: k.t3),
                    ),
                    const Spacer(),
                    Text(
                      '开始精读',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: k.deep,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 17, color: k.deep),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPasteTab(KColors k) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: k.tint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.auto_stories_rounded,
                        color: k.deep, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '粘贴印尼语文章、字幕或歌词',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: k.text,
                          ),
                        ),
                        Text(
                          '支持文章、SRT/VTT 字幕与 LRC 歌词 · 自动标出生词',
                          style: TextStyle(fontSize: 12, color: k.t2),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: _ctl.text.isNotEmpty
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            tooltip: '清空输入',
                            onPressed: () => setState(() => _ctl.clear()),
                            icon: Icon(Icons.clear_rounded,
                                size: 20, color: k.t3),
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctl,
                maxLines: 7,
                minLines: 5,
                onChanged: (_) => setState(() {}),
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                style: TextStyle(fontSize: 14, height: 1.55, color: k.text),
                decoration: InputDecoration(
                  hintText: '在此粘贴印尼语新闻、SRT/VTT 字幕或 LRC 歌词…',
                  hintStyle: TextStyle(color: k.faint),
                  filled: true,
                  fillColor: k.bg,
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
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.tint,
                        foregroundColor: k.deep,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.content_paste_rounded, size: 16),
                      label: const Text('粘贴剪贴板'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _loadSampleSubtitle,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('示例字幕'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton.icon(
                  key: const ValueKey('reader-analyze-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: k.brand,
                    foregroundColor: k.onbrand,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    if (_ctl.text.trim() != _activeArticle?.fullText) {
                      _activeArticle = null;
                      _showTranslation = false;
                    }
                    unawaited(_analyze());
                  },
                  icon: const Icon(Icons.highlight_rounded, size: 18),
                  label: const Text(
                    '开始高亮阅读',
                    style: TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab(KColors k) {
    if (_history.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: k.tint,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.history_rounded, size: 28, color: k.deep),
              ),
              const SizedBox(height: 14),
              Text(
                '还没有阅读记录',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '读过的精读库短文或粘贴段落会自动保存在这里，随时重温最新掌握度。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: k.t2, height: 1.5),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      children: [
        _buildHistorySection(k),
      ],
    );
  }

  Widget _buildHistorySection(KColors k) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Text(
                '最近阅读（${_history.length}）',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: k.text,
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: k.t3,
                ),
                onPressed: _clearHistory,
                child: const Text('清空', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Container(
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.6),
          ),
          child: Column(
            children: [
              for (var i = 0; i < _history.length; i++) ...[
                if (i > 0)
                  Divider(height: 1, thickness: 0.5, indent: 14, color: k.line),
                _buildHistoryRow(k, _history[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryRow(KColors k, _ReaderHistoryItem item) {
    final estMin = math.max(1, (item.wordCount / 110).ceil());
    final pct = item.coveragePct.round();
    final timeStr = _formatTimeAgo(item.savedAtMs);
    return InkWell(
      key: ValueKey('history-${item.id}'),
      onTap: () {
        _activeArticle = builtInArticleById(item.articleId);
        _activeChapterIdx = (_activeArticle?.isMultiChapter ?? false)
            ? item.chapterIdx.clamp(0, _activeArticle!.chapters.length - 1)
            : 0;
        _showTranslation = false;
        _ctl.text = item.text;
        unawaited(_analyze());
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: k.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '约 $estMin 分钟 · ${item.wordCount} 词 · 生词 ${item.unknownCount} · $timeStr',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: k.t2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: k.tint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: k.deep,
                ),
              ),
            ),
            IconButton(
              tooltip: '删除记录',
              icon: Icon(Icons.close_rounded, size: 17, color: k.t3),
              visualDensity: VisualDensity.compact,
              onPressed: () => _deleteHistory(item.id),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimeAgo(int ms) {
    if (ms <= 0) return '本地记录';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$m-$d';
  }

  Widget _buildReadingBody(KColors k, TextReaderResult res) {
    final pct = res.coveragePct.toStringAsFixed(0);
    final estMin = math.max(1, (res.totalWords / 110).ceil());
    final unknownCards = res.uniqueCards
        .where((c) =>
            !_ignoredWords.contains(c.id) &&
            res.statusById[c.id] == ReaderWordStatus.unknown)
        .toList();
    final listCards =
        _listFilter == 'unknown' ? unknownCards : res.uniqueCards;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unknownColor =
        dark ? const Color(0xFFFFB74D) : const Color(0xFFE67E22);
    final total = math.max(1, res.totalWords);

    return Column(
      children: [
        Container(
          margin: EdgeInsets.fromLTRB(14, _headerCollapsed ? 6 : 10, 14, 6),
          padding: EdgeInsets.fromLTRB(
              14, _headerCollapsed ? 8 : 12, 10, _headerCollapsed ? 8 : 12),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.7),
          ),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '词汇覆盖率 $pct%',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: _headerCollapsed ? 14.5 : 16,
                              fontWeight: FontWeight.w800,
                              color: k.text,
                            ),
                          ),
                          if (!_headerCollapsed) ...[
                            const SizedBox(height: 2),
                            Text(
                              '约 $estMin 分钟 · ${res.totalWords} 词',
                              style: TextStyle(fontSize: 11.5, color: k.t2),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 138,
                      child: SegmentedPillBar(
                        padding: EdgeInsets.zero,
                        compact: true,
                        activeIndex: _viewTab,
                        onChanged: (i) => setState(() => _viewTab = i),
                        labels: const ['原文', '清单'],
                        badgeTexts: [null, '${unknownCards.length}'],
                      ),
                    ),
                    const SizedBox(width: 2),
                    IconButton(
                      key: const ValueKey('reader-header-toggle'),
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      padding: EdgeInsets.zero,
                      tooltip: _headerCollapsed ? '展开阅读栏' : '收起阅读栏',
                      icon: Icon(
                        _headerCollapsed
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_up_rounded,
                        size: 22,
                        color: k.t2,
                      ),
                      onPressed: () =>
                          setState(() => _headerCollapsed = !_headerCollapsed),
                    ),
                  ],
                ),
                if (!_headerCollapsed) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: SizedBox(
                      height: 6,
                      child: Row(
                        children: [
                          if (res.knownCount > 0)
                            Expanded(
                              flex: math.max(1, (res.knownCount * 1000 ~/ total)),
                              child: Container(color: k.brand),
                            ),
                          if (res.learningCount > 0)
                            Expanded(
                              flex: math.max(
                                  1, (res.learningCount * 1000 ~/ total)),
                              child:
                                  Container(color: k.deep.withValues(alpha: 0.6)),
                            ),
                          if (res.unknownCount > 0)
                            Expanded(
                              flex:
                                  math.max(1, (res.unknownCount * 1000 ~/ total)),
                              child: Container(color: unknownColor),
                            ),
                          if (res.knownCount +
                                  res.learningCount +
                                  res.unknownCount ==
                              0)
                            Expanded(child: Container(color: k.border)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _LegendPill(
                        label: '已掌握 ${res.knownCount}',
                        bg: k.brand.withValues(alpha: 0.14),
                        fg: k.deep,
                      ),
                      _LegendPill(
                        label: '学习中 ${res.learningCount}',
                        bg: k.tint,
                        fg: k.deep,
                      ),
                      _LegendPill(
                        label: '生词 ${res.unknownCount}',
                        bg: const Color(0x28E67E22),
                        fg: dark
                            ? const Color(0xFFFFB74D)
                            : const Color(0xFFB35300),
                      ),
                    ],
                  ),
                  if (_viewTab == 0) ...[
                    const SizedBox(height: 10),
                    Divider(height: 1, thickness: 0.5, color: k.line),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _ModeChip(
                                  label: '全标',
                                  selected: _highlightMode == _HighlightMode.all,
                                  onTap: () => setState(
                                      () => _highlightMode = _HighlightMode.all),
                                ),
                                const SizedBox(width: 6),
                                _ModeChip(
                                  label: '生词',
                                  selected: _highlightMode ==
                                      _HighlightMode.unknownOnly,
                                  onTap: () => setState(() => _highlightMode =
                                      _HighlightMode.unknownOnly),
                                ),
                                const SizedBox(width: 6),
                                _ModeChip(
                                  label: '纯净',
                                  selected:
                                      _highlightMode == _HighlightMode.clean,
                                  onTap: () => setState(() =>
                                      _highlightMode = _HighlightMode.clean),
                                ),
                                const SizedBox(width: 6),
                                _ModeChip(
                                  label: '色块',
                                  selected: !_softStyle,
                                  onTap: () =>
                                      setState(() => _softStyle = !_softStyle),
                                ),
                                const SizedBox(width: 6),
                                _ModeChip(
                                  key: const ValueKey('reader-paper-tint'),
                                  label: _paperTintLabel,
                                  selected: _paperTint != _PaperTint.normal,
                                  onTap: () => unawaited(_cyclePaperTint()),
                                ),
                                if (_activeArticle != null) ...[
                                  const SizedBox(width: 6),
                                  _ModeChip(
                                    label: '译文',
                                    selected: _showTranslation,
                                    onTap: () => setState(() =>
                                        _showTranslation = !_showTranslation),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FontSizePill(
                          canDecrease: _fontSize > _kFontSizes.first,
                          canIncrease: _fontSize < _kFontSizes.last,
                          onDecrease: () => _stepFontSize(-1),
                          onIncrease: () => _stepFontSize(1),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _viewTab,
            children: [
              _buildParagraphList(k, res),
              _buildCardList(k, listCards, unknownCards.length),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildParagraphList(KColors k, TextReaderResult res) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final unknownBg =
        dark ? const Color(0x33F39C12) : const Color(0x28E67E22);
    final unknownFg =
        dark ? const Color(0xFFFFCC80) : const Color(0xFFA84300);

    final entries = <({List<ReaderToken> tokens, String? timestamp})>[
      for (var i = 0; i < res.paragraphs.length; i++)
        if (res.paragraphs[i].isNotEmpty)
          (
            tokens: res.paragraphs[i],
            timestamp: i < res.cueTimestamps.length ? res.cueTimestamps[i] : null,
          ),
    ];
    final isSub = res.isSubtitleMode;

    return ListView(
      controller: _readerScrollCtl,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 28),
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            color: _paperBg(k, dark),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: k.line.withValues(alpha: 0.7), width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isSub) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: k.tint.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.subtitles_outlined, size: 14, color: k.deep),
                      const SizedBox(width: 6),
                      Text(
                        '字幕 / 歌词精读 · 共 ${entries.length} 句',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: k.deep,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_activeArticle != null) ...[
                Text(
                  '${_activeArticle!.level.label} · ${_activeArticle!.topic}'
                  '${_activeArticle!.region != null ? ' · ${_activeArticle!.region}' : ''}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: k.deep,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _activeArticle!.title,
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: k.text,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _activeArticle!.titleZh,
                  style: TextStyle(fontSize: 12.5, color: k.t2),
                ),
                if (_activeArticle!.isMultiChapter) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var ci = 0;
                            ci < _activeArticle!.chapters.length;
                            ci++) ...[
                          _ModeChip(
                            label: '第 ${ci + 1} 章',
                            selected: _activeChapterIdx == ci,
                            onTap: () => _openBuiltInArticle(_activeArticle!,
                                chapterIdx: ci),
                          ),
                          if (ci + 1 < _activeArticle!.chapters.length)
                            const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_activeArticle!.chapters[_activeChapterIdx].title} · ${_activeArticle!.chapters[_activeChapterIdx].titleZh}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: k.deep,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Divider(height: 1, thickness: 0.6, color: k.line),
                const SizedBox(height: 12),
              ],
              for (var idx = 0; idx < entries.length; idx++) ...[
                if (idx > 0) ...[
                  if (isSub) ...[
                    const SizedBox(height: 10),
                    Divider(height: 1, thickness: 0.5, color: k.line),
                    const SizedBox(height: 10),
                  ] else
                    const SizedBox(height: 12),
                ],
                _buildSingleParagraph(
                  k,
                  entries[idx].tokens,
                  paraIdx: idx,
                  timestamp: entries[idx].timestamp,
                  unknownBg: unknownBg,
                  unknownFg: unknownFg,
                  builtInZh: _activeArticle == null
                      ? null
                      : (_activeArticle!.isMultiChapter
                          ? (idx <
                                  _activeArticle!
                                      .chapters[_activeChapterIdx]
                                      .translations
                                      .length
                              ? _activeArticle!
                                  .chapters[_activeChapterIdx]
                                  .translations[idx]
                              : null)
                          : (idx < _activeArticle!.translations.length
                              ? _activeArticle!.translations[idx]
                              : null)),
                ),
              ],
              if (_activeArticle != null) ...[
                const SizedBox(height: 16),
                _buildArticleCompanionCard(k, _activeArticle!),
              ],
            ],
          ),
        ),
        if (_unenrolledUnknownCards(res).isNotEmpty)
          _buildQuickCollectCard(k, res),
        if (_activeArticle != null) _buildArticlePager(k, _activeArticle!),
      ],
    );
  }

  Widget _buildQuickCollectCard(KColors k, TextReaderResult res) {
    final unknowns = _unenrolledUnknownCards(res);
    final topN = math.min(5, unknowns.length);
    return Container(
      key: const ValueKey('reader.quickCollectCard'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.border.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.playlist_add_check_rounded, size: 18, color: k.deep),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '本文还有 ${unknowns.length} 个未加入记忆的生词',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: k.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in unknowns.take(6))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: k.bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: k.line),
                  ),
                  child: Text(
                    (c.zh ?? '').isEmpty
                        ? c.word
                        : '${c.word} · ${c.zh!.split(RegExp(r'[；;，,]')).first}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: k.t2),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                key: const ValueKey('reader.quickCollectTop5'),
                onPressed: () =>
                    _quickSelectTopUnknowns(topN, switchToList: true),
                style: FilledButton.styleFrom(
                  backgroundColor: k.tint,
                  foregroundColor: k.deep,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: Text('勾选前 $topN 高频词'),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _listFilter = 'unknown';
                    _viewTab = 1;
                  });
                },
                child: const Text('查看全部生词'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildArticleCompanionCard(KColors k, BuiltInArticle art) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.tint.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: k.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_stories_outlined, size: 16, color: k.deep),
              const SizedBox(width: 6),
              Text(
                art.culturalNote != null ? '文化背景与语言锦囊' : '语言亮点',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: k.deep,
                ),
              ),
              const Spacer(),
              if (kAiChat)
                TextButton.icon(
                  onPressed: () => _explainArticleCulture(art),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 14),
                  label: const Text('AI 深讲', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          if (art.culturalNote != null) ...[
            const SizedBox(height: 6),
            Text(
              art.culturalNote!,
              style: TextStyle(fontSize: 12.5, height: 1.55, color: k.text),
            ),
          ],
          if (art.characters.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '主要人物：${art.characters.join(' ｜ ')}',
              style: TextStyle(fontSize: 12, height: 1.5, color: k.t2),
            ),
          ],
          if (art.historicalNote != null) ...[
            const SizedBox(height: 8),
            Text(
              '历史与地理考据：${art.historicalNote!}',
              style: TextStyle(fontSize: 12, height: 1.55, color: k.t2),
            ),
          ],
          if (art.moral != null) ...[
            const SizedBox(height: 6),
            Text(
              '寓意：${art.moral!}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.5,
                color: k.deep,
              ),
            ),
          ],
          if (art.keyExpressions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final expr in art.keyExpressions)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: k.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: k.border),
                    ),
                    child: Text(
                      expr,
                      style: TextStyle(fontSize: 11.5, color: k.text),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lightbulb_outline_rounded, size: 15, color: k.deep),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '语言亮点：${art.tip}',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: k.deep,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildArticlePager(KColors k, BuiltInArticle art) {
    final idx = kBuiltInArticles.indexWhere((a) => a.id == art.id);
    if (idx < 0) return const SizedBox.shrink();
    final hasPrevChap = art.isMultiChapter && _activeChapterIdx > 0;
    final hasNextChap =
        art.isMultiChapter && _activeChapterIdx + 1 < art.chapters.length;
    final prevArt = idx > 0 ? kBuiltInArticles[idx - 1] : null;
    final nextArt =
        idx + 1 < kBuiltInArticles.length ? kBuiltInArticles[idx + 1] : null;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: hasPrevChap
                  ? () => _openBuiltInArticle(art,
                      chapterIdx: _activeChapterIdx - 1)
                  : (prevArt == null
                      ? null
                      : () => _openBuiltInArticle(prevArt)),
              icon: const Icon(Icons.chevron_left_rounded, size: 18),
              label: Text(
                hasPrevChap
                    ? '上一章（第 $_activeChapterIdx 章）'
                    : (prevArt?.titleZh ?? '已是第一篇'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: hasNextChap
                  ? () => _openBuiltInArticle(art,
                      chapterIdx: _activeChapterIdx + 1)
                  : (nextArt == null
                      ? null
                      : () => _openBuiltInArticle(nextArt)),
              icon: const Icon(Icons.chevron_right_rounded, size: 18),
              label: Text(
                hasNextChap
                    ? '下一章（第 ${_activeChapterIdx + 2} 章）'
                    : (nextArt?.titleZh ?? '已是最后一篇'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSingleParagraph(
    KColors k,
    List<ReaderToken> tokens, {
    required int paraIdx,
    String? timestamp,
    required Color unknownBg,
    required Color unknownFg,
    String? builtInZh,
  }) {
    final paraText = tokens.map((t) => t.raw).join().trim();
    final seenIds = <String>{};
    final paraCards = <WordCard>[
      for (final t in tokens)
        if (t.card != null && seenIds.add(t.card!.id)) t.card!,
    ];
    final paraUnknowns = <String>{
      for (final t in tokens)
        if (t.card != null && t.status == ReaderWordStatus.unknown)
          t.card!.word,
    }.toList();
    final inlineZh = _inlineZh[paraIdx];
    final shownZh = builtInZh != null
        ? (_showTranslation ? builtInZh : null)
        : inlineZh;

    final textRich = Text.rich(
      TextSpan(
        style: TextStyle(fontSize: _fontSize, height: 1.85, color: k.text),
        children: [
          for (final tok in tokens)
            _buildTokenSpan(
              k,
              tok,
              unknownBg,
              unknownFg,
              paragraphText: paraText,
              paragraphZh: shownZh,
            ),
        ],
      ),
    );

    final wideSplit =
        shownZh != null && MediaQuery.sizeOf(context).width >= 840;
    final zhBox = shownZh == null
        ? null
        : Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
            decoration: BoxDecoration(
              color: k.bg,
              borderRadius: BorderRadius.circular(10),
              border: Border(
                left: BorderSide(color: k.brand, width: 3),
              ),
            ),
            child: Text(
              shownZh,
              style: TextStyle(
                fontSize: math.max(13.0, _fontSize - 2.0),
                height: 1.6,
                color: k.t2,
              ),
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (wideSplit)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 11,
                child: timestamp != null
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 52,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                timestamp,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: 'monospace',
                                  color: k.t3,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: textRich),
                        ],
                      )
                    : textRich,
              ),
              const SizedBox(width: 20),
              Expanded(flex: 9, child: zhBox!),
            ],
          )
        else ...[
          if (timestamp != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 52,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      timestamp,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'monospace',
                        color: k.t3,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: textRich),
              ],
            )
          else
            textRich,
          if (zhBox != null) ...[
            const SizedBox(height: 8),
            zhBox,
          ],
        ],
        if (paraText.isNotEmpty) ...[
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (builtInZh == null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: _translatingIdx.contains(paraIdx)
                        ? '翻译中…'
                        : (inlineZh != null ? '收起译文' : '翻译本段'),
                    icon: Icon(
                      Icons.translate_rounded,
                      size: 16,
                      color: inlineZh != null ? k.brand : k.t3.withValues(alpha: 0.75),
                    ),
                    onPressed: () => _translateParagraphInline(
                      paraIdx,
                      paraText,
                      unknownWords: paraUnknowns,
                      cards: paraCards,
                    ),
                  )
                else
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: _showTranslation ? '收起译文' : '查看译文',
                    icon: Icon(
                      Icons.translate_rounded,
                      size: 16,
                      color: _showTranslation
                          ? k.brand
                          : k.t3.withValues(alpha: 0.75),
                    ),
                    onPressed: () =>
                        setState(() => _showTranslation = !_showTranslation),
                  ),
                if (kAiChat)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'AI 精讲本段',
                    icon: Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: k.t3.withValues(alpha: 0.75),
                    ),
                    onPressed: () =>
                        _explainParagraph(paraText, paraUnknowns, paraCards),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  InlineSpan _buildTokenSpan(
    KColors k,
    ReaderToken tok,
    Color unknownBg,
    Color unknownFg, {
    required String paragraphText,
    String? paragraphZh,
  }) {
    final isIgnored = tok.card != null && _ignoredWords.contains(tok.card!.id);
    final showHighlight = isIgnored
        ? false
        : switch (_highlightMode) {
            _HighlightMode.all =>
              tok.card != null && tok.status != ReaderWordStatus.known,
            _HighlightMode.unknownOnly =>
              tok.card != null && tok.status == ReaderWordStatus.unknown,
            _HighlightMode.clean => false,
          };

    if (!showHighlight) {
      if (tok.card == null) {
        if (isTappableId(tok.raw)) {
          return WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: GestureDetector(
              onTap: () => _showUnmatchedWordSheet(
                tok.raw,
                paragraphText,
                paragraphZh,
              ),
              child: Text(
                tok.raw,
                style: TextStyle(fontSize: _fontSize, height: 1.85, color: k.text),
              ),
            ),
          );
        }
        return TextSpan(
          text: tok.raw,
          style: TextStyle(fontSize: _fontSize, height: 1.85, color: k.text),
        );
      }
      return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          onTap: () => _openWord(tok.card!, query: tok.raw),
          onLongPress: () => _showTokenActions(
            tok,
            paragraphText: paragraphText,
            paragraphZh: paragraphZh,
          ),
          child: Text(
            tok.raw,
            style: TextStyle(
                fontSize: _fontSize, height: 1.85, color: k.text),
          ),
        ),
      );
    }

    final isUnknown = tok.status == ReaderWordStatus.unknown;
    if (_softStyle) {
      final lineColor = isUnknown
          ? unknownFg.withValues(alpha: 0.62)
          : k.brand.withValues(alpha: 0.52);
      return WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          onTap: () => _openWord(tok.card!, query: tok.raw),
          onLongPress: () => _showTokenActions(
            tok,
            paragraphText: paragraphText,
            paragraphZh: paragraphZh,
          ),
          child: Container(
            padding: EdgeInsets.zero,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: lineColor,
                  width: isUnknown ? 1.4 : 1.1,
                ),
              ),
            ),
            child: Text(
              tok.raw,
              style: TextStyle(
                fontSize: _fontSize,
                height: 1.68,
                fontWeight: FontWeight.w400,
                color: k.text,
              ),
            ),
          ),
        ),
      );
    }

    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: () => _openWord(tok.card!, query: tok.raw),
        onLongPress: () => _showTokenActions(
          tok,
          paragraphText: paragraphText,
          paragraphZh: paragraphZh,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: isUnknown
              ? BoxDecoration(
                  color: unknownBg,
                  borderRadius: BorderRadius.circular(5),
                )
              : BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: k.brand, width: 1.8),
                  ),
                ),
          child: Text(
            tok.raw,
            style: TextStyle(
              fontSize: _fontSize,
              height: 1.5,
              fontWeight: isUnknown ? FontWeight.w600 : FontWeight.w500,
              color: isUnknown ? unknownFg : k.deep,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardList(
      KColors k, List<WordCard> cards, int unknownTotal) {
    final unEnrolled = cards.where((c) => !_enrolledOf(c)).toList()
      ..sort((a, b) => (a.rank ?? 999999).compareTo(b.rank ?? 999999));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: Text('仅生词 ($unknownTotal)'),
                  selected: _listFilter == 'unknown',
                  onSelected: (_) => setState(() => _listFilter = 'unknown'),
                ),
                ChoiceChip(
                  label: Text('全部命中 (${_result!.uniqueCards.length})'),
                  selected: _listFilter == 'all',
                  onSelected: (_) => setState(() => _listFilter = 'all'),
                ),
                if (_ignoredWords.isNotEmpty)
                  ActionChip(
                    key: const ValueKey('reader-ignored-chip'),
                    label: Text('已忽略 ${_ignoredWords.length}'),
                    onPressed: () => unawaited(_showIgnoredWordsSheet()),
                  ),
                if (unEnrolled.length > 5)
                  TextButton(
                    onPressed: () =>
                        _quickSelectTopUnknowns(5, source: unEnrolled),
                    child: const Text('选前 5'),
                  ),
                if (unEnrolled.length > 10)
                  TextButton(
                    onPressed: () =>
                        _quickSelectTopUnknowns(10, source: unEnrolled),
                    child: const Text('选前 10'),
                  ),
                if (cards.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      setState(() {
                        final ids = [for (final c in unEnrolled) c.id];
                        if (_sel.length == ids.length && ids.isNotEmpty) {
                          _sel.clear();
                        } else {
                          _sel
                            ..clear()
                            ..addAll(ids);
                        }
                      });
                    },
                    child: const Text('全选未加入'),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: cards.isEmpty
              ? Center(
                  child: Text('这篇内容里没有生词，覆盖率很高！',
                      style: TextStyle(color: k.t2)),
                )
              : ListView.builder(
                  itemCount: cards.length,
                  itemBuilder: (_, i) {
                    final card = cards[i];
                    final enrolled = _enrolledOf(card);
                    return WordTile(
                      card: card,
                      selectMode: true,
                      selected: _sel.contains(card.id),
                      selectable: !enrolled,
                      member: enrolled,
                      enrolled: enrolled,
                      strength: strengthOf(_levels, card.id),
                      onTap: () {
                        if (!enrolled) {
                          setState(() {
                            if (!_sel.add(card.id)) _sel.remove(card.id);
                          });
                        } else {
                          _openWord(card);
                        }
                      },
                      onLongPress: () => _openWord(card),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _FontSizePill extends StatelessWidget {
  final bool canDecrease;
  final bool canIncrease;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  const _FontSizePill({
    required this.canDecrease,
    required this.canIncrease,
    required this.onDecrease,
    required this.onIncrease,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: k.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: k.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(999),
            ),
            onTap: canDecrease ? onDecrease : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  'A-',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: canDecrease ? k.text : k.t3,
                  ),
                ),
              ),
            ),
          ),
          Container(width: 1, height: 16, color: k.border),
          InkWell(
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(999),
            ),
            onTap: canIncrease ? onIncrease : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  'A+',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: canIncrease ? k.text : k.t3,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 38),
        child: Center(
          widthFactor: 1.0,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? k.tint : k.bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? k.brand.withValues(alpha: 0.45) : k.border,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? k.deep : k.t2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const _LegendPill({
    required this.label,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
