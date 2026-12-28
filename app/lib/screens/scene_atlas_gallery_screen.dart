library;

import 'package:flutter/material.dart';

import '../atlas/scene_atlas.dart';
import '../theme/k_colors.dart';
import '../widgets/scene_atlas_view.dart';

/// 知识库顶层「场景图解总览」页面：集中展示全部已上线可视化词图，
/// 避免用户必须深入多层主题词库才能发现图解入口。
class SceneAtlasGalleryScreen extends StatefulWidget {
  const SceneAtlasGalleryScreen({super.key});

  @override
  State<SceneAtlasGalleryScreen> createState() =>
      _SceneAtlasGalleryScreenState();
}

enum _AtlasCat {
  all('全部'),
  geo('地理'),
  life('生活'),
  food('饮食'),
  culture('文化'),
  core('基础');

  final String label;
  const _AtlasCat(this.label);
}

class _SceneAtlasGalleryScreenState extends State<SceneAtlasGalleryScreen> {
  _AtlasCat _cat = _AtlasCat.all;

  static _AtlasCat _categoryOf(SceneAtlas a) {
    final id = a.id.toLowerCase();
    if (a.bookId == 'prop' ||
        id.contains('map') ||
        id.contains('java') ||
        id.contains('sumatra') ||
        id.contains('kalimantan') ||
        id.contains('sulawesi') ||
        id.contains('nusa') ||
        id.contains('maluku') ||
        id.contains('nature')) {
      return _AtlasCat.geo;
    }
    if (id.contains('food') ||
        id.contains('spice') ||
        id.contains('cook') ||
        id.contains('produce') ||
        id.contains('kitchen')) {
      return _AtlasCat.food;
    }
    if (id.contains('culture') || id.contains('street')) {
      return _AtlasCat.culture;
    }
    if (id.contains('direction') ||
        id.contains('color') ||
        id.contains('family') ||
        id.contains('time') ||
        id.contains('number') ||
        id.contains('emotion')) {
      return _AtlasCat.core;
    }
    return _AtlasCat.life;
  }

  static IconData _fallbackIcon(SceneAtlas a) {
    final id = a.id.toLowerCase();
    if (id.contains('family')) return Icons.account_tree_outlined;
    if (id.contains('time')) return Icons.schedule_rounded;
    if (id.contains('direction')) return Icons.open_with_rounded;
    if (id.contains('color')) return Icons.palette_outlined;
    if (id.contains('number')) return Icons.pin_outlined;
    if (a.bookId == 'prop' || id.contains('map')) return Icons.map_outlined;
    return Icons.explore_outlined;
  }

  static int _pinCount(SceneAtlas a) {
    final ids = <String>{};
    for (final v in a.views) {
      for (final p in v.pins) {
        ids.add(p.wordId);
      }
    }
    return ids.length;
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final all = SceneAtlasRegistry.kSceneAtlases;
    final items = _cat == _AtlasCat.all
        ? all
        : all.where((a) => _categoryOf(a) == _cat).toList();

    return Scaffold(
      backgroundColor: k.bg,
      appBar: AppBar(
        title: Text('场景图解（${all.length} 套）'),
        backgroundColor: k.surface,
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              scrollDirection: Axis.horizontal,
              itemCount: _AtlasCat.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final c = _AtlasCat.values[i];
                final active = c == _cat;
                return ChoiceChip(
                  label: Text(
                    c.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? k.deep : k.t2,
                    ),
                  ),
                  selected: active,
                  showCheckmark: false,
                  selectedColor: k.tint,
                  backgroundColor: k.surface,
                  side: BorderSide(
                    color: active ? k.brand.withValues(alpha: 0.45) : k.border,
                    width: 0.9,
                  ),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _cat = c),
                );
              },
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.02,
              ),
              itemCount: items.length,
              itemBuilder: (ctx, i) {
                final atlas = items[i];
                String? previewAsset;
                for (final v in atlas.views) {
                  if (v.assetPath != null && v.assetPath!.isNotEmpty) {
                    previewAsset = v.assetPath;
                    break;
                  }
                }
                final pins = _pinCount(atlas);
                return InkWell(
                  key: ValueKey('atlas.gallery-${atlas.id}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => SceneAtlasScreen(atlas: atlas),
                    ),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: k.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: k.border, width: 0.8),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Container(
                            color: k.tint.withValues(alpha: 0.45),
                            padding: const EdgeInsets.all(6),
                            child: previewAsset != null
                                ? Image.asset(
                                    previewAsset,
                                    fit: BoxFit.contain,
                                    cacheWidth: 280,
                                    gaplessPlayback: true,
                                    filterQuality: FilterQuality.medium,
                                    errorBuilder: (_, __, ___) => Icon(
                                      _fallbackIcon(atlas),
                                      size: 32,
                                      color: k.deep.withValues(alpha: 0.7),
                                    ),
                                  )
                                : Center(
                                    child: Icon(
                                      _fallbackIcon(atlas),
                                      size: 36,
                                      color: k.deep.withValues(alpha: 0.8),
                                    ),
                                  ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                atlas.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: k.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${atlas.views.length} 视角 · $pins 词',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: k.t3),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
