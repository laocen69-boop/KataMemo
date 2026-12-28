library;

import 'package:flutter/material.dart';

import '../atlas/scene_atlas.dart';
import '../theme/k_colors.dart';
import 'scene_atlas_view.dart';
import 'speak_button.dart' show kSpeakGreen;
import 'unified_indonesia_map.dart';

/// 助记区「完整图解对照」内嵌组件（零复制图片、不改写 `mn` 文本字段）：
/// - 未绑定图解时返回 `SizedBox.shrink()`；
/// - 绑定后**直接在学习卡 / 词条详情的「助记」区渲染该词所在视角的完整对照图**
///   （无论 PNG 插画、色卡墙、家谱树、罗盘或群岛总图），并高亮当前正在学习的单词；
/// - 轻点整张图才打开支持双指缩放、切换视角与点查其他词的完整图解页；
/// - `customBuilder` 交互小工具（时钟/日期/数字拼读）保持紧凑一行跳转条。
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

  @override
  Widget build(BuildContext context) {
    final refs = SceneAtlasRegistry.lookupAtlasRefs(
      widget.wordId,
      atlases: widget.atlases,
    );
    if (refs.isEmpty) return const SizedBox.shrink();
    final ref = refs.first;
    final k = context.k;

    final headerText = ref.pin.wordId != widget.wordId
        ? '${ref.atlas.title} · ${ref.view.label} · 对应 ${ref.pin.displayName ?? ref.pin.wordId}'
        : ref.pin.kind == AtlasPinKind.numbered
            ? '${ref.atlas.title} · ${ref.view.label} #${ref.pinNumber}'
            : '${ref.atlas.title} · ${ref.view.label} · ${ref.pin.kindLabel}';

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

    final showFullCanvas = ref.view.customBuilder == null;
    final isUnifiedMap = ref.atlas.id == 'id_unified_map';

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        key: ValueKey('atlas.mnemonic-${widget.wordId}'),
        borderRadius: BorderRadius.circular(12),
        onTap: openFull,
        child: Container(
          padding: EdgeInsets.all(showFullCanvas ? 8 : 9),
          decoration: BoxDecoration(
            color: k.tint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: kSpeakGreen.withValues(alpha: 0.25),
              width: 0.75,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.explore_outlined, size: 15, color: kSpeakGreen),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      headerText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: k.deep,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    showFullCanvas ? '全屏互动' : '打开互动',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: kSpeakGreen,
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 15, color: kSpeakGreen),
                ],
              ),
              if (showFullCanvas) ...[
                const SizedBox(height: 6),
                if (isUnifiedMap)
                  IgnorePointer(
                    child: AspectRatio(
                      aspectRatio: 1.6,
                      child: UnifiedIndonesiaMap(
                        cardsById: const {},
                        initialWordId: ref.pin.wordId,
                        interactive: false,
                      ),
                    ),
                  )
                else
                  SceneAtlasView(
                    atlas: ref.atlas,
                    cardsById: const {},
                    initialWordId: ref.pin.wordId,
                    previewOnly: true,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
