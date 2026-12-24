/// 纯 Dart 印尼语 Sastrawi（Nazief-Adriani + ECS）多层派生/附着/重叠词形回溯。
///
/// 运行期零依赖，仅当词库中确有词根时才命中；内置 Sastrawi 非法词缀组合黑名单
/// （如 `be-...-i`、`di-...-an`、`ke-...-i`、`me-...-an`、`se-...-i`）。
library;

import 'derived_form.dart';

const _vowels = {'a', 'e', 'i', 'o', 'u'};

/// 中缀（Sisipan `-el- / -em- / -er- / -in-`）严格白名单。
///
/// 印尼语中缀已非能产词缀且仅存于有限固定词项中，绝不能用通用正则盲切
/// （否则会误切 `selamat`、`kembali` 等独立词），一律走词库核验白名单。
const Map<String, ({String root, String tag})> _kInfixWhitelist = {
  'telunjuk': (root: 'tunjuk', tag: '中缀 -el-'),
  'gelembung': (root: 'gembung', tag: '中缀 -el-'),
  'geligi': (root: 'gigi', tag: '中缀 -el-'),
  'pelatuk': (root: 'patuk', tag: '中缀 -el-'),
  'telapak': (root: 'tapak', tag: '中缀 -el-'),
  'gemetar': (root: 'getar', tag: '中缀 -em-'),
  'gemuruh': (root: 'guruh', tag: '中缀 -em-'),
  'kemilau': (root: 'kilau', tag: '中缀 -em-'),
  'temali': (root: 'tali', tag: '中缀 -em-'),
  'jemari': (root: 'jari', tag: '中缀 -em-'),
  'kemuning': (root: 'kuning', tag: '中缀 -em-'),
  'seruling': (root: 'suling', tag: '中缀 -er-'),
  'gerigi': (root: 'gigi', tag: '中缀 -er-'),
  'kerudung': (root: 'kudung', tag: '中缀 -er-'),
  'kinerja': (root: 'kerja', tag: '中缀 -in-'),
  'sinambung': (root: 'sambung', tag: '中缀 -in-'),
  'tinambah': (root: 'tambah', tag: '中缀 -in-'),
};

/// 高频部分重叠（Dwipurwa）严格白名单。
///
/// 严禁通用正则盲切（否则会把 `beban` 误切为 `ban`、`gejala` 误切为 `jala`）。
const Map<String, String> _kDwipurwaWhitelist = {
  'lelaki': 'laki',
  'tetangga': 'tangga',
  'pepohonan': 'pohon',
  'dedaunan': 'daun',
  'rerumputan': 'rumput',
  'bebatuan': 'batu',
  'tetumbuhan': 'tumbuh',
  'sesama': 'sama',
  'leluhur': 'luhur',
  'tetamu': 'tamu',
  'jejaring': 'jaring',
  'sesaji': 'saji',
};

/// 常见变音重叠（Dwilingga Salin Suara）白名单 → 核心词根。
const Map<String, String> _kSalinSuaraWhitelist = {
  'sayur-mayur': 'sayur',
  'bolak-balik': 'balik',
  'warna-warni': 'warna',
  'lauk-pauk': 'lauk',
  'gerak-gerik': 'gerak',
  'ramah-tamah': 'ramah',
  'serba-serbi': 'serba',
  'mondar-mandir': 'mandir',
  'hiruk-pikuk': 'hiruk',
  'compang-camping': 'camping',
};

