library;

import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../atlas/scene_atlas.dart';
import '../audio.dart';
import '../models.dart';
import '../screens/word_detail_screen.dart';
import '../theme/k_colors.dart';
import 'segmented_pill_bar.dart';
import 'speak_button.dart' show kSpeakGreen;

/// 通用「场景图解」交互组件：
/// - 多视角 Tab 切换（`SegmentedPillBar`）；
/// - 支持双指缩放/拖动（`InteractiveViewer` 1.0x–3.0x）；
/// - 图面只画干净的编号圆点（绝不堆砌重叠文字），底图包进 `RepaintBoundary`；
/// - 词条详情卡固定在画布**下方**独立区块，物理上绝不可能遮挡任何标点。
class SceneAtlasView extends StatefulWidget {
  const SceneAtlasView({
    super.key,
    required this.atlas,
    required this.cardsById,
    this.plannedIds = const {},
    this.initialWordId,
    this.onTogglePlan,
    this.onOpenDetail,
  });

  final SceneAtlas atlas;
  final Map<String, WordCard> cardsById;
  final Set<String> plannedIds;

  /// 从词条「助记 → 图解定位」跳入时指定：自动切到包含该词的视角并高亮该标点。
  final String? initialWordId;

  final Future<void> Function(WordCard card)? onTogglePlan;
  final ValueChanged<WordCard>? onOpenDetail;

  @override
  State<SceneAtlasView> createState() => _SceneAtlasViewState();
}

class _SceneAtlasViewState extends State<SceneAtlasView> {
  final TransformationController _zoomCtl = TransformationController();
  late int _viewIndex;
  String? _selectedPinId;

  @override
  void initState() {
    super.initState();
    _initSelection();
  }

