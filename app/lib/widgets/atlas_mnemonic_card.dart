library;

import 'package:flutter/material.dart';

import '../atlas/color_atlas.dart' show colorSwatchForWord;
import '../atlas/scene_atlas.dart';
import '../theme/k_colors.dart';
import 'scene_atlas_view.dart';
import 'speak_button.dart' show kSpeakGreen;

/// 助记区「图解助记」内嵌预览（零复制图片、不改写 `mn` 文本字段）：
/// - 未绑定图解时返回 `SizedBox.shrink()`（零开销、零假按钮）；
/// - 真实 PNG 插画：直接在学习卡背面渲染**该词局部特写图**（不用多点一步就能看见图像），
///   点图才展开完整互动图解；
/// - 颜色词：直接渲染真实色块；
/// - 其他实用矢量/交互图解（亲属/方位/时钟/数字/群岛总图）：渲染紧凑定位卡片。
class AtlasMnemonicBanner extends StatefulWidget {
  const AtlasMnemonicBanner({
    super.key,
    required this.wordId,
    this.atlases,
    this.onTapRef,
  });

  final String wordId;

  /// 测试注入用；生产为 null，默认读 [SceneAtlasRegistry.kSceneAtlases]。
  final List<SceneAtlas>? atlases;

  /// 可选自定义跳转（测试用）；生产默认打开 [SceneAtlasScreen]。
  final ValueChanged<AtlasRef>? onTapRef;

  @override
  State<AtlasMnemonicBanner> createState() => _AtlasMnemonicBannerState();
}

class _AtlasMnemonicBannerState extends State<AtlasMnemonicBanner> {
  String? _prefetchedAsset;

  void _schedulePrefetch() {
    final refs = SceneAtlasRegistry.lookupAtlasRefs(
      widget.wordId,
      atlases: widget.atlases,
    );
    if (refs.isEmpty) return;
    final asset = refs.first.view.assetPath;
    if (asset == null || asset.isEmpty || asset == _prefetchedAsset) return;
    _prefetchedAsset = asset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      precacheImage(
        AssetImage(asset),
        context,
        onError: (_, __) {},
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedulePrefetch();
  }

  @override
  void didUpdateWidget(covariant AtlasMnemonicBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wordId != widget.wordId ||
        oldWidget.atlases != widget.atlases) {
      _prefetchedAsset = null;
      _schedulePrefetch();
    }
  }

  static bool _isSpriteGridAtlas(String atlasId) {
    return atlasId == 'id_spices' ||
        atlasId == 'id_cooking' ||
        atlasId == 'id_culture' ||
        atlasId == 'id_street' ||
        atlasId == 'id_food' ||
        atlasId == 'id_produce' ||
        atlasId == 'id_clothes' ||
        atlasId == 'id_emotion' ||
        atlasId == 'id_stationery' ||
        atlasId == 'id_transport';
  }

  /// 计算局部特写裁切中心 `(cx, cy)` 与缩放倍数 `(zoom)`，保证直接聚焦到实物本身。
  static ({double cx, double cy, double zoom, bool showDot}) _focusFor(
    AtlasRef ref,
  ) {
    final p = ref.pin;
    if (_isSpriteGridAtlas(ref.atlas.id)) {
      // 2×4 易混陈列图：标签在顶部/底部边缘，实物居中落在 y≈0.36 / y≈0.64。
      final cy = p.y < 0.28
          ? 0.36
          : (p.y > 0.72 ? 0.64 : p.y.clamp(0.28, 0.72));
      return (cx: p.x.clamp(0.10, 0.90), cy: cy, zoom: 2.9, showDot: false);
    }
    // 室内剖面 / 人体图：标注点直接落在目标位置上。
    return (
      cx: p.x.clamp(0.14, 0.86),
      cy: p.y.clamp(0.14, 0.86),
      zoom: 2.1,
      showDot: true,
    );
  }