/// 生成 [folded]（已小写折叠的印尼语词形）的候选词根拆解列表，按优先级排序且去重。
List<DerivedParse> indoMorphParses(String folded) {
  final w = folded.trim();
  if (w.length < 4) return const [];

  final out = <DerivedParse>[];
  final seen = <String>{};

  void add(String root, String suffix) {
    if (root.length < 3 || root == w) return;
    final key = '$root\u0000$suffix';
    if (seen.add(key)) {
      out.add(DerivedParse(clicked: w, root: root, suffix: suffix));
    }
  }

  // 1. 重叠式（完全重叠、带前后缀/附着词重叠、变音重叠）
  final dash = w.indexOf('-');
  if (dash > 0 && dash == w.lastIndexOf('-') && dash < w.length - 1) {
    _collectRedupParses(w, dash, add);
  }

  // 含连字符的其他情况不再往下做单前缀猜测
  if (w.contains('-')) return out;

  // 2. 粒子/附着词剥离（Sastrawi 第一层：-lah/-kah/-pun 与 -ku/-mu/-nya），
  //    同时对原词与去附着词后的词干跑多层词缀拆解。
  final candidates = <({String word, String tag})>[(word: w, tag: '')];
  var base = w;
  var cliticTag = '';
  for (final p in const ['lah', 'kah', 'pun']) {
    if (base.endsWith(p) && base.length - p.length >= 4) {
      base = base.substring(0, base.length - p.length);
      cliticTag = '+-$p';
      candidates.add((word: base, tag: cliticTag));
      break;
    }
  }
  for (final c in const ['nya', 'ku', 'mu']) {
    if (base.endsWith(c) && base.length - c.length >= 3) {
      base = base.substring(0, base.length - c.length);
      cliticTag = '+-$c$cliticTag';
      candidates.add((word: base, tag: cliticTag));
      break;
    }
  }

  for (final cand in candidates) {
    _collectAffixParses(cand.word, cand.tag, add);
  }

  return out;
}

void _collectRedupParses(
  String w,
  int dash,
  void Function(String root, String suffix) add,
) {
  final left = w.substring(0, dash);
  final right = w.substring(dash + 1);
  if (left.length < 3 || right.length < 3) return;

  // 1a. 变音重叠白名单（支持右侧附着词如 `sayur-mayurnya`）
  final salinDirect = _kSalinSuaraWhitelist[w];
  if (salinDirect != null) {
    add(salinDirect, '变音重叠');
    return;
  }

  // 剥离右侧可选附着词（-lah/-kah/-pun 与 -nya/-ku/-mu）
  final rightForms = <({String stem, String clitic})>[(stem: right, clitic: '')];
  var rb = right;
  var rc = '';
  for (final p in const ['lah', 'kah', 'pun']) {
    if (rb.endsWith(p) && rb.length - p.length >= 3) {
      rb = rb.substring(0, rb.length - p.length);
      rc = '+-$p';
      rightForms.add((stem: rb, clitic: rc));
      break;
    }
  }
  for (final c in const ['nya', 'ku', 'mu']) {
    if (rb.endsWith(c) && rb.length - c.length >= 3) {
      rb = rb.substring(0, rb.length - c.length);
      rc = '+-$c$rc';
      rightForms.add((stem: rb, clitic: rc));
      break;
    }
  }

  for (final rf in rightForms) {
    final rs = rf.stem;
    final ct = rf.clitic;
    if (rs.length < 3) continue;

    if (ct.isNotEmpty) {
      final salinBase = _kSalinSuaraWhitelist['$left-$rs'];
      if (salinBase != null) {
        add(salinBase, '变音重叠$ct');
      }
    }

    // 完全重叠（含附着词：`buku-bukunya`）与带词缀重叠（如 `pertanyaan-pertanyaan` → `tanya`）
    if (left == rs) {
      add(left, '重叠式$ct');
      _collectAffixParses(left, '', (r, t) {
        if (r != left) add(r, '重叠式+$t$ct');
      });
    }

    // 前缀 + 重叠（含 `sebaik-baiknya` / `berlari-lari` / `dikejar-kejarnya`）
    _matchPrefixedRedup(left, rs, '', ct, add);

    // 带后缀重叠（左右剥完必须严格相等，零误切）：
    //   `rumah-rumahan` / `buah-buahan` / `keanak-anakan` / `berkejar-kejaran` / `dibesar-besarkan`
    for (final sfx in const ['kan', 'an', 'i']) {
      if (rs.endsWith(sfx) && rs.length - sfx.length >= 3) {
        final rRoot = rs.substring(0, rs.length - sfx.length);
        if (left == rRoot) {
          add(rRoot, '重叠式-$sfx$ct');
        }
        _matchPrefixedRedup(left, rRoot, '-$sfx', ct, add);
      }
    }
  }
}

