library;

import 'number_builder_widget.dart';
import 'scene_atlas.dart';

/// 数字与序数互动图解（绑定 `topc_数字`，纯矢量零图片体积，覆盖 `topc_数字` 58/58 与 `topc_序数` 4/4）。
///
/// 2 个交互视角：
/// - 视角 1「数字拼读」：`0..999万亿` 实时按 EYD V 转换、彩色数位拆解、`se-` 前缀规则提示与考考我自测；
/// - 视角 2「序数·分数」：`ke-1..100` 序数、`1/2..3/4` 分数条、逗号小数 `koma` / 百分比 `persen`、`ber-`/`-an` 群数与概数。
final SceneAtlas kNumberAtlas = SceneAtlas(
  id: 'id_number',
  bookId: 'topc_数字',
  title: '数字与序数',
  subtitle: '实时拼读 · 序数分数 · 零图片纯矢量',
  sourceNote: '纯矢量交互组件（按 KBBI 与 EYD V 数词拼写规范：千分位点号 .，小数逗号 ,，sebelas/seratus/seribu 连写）',
  views: [
    AtlasViewSpec(
      id: 'cardinal',
      label: '数字拼读',
      aspectRatio: 1.0,
      customBuilder: (ctx, initialWordId) =>
          InteractiveNumberBuilder(initialWordId: initialWordId),
      pins: _kCardinalPins,
    ),
    AtlasViewSpec(
      id: 'ordinal_frac',
      label: '序数·分数',
      aspectRatio: 1.0,
      customBuilder: (ctx, initialWordId) =>
          InteractiveOrdinalFractionWidget(initialWordId: initialWordId),
      pins: _kOrdinalFracPins,
    ),
  ],
);

// 静态锚点（仅用于反向助记定位与防重叠检查，图面由 customBuilder 渲染）
const List<AtlasPin> _kCardinalPins = [
  AtlasPin(id: 'nm_nol', x: 0.12, y: 0.15, wordId: 'nol'),
  AtlasPin(id: 'nm_kosong', x: 0.30, y: 0.15, wordId: 'kosong'),
  AtlasPin(id: 'nm_satu', x: 0.48, y: 0.15, wordId: 'satu'),
  AtlasPin(id: 'nm_dua', x: 0.66, y: 0.15, wordId: 'dua'),
  AtlasPin(id: 'nm_tiga', x: 0.84, y: 0.15, wordId: 'tiga'),
  AtlasPin(id: 'nm_empat', x: 0.12, y: 0.32, wordId: 'empat'),
  AtlasPin(id: 'nm_lima', x: 0.30, y: 0.32, wordId: 'lima'),
  AtlasPin(id: 'nm_enam', x: 0.48, y: 0.32, wordId: 'enam'),
  AtlasPin(id: 'nm_tujuh', x: 0.66, y: 0.32, wordId: 'tujuh'),
  AtlasPin(id: 'nm_delapan', x: 0.84, y: 0.32, wordId: 'delapan'),
  AtlasPin(id: 'nm_sembilan', x: 0.12, y: 0.49, wordId: 'sembilan'),
  AtlasPin(id: 'nm_sepuluh', x: 0.30, y: 0.49, wordId: 'sepuluh'),
  AtlasPin(id: 'nm_sebelas', x: 0.48, y: 0.49, wordId: 'sebelas'),
  AtlasPin(id: 'nm_belas', x: 0.66, y: 0.49, wordId: 'belas'),
  AtlasPin(id: 'nm_puluh', x: 0.84, y: 0.49, wordId: 'puluh'),
  AtlasPin(id: 'nm_seratus', x: 0.12, y: 0.66, wordId: 'seratus'),
  AtlasPin(id: 'nm_ratus', x: 0.30, y: 0.66, wordId: 'ratus'),
  AtlasPin(id: 'nm_seribu', x: 0.48, y: 0.66, wordId: 'seribu'),
  AtlasPin(id: 'nm_ribu', x: 0.66, y: 0.66, wordId: 'ribu'),
  AtlasPin(id: 'nm_juta', x: 0.84, y: 0.66, wordId: 'juta'),
  AtlasPin(id: 'nm_sejuta', x: 0.12, y: 0.83, wordId: 'sejuta'),
  AtlasPin(id: 'nm_miliar', x: 0.30, y: 0.83, wordId: 'miliar'),
  AtlasPin(id: 'nm_triliun', x: 0.48, y: 0.83, wordId: 'triliun'),
  AtlasPin(id: 'nm_setriliun', x: 0.66, y: 0.83, wordId: 'setriliun'),
  AtlasPin(id: 'nm_angka', x: 0.84, y: 0.83, wordId: 'angka'),
];

const List<AtlasPin> _kOrdinalFracPins = [
  AtlasPin(id: 'no_pertama', x: 0.12, y: 0.16, wordId: 'pertama'),
  AtlasPin(id: 'no_kedua', x: 0.30, y: 0.16, wordId: 'kedua'),
  AtlasPin(id: 'no_ketiga', x: 0.48, y: 0.16, wordId: 'ketiga'),
  AtlasPin(id: 'no_keempat', x: 0.66, y: 0.16, wordId: 'keempat'),
  AtlasPin(id: 'no_keenam', x: 0.84, y: 0.16, wordId: 'keenam'),
  AtlasPin(id: 'no_kesembilan', x: 0.12, y: 0.34, wordId: 'kesembilan'),
  AtlasPin(id: 'no_kesepuluh', x: 0.30, y: 0.34, wordId: 'kesepuluh'),
  AtlasPin(id: 'no_kesebelas', x: 0.48, y: 0.34, wordId: 'kesebelas'),
  AtlasPin(id: 'no_setengah', x: 0.66, y: 0.34, wordId: 'setengah'),
  AtlasPin(id: 'no_sepertiga', x: 0.84, y: 0.34, wordId: 'sepertiga'),
  AtlasPin(id: 'no_seperempat', x: 0.12, y: 0.52, wordId: 'seperempat'),
  AtlasPin(id: 'no_seperlima', x: 0.30, y: 0.52, wordId: 'seperlima'),
  AtlasPin(id: 'no_pecahan', x: 0.48, y: 0.52, wordId: 'pecahan'),
  AtlasPin(id: 'no_desimal', x: 0.66, y: 0.52, wordId: 'desimal'),
  AtlasPin(id: 'no_persen', x: 0.84, y: 0.52, wordId: 'persen'),
  AtlasPin(id: 'no_berdua', x: 0.12, y: 0.70, wordId: 'berdua'),
  AtlasPin(id: 'no_bertiga', x: 0.30, y: 0.70, wordId: 'bertiga'),
  AtlasPin(id: 'no_berempat', x: 0.48, y: 0.70, wordId: 'berempat'),
  AtlasPin(id: 'no_lusin', x: 0.66, y: 0.70, wordId: 'lusin'),
  AtlasPin(id: 'no_puluhan', x: 0.84, y: 0.70, wordId: 'puluhan'),
];
