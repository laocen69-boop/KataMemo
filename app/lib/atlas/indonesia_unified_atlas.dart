library;

import 'indonesia_unified_data.dart';
import 'scene_atlas.dart';

/// 所有共享同一张统一可缩放印尼地图的词书 ID。
/// ⚠️ 严格遵守红线：`pkp_china`（中国地名）与 `pkp_world_countries`（各国与大洲）绝不接入地图。
const Set<String> kIdnUnifiedBookIds = <String>{
  'pk_place',
  'pkp_all',
  'prop',
  'pkp_jawa_bali',
  'pkp_sumatra',
  'pkp_kalimantan',
  'pkp_sulawesi',
  'pkp_nusa_tenggara',
  'pkp_maluku_papua',
  'pkp_alam_id',
};

/// 全印尼单一统一矢量地图的注册入口（供 `lookupAtlasRefs` / 助记卡 / 词书总入口复用）。
/// 渲染层直接由 [UnifiedIndonesiaMap] 驱动（L1 群岛总览 → L2 38 省界与省会 → L3 市县与火山地标）。
final SceneAtlas kIndonesiaUnifiedAtlas = SceneAtlas(
  id: 'id_unified_map',
  bookId: 'pk_place',
  title: '印尼全景地图',
  subtitle: '一张矢量图分级缩放：群岛 · 38 省界 · 市县与火山海域',
  sourceNote: kIdnUnifiedSourceNote,
  views: [
    AtlasViewSpec(
      id: 'unified',
      label: '全景图',
      aspectRatio: kIdnWorldAspect,
      pins: [
        for (final p in kIdnUnifiedPins)
          AtlasPin(
            id: p.id,
            x: p.x,
            y: p.y,
            wordId: p.wordId,
            shortLabel: p.badge,
            displayName: p.label,
            badgeLabel: p.badge,
            kind: switch (p.kind) {
              IdnPinKind.island => AtlasPinKind.island,
              IdnPinKind.volcano ||
              IdnPinKind.heritage ||
              IdnPinKind.sea ||
              IdnPinKind.strait ||
              IdnPinKind.river =>
                AtlasPinKind.landmark,
              IdnPinKind.capital ||
              IdnPinKind.province ||
              IdnPinKind.provCapital ||
              IdnPinKind.city =>
                AtlasPinKind.city,
            },
            adminLevel: switch (p.kind) {
              IdnPinKind.capital => AtlasAdminLevel.capital,
              IdnPinKind.province => AtlasAdminLevel.province,
              IdnPinKind.provCapital => AtlasAdminLevel.provCapital,
              IdnPinKind.city => AtlasAdminLevel.city,
              IdnPinKind.island => AtlasAdminLevel.island,
              IdnPinKind.volcano ||
              IdnPinKind.heritage ||
              IdnPinKind.sea ||
              IdnPinKind.strait ||
              IdnPinKind.river =>
                AtlasAdminLevel.landmark,
            },
            isCapital: p.kind == IdnPinKind.capital,
          ),
      ],
    ),
  ],
);