void _matchPrefixedRedup(
  String left,
  String rightRoot,
  String sfxTag,
  String cliticTag,
  void Function(String root, String suffix) add,
) {
  if (rightRoot.length < 3) return;
  for (final p in const ['ber', 'ter', 'se', 'di', 'ke']) {
    if (left == '$p$rightRoot') {
      add(rightRoot, '$p-...-重叠式$sfxTag$cliticTag');
    }
  }
  for (final r in _stripNasalisasi(left, 'me')) {
    if (r == rightRoot) add(rightRoot, 'meN-...-重叠式$sfxTag$cliticTag');
  }
  for (final r in _stripNasalisasi(left, 'pe')) {
    if (r == rightRoot) add(rightRoot, 'peN-...-重叠式$sfxTag$cliticTag');
  }
}

void _collectAffixParses(
  String w,
  String cliticTag,
  void Function(String root, String suffix) add,
) {
  if (w.length < 3) return;
  if (cliticTag.isNotEmpty) {
    add(w, cliticTag.substring(1));
  }
  if (w.length < 4) return;

  // 2.0 中缀（Sisipan）与部分重叠（Dwipurwa）严格白名单（自动兼容外层附着词与常见派生）
  final infixHit = _kInfixWhitelist[w];
  if (infixHit != null) {
    add(infixHit.root, '${infixHit.tag}$cliticTag');
  }
  if (w.endsWith('an') && w.length >= 7) {
    final noAn = _kInfixWhitelist[w.substring(0, w.length - 2)];
    if (noAn != null) add(noAn.root, '${noAn.tag}+-an$cliticTag');
  }
  for (final p in const ['ber', 'ter']) {
    if (w.startsWith(p) && w.length >= 8) {
      final pHit = _kInfixWhitelist[w.substring(p.length)];
      if (pHit != null) add(pHit.root, '$p-+${pHit.tag}$cliticTag');
    }
  }
  final dwipurwaHit = _kDwipurwaWhitelist[w];
  if (dwipurwaHit != null) {
    add(dwipurwaHit, '部分重叠$cliticTag');
  }

  // 2a. ke-tidak-...-an 否定名词环缀（如 ketidakpastian）
  if (w.startsWith('ketidak') && w.endsWith('an') && w.length >= 12) {
    final stem = w.substring(7, w.length - 2);
    if (stem.length >= 3) {
      add(stem, 'ke-tidak-...-an$cliticTag');
    }
  }
  // 多层派生：keber-...-an（如 keberhasilan → hasil）、berke-...-an（如 berkebangsaan → bangsa）、
  // berpeN-...-an（如 berpendidikan → didik）
  if (w.endsWith('an') && w.length >= 9) {
    final noAn = w.substring(0, w.length - 2);
    if (noAn.startsWith('keber') && noAn.length >= 8) {
      add(noAn.substring(5), 'ke-ber-...-an$cliticTag');
    }
    if (noAn.startsWith('berke') && noAn.length >= 8) {
      add(noAn.substring(5), 'ber-ke-...-an$cliticTag');
    }
    if (noAn.startsWith('berpe') && noAn.length >= 9) {
      for (final r in _stripNasalisasi(noAn.substring(3), 'pe')) {
        add(r, 'ber-peN-...-an$cliticTag');
      }
    }
  }

  // 2b. 常规环缀（ke-...-an / peN-...-an / per-...-an / ber-...-an）
  //     注意 Sastrawi 禁配：di-...-an 与 me-...-an 不作为环缀拆解。
  if (w.endsWith('an') && w.length >= 7) {
    final noAn = w.substring(0, w.length - 2);
    if (noAn.startsWith('ke') && noAn.length >= 5) {
      add(noAn.substring(2), 'ke-...-an$cliticTag');
    }
    if (noAn.startsWith('per') && noAn.length >= 6) {
      add(noAn.substring(3), 'per-...-an$cliticTag');
    }
    if (noAn.startsWith('ber') && noAn.length >= 6) {
      add(noAn.substring(3), 'ber-...-an$cliticTag');
    }
    for (final r in _stripNasalisasi(noAn, 'pe')) {
      add(r, 'peN-...-an$cliticTag');
    }
  }

  // 2c. 动词环缀（meN-/di-/memper-/diper-/ter- × -kan / -i）
  //     注意 Sastrawi 禁配：be-...-i、ke-...-i、se-...-i 不在此列。
  if (w.endsWith('kan') && w.length >= 8) {
    final noKan = w.substring(0, w.length - 3);
    if (noKan.startsWith('memper') && noKan.length >= 9) {
      add(noKan.substring(6), 'memper-...-kan$cliticTag');
      if (noKan[5] == 'r') {
        add(noKan.substring(5), 'memper-...-kan$cliticTag'); // r 脱落：memper+rebut→memperebutkan
      }
    } else if (noKan.startsWith('mempe') && noKan.length >= 8) {
      final rest = noKan.substring(5);
      if (rest.startsWith('r')) add(rest, 'memper-...-kan$cliticTag');
    }
    if (noKan.startsWith('diper') && noKan.length >= 8) {
      add(noKan.substring(5), 'diper-...-kan$cliticTag');
      if (noKan[4] == 'r') {
        add(noKan.substring(4), 'diper-...-kan$cliticTag'); // r 脱落：diper+rebut→diperebutkan
      }
    } else if (noKan.startsWith('dipe') && noKan.length >= 7) {
      final rest = noKan.substring(4);
      if (rest.startsWith('r')) add(rest, 'diper-...-kan$cliticTag');
    }
    if (noKan.startsWith('diber') && noKan.length >= 8) {
      add(noKan.substring(5), 'di-ber-...-kan$cliticTag');
    }
    if (noKan.startsWith('ber') && noKan.length >= 6) {
      add(noKan.substring(3), 'ber-...-kan$cliticTag');
      add(noKan.substring(2), 'ber-...-kan$cliticTag');
    }
    for (final r in _stripNasalisasi(noKan, 'me')) {
      add(r, 'meN-...-kan$cliticTag');
    }
    if (noKan.startsWith('di') && noKan.length >= 5) {
      add(noKan.substring(2), 'di-...-kan$cliticTag');
    }
    if (noKan.startsWith('ter') && noKan.length >= 6) {
      add(noKan.substring(3), 'ter-...-kan$cliticTag');
      add(noKan.substring(2), 'ter-...-kan$cliticTag');
    }
  }
  if (w.endsWith('i') && w.length >= 6) {
    final noI = w.substring(0, w.length - 1);
    if (noI.startsWith('mempel') && noI.length >= 9) {
      add(noI.substring(6), 'mempel-...-i$cliticTag'); // mempelajari → ajar
    }
    if (noI.startsWith('dipel') && noI.length >= 8) {
      add(noI.substring(5), 'dipel-...-i$cliticTag'); // dipelajari → ajar
    }
    if (noI.startsWith('dike') && noI.length >= 7) {
      add(noI.substring(4), 'di-ke-...-i$cliticTag'); // diketahui → tahu
    }
    if (noI.startsWith('memper') && noI.length >= 9) {
      add(noI.substring(6), 'memper-...-i$cliticTag');
    }
    if (noI.startsWith('diper') && noI.length >= 8) {
      add(noI.substring(5), 'diper-...-i$cliticTag');
    }
    for (final r in _stripNasalisasi(noI, 'me')) {
      add(r, 'meN-...-i$cliticTag');
    }
    if (noI.startsWith('di') && noI.length >= 5) {
      add(noI.substring(2), 'di-...-i$cliticTag');
    }
    if (noI.startsWith('ter') && noI.length >= 6) {
      add(noI.substring(3), 'ter-...-i$cliticTag');
      add(noI.substring(2), 'ter-...-i$cliticTag');
    }
  }

  // 3. 复合前缀（diper- / memper-）
  if (w.startsWith('diper') && w.length >= 8) {
    add(w.substring(5), 'diper-$cliticTag');
  }
  if (w.startsWith('memper') && w.length >= 9) {
    add(w.substring(6), 'memper-$cliticTag');
  }

  // 4. meN- / peN- 鼻音化前缀
  for (final r in _stripNasalisasi(w, 'me')) {
    add(r, 'meN-$cliticTag');
  }
  for (final r in _stripNasalisasi(w, 'pe')) {
    add(r, 'peN-$cliticTag');
  }

  // 5. ber- / ter- / per- / di-
  //    TBBBI 音系规则：ber- 仅在词根以 r 开头（ber+renang→berenang）或首音节含 -er-
  //    （ber+kerja→bekerja、ber+serta→beserta、ber+ternak→beternak）时脱落 r 为 be-，
  //    绝不可把 beban/bebas/benar 等独立词盲切为 be-。
  if (w.startsWith('ber') && w.length >= 6) {
    add(w.substring(3), 'ber-$cliticTag');
    add(w.substring(2), 'ber-$cliticTag'); // ber + renang → berenang / ber + rumah → berumah
    // ber- + peN-（如 berpendapat → dapat）
    if (w.substring(3).startsWith('pe') && w.length >= 9) {
      for (final r in _stripNasalisasi(w.substring(3), 'pe')) {
        add(r, 'ber-peN-$cliticTag');
      }
    }
  } else if (w.startsWith('bel') && w.length >= 6) {
    add(w.substring(3), 'ber-$cliticTag');
  } else if (w.startsWith('be') && w.length >= 6) {
    final rest = w.substring(2);
    if (rest.startsWith('r') ||
        (rest.length >= 4 && rest.substring(1, 3) == 'er')) {
      add(rest, 'ber-$cliticTag');
    }
  }
  if (w.startsWith('ter') && w.length >= 6) {
    add(w.substring(3), 'ter-$cliticTag');
    add(w.substring(2), 'ter-$cliticTag'); // ter + rendah → terendah / ter + rasa → terasa
  } else if (w.startsWith('te') && w.length >= 6 && w[2] == 'r') {
    add(w.substring(2), 'ter-$cliticTag');
  }
  if (w.startsWith('per') && w.length >= 6) {
    add(w.substring(3), 'per-$cliticTag');
  }
  if (w.startsWith('di') && w.length >= 5) {
    add(w.substring(2), 'di-$cliticTag');
  }

  // 5b. 常见构词前缀（antar- / non- / se-）
  if (w.startsWith('antar') && w.length >= 9) {
    add(w.substring(5), 'antar-$cliticTag');
  }
  if (w.startsWith('non') && w.length >= 7) {
    add(w.substring(3), 'non-$cliticTag');
  }
  if (w.startsWith('se') && w.length >= 6) {
    final rest = w.substring(2);
    add(rest, 'se-$cliticTag');
    if (rest.endsWith('an') && rest.length >= 5) {
      add(rest.substring(0, rest.length - 2), 'se-...-an$cliticTag'); // sebagian → bagi / sehubungan → hubung
    }
  }

  // 6. 单后缀（-kan / -i / -an）
  if (w.endsWith('kan') && w.length >= 6) {
    add(w.substring(0, w.length - 3), '-kan$cliticTag');
  }
  if (w.endsWith('i') && w.length >= 5) {
    add(w.substring(0, w.length - 1), '-i$cliticTag');
  }
  if (w.endsWith('an') && w.length >= 5) {
    add(w.substring(0, w.length - 2), 'an$cliticTag');
  }
}

