/// 知识库容器（Tab 1）：顶部 `词库 | 语法` 切换，集中收纳静态参考资料。
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../grammar/grammar_edit.dart' show kGScopeGrammar;
import '../theme/k_colors.dart';
import '../widgets/segmented_pill_bar.dart';
import 'dict_screen.dart';
import 'grammar/grammar_edits_screen.dart';
import 'grammar/grammar_hub_screen.dart';
import 'my_words_screen.dart';
import 'scan_screen.dart';
import 'select_screen.dart';

class KnowledgeHubScreen extends StatefulWidget {
  const KnowledgeHubScreen({
    super.key,
    this.focusTick,
    this.onGoStudy,
  });

  final ValueNotifier<int>? focusTick;
  final VoidCallback? onGoStudy;

  @override
  State<KnowledgeHubScreen> createState() => _KnowledgeHubScreenState();
}

class _KnowledgeHubScreenState extends State<KnowledgeHubScreen> {
  int _seg = 0;
  final ValueNotifier<int> _vocabTick = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    widget.focusTick?.addListener(_onFocusTick);
  }

  @override
  void dispose() {
    widget.focusTick?.removeListener(_onFocusTick);
    _vocabTick.dispose();
    super.dispose();
  }

  void _onFocusTick() {
    _vocabTick.value++;
    if (_seg == 1 && mounted) {
      unawaited(context.read<AppState>().grammar.ensureLoaded());
    }
  }

  void _onSegChanged(int i) {
    if (i == _seg) return;
    setState(() => _seg = i);
    if (i == 1) {
      final app = context.read<AppState>();
      unawaited(app.grammar.ensureLoaded());
      unawaited(app.writing.ensureLoaded());
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        centerTitle: true,
        titleSpacing: 0,
        leading: _seg == 0
            ? IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  kIsWeb
                      ? Icons.text_snippet_outlined
                      : Icons.photo_camera_outlined,
                  size: 21,
                  color: k.t2,
                ),
                tooltip: kIsWeb ? '粘贴文本抓词' : '拍照抓词',
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ScanScreen()),
                  );
                  if (mounted) _vocabTick.value++;
                },
              )
            : null,
        title: SizedBox(
          width: 128,
          child: SegmentedPillBar(
            compact: true,
            fontSize: 13,
            verticalPadding: 5,
            padding: EdgeInsets.zero,
            activeIndex: _seg,
            labels: const ['词库', '语法'],
            itemKeys: const [
              ValueKey('knowledge-tab-vocab'),
              ValueKey('knowledge-tab-grammar'),
            ],
            onChanged: _onSegChanged,
          ),
        ),
        actions: _seg == 0
            ? [
                IconButton(
                  key: const ValueKey('library-dict'),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.menu_book_outlined, size: 20, color: k.t2),
                  tooltip: '本地词典',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const DictScreen()),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const MyScreen()),
                  ),
                  child: Text(
                    '自建卡片',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: k.deep,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ]
            : [
                TextButton(
                  key: const ValueKey('knowledge-writing-guide'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const GrammarHubScreen(writing: true),
                    ),
                  ),
                  child: Text(
                    '写作指南',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: k.deep,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('gram-my-edits'),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  constraints: const BoxConstraints(),
                  tooltip: '我的修改与笔记',
                  icon: Icon(Icons.edit_note_outlined, size: 21, color: k.deep),
                  onPressed: () {
                    final app = context.read<AppState>();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => GrammarEditsScreen(
                          repo: app.grammar,
                          scope: kGScopeGrammar,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 4),
              ],
      ),
      body: IndexedStack(
        index: _seg,
        children: [
          SelectScreen(
            embedded: true,
            focusTick: _vocabTick,
            onGoStudy: widget.onGoStudy,
          ),
          const GrammarHubScreen(embedded: true),
        ],
      ),
    );
  }
}
