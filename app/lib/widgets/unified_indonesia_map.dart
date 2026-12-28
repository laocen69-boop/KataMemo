library;

import 'dart:async' show unawaited;
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../atlas/indonesia_unified_data.dart';
import '../audio.dart';
import '../models.dart';
import '../screens/word_detail_screen.dart';
import '../theme/k_colors.dart';
import 'speak_button.dart' show kSpeakGreen;

/// 单一统一可缩放矢量印尼地图（L1 群岛总览 → L2 38 省界与省会 → L3 市县与火山地标）。
///
/// 架构亮点：
/// - 单一 WGS-84 坐标系覆盖全印尼（含 2012 北加里曼丹与 2022 巴布亚六省共 38 个真实省界）；
/// - 矢量底图与屏幕空间标签共享同一线性变换，从 1.0× 缩放到 12.0× 全程文字/图标锐利不变形；
/// - 实时屏幕空间碰撞抽稀：任意缩放倍率与屏幕宽度下，文字标签物理零重叠；
/// - 整页模式自由单指拖动 + 双指缩放 + 滚轮缩放 + 右下 `+ / − / 总览` 按钮；
/// - 学习卡内嵌预览模式（`interactive: false`）自动聚焦到目标词对应的理想层级并锁定防误触。
class UnifiedIndonesiaMap extends StatefulWidget {
  const UnifiedIndonesiaMap({
    super.key,
    required this.cardsById,
    this.plannedIds = const {},
    this.initialRegionId,
    this.initialWordId,
    this.interactive = true,
    this.onTogglePlan,
    this.onOpenDetail,
  });

  final Map<String, WordCard> cardsById;
  final Set<String> plannedIds;
  final String? initialRegionId;
  final String? initialWordId;

  /// `true` = 整页自由交互模式；`false` = 学习卡内嵌锁定预览模式。
  final bool interactive;

  final Future<void> Function(WordCard card)? onTogglePlan;
  final ValueChanged<WordCard>? onOpenDetail;

  static IdnRegionPreset presetForId(String? id) {
    if (id != null) {
      for (final p in kIdnRegionPresets) {
        if (p.id == id || p.bookId == id) return p;
      }
    }
    return kIdnRegionPresets.first;
  }

  static IdnPin? pinForWord(String? wordId) {
    if (wordId == null || wordId.isEmpty) return null;
    // Prefer specific pin (capital / city / provCapital / volcano / water) over generic province watermark
    IdnPin? fallback;
    for (final p in kIdnUnifiedPins) {
      if (p.wordId == wordId) {
        if (p.kind != IdnPinKind.province) return p;
        fallback = p;
      }
    }
    return fallback;
  }

  @override
  State<UnifiedIndonesiaMap> createState() => _UnifiedIndonesiaMapState();
}

