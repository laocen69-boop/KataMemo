library;

import 'package:flutter/material.dart';

import '../atlas/scene_atlas.dart';
import '../theme/k_colors.dart';
import 'scene_atlas_view.dart';
import 'speak_button.dart' show kSpeakGreen;

/// 助记区「图解定位」轻量联动条（零复制图片、不改写 `mn` 文本字段）：
/// - 当该词条未绑定任何已上线图解时返回 `SizedBox.shrink()`（零开销、零假按钮）；
/// - 绑定后展示紧凑胶囊条，并在后台静默预解码对应视角底图，点击即刻直达对应标点。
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

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        key: ValueKey('atlas.mnemonic-${widget.wordId}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () {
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
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: context.k.tint,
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
                      ? '图解定位 · ${ref.atlas.title}（${ref.view.label} · 对应 ${ref.pin.displayName ?? ref.pin.wordId}）'
                      : ref.pin.kind == AtlasPinKind.numbered
                          ? '图解定位 · ${ref.atlas.title}（${ref.view.label} #${ref.pinNumber}）'
                          : '图解定位 · ${ref.atlas.title}（${ref.view.label} · ${ref.pin.kindLabel}）',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.k.deep,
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
