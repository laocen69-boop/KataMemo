library;

import 'dart:async' show Timer, unawaited;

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
    this.previewOnly = false,
    this.floatingBottomCard = false,
    this.headerText,
  });

  final SceneAtlas atlas;
  final Map<String, WordCard> cardsById;
  final Set<String> plannedIds;

  /// 从词条「助记 → 图解定位」跳入时指定：自动切到包含该词的视角并高亮该标点。
  final String? initialWordId;

  final Future<void> Function(WordCard card)? onTogglePlan;
  final ValueChanged<WordCard>? onOpenDetail;

  /// 内嵌于学习卡 / 词条助记区的完整对照图模式：
  /// 只渲染当前视角完整图面 + 全套标注（高亮当前词），无视角 Tab、无底部词卡、无手势拦截。
  final bool previewOnly;

  /// 整页图解模式：内部自带可滑动图面区 + 底部固定悬浮可折叠词卡，
  /// 不管图面滑到哪、放大到哪，当前选中词卡始终贴底触手可及。
  final bool floatingBottomCard;

  /// 可选顶部标题小字（在 `floatingBottomCard` 模式下置于滑动区顶部）。
  final String? headerText;

  @override
  State<SceneAtlasView> createState() => _SceneAtlasViewState();
}

class _SceneAtlasViewState extends State<SceneAtlasView> {
  final TransformationController _zoomCtl = TransformationController();
  final Set<int> _activePointers = <int>{};
  Timer? _pinchArmTimer;
  Timer? _zoomHintTimer;
  bool _pinchArmed = false;
  bool _zoomUnlocked = false;
  bool _multiTouchInGesture = false;
  String? _zoomHint;
  bool _cardExpanded = false;
  late int _viewIndex;
  String? _selectedPinId;

  void _showZoomHint(String msg, {Duration duration = const Duration(milliseconds: 2400)}) {
    _zoomHintTimer?.cancel();
    if (!mounted) return;
    setState(() => _zoomHint = msg);
    _zoomHintTimer = Timer(duration, () {
      if (mounted) setState(() => _zoomHint = null);
    });
  }

  void _resetZoomAndLock() {
    _pinchArmTimer?.cancel();
    _pinchArmed = false;
    _zoomCtl.value = Matrix4.identity();
    if (_zoomUnlocked) {
      setState(() => _zoomUnlocked = false);
    }
  }

  void _handlePointerDown(PointerDownEvent e) {
    _activePointers.add(e.pointer);
    if (_activePointers.length >= 2 && !_multiTouchInGesture) {
      _multiTouchInGesture = true;
      if (!_zoomUnlocked) {
        if (_pinchArmed) {
          _pinchArmTimer?.cancel();
          _pinchArmed = false;
          setState(() => _zoomUnlocked = true);
          _showZoomHint('已解锁缩放 · 缩回原样自动上锁');
        } else {
          _pinchArmed = true;
          _pinchArmTimer?.cancel();
          _pinchArmTimer = Timer(const Duration(seconds: 4), () {
            _pinchArmed = false;
          });
          _showZoomHint('再双指捏合一次解锁缩放');
        }
      }
    }
  }

  void _handlePointerUpOrCancel(PointerEvent e) {
    _activePointers.remove(e.pointer);
    if (_activePointers.isEmpty) {
      _multiTouchInGesture = false;
      if (_zoomUnlocked && _zoomCtl.value.getMaxScaleOnAxis() <= 1.02) {
        _zoomCtl.value = Matrix4.identity();
        setState(() => _zoomUnlocked = false);
        _showZoomHint('已恢复原样并重新锁定', duration: const Duration(milliseconds: 1600));
      }
    }
  }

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
    _pinchArmTimer?.cancel();
    _zoomHintTimer?.cancel();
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
    if (widget.previewOnly) {
      if (view.customBuilder != null) return const SizedBox.shrink();
      return _inlinePreviewCanvas(context, view, selectedPin);
    }
    final selectedCard =
        selectedPin != null ? widget.cardsById[selectedPin.wordId] : null;