  Widget _buildCroppedThumb(BuildContext context, AtlasRef ref) {
    final asset = ref.view.assetPath!;
    final f = _focusFor(ref);
    final ar = ref.view.aspectRatio > 0 ? ref.view.aspectRatio : 1.0;
    const double boxW = 104;
    const double boxH = 84;
    final imgW = boxW * f.zoom;
    final imgH = imgW / ar;

    final left = (boxW / 2 - f.cx * imgW).clamp(boxW - imgW, 0.0);
    final top = imgH >= boxH
        ? (boxH / 2 - f.cy * imgH).clamp(boxH - imgH, 0.0)
        : (boxH - imgH) / 2;

    final dotX = left + f.cx * imgW;
    final dotY = top + f.cy * imgH;

    return Container(
      width: boxW,
      height: boxH,
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? context.k.surface
            : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: kSpeakGreen.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: imgW,
            height: imgH,
            child: Image.asset(
              asset,
              fit: BoxFit.fill,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 22,
                  color: context.k.nFaint2,
                ),
              ),
            ),
          ),
          if (f.showDot)
            Positioned(
              left: dotX - 5,
              top: dotY - 5,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: kSpeakGreen,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.6),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSwatchThumb(BuildContext context, Color color, bool metallic) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final lum = color.computeLuminance();
    final crispBorder = (isLight && lum > 0.72) || (!isLight && lum < 0.08);
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: metallic ? null : color,
        gradient: metallic
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(color, Colors.white, 0.42)!,
                  color,
                  Color.lerp(color, Colors.black, 0.16)!,
                ],
              )
            : null,
        border: Border.all(
          color: crispBorder
              ? context.k.line
              : Colors.black.withValues(alpha: isLight ? 0.08 : 0.22),
          width: crispBorder ? 1.1 : 0.7,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final refs = SceneAtlasRegistry.lookupAtlasRefs(
      widget.wordId,
      atlases: widget.atlases,
    );
    if (refs.isEmpty) return const SizedBox.shrink();
    final ref = refs.first;
    final asset = ref.view.assetPath;
    final hasAsset = asset != null && asset.isNotEmpty;
    final swatch = ref.atlas.id == 'id_color_swatches'
        ? colorSwatchForWord(ref.pin.wordId)
        : null;
    final k = context.k;

    final note = ref.pin.wordId != widget.wordId
        ? '对应 ${ref.pin.displayName ?? ref.pin.wordId}'
        : (ref.pin.shortLabel ?? '');

    void openFull() {
      if (widget.onTapRef != null) {
        widget.onTapRef!(ref);
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SceneAtlasScreen(
            atlas: ref.atlas,
            initialWordId: ref.pin.wordId,
          ),
        ),
      );
    }

    if (hasAsset || swatch != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: InkWell(
          key: ValueKey('atlas.mnemonic-${widget.wordId}'),
          borderRadius: BorderRadius.circular(12),
          onTap: openFull,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: k.tint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: kSpeakGreen.withValues(alpha: 0.25),
                width: 0.75,
              ),
            ),
            child: Row(
              children: [
                if (hasAsset)
                  _buildCroppedThumb(context, ref)
                else
                  _buildSwatchThumb(context, swatch!.color, swatch.metallic),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${ref.atlas.title} · ${ref.view.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: k.deep,
                        ),
                      ),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: k.text,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.zoom_in_rounded,
                              size: 13.5, color: kSpeakGreen),
                          const SizedBox(width: 3),
                          Text(
                            '点图看全图对比',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: kSpeakGreen,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 纯矢量/交互图解（亲属/方位/时钟/数字/群岛总图）：紧凑卡片直接展示定位要点，点开交互大图。
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        key: ValueKey('atlas.mnemonic-${widget.wordId}'),
        borderRadius: BorderRadius.circular(10),
        onTap: openFull,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: k.tint,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: kSpeakGreen.withValues(alpha: 0.25),
              width: 0.7,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.explore_outlined, size: 15, color: kSpeakGreen),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ref.pin.wordId != widget.wordId
                      ? '${ref.atlas.title} · ${ref.view.label} · $note'
                      : ref.pin.kind == AtlasPinKind.numbered
                          ? '${ref.atlas.title} · ${ref.view.label} #${ref.pinNumber}'
                          : '${ref.atlas.title} · ${ref.view.label} · ${ref.pin.kindLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: k.deep,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, size: 16, color: kSpeakGreen),
            ],
          ),
        ),
      ),
    );
  }
}