/// 剥离 `meN-` / `peN-` 并还原鼻音化脱落的首字母（p/t/k/s）。
List<String> _stripNasalisasi(String word, String base) {
  final out = <String>[];
  if (!word.startsWith(base) || word.length < base.length + 3) return out;

  final rest = word.substring(base.length);

  // menge- / penge-（单音节词根如 lap -> mengelap）
  if (rest.startsWith('nge') && rest.length >= 6) {
    out.add(rest.substring(3));
  }

  // meng- / peng- -> k + stem 或元音/g/h 开头的 stem
  if (rest.startsWith('ng') && rest.length >= 5) {
    final s = rest.substring(2);
    out.add('k$s');
    out.add(s);
  }

  // meny- / peny- -> s + stem
  if (rest.startsWith('ny') && rest.length >= 5) {
    final s = rest.substring(2);
    if (s.isNotEmpty && _vowels.contains(s[0])) {
      out.add('s$s');
    }
  }

  // men- / pen- -> t + stem 或 c/d/j/z/t 开头的 stem
  if (rest.startsWith('n') && rest.length >= 4) {
    final s = rest.substring(1);
    out.add('t$s');
    out.add(s);
  }

  // mem- / pem- -> p + stem 或 b/f/v/p 开头的 stem
  if (rest.startsWith('m') && rest.length >= 4) {
    final s = rest.substring(1);
    out.add('p$s');
    out.add(s);
  }

  // me- / pe- -> l/m/n/r/w/y 等
  if (rest.length >= 3) {
    out.add(rest);
  }

  return out;
}