    final topBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.headerText != null && widget.headerText!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Text(
              widget.headerText!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: context.k.t2,
              ),
            ),
          ),
        if (widget.atlas.views.length > 1) ...[
          SegmentedPillBar(
            activeIndex: _viewIndex,
            labels: [for (final v in widget.atlas.views) v.label],
            compact: true,
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 7),
            onChanged: (i) {
              setState(() {
                _viewIndex = i;
                _zoomCtl.value = Matrix4.identity();
                _zoomUnlocked = false;
                _pinchArmed = false;
                final nextPins = widget.atlas.views[i].pins;
                _selectedPinId = nextPins.isNotEmpty ? nextPins.first.id : null;
              });
            },
          ),
        ],
        if (view.customBuilder != null)
          view.customBuilder!(context, widget.initialWordId)
        else ...[
          _canvasCard(context, view, selectedPin),
          if (!widget.floatingBottomCard) ...[
            const SizedBox(height: 12),
            if (selectedPin != null)
              _selectedWordCard(context, selectedPin, pinNo, selectedCard),
          ],
        ],
        if (widget.atlas.sourceNote.isNotEmpty) ...[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '图资来源：${widget.atlas.sourceNote}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: context.k.nFaint2),
            ),
          ),
        ],
      ],
    );

    if (!widget.floatingBottomCard) return topBody;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            physics: _zoomUnlocked
                ? const NeverScrollableScrollPhysics()
                : const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
            child: topBody,
          ),
        ),
        if (view.customBuilder == null && selectedPin != null)
          _floatingBottomDock(context, selectedPin, pinNo, selectedCard),
      ],
    );
  }

  Widget _inlinePreviewCanvas(
    BuildContext context,
    AtlasViewSpec view,
    AtlasPin? selectedPin,
  ) {
    final k = context.k;
    return IgnorePointer(
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: k.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: k.line.withValues(alpha: 0.7), width: 0.75),
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: view.aspectRatio,
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              return Stack(
                children: [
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
              );
            },
          ),
        ),
      ),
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
            child: Listener(
              onPointerDown: _handlePointerDown,
              onPointerUp: _handlePointerUpOrCancel,
              onPointerCancel: _handlePointerUpOrCancel,
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  return Stack(
                    children: [
                      InteractiveViewer(
                        transformationController: _zoomCtl,
                        panEnabled: _zoomUnlocked,
                        scaleEnabled: _zoomUnlocked,
                        minScale: 1.0,
                        maxScale: 3.0,
                        child: SizedBox(
                          width: w,
                          height: h,
                          child: Stack(
                            children: [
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
                      ),
                      if (_zoomHint != null)
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 12,
                          child: IgnorePointer(
                            child: Center(
                              child: Container(
                                key: const ValueKey('atlas.zoomHintPill'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _zoomHint!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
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
                if (view.pins.any((p) => p.kind != AtlasPinKind.numbered)) ...[
                  Expanded(
                    child: Wrap(
                      spacing: 9,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (view.pins.any((p) =>
                            p.adminLevel == AtlasAdminLevel.capital ||
                            (p.adminLevel == AtlasAdminLevel.none && p.isCapital)))
                          _adminLegendDot(context, _capitalRed, 'Ibu Kota Negara', ring: true),
                        if (view.pins.any((p) => p.adminLevel == AtlasAdminLevel.province))
                          _provinceLegendBox(context, 'Provinsi'),
                        if (view.pins.any((p) => p.adminLevel == AtlasAdminLevel.provCapital))
                          _adminLegendDot(context, kSpeakGreen, 'Ibu Kota Prov.', ring: true),
                        if (view.pins.any((p) =>
                            p.adminLevel == AtlasAdminLevel.city ||
                            (p.adminLevel == AtlasAdminLevel.none &&
                                p.kind == AtlasPinKind.city &&
                                !p.isCapital)))
                          _adminLegendDot(
                            context,
                            kSpeakGreen,
                            view.pins.any((p) => p.adminLevel != AtlasAdminLevel.none)
                                ? 'Kota / Kab.'
                                : 'Kota',
                            ring: false,
                          ),
                        if (view.pins.any((p) => p.kind == AtlasPinKind.island))
                          _legendItem(context, AtlasPinKind.island, 'Pulau'),
                        if (view.pins.any((p) =>
                            p.kind == AtlasPinKind.landmark && !p.isWaterLandmark))
                          _diamondLegend(
                            context,
                            _landmarkAmber,
                            view.pins.any((p) => p.isWaterLandmark)
                                ? 'Gunung / Wisata'
                                : 'Selat / Gunung',
                          ),
                        if (view.pins.any((p) => p.isWaterLandmark))
                          _diamondLegend(context, _waterBlue, 'Perairan'),
                        if (view.pins.any((p) => p.kind == AtlasPinKind.label && !p.isMinor))
                          _legendItem(context, AtlasPinKind.label, view.primaryLegendLabel ?? 'Arah Utama'),
                        if (view.pins.any((p) => p.kind == AtlasPinKind.label && p.isMinor))
                          _legendItem(context, AtlasPinKind.label, view.minorLegendLabel ?? 'Arah Lain', muted: true),
                      ],
                    ),
                  ),
                ] else ...[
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
                ],
                const SizedBox(width: 6),
                GestureDetector(
                  key: const ValueKey('atlas.zoomLockBtn'),
                  onTap: () {
                    if (_zoomUnlocked) {
                      _resetZoomAndLock();
                      _showZoomHint('已锁定缩放，可顺滑上下滑动',
                          duration: const Duration(milliseconds: 1600));
                    } else {
                      setState(() => _zoomUnlocked = true);
                      _showZoomHint('已解锁缩放 · 缩回原样自动上锁');
                    }
                  },
                  child: Text(
                    _zoomUnlocked ? '解锁中' : '锁定',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _zoomUnlocked ? Colors.orange.shade700 : k.nT2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _resetZoomAndLock,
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

  Widget _atlasImage(BuildContext context, String assetPath) {
    return Image.asset(
      assetPath,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      frameBuilder: (ctx, child, frame, wasSync) {
        if (wasSync || frame != null) return child;
        return Container(
          decoration: BoxDecoration(
            color: ctx.k.alt.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Icon(
              Icons.image_outlined,
              size: 28,
              color: ctx.k.nFaint2.withValues(alpha: 0.6),
            ),
          ),
        );
      },
      errorBuilder: (_, __, ___) => Center(
        child: Text(
          '图解资源缺失：$assetPath',
          style: TextStyle(fontSize: 12, color: context.k.nT2),
        ),
      ),
    );
  }

  Widget _buildBackground(BuildContext context, AtlasViewSpec view) {
    final hasAsset = view.assetPath != null && view.assetPath!.isNotEmpty;
    final hasPainter = view.painterBuilder != null;
    if (hasAsset && hasPainter) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _atlasImage(context, view.assetPath!),
          CustomPaint(painter: view.painterBuilder!(context)),
        ],
      );
    }
    if (hasAsset) {
      return _atlasImage(context, view.assetPath!);
    }
    if (hasPainter) {
      return CustomPaint(painter: view.painterBuilder!(context));
    }
    return ColoredBox(color: context.k.nFaint2.withValues(alpha: 0.06));
  }

  static const Color _landmarkAmber = Color(0xFFD97706);
  static const Color _waterBlue = Color(0xFF0284C7);
  static const Color _capitalRed = Color(0xFFDC2626);
  static const Color _provinceIndigo = Color(0xFF4F46E5);

  Widget _adminLegendDot(BuildContext context, Color color, String text, {required bool ring}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: ring ? 10 : 6.5,
          height: ring ? 10 : 6.5,
          alignment: Alignment.center,
          decoration: ring
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 1.2),
                  color: color.withValues(alpha: 0.16),
                )
              : BoxDecoration(color: color, shape: BoxShape.circle),
          child: ring
              ? Container(
                  width: 4.5,
                  height: 4.5,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                )
              : null,
        ),
        const SizedBox(width: 3.5),
        Text(text, style: TextStyle(fontSize: 10.0, color: context.k.nT2)),
      ],
    );
  }

  Widget _provinceLegendBox(BuildContext context, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 8,
          decoration: BoxDecoration(
            color: _provinceIndigo.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(2.5),
            border: Border.all(color: _provinceIndigo.withValues(alpha: 0.85), width: 0.9),
          ),
        ),
        const SizedBox(width: 3.5),
        Text(text, style: TextStyle(fontSize: 10.0, color: context.k.nT2)),
      ],
    );
  }

  Widget _diamondLegend(BuildContext context, Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: 0.785398,
          child: Container(width: 6.0, height: 6.0, color: color),
        ),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 10.0, color: context.k.nT2)),
      ],
    );
  }

  Widget _legendItem(BuildContext context, AtlasPinKind kind, String text, {bool muted = false}) {
    final k = context.k;
    final Widget dot = switch (kind) {
      AtlasPinKind.island => Container(
          width: 11,
          height: 6,
          decoration: BoxDecoration(
            color: k.tint,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: kSpeakGreen.withValues(alpha: 0.7), width: 0.8),
          ),
        ),
      AtlasPinKind.label => Container(
          width: 11,
          height: 6,
          decoration: BoxDecoration(
            color: muted ? k.nFaint2.withValues(alpha: 0.14) : k.tint,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: muted
                  ? k.nFaint2.withValues(alpha: 0.55)
                  : kSpeakGreen.withValues(alpha: 0.75),
              width: 0.8,
            ),
          ),
        ),
      AtlasPinKind.city => Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: kSpeakGreen,
            shape: BoxShape.circle,
          ),
        ),
      AtlasPinKind.landmark => Transform.rotate(
          angle: 0.785398,
          child: Container(
            width: 6.5,
            height: 6.5,
            color: _landmarkAmber,
          ),
        ),
      AtlasPinKind.numbered => const SizedBox.shrink(),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot,
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 10.5, color: k.nT2)),
      ],
    );
  }

  Widget _buildPin(
    BuildContext context, {
    required AtlasPin pin,
    required int number,
    required double canvasWidth,
    required double canvasHeight,
    required bool selected,
  }) {
    // 一级行政区（省/特区）：靛蓝圆角方框描边徽章，绝不和城市圆点混用
    if (pin.adminLevel == AtlasAdminLevel.province) {
      final label = pin.displayName ?? pin.wordId;
      return Positioned(
        left: pin.x * canvasWidth + pin.labelOffset.dx,
        top: pin.y * canvasHeight + pin.labelOffset.dy,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: GestureDetector(
            key: ValueKey('atlas.pin-${pin.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selectedPinId = pin.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1.5),
              decoration: BoxDecoration(
                color: selected
                    ? _provinceIndigo
                    : context.k.surface.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(3.5),
                border: Border.all(
                  color: selected
                      ? Colors.white
                      : _provinceIndigo.withValues(alpha: 0.80),
                  width: selected ? 1.2 : 0.85,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: selected ? 0.18 : 0.06),
                    blurRadius: selected ? 4 : 2,
                  ),
                ],
              ),
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 7.8,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : _provinceIndigo,
                  letterSpacing: 0.15,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if ((pin.kind == AtlasPinKind.island && !pin.isMinor) ||
        pin.kind == AtlasPinKind.label) {
      final isSemanticLabel = pin.kind == AtlasPinKind.label;
      final label = pin.displayName ?? pin.wordId;
      final pillH = isSemanticLabel ? (pin.isMinor ? 21.0 : 23.0) : 18.0;
      return Positioned(
        left: pin.x * canvasWidth + pin.labelOffset.dx,
        top: pin.y * canvasHeight + pin.labelOffset.dy,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: GestureDetector(
            key: ValueKey('atlas.pin-${pin.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selectedPinId = pin.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: pillH,
              padding: EdgeInsets.symmetric(horizontal: isSemanticLabel ? 8 : 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? kSpeakGreen
                    : (isSemanticLabel && pin.isMinor)
                        ? context.k.surface.withValues(alpha: 0.90)
                        : context.k.surface.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(pillH / 2),
                border: Border.all(
                  color: selected
                      ? Colors.white
                      : (isSemanticLabel && pin.isMinor)
                          ? context.k.line.withValues(alpha: 0.95)
                          : kSpeakGreen.withValues(alpha: isSemanticLabel ? 0.65 : 0.55),
                  width: selected ? 1.3 : (isSemanticLabel ? 0.95 : 0.7),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: selected ? 0.18 : 0.08),
                    blurRadius: selected ? 5 : 2.5,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: isSemanticLabel ? (pin.isMinor ? 9.5 : 10.5) : 9.5,
                  fontWeight: selected
                      ? FontWeight.w700
                      : (isSemanticLabel && pin.isMinor)
                          ? FontWeight.w500
                          : FontWeight.w600,
                  color: selected
                      ? Colors.white
                      : (isSemanticLabel && pin.isMinor)
                          ? context.k.nT1
                          : context.k.deep,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (pin.kind == AtlasPinKind.city ||
        pin.kind == AtlasPinKind.landmark ||
        (pin.kind == AtlasPinKind.island && pin.isMinor)) {
      final isLandmark = pin.kind == AtlasPinKind.landmark;
      final isWater = pin.isWaterLandmark;
      final isMinorIsland = pin.kind == AtlasPinKind.island && pin.isMinor;
      final isCapital = pin.adminLevel == AtlasAdminLevel.capital || pin.isCapital;
      final isProvCapital = pin.adminLevel == AtlasAdminLevel.provCapital;
      final hasOuterRing = isCapital || isProvCapital;
      final dotColor = isLandmark
          ? (isWater ? _waterBlue : _landmarkAmber)
          : isCapital
              ? _capitalRed
              : (isMinorIsland ? context.k.nFaint2 : kSpeakGreen);
      final hitSize = selected ? 22.0 : 19.0;
      final visualSize = isLandmark
          ? (selected ? 10.0 : 7.8)
          : isMinorIsland
              ? (selected ? 7.5 : 5.0)
              : isCapital
                  ? (selected ? 14.0 : 12.0)
                  : isProvCapital
                      ? (selected ? 12.5 : 10.5)
                      : (selected ? 9.0 : 6.8);
      final label = pin.displayName ?? '';
      final left = (pin.x * canvasWidth - hitSize / 2)
          .clamp(0.0, (canvasWidth - hitSize).clamp(0.0, double.infinity));
      final top = (pin.y * canvasHeight - hitSize / 2)
          .clamp(0.0, (canvasHeight - hitSize).clamp(0.0, double.infinity));

      final Widget marker = isLandmark
          ? Transform.rotate(
              angle: 0.785398,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: visualSize,
                height: visualSize,
                decoration: BoxDecoration(
                  color: dotColor,
                  border: Border.all(
                    color: Colors.white,
                    width: selected ? 1.8 : 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: dotColor.withValues(alpha: selected ? 0.45 : 0.2),
                      blurRadius: selected ? 5 : 2,
                    ),
                  ],
                ),
              ),
            )
          : hasOuterRing
              ? AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: visualSize,
                  height: visualSize,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.k.surface.withValues(alpha: 0.92),
                    border: Border.all(
                      color: dotColor,
                      width: selected ? 1.9 : 1.35,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: selected ? 0.45 : 0.22),
                        blurRadius: selected ? 6 : 2.5,
                      ),
                    ],
                  ),
                  child: Container(
                    width: isCapital ? 5.6 : 4.8,
                    height: isCapital ? 5.6 : 4.8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: visualSize,
                  height: visualSize,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white,
                      width: selected ? 1.6 : 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: selected ? 0.42 : 0.18),
                        blurRadius: selected ? 5 : 2,
                      ),
                    ],
                  ),
                );

      final children = <Widget>[
        Positioned(
          left: left,
          top: top,
          child: GestureDetector(
            key: ValueKey('atlas.pin-${pin.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _selectedPinId = pin.id),
            child: SizedBox(
              width: hitSize,
              height: hitSize,
              child: Center(child: marker),
            ),
          ),
        ),
      ];

      if (label.isNotEmpty) {
        var textW = 0.0;
        for (final rune in label.runes) {
          textW += rune < 128 ? 5.8 : 9.5;
        }
        final estW = textW + 8.0;
        final lx = (pin.x * canvasWidth + pin.labelOffset.dx - estW / 2)
            .clamp(2.0, (canvasWidth - estW - 2.0).clamp(2.0, double.infinity));
        final ly = (pin.y * canvasHeight + pin.labelOffset.dy - 7.0)
            .clamp(2.0, (canvasHeight - 14.0).clamp(2.0, double.infinity));
        children.add(
          Positioned(
            left: lx,
            top: ly,
            child: IgnorePointer(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isMinorIsland ? 8.0 : 9.0,
                  fontWeight: selected
                      ? FontWeight.w800
                      : (isMinorIsland ? FontWeight.w500 : FontWeight.w600),
                  color: selected
                      ? (isMinorIsland ? kSpeakGreen : dotColor)
                      : (isMinorIsland
                          ? context.k.nT2.withValues(alpha: 0.78)
                          : context.k.nT1.withValues(alpha: 0.90)),
                  shadows: [
                    Shadow(
                      color: context.k.surface.withValues(alpha: 0.95),
                      blurRadius: 3,
                    ),
                    Shadow(
                      color: context.k.surface.withValues(alpha: 0.95),
                      blurRadius: 3,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return Positioned.fill(child: Stack(children: children));
    }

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

  Widget _floatingBottomDock(
    BuildContext context,
    AtlasPin pin,
    int number,
    WordCard? card,
  ) {
    final k = context.k;
    final planned = card != null && widget.plannedIds.contains(card.id);
    final audio = card?.audioArdi ?? card?.audioHuman;
    final displayWord = card?.word ?? pin.displayName ?? pin.wordId;
    final zhText = card?.zh ?? (pin.shortLabel ?? '词库中未找到该词条');
    final hasDrillDown = pin.drillDownBookId != null &&
        SceneAtlasRegistry.atlasForBook(pin.drillDownBookId!) != null;

    return Container(
      key: const ValueKey('atlas.floatingBottomCard'),
      decoration: BoxDecoration(
        color: k.surface,
        border: Border(top: BorderSide(color: k.line, width: 0.8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _cardExpanded = !_cardExpanded),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: k.tint,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              pin.kind == AtlasPinKind.numbered
                                  ? '#$number'
                                  : pin.kindLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: k.deep,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  displayWord,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: k.text,
                                  ),
                                ),
                                Text(
                                  zhText,
                                  maxLines: _cardExpanded ? 4 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: k.t2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (card != null) ...[
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: '朗读发音',
                      icon: Icon(Icons.volume_up_rounded,
                          size: 20, color: kSpeakGreen),
                      onPressed: () => unawaited(
                        AudioService.instance.playCard(
                          audio: audio,
                          parts: card.audioParts,
                          word: card.word,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: planned ? '已在记忆中' : '加入记忆',
                      icon: Icon(
                        planned
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 20,
                        color: planned ? k.brand : k.deep,
                      ),
                      onPressed: planned || widget.onTogglePlan == null
                          ? null
                          : () => widget.onTogglePlan!(card),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: widget.onOpenDetail == null
                          ? null
                          : () => widget.onOpenDetail!(card),
                      child: const Text(
                        '详情',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (hasDrillDown && _cardExpanded) ...[
                const SizedBox(height: 8),
                Builder(builder: (ctx) {
                  final sub =
                      SceneAtlasRegistry.atlasForBook(pin.drillDownBookId!)!;
                  return SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: kSpeakGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      onPressed: () => Navigator.of(ctx).push(
                        MaterialPageRoute(
                          builder: (_) => SceneAtlasScreen(atlas: sub),
                        ),
                      ),
                      icon: const Icon(Icons.zoom_in_map_rounded, size: 16),
                      label: Text(
                        '展开${sub.title} ▸',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }),
              ] else if (hasDrillDown) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Builder(builder: (ctx) {
                    final sub =
                        SceneAtlasRegistry.atlasForBook(pin.drillDownBookId!)!;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => Navigator.of(ctx).push(
                        MaterialPageRoute(
                          builder: (_) => SceneAtlasScreen(atlas: sub),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: k.tint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.zoom_in_map_rounded,
                                size: 14, color: k.deep),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '展开${sub.title} ▸',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: k.deep,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ],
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
              if (pin.kind == AtlasPinKind.numbered)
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
                )
              else
                Builder(builder: (_) {
                  final badgeColor = pin.adminLevel == AtlasAdminLevel.capital ||
                          (pin.adminLevel == AtlasAdminLevel.none && pin.isCapital)
                      ? _capitalRed
                      : pin.adminLevel == AtlasAdminLevel.province
                          ? _provinceIndigo
                          : pin.isWaterLandmark
                              ? _waterBlue
                              : pin.kind == AtlasPinKind.landmark
                                  ? _landmarkAmber
                                  : (pin.kind == AtlasPinKind.island
                                      ? k.deep
                                      : kSpeakGreen);
                  final badgeBg = pin.kind == AtlasPinKind.island &&
                          pin.adminLevel != AtlasAdminLevel.province
                      ? k.tint
                      : badgeColor.withValues(alpha: 0.13);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(
                        pin.adminLevel == AtlasAdminLevel.province ? 5 : 8,
                      ),
                      border: pin.adminLevel == AtlasAdminLevel.province
                          ? Border.all(
                              color: _provinceIndigo.withValues(alpha: 0.45),
                              width: 0.8,
                            )
                          : null,
                    ),
                    child: Text(
                      pin.kindLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    ),
                  );
                }),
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
          if (pin.drillDownBookId != null &&
              SceneAtlasRegistry.atlasForBook(pin.drillDownBookId!) != null) ...[
            const SizedBox(height: 10),
            Builder(builder: (ctx) {
              final sub = SceneAtlasRegistry.atlasForBook(pin.drillDownBookId!)!;
              return SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kSpeakGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                  ),
                  onPressed: () => Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => SceneAtlasScreen(atlas: sub),
                    ),
                  ),
                  icon: const Icon(Icons.zoom_in_map_rounded, size: 17),
                  label: Text(
                    '展开${sub.title} ▸',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              );
            }),
          ],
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
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    final assets = <String>{
      for (final v in widget.atlas.views)
        if (v.assetPath != null && v.assetPath!.isNotEmpty) v.assetPath!,
    };
    for (final a in assets) {
      precacheImage(AssetImage(a), context, onError: (_, __) {});
    }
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
    final planned = cards.isEmpty
        ? const <String>{}
        : await app.db.plannedIds([for (final c in cards) c.id]);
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
          : SceneAtlasView(
              atlas: widget.atlas,
              cardsById: _cardsById,
              plannedIds: _plannedIds,
              initialWordId: widget.initialWordId,
              floatingBottomCard: true,
              onTogglePlan: _planCard,
              onOpenDetail: (card) => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => WordDetailScreen(cardId: card.id),
                ),
              ),
            ),
    );
  }
}