class _UnifiedIndonesiaMapState extends State<UnifiedIndonesiaMap>
    with SingleTickerProviderStateMixin {
  static const double _minZoom = 1.0;
  static const double _maxZoom = 28.0;

  double _cx = 0.5;
  double _cy = 0.5;
  double _zoom = 1.0;
  bool _natureMode = false;
  String _activePresetId = 'all';
  String? _selectedPinId;
  bool _cardExpanded = false;

  // Gesture tracking
  double _dragStartZoom = 1.0;
  double _dragStartCx = 0.5;
  double _dragStartCy = 0.5;
  Offset _dragStartFocal = Offset.zero;
  Size _lastViewport = Size.zero;

  late final AnimationController _flyCtl;
  double _fromCx = 0.5, _fromCy = 0.5, _fromZ = 1.0;
  double _toCx = 0.5, _toCy = 0.5, _toZ = 1.0;

  @override
  void initState() {
    super.initState();
    _flyCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_flyCtl.value);
        setState(() {
          _cx = _fromCx + (_toCx - _fromCx) * t;
          _cy = _fromCy + (_toCy - _fromCy) * t;
          // Log-space zoom interpolation feels way more natural than linear
          _zoom = math.exp(
            math.log(_fromZ) + (math.log(_toZ) - math.log(_fromZ)) * t,
          );
        });
      });
    _applyInitialFocus();
  }

  @override
  void didUpdateWidget(covariant UnifiedIndonesiaMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialWordId != widget.initialWordId ||
        oldWidget.initialRegionId != widget.initialRegionId) {
      _applyInitialFocus();
    }
  }

  void _applyInitialFocus() {
    final pin = UnifiedIndonesiaMap.pinForWord(widget.initialWordId);
    if (pin != null) {
      _selectedPinId = pin.id;
      _cx = pin.x;
      _cy = pin.y;
      _zoom = widget.interactive
          ? pin.focusZoom.clamp(_minZoom, _maxZoom)
          : (pin.focusZoom * 0.92).clamp(_minZoom, 6.2);
      _natureMode = pin.kind == IdnPinKind.volcano ||
          pin.kind == IdnPinKind.sea ||
          pin.kind == IdnPinKind.strait ||
          pin.kind == IdnPinKind.river;
      _activePresetId = _natureMode ? 'nature' : '';
      return;
    }
    final preset = UnifiedIndonesiaMap.presetForId(widget.initialRegionId);
    _activePresetId = preset.id;
    _natureMode = preset.highlightNature;
    _cx = preset.centerX;
    _cy = preset.centerY;
    _zoom = preset.zoom.clamp(_minZoom, _maxZoom);
    _selectedPinId = _natureMode ? 'vl_merapi' : 'cap_jakarta';
  }

  @override
  void dispose() {
    _flyCtl.dispose();
    super.dispose();
  }

  double _baseScaleFor(Size vp) {
    // Fit entire archipelago comfortably inside viewport width (and height if very short)
    final byW = (vp.width * 0.96) / kIdnWorldAspect;
    final byH = vp.height * 0.92;
    return math.min(byW, byH);
  }

  Offset _worldToScreen(double nx, double ny, Size vp) {
    final bs = _baseScaleFor(vp);
    return Offset(
      vp.width / 2 + (nx - _cx) * bs * _zoom * kIdnWorldAspect,
      vp.height / 2 + (ny - _cy) * bs * _zoom,
    );
  }

  (double, double) _screenToWorld(Offset pt, Size vp) {
    final bs = _baseScaleFor(vp);
    return (
      _cx + (pt.dx - vp.width / 2) / (bs * _zoom * kIdnWorldAspect),
      _cy + (pt.dy - vp.height / 2) / (bs * _zoom),
    );
  }

  (double, double) _clampCenter(double cx, double cy, double z) {
    final padX = 0.08 + 0.36 / z;
    final padY = 0.08 + 0.36 / z;
    return (
      cx.clamp(0.0 - 0.1 + padX * 0.2, 1.0 + 0.1 - padX * 0.2),
      cy.clamp(0.0 - 0.1 + padY * 0.2, 1.0 + 0.1 - padY * 0.2),
    );
  }

  void _flyTo(double cx, double cy, double zoom, {String? presetId, bool? nature}) {
    _fromCx = _cx;
    _fromCy = _cy;
    _fromZ = _zoom;
    final clampedZ = zoom.clamp(_minZoom, _maxZoom);
    final (tcx, tcy) = _clampCenter(cx, cy, clampedZ);
    _toCx = tcx;
    _toCy = tcy;
    _toZ = clampedZ;
    if (presetId != null) _activePresetId = presetId;
    if (nature != null) _natureMode = nature;
    _flyCtl.forward(from: 0);
  }

  void _stepZoom(double factor) {
    _flyTo(_cx, _cy, _zoom * factor, presetId: '');
  }

  IdnPin? get _selectedPin {
    if (_selectedPinId != null) {
      for (final p in kIdnUnifiedPins) {
        if (p.id == _selectedPinId) return p;
      }
    }
    return kIdnUnifiedPins.first;
  }

  String get _lodBadge {
    if (_natureMode && _zoom < 3.6) return '火山海域';
    if (_zoom < 2.0) return 'L1 总览';
    if (_zoom < 3.6) return 'L2 省级';
    if (_zoom < 8.5) return 'L3 市县';
    return 'L4 超近';
  }

  void _handleScaleStart(ScaleStartDetails d) {
    _flyCtl.stop();
    _dragStartZoom = _zoom;
    _dragStartCx = _cx;
    _dragStartCy = _cy;
    _dragStartFocal = d.localFocalPoint;
  }

  void _handleScaleUpdate(ScaleUpdateDetails d, Size vp) {
    final bs = _baseScaleFor(vp);
    final nextZoom = (_dragStartZoom * d.scale).clamp(_minZoom, _maxZoom);
    // Keep world point under initial focal finger anchored under current focal finger
    final wx = _dragStartCx +
        (_dragStartFocal.dx - vp.width / 2) / (bs * _dragStartZoom * kIdnWorldAspect);
    final wy = _dragStartCy +
        (_dragStartFocal.dy - vp.height / 2) / (bs * _dragStartZoom);
    final rawCx = wx -
        (d.localFocalPoint.dx - vp.width / 2) / (bs * nextZoom * kIdnWorldAspect);
    final rawCy = wy -
        (d.localFocalPoint.dy - vp.height / 2) / (bs * nextZoom);
    final (cx, cy) = _clampCenter(rawCx, rawCy, nextZoom);
    setState(() {
      _zoom = nextZoom;
      _cx = cx;
      _cy = cy;
      if (_activePresetId.isNotEmpty) _activePresetId = '';
    });
  }

  void _handlePointerScroll(PointerSignalEvent e, Size vp) {
    if (e is! PointerScrollEvent) return;
    _flyCtl.stop();
    final factor = e.scrollDelta.dy > 0 ? 0.84 : 1.19;
    final nextZoom = (_zoom * factor).clamp(_minZoom, _maxZoom);
    final (wx, wy) = _screenToWorld(e.localPosition, vp);
    final bs = _baseScaleFor(vp);
    final rawCx = wx - (e.localPosition.dx - vp.width / 2) / (bs * nextZoom * kIdnWorldAspect);
    final rawCy = wy - (e.localPosition.dy - vp.height / 2) / (bs * nextZoom);
    final (cx, cy) = _clampCenter(rawCx, rawCy, nextZoom);
    setState(() {
      _zoom = nextZoom;
      _cx = cx;
      _cy = cy;
      _activePresetId = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final selected = _selectedPin;
    final selectedCard =
        selected != null ? widget.cardsById[selected.wordId] : null;

    final mapCanvas = LayoutBuilder(
      builder: (ctx, constraints) {
        final vp = Size(constraints.maxWidth, constraints.maxHeight);
        _lastViewport = vp;
        final bs = _baseScaleFor(vp);
        final oceanBg =
            isLight ? const Color(0xFFE7F0F4) : const Color(0xFF132129);

        final coreStack = Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: ColoredBox(color: oceanBg),
            ),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _UnifiedIndonesiaPainter(
                    cx: _cx,
                    cy: _cy,
                    zoom: _zoom,
                    baseScale: bs,
                    isLight: isLight,
                    selectedWordId: selected?.wordId,
                    natureMode: _natureMode,
                    k: context.k,
                  ),
                ),
              ),
            ),
            ..._buildScreenSpacePins(ctx, vp, selected),
            if (widget.interactive) ...[
              Positioned(
                left: 10,
                bottom: 10,
                child: IgnorePointer(child: _miniLegend(context, isLight)),
              ),
              Positioned(
                right: 10,
                bottom: 10,
                child: _zoomControls(context, isLight),
              ),
            ] else ...[
              Positioned(
                left: 8,
                top: 8,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: (isLight ? Colors.white : const Color(0xFF0F1E1A))
                          .withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$_lodBadge · 点击查看全图',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: context.k.deep,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

        if (!widget.interactive) return coreStack;

        return Listener(
          onPointerSignal: (e) => _handlePointerScroll(e, vp),
          child: GestureDetector(
            key: const ValueKey('atlas.unifiedMapGesture'),
            behavior: HitTestBehavior.translucent,
            onScaleStart: _handleScaleStart,
            onScaleUpdate: (d) => _handleScaleUpdate(d, vp),
            child: ClipRect(child: coreStack),
          ),
        );
      },
    );

    if (!widget.interactive) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: mapCanvas,
      );
    }

    return Column(
      children: [
        Material(
          color: context.k.surface,
          elevation: 0,
          child: _regionPresetStrip(context, isLight),
        ),
        Expanded(child: ClipRect(child: mapCanvas)),
        if (selected != null)
          _floatingBottomDock(context, selected, selectedCard),
      ],
    );
  }

  Widget _regionPresetStrip(BuildContext context, bool isLight) {
    final k = context.k;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: k.surface,
        border: Border(
          bottom: BorderSide(color: k.line.withValues(alpha: 0.6), width: 0.6),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        itemCount: kIdnRegionPresets.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (ctx, i) {
          final p = kIdnRegionPresets[i];
          final active = _activePresetId == p.id;
          return GestureDetector(
            key: ValueKey('atlas.preset-${p.id}'),
            onTap: () => _flyTo(
              p.centerX,
              p.centerY,
              p.zoom,
              presetId: p.id,
              nature: p.highlightNature,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 0),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? (p.highlightNature ? const Color(0xFFD97706) : kSpeakGreen)
                    : (isLight ? k.alt : k.nFaint2.withValues(alpha: 0.16)),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                p.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? Colors.white : k.nT1,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildScreenSpacePins(
    BuildContext context,
    Size vp,
    IdnPin? selected,
  ) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final candidates = <IdnPin>[];

    for (final p in kIdnUnifiedPins) {
      final isSel = selected?.id == p.id;
      if (!isSel) {
        if (_natureMode && _zoom < 3.6) {
          // Nature theme mode: showcase volcanoes, heritage, seas, straits, rivers + Jakarta anchor
          if (p.kind != IdnPinKind.volcano &&
              p.kind != IdnPinKind.sea &&
              p.kind != IdnPinKind.strait &&
              p.kind != IdnPinKind.river &&
              p.kind != IdnPinKind.heritage &&
              p.kind != IdnPinKind.capital) {
            continue;
          }
        } else {
          if (_zoom < p.minZoom || _zoom > p.maxZoom) continue;
        }
      }
      final sc = _worldToScreen(p.x, p.y, vp);
      if (sc.dx < -40 || sc.dx > vp.width + 40 || sc.dy < -30 || sc.dy > vp.height + 30) {
        continue;
      }
      candidates.add(p);
    }

    // Sort strictly by priority DESC; selected/studied pin ALWAYS wins!
    candidates.sort((a, b) {
      final pa = a.id == selected?.id ? 9999 : a.priority;
      final pb = b.id == selected?.id ? 9999 : b.priority;
      return pb.compareTo(pa);
    });

    final placedLabelRects = <Rect>[];
    final placedDotRects = <Rect>[];
    final dotRectById = <String, Rect>{};
    final acceptedPointIds = <String>{};
    final underLayer = <Widget>[]; // province watermarks & water labels
    final overLayer = <Widget>[];  // cities, capitals, volcanoes, islands

    bool collides(Rect r, List<Rect> existing) {
      for (final o in existing) {
        if (r.overlaps(o)) return true;
      }
      return false;
    }

    bool collidesAnyDot(Rect r, {String? exceptId}) {
      for (final e in dotRectById.entries) {
        if (e.key == exceptId) continue;
        if (r.overlaps(e.value)) return true;
      }
      return false;
    }

    double estimateWidth(String text, double fs, double letterSpacing) {
      var w = 0.0;
      for (final r in text.runes) {
        w += (r < 128 ? fs * 0.62 : fs * 1.02) + letterSpacing;
      }
      return w + 4.0;
    }

    // Pre-compute visible point-feature marker rects BEFORE placing any text labels
    // so water / island / province labels never collide with dots or volcano triangles!
    for (final p in candidates) {
      if (p.kind == IdnPinKind.province ||
          p.kind == IdnPinKind.island ||
          p.kind == IdnPinKind.sea ||
          p.kind == IdnPinKind.strait ||
          p.kind == IdnPinKind.river) {
        continue;
      }
      final isSel = selected?.id == p.id;
      final sc = _worldToScreen(p.x, p.y, vp);
      final dotSz = p.kind == IdnPinKind.capital
          ? (isSel ? 14.0 : 12.0)
          : p.kind == IdnPinKind.provCapital
              ? (isSel ? 11.0 : 9.0)
              : (p.kind == IdnPinKind.volcano || p.kind == IdnPinKind.heritage)
                  ? (isSel ? 11.5 : 9.2)
                  : (isSel ? 8.0 : 5.4);
      final dotRect = Rect.fromCenter(center: sc, width: dotSz + 3, height: dotSz + 3);
      if (!isSel && collides(dotRect, placedDotRects)) continue;
      placedDotRects.add(dotRect);
      dotRectById[p.id] = dotRect;
      acceptedPointIds.add(p.id);
    }

    for (final p in candidates) {
      final isSel = selected?.id == p.id;
      final sc = _worldToScreen(p.x, p.y, vp);

      if (p.kind == IdnPinKind.province) {
        final lbl = p.label.toUpperCase();
        final fs = (10.0 + (_zoom - 2.0) * 1.1).clamp(10.0, 14.5);
        final w = estimateWidth(lbl, fs, 1.5);
        const h = 18.0;
        final rect = Rect.fromCenter(center: sc, width: w, height: h);
        if (rect.left < 2 || rect.right > vp.width - 2 || rect.top < 2 || rect.bottom > vp.height - 2) {
          if (!isSel) continue;
        }
        if (!isSel &&
            (collides(rect.inflate(4), placedLabelRects) ||
                collidesAnyDot(rect.inflate(2)))) {
          continue;
        }
        placedLabelRects.add(rect);
        underLayer.add(
          Positioned(
            left: sc.dx - w / 2,
            top: sc.dy - h / 2,
            child: GestureDetector(
              key: ValueKey('atlas.pin-${p.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.interactive
                  ? () => setState(() {
                        _selectedPinId = p.id;
                        _cardExpanded = false;
                      })
                  : null,
              child: SizedBox(
                width: w,
                height: h,
                child: Center(
                  child: Text(
                    lbl,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: fs,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      color: isSel
                          ? (isLight ? kSpeakGreen : const Color(0xFF6EE7B7))
                          : (isLight ? const Color(0xFF1A473C) : Colors.white)
                              .withValues(alpha: isLight ? 0.25 : 0.28),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        continue;
      }

      if (p.kind == IdnPinKind.island) {
        final lbl = p.label;
        final isBig = _zoom < 2.2 && p.priority >= 86;
        final fs = isBig ? 11.0 : 9.2;
        final w = estimateWidth(lbl, fs, isBig ? 1.1 : 0.4);
        final h = fs * 1.3;
        final rect = Rect.fromCenter(center: sc, width: w, height: h);
        if (rect.left < 2 || rect.right > vp.width - 2 || rect.top < 2 || rect.bottom > vp.height - 2) {
          if (!isSel) continue;
        }
        if (!isSel &&
            (collides(rect.inflate(3), placedLabelRects) ||
                collidesAnyDot(rect.inflate(2)))) {
          continue;
        }
        placedLabelRects.add(rect);
        underLayer.add(
          Positioned(
            left: sc.dx - w / 2,
            top: sc.dy - h / 2,
            child: GestureDetector(
              key: ValueKey('atlas.pin-${p.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.interactive
                  ? () => setState(() {
                        _selectedPinId = p.id;
                        _cardExpanded = false;
                      })
                  : null,
              child: SizedBox(
                width: w,
                height: h,
                child: Center(
                  child: Text(
                    isBig ? lbl.toUpperCase() : lbl,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: fs,
                      fontStyle: isBig ? FontStyle.normal : FontStyle.italic,
                      fontWeight: isSel
                          ? FontWeight.w800
                          : (isBig ? FontWeight.w700 : FontWeight.w600),
                      letterSpacing: isBig ? 1.1 : 0.4,
                      color: isSel
                          ? kSpeakGreen
                          : (isLight
                              ? const Color(0xFF1F4E42).withValues(alpha: isBig ? 0.72 : 0.80)
                              : const Color(0xFFB5E3D3).withValues(alpha: 0.85)),
                      shadows: [
                        Shadow(
                          color: (isLight ? Colors.white : const Color(0xFF0E1D19))
                              .withValues(alpha: 0.88),
                          blurRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        continue;
      }

      // 3 distinct cartographic water tiers: sea (wide uppercase), strait (italic channel), river (compact + blue dot)
      if (p.kind == IdnPinKind.sea ||
          p.kind == IdnPinKind.strait ||
          p.kind == IdnPinKind.river) {
        final isSea = p.kind == IdnPinKind.sea;
        final isRiver = p.kind == IdnPinKind.river;
        final lbl = isSea ? p.label.toUpperCase() : p.label;
        final fs = isSea ? 9.2 : (isRiver ? 7.8 : 8.2);
        final ls = isSea ? 1.8 : (isRiver ? 0.15 : 0.45);
        final w = estimateWidth(lbl, fs, ls) + (isRiver ? 10 : 4);
        const h = 15.0;
        final cx = sc.dx.clamp(w / 2 + 4, vp.width - w / 2 - 4);
        final cy = sc.dy.clamp(h / 2 + 4, vp.height - h / 2 - 4);
        final rect = Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
        if (!isSel &&
            (collides(rect.inflate(3), placedLabelRects) ||
                collidesAnyDot(rect.inflate(2)))) {
          continue;
        }
        placedLabelRects.add(rect);
        final seaLight = const Color(0xFF4B7D94).withValues(alpha: isSel ? 0.96 : 0.56);
        final straitLight = const Color(0xFF396C85).withValues(alpha: isSel ? 0.96 : 0.72);
        final riverLight = const Color(0xFF285F78).withValues(alpha: isSel ? 0.98 : 0.84);
        final fgColor = isSel
            ? kSpeakGreen
            : isLight
                ? (isSea ? seaLight : (isRiver ? riverLight : straitLight))
                : (isSea
                    ? const Color(0xFF88C2DB).withValues(alpha: 0.58)
                    : const Color(0xFF7EC0DC).withValues(alpha: 0.84));
        underLayer.add(
          Positioned(
            left: cx - w / 2,
            top: cy - h / 2,
            child: GestureDetector(
              key: ValueKey('atlas.pin-${p.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.interactive
                  ? () => setState(() {
                        _selectedPinId = p.id;
                        _cardExpanded = false;
                      })
                  : null,
              child: SizedBox(
                width: w,
                height: h,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isRiver) ...[
                      Container(
                        width: 4.0,
                        height: 4.0,
                        decoration: BoxDecoration(
                          color: isSel ? kSpeakGreen : const Color(0xFF4E91AF),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                    ],
                    Flexible(
                      child: Text(
                        lbl,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: TextStyle(
                          fontSize: isSel ? fs + 0.6 : fs,
                          fontStyle: isSea ? FontStyle.normal : FontStyle.italic,
                          fontWeight: isSel
                              ? FontWeight.w800
                              : (isSea ? FontWeight.w600 : FontWeight.w500),
                          letterSpacing: ls,
                          color: fgColor,
                          shadows: isSea
                              ? null
                              : [
                                  Shadow(
                                    color: (isRiver
                                            ? (isLight
                                                ? const Color(0xFFE0F0E8)
                                                : const Color(0xFF19322D))
                                            : (isLight
                                                ? const Color(0xFFE7F0F4)
                                                : const Color(0xFF132129)))
                                        .withValues(alpha: 0.90),
                                    blurRadius: 2.5,
                                  ),
                                ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        continue;
      }

      // Point features: capital / provCapital / city / volcano / heritage
      final isCap = p.kind == IdnPinKind.capital;
      final isProvCap = p.kind == IdnPinKind.provCapital;
      final isVolc = p.kind == IdnPinKind.volcano;
      final isHerit = p.kind == IdnPinKind.heritage;
      final dotSz = isCap
          ? (isSel ? 14.0 : 12.0)
          : isProvCap
              ? (isSel ? 11.0 : 9.0)
              : (isVolc || isHerit)
                  ? (isSel ? 11.5 : 9.2)
                  : (isSel ? 8.0 : 5.4);
      if (!isSel && !acceptedPointIds.contains(p.id)) continue;

      final dotColor = isCap
          ? const Color(0xFFDC2626)
          : isProvCap
              ? kSpeakGreen
              : isVolc
                  ? const Color(0xFFD97706)
                  : isHerit
                      ? const Color(0xFF7C3AED)
                      : const Color(0xFF475569);

      final Widget marker = (isVolc || isHerit)
          ? CustomPaint(
              size: Size(dotSz, dotSz * 0.88),
              painter: _MarkerShapePainter(
                fill: dotColor,
                stroke: Colors.white,
                diamond: isHerit,
                strokeWidth: isSel ? 1.5 : 0.9,
              ),
            )
          : (isCap || isProvCap)
              ? Container(
                  width: dotSz,
                  height: dotSz,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.95),
                    border: Border.all(
                      color: dotColor,
                      width: isSel ? 2.0 : (isCap ? 1.5 : 1.25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: dotColor.withValues(alpha: isSel ? 0.50 : 0.22),
                        blurRadius: isSel ? 7 : 2.5,
                      ),
                    ],
                  ),
                  child: Container(
                    width: isCap ? 4.8 : 3.8,
                    height: isCap ? 4.8 : 3.8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : Container(
                  width: dotSz,
                  height: dotSz,
                  decoration: BoxDecoration(
                    color: isSel ? kSpeakGreen : dotColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 0.95),
                  ),
                );

      overLayer.add(
        Positioned(
          left: sc.dx - 11,
          top: sc.dy - 11,
          child: GestureDetector(
            key: ValueKey('atlas.pin-${p.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.interactive
                ? () => setState(() {
                      _selectedPinId = p.id;
                      _cardExpanded = false;
                    })
                : null,
            child: SizedBox(width: 22, height: 22, child: Center(child: marker)),
          ),
        ),
      );

      // Try 4 smart label anchor spots (top -> right -> bottom -> left) to maximize crisp readable labels with ZERO overlap!
      final fs = isCap
          ? 10.8
          : isProvCap
              ? 9.4
              : (isVolc || isHerit)
                  ? 8.2
                  : 8.2;
      final lw = estimateWidth(p.label, fs, isCap ? 0.2 : 0.1);
      final lh = fs * 1.3;
      final gap = dotSz / 2 + 2.5;
      final spotCandidates = <Offset>[
        Offset(sc.dx, sc.dy - gap - lh / 2),                  // top
        Offset(sc.dx + gap + lw / 2, sc.dy),                  // right
        Offset(sc.dx, sc.dy + gap + lh / 2),                  // bottom
        Offset(sc.dx - gap - lw / 2, sc.dy),                  // left
      ];
      Rect? chosen;
      for (final c in spotCandidates) {
        final r = Rect.fromCenter(center: c, width: lw, height: lh);
        if (r.left < 2 || r.right > vp.width - 2 || r.top < 2 || r.bottom > vp.height - 2) {
          continue;
        }
        if (isSel ||
            (!collides(r.inflate(1.5), placedLabelRects) &&
                !collidesAnyDot(r.inflate(1.0), exceptId: p.id))) {
          chosen = r;
          break;
        }
      }
      if (chosen == null && isSel) {
        chosen = Rect.fromCenter(
          center: Offset(
            sc.dx.clamp(lw / 2 + 4, vp.width - lw / 2 - 4),
            (sc.dy - gap - lh / 2).clamp(lh / 2 + 4, vp.height - lh / 2 - 4),
          ),
          width: lw,
          height: lh,
        );
      }
      if (chosen != null) {
        placedLabelRects.add(chosen);
        final halo = (isLight ? Colors.white : const Color(0xFF0E1D19))
            .withValues(alpha: 0.94);
        final textColor = isSel
            ? (isCap ? const Color(0xFFDC2626) : kSpeakGreen)
            : isCap
                ? (isLight ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5))
                : isProvCap
                    ? (isLight ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9))
                    : isVolc
                        ? (isLight ? const Color(0xFF92400E) : const Color(0xFFFCD34D))
                        : isHerit
                            ? (isLight ? const Color(0xFF5B21B6) : const Color(0xFFC4B5FD))
                            : (isLight ? const Color(0xFF475569) : const Color(0xFF94A3B8));
        overLayer.add(
          Positioned(
            left: chosen.left,
            top: chosen.top,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.interactive
                  ? () => setState(() {
                        _selectedPinId = p.id;
                        _cardExpanded = false;
                      })
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                child: Text(
                  p.label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: isSel ? fs + 0.6 : fs,
                    fontWeight: isSel
                        ? FontWeight.w800
                        : (isCap
                            ? FontWeight.w800
                            : (isProvCap ? FontWeight.w700 : FontWeight.w500)),
                    fontStyle: (isVolc || isHerit) ? FontStyle.italic : FontStyle.normal,
                    color: textColor,
                    shadows: [
                      Shadow(color: halo, blurRadius: 3.2),
                      Shadow(color: halo, blurRadius: 3.2),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    return [...underLayer, ...overLayer];
  }

  Widget _miniLegend(BuildContext context, bool isLight) {
    final bg = (isLight ? Colors.white : const Color(0xFF10201C))
        .withValues(alpha: 0.88);
    final fg = context.k.nT2;
    Widget dot(Color c, {bool ring = false, double sz = 7}) => Container(
          width: sz,
          height: sz,
          alignment: Alignment.center,
          decoration: ring
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: c, width: 1.2),
                )
              : BoxDecoration(shape: BoxShape.circle, color: c),
          child: ring
              ? Container(
                  width: sz * 0.42,
                  height: sz * 0.42,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                )
              : null,
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.k.line.withValues(alpha: 0.6), width: 0.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: kSpeakGreen.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              _lodBadge,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: kSpeakGreen,
              ),
            ),
          ),
          const SizedBox(width: 7),
          dot(const Color(0xFFDC2626), ring: true, sz: 9),
          const SizedBox(width: 3),
          Text('首都', style: TextStyle(fontSize: 9.5, color: fg)),
          if (_zoom >= 1.8 || _natureMode) ...[
            const SizedBox(width: 6),
            dot(kSpeakGreen, ring: true, sz: 8),
            const SizedBox(width: 3),
            Text('省会', style: TextStyle(fontSize: 9.5, color: fg)),
          ],
          if (_zoom >= 3.6) ...[
            const SizedBox(width: 6),
            dot(const Color(0xFF475569), sz: 5),
            const SizedBox(width: 3),
            Text('市县', style: TextStyle(fontSize: 9.5, color: fg)),
          ],
          if (_zoom >= 2.8 || _natureMode) ...[
            const SizedBox(width: 6),
            const CustomPaint(
              size: Size(7, 6.5),
              painter: _MarkerShapePainter(
                fill: Color(0xFFD97706),
                stroke: Colors.white,
              ),
            ),
            const SizedBox(width: 3),
            Text('火山', style: TextStyle(fontSize: 9.5, color: fg)),
          ],
        ],
      ),
    );
  }

  Widget _zoomControls(BuildContext context, bool isLight) {
    final bg = (isLight ? Colors.white : const Color(0xFF152823))
        .withValues(alpha: 0.94);
    final line = context.k.line.withValues(alpha: 0.7);
    Widget btn(IconData icon, String keyStr, VoidCallback onTap, {String? tip}) =>
        InkWell(
          key: ValueKey(keyStr),
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Tooltip(
            message: tip ?? '',
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(icon, size: 18, color: context.k.nT1),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line, width: 0.7),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.add_rounded, 'atlas.zoomIn', () => _stepZoom(1.55), tip: '放大'),
          Container(width: 22, height: 0.6, color: line),
          btn(Icons.remove_rounded, 'atlas.zoomOut', () => _stepZoom(0.65), tip: '缩小'),
          Container(width: 22, height: 0.6, color: line),
          btn(Icons.public_rounded, 'atlas.zoomReset', () {
            _flyTo(0.5, 0.5, 1.0, presetId: 'all', nature: false);
          }, tip: '回到总览'),
        ],
      ),
    );
  }

  Widget _floatingBottomDock(
    BuildContext context,
    IdnPin pin,
    WordCard? card,
  ) {
    final k = context.k;
    final planned = card != null && widget.plannedIds.contains(card.id);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final badgeColor = pin.kind == IdnPinKind.capital
        ? const Color(0xFFDC2626)
        : pin.kind == IdnPinKind.volcano
            ? const Color(0xFFD97706)
            : (pin.kind == IdnPinKind.sea ||
                    pin.kind == IdnPinKind.strait ||
                    pin.kind == IdnPinKind.river)
                ? const Color(0xFF285F78)
                : pin.kind == IdnPinKind.heritage
                    ? const Color(0xFF7C3AED)
                    : k.deep;

    return Material(
      key: const ValueKey('atlas.floatingBottomCard'),
      color: k.surface,
      elevation: isLight ? 8 : 0,
      shadowColor: Colors.black.withValues(alpha: 0.14),
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: k.line, width: 0.7)),
        ),
        padding: EdgeInsets.fromLTRB(
          14,
          9,
          12,
          MediaQuery.paddingOf(context).bottom + 9,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                pin.badge,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _cardExpanded = !_cardExpanded),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      card?.word ?? pin.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: k.text,
                      ),
                    ),
                    Text(
                      card?.zh ?? pin.wordId,
                      maxLines: _cardExpanded ? 4 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: k.nT2, height: 1.3),
                    ),
                  ],
                ),
              ),
            ),
            if (card != null) ...[
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                tooltip: '朗读',
                icon: Icon(Icons.volume_up_rounded, size: 20, color: kSpeakGreen),
                onPressed: () {
                  final audio = card.audioArdi ?? card.audioHuman;
                  unawaited(
                    AudioService.instance.playCard(
                      audio: audio,
                      parts: card.audioParts,
                      word: card.word,
                    ),
                  );
                },
              ),
              if (widget.onTogglePlan != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  padding: EdgeInsets.zero,
                  tooltip: planned ? '已在学习计划中' : '加入学习计划',
                  icon: Icon(
                    planned ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                    size: 20,
                    color: planned ? kSpeakGreen : k.deep,
                  ),
                  onPressed: planned ? null : () => widget.onTogglePlan!(card),
                ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(42, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () {
                  if (widget.onOpenDetail != null) {
                    widget.onOpenDetail!(card);
                  } else {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => WordDetailScreen(cardId: card.id),
                      ),
                    );
                  }
                },
                child: const Text(
                  '详情',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
            // Locate button: gently fly straight to this selected pin!
            if (_lastViewport != Size.zero)
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                padding: EdgeInsets.zero,
                tooltip: '定位到此处',
                icon: Icon(Icons.center_focus_strong_rounded, size: 17, color: k.nT2),
                onPressed: () => _flyTo(pin.x, pin.y, pin.focusZoom, presetId: ''),
              ),
          ],
        ),
      ),
    );
  }
}

class _UnifiedIndonesiaPainter extends CustomPainter {
  const _UnifiedIndonesiaPainter({
    required this.cx,
    required this.cy,
    required this.zoom,
    required this.baseScale,
    required this.isLight,
    required this.selectedWordId,
    required this.natureMode,
    required this.k,
  });

  final double cx;
  final double cy;
  final double zoom;
  final double baseScale;
  final bool isLight;
  final String? selectedWordId;
  final bool natureMode;
  final KColors k;

  Offset _toScreen(double nx, double ny, Size size) {
    return Offset(
      size.width / 2 + (nx - cx) * baseScale * zoom * kIdnWorldAspect,
      size.height / 2 + (ny - cy) * baseScale * zoom,
    );
  }

  Path _buildPolyPath(Size size, List<List<double>> rings) {
    final path = Path();
    for (final ring in rings) {
      if (ring.length < 6) continue;
      final p0 = _toScreen(ring[0], ring[1], size);
      path.moveTo(p0.dx, p0.dy);
      for (var i = 2; i < ring.length; i += 2) {
        final pi = _toScreen(ring[i], ring[i + 1], size);
        path.lineTo(pi.dx, pi.dy);
      }
      path.close();
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Hard clip at canvas level so CanvasKit never bleeds zoomed polygons over the top toolbar!
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // 1. Subtle equator line
    final eqY = _toScreen(0.5, kIdnEquatorY, size).dy;
    if (eqY >= 0 && eqY <= size.height) {
      final eqPaint = Paint()
        ..color = (isLight ? const Color(0xFF6B93A6) : const Color(0xFF456678))
            .withValues(alpha: 0.35)
        ..strokeWidth = 0.8;
      for (var x = 0.0; x < size.width; x += 9.0) {
        canvas.drawLine(
          Offset(x, eqY),
          Offset((x + 5.0).clamp(0.0, size.width), eqY),
          eqPaint,
        );
      }
    }

    // 2. Borderless neighbor landmasses (draw each ring independently so overlaps NEVER punch white holes!)
    final nbrFill = Paint()
      ..isAntiAlias = true
      ..color = isLight ? const Color(0xFFDEE4E7) : const Color(0xFF233037);
    for (final ring in kIdnNeighborsBg) {
      if (ring.length < 6) continue;
      final rp = Path();
      final p0 = _toScreen(ring[0], ring[1], size);
      rp.moveTo(p0.dx, p0.dy);
      for (var i = 2; i < ring.length; i += 2) {
        final pi = _toScreen(ring[i], ring[i + 1], size);
        rp.lineTo(pi.dx, pi.dy);
      }
      rp.close();
      canvas.drawPath(rp, nbrFill);
    }

    // 3. Indonesian 38 provinces (L1: clean uniform sage; L2+: smooth crossfade to 4 harmonious tints!)
    final l2Alpha = ((zoom - 1.75) / 0.65).clamp(0.0, 1.0);
    final uniformLand = isLight ? const Color(0xFFD3E8DD) : const Color(0xFF203D37);
    const lightTints = <Color>[
      Color(0xFFD6EBE0),
      Color(0xFFE8F4ED),
      Color(0xFFC9E3D7),
      Color(0xFFF3EBDF), // DKI Jakarta / DIY warm enclave tint
    ];
    const darkTints = <Color>[
      Color(0xFF1E3B35),
      Color(0xFF264740),
      Color(0xFF19322D),
      Color(0xFF3D362E),
    ];
    final palette = isLight ? lightTints : darkTints;

    final coastStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = zoom >= 3.0 ? 0.95 : 0.75
      ..strokeJoin = StrokeJoin.round
      ..color = isLight
          ? const Color(0xFF4F8273).withValues(alpha: 0.72)
          : const Color(0xFF5FA390).withValues(alpha: 0.72);

    for (final prov in kIdnProvinces38) {
      final path = _buildPolyPath(size, prov.rings);
      final isSel = selectedWordId != null &&
          (prov.wordId == selectedWordId ||
              (selectedWordId == 'jakarta' && prov.wordId == 'dki jakarta'));
      final baseFill = Color.lerp(
        uniformLand,
        palette[prov.tint.clamp(0, palette.length - 1)],
        l2Alpha,
      )!;
      canvas.drawPath(
        path,
        Paint()
          ..color = isSel
              ? (isLight ? const Color(0xFFAFDBC6) : const Color(0xFF2F6F5C))
              : baseFill,
      );
      canvas.drawPath(path, coastStroke);
    }

    // 3.5. Real Natural Earth 10m river centerlines (subtle hydrological blue)
    final riverAlpha = natureMode
        ? 0.85
        : ((zoom - 1.9) / 0.8).clamp(0.0, 0.78);
    if (riverAlpha > 0.05) {
      final riverPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (zoom >= 4.0 ? 1.4 : 1.05)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = (isLight ? const Color(0xFF6FAAC4) : const Color(0xFF4F8CA8))
            .withValues(alpha: riverAlpha);
      for (final line in kIdnRivers) {
        if (line.length < 4) continue;
        final rp = Path();
        final r0 = _toScreen(line[0], line[1], size);
        rp.moveTo(r0.dx, r0.dy);
        for (var i = 2; i < line.length; i += 2) {
          final ri = _toScreen(line[i], line[i + 1], size);
          rp.lineTo(ri.dx, ri.dy);
        }
        canvas.drawPath(rp, riverPaint);
      }
    }

    // 4. Real 38-province interior dashed borders (fade in smoothly at L2+ — ZERO spiderweb at L1!)
    if (l2Alpha > 0.05) {
      final casingPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = (isLight ? Colors.white : const Color(0xFF0E1B18))
            .withValues(alpha: (isLight ? 0.50 : 0.32) * l2Alpha);
      final dashPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..strokeCap = StrokeCap.round
        ..color = (isLight ? const Color(0xFF41665B) : const Color(0xFF81B9A7))
            .withValues(alpha: 0.76 * l2Alpha);
      for (final line in kIdnInteriorBorders38) {
        if (line.length < 4) continue;
        final p = Path();
        final p0 = _toScreen(line[0], line[1], size);
        p.moveTo(p0.dx, p0.dy);
        for (var i = 2; i < line.length; i += 2) {
          final pi = _toScreen(line[i], line[i + 1], size);
          p.lineTo(pi.dx, pi.dy);
        }
        canvas.drawPath(p, casingPaint);
        for (final PathMetric pm in p.computeMetrics()) {
          var dist = 0.0;
          const dashLen = 3.8;
          const gapLen = 2.6;
          while (dist < pm.length) {
            final end = (dist + dashLen).clamp(0.0, pm.length);
            canvas.drawPath(pm.extractPath(dist, end), dashPaint);
            dist += dashLen + gapLen;
          }
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _UnifiedIndonesiaPainter oldDelegate) =>
      oldDelegate.cx != cx ||
      oldDelegate.cy != cy ||
      oldDelegate.zoom != zoom ||
      oldDelegate.baseScale != baseScale ||
      oldDelegate.isLight != isLight ||
      oldDelegate.selectedWordId != selectedWordId ||
      oldDelegate.natureMode != natureMode;
}

class _MarkerShapePainter extends CustomPainter {
  const _MarkerShapePainter({
    required this.fill,
    required this.stroke,
    this.diamond = false,
    this.strokeWidth = 0.9,
  });

  final Color fill;
  final Color stroke;
  final bool diamond;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final path = diamond
        ? (Path()
          ..moveTo(size.width / 2, 0)
          ..lineTo(size.width, size.height / 2)
          ..lineTo(size.width / 2, size.height)
          ..lineTo(0, size.height / 2)
          ..close())
        : (Path()
          ..moveTo(size.width / 2, 0)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close());
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..color = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _MarkerShapePainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.stroke != stroke ||
      oldDelegate.diamond != diamond ||
      oldDelegate.strokeWidth != strokeWidth;
}