  @override
  void didUpdateWidget(covariant SceneAtlasView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.atlas.id != widget.atlas.id ||
        oldWidget.initialWordId != widget.initialWordId) {
      _initSelection();
    }
  }

  void _initSelection() {
    _viewIndex = 0;
    _selectedPinId = null;
    final target = widget.initialWordId;
    if (target != null && target.isNotEmpty) {
      for (var vi = 0; vi < widget.atlas.views.length; vi++) {
        for (final p in widget.atlas.views[vi].pins) {
          if (p.wordId == target) {
            _viewIndex = vi;
            _selectedPinId = p.id;
            return;
          }
        }
      }
    }
    if (widget.atlas.views.isNotEmpty &&
        widget.atlas.views.first.pins.isNotEmpty) {
      _selectedPinId = widget.atlas.views.first.pins.first.id;
    }
  }

  @override
  void dispose() {
    _zoomCtl.dispose();
    super.dispose();
  }

  AtlasViewSpec get _currentView => widget.atlas.views[_viewIndex];

  (AtlasPin?, int) get _selectedPinWithNumber {
    final pins = _currentView.pins;
    if (_selectedPinId != null) {
      for (var i = 0; i < pins.length; i++) {
        if (pins[i].id == _selectedPinId) return (pins[i], i + 1);
      }
    }
    if (pins.isNotEmpty) return (pins.first, 1);
    return (null, 0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.atlas.views.isEmpty) {
      return Center(
        child: Text(
          '当前图解暂无视角数据',
          style: TextStyle(fontSize: 13, color: context.k.nT2),
        ),
      );
    }

    final view = _currentView;
    final (selectedPin, pinNo) = _selectedPinWithNumber;
    final selectedCard =
        selectedPin != null ? widget.cardsById[selectedPin.wordId] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.atlas.views.length > 1) ...[
          SegmentedPillBar(
            activeIndex: _viewIndex,
            labels: [for (final v in widget.atlas.views) v.label],
            compact: true,
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
            onChanged: (i) {
              setState(() {
                _viewIndex = i;
                _zoomCtl.value = Matrix4.identity();
                final nextPins = widget.atlas.views[i].pins;
                _selectedPinId = nextPins.isNotEmpty ? nextPins.first.id : null;
              });
            },
          ),
        ],
        _canvasCard(context, view, selectedPin),
        const SizedBox(height: 12),
        if (selectedPin != null)
          _selectedWordCard(context, selectedPin, pinNo, selectedCard),
        if (widget.atlas.sourceNote.isNotEmpty) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '图资来源：${widget.atlas.sourceNote}',
              style: TextStyle(fontSize: 11, color: context.k.nFaint2),
            ),
          ),
        ],
      ],
    );
  }

  Widget _canvasCard(
    BuildContext context,
    AtlasViewSpec view,
    AtlasPin? selectedPin,
  ) {
    final k = context.k;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: k.line.withValues(alpha: 0.75), width: 0.8),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: view.aspectRatio,
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final w = constraints.maxWidth;
                final h = constraints.maxHeight;
                return InteractiveViewer(
                  transformationController: _zoomCtl,
                  minScale: 1.0,
                  maxScale: 3.0,
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Stack(
                      children: [
                        // 底图单独进 RepaintBoundary：点切换标点时不重绘底图
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: _buildBackground(ctx, view),
                          ),
                        ),
                        for (var i = 0; i < view.pins.length; i++)
                          _buildPin(
                            ctx,
                            pin: view.pins[i],
                            number: i + 1,
                            canvasWidth: w,
                            canvasHeight: h,
                            selected: selectedPin?.id == view.pins[i].id,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: k.nFaint2.withValues(alpha: 0.05),
              border: Border(
                top: BorderSide(color: k.line.withValues(alpha: 0.5), width: 0.6),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.touch_app_outlined, size: 14, color: k.nFaint2),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '点击编号查看词卡，双指可缩放查看细节',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: k.nT2),
                  ),
                ),
                GestureDetector(
                  onTap: () => _zoomCtl.value = Matrix4.identity(),
                  child: Text(
                    '重置视角',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: kSpeakGreen,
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

  Widget _buildBackground(BuildContext context, AtlasViewSpec view) {
    if (view.assetPath != null && view.assetPath!.isNotEmpty) {
      return Image.asset(
        view.assetPath!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Center(
          child: Text(
            '图解资源缺失：${view.assetPath}',
            style: TextStyle(fontSize: 12, color: context.k.nT2),
          ),
        ),
      );
    }
    if (view.painterBuilder != null) {
      return CustomPaint(painter: view.painterBuilder!(context));
    }
    return ColoredBox(color: context.k.nFaint2.withValues(alpha: 0.06));
  }

  Widget _buildPin(
    BuildContext context, {
    required AtlasPin pin,
    required int number,
    required double canvasWidth,
    required double canvasHeight,
    required bool selected,
  }) {
    const baseSize = 24.0;
    const activeSize = 28.0;
    final size = selected ? activeSize : baseSize;
    final left = (pin.x * canvasWidth - size / 2)
        .clamp(2.0, (canvasWidth - size - 2.0).clamp(2.0, double.infinity));
    final top = (pin.y * canvasHeight - size / 2)
        .clamp(2.0, (canvasHeight - size - 2.0).clamp(2.0, double.infinity));

    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        key: ValueKey('atlas.pin-${pin.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selectedPinId = pin.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? kSpeakGreen : context.k.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? Colors.white : kSpeakGreen,
              width: selected ? 2.0 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: selected ? 0.22 : 0.12),
                blurRadius: selected ? 6 : 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            '$number',
            maxLines: 1,
            style: TextStyle(
              fontSize: selected ? 11.5 : 10.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : kSpeakGreen,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _selectedWordCard(
    BuildContext context,
    AtlasPin pin,
    int number,
    WordCard? card,
  ) {
    final k = context.k;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final planned = card != null && widget.plannedIds.contains(card.id);
    final audio = card == null
        ? null
        : (card.audioArdi?.isNotEmpty == true
            ? card.audioArdi
            : card.audioHuman);

    return Container(
      key: const ValueKey('atlas.wordCard'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: kSpeakGreen.withValues(alpha: 0.35),
          width: 0.9,
        ),
        boxShadow: isLight
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: kSpeakGreen,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card?.word ?? pin.wordId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: k.nT1,
                      ),
                    ),
                    if (card?.phonetic != null && card!.phonetic!.isNotEmpty)
                      Text(
                        card.phonetic!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: k.nT2),
                      ),
                  ],
                ),
              ),
              if (card != null)
                IconButton(
                  tooltip: '朗读发音',
                  icon: Icon(Icons.volume_up_rounded, color: kSpeakGreen),
                  onPressed: () => unawaited(
                    AudioService.instance.playCard(
                      audio: audio,
                      parts: card.audioParts,
                      word: card.word,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            card?.zh ?? (pin.shortLabel ?? '词库中未找到该词条'),
            style: TextStyle(fontSize: 13.5, height: 1.45, color: k.nT1),
          ),
          if (card != null &&
              (widget.onTogglePlan != null || widget.onOpenDetail != null)) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (widget.onTogglePlan != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: planned ? k.nT2 : kSpeakGreen,
                        side: BorderSide(
                          color: planned
                              ? k.line
                              : kSpeakGreen.withValues(alpha: 0.5),
                        ),
                      ),
                      onPressed: planned
                          ? null
                          : () => unawaited(widget.onTogglePlan!(card)),
                      icon: Icon(
                        planned ? Icons.check : Icons.add,
                        size: 16,
                      ),
                      label: Text(
                        planned ? '已在记忆' : '加入记忆',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                if (widget.onTogglePlan != null && widget.onOpenDetail != null)
                  const SizedBox(width: 8),
                if (widget.onOpenDetail != null)
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.tint,
                        foregroundColor: k.deep,
                      ),
                      onPressed: () => widget.onOpenDetail!(card),
                      icon: const Icon(Icons.menu_book_outlined, size: 16),
                      label: const Text(
                        '词条详情',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 独立图解页面：按 `atlas` 一次性批量加载所需词条（`wordsByIdsChunked`）。
class SceneAtlasScreen extends StatefulWidget {
  const SceneAtlasScreen({
    super.key,
    required this.atlas,
    this.initialWordId,
  });

  final SceneAtlas atlas;
  final String? initialWordId;

  @override
  State<SceneAtlasScreen> createState() => _SceneAtlasScreenState();
}

class _SceneAtlasScreenState extends State<SceneAtlasScreen> {
  Map<String, WordCard> _cardsById = const {};
  Set<String> _plannedIds = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppState>();
    final ids = <String>{
      for (final v in widget.atlas.views)
        for (final p in v.pins) p.wordId,
    }.toList();
    final cards = ids.isEmpty
        ? const <WordCard>[]
        : await app.db.wordsByIdsChunked(ids);
    final planned = <String>{};
    for (final c in cards) {
      if (await app.db.isPlanned(c.id)) planned.add(c.id);
    }
    if (!mounted) return;
    setState(() {
      _cardsById = {for (final c in cards) c.id: c};
      _plannedIds = planned;
      _loading = false;
    });
  }

  Future<void> _planCard(WordCard card) async {
    final app = context.read<AppState>();
    await app.db.planWord([card.id]);
    if (!mounted) return;
    setState(() => _plannedIds = {..._plannedIds, card.id});
    app.bumpPlan();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.atlas.title),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
              child: SceneAtlasView(
                atlas: widget.atlas,
                cardsById: _cardsById,
                plannedIds: _plannedIds,
                initialWordId: widget.initialWordId,
                onTogglePlan: _planCard,
                onOpenDetail: (card) => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => WordDetailScreen(cardId: card.id),
                  ),
                ),
              ),
            ),
    );
  }
}
