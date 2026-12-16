import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/indo_morph.dart';
import 'package:katamemo/indo_slang.dart';
import 'package:katamemo/spell_suggest.dart';

void main() {
  group('Sastrawi 多层词缀还原', () {
    test('多层复合词缀与附着词剥离', () {
      expect(
        indoMorphParses('mempertahankan').map((e) => e.root),
        contains('tahan'),
      );
      expect(
        indoMorphParses('diperbarui').map((e) => e.root),
        contains('baru'),
      );
      expect(
        indoMorphParses('meningkatkan').map((e) => e.root),
        contains('tingkat'),
      );
      expect(
        indoMorphParses('ketidakpastiannya').map((e) => e.root),
        contains('pasti'),
      );
    });

    test('遵守 Sastrawi 非法词缀组合禁配', () {
      final diAn = indoMorphParses('dimakan').where((e) => e.suffix == 'di-...-an');
      final meAn = indoMorphParses('makanan').where((e) => e.suffix == 'me-...-an');
      expect(diAn, isEmpty);
      expect(meAn, isEmpty);
    });

    test('中缀、带后缀重叠、部分重叠与变音重叠回溯且防误切', () {
      // 中缀（含附着词与派生）
      expect(indoMorphParses('telunjuk').map((e) => e.root), contains('tunjuk'));
      expect(indoMorphParses('gemetar').map((e) => e.root), contains('getar'));
      expect(indoMorphParses('gerigi').map((e) => e.root), contains('gigi'));
      expect(indoMorphParses('kinerjanya').map((e) => e.root), contains('kerja'));
      expect(indoMorphParses('berkinerja').map((e) => e.root), contains('kerja'));
      // 带后缀与环缀重叠
      expect(indoMorphParses('setinggi-tingginya').map((e) => e.root), contains('tinggi'));
      expect(indoMorphParses('buah-buahan').map((e) => e.root), contains('buah'));
      expect(indoMorphParses('keanak-anakan').map((e) => e.root), contains('anak'));
      expect(indoMorphParses('berkejar-kejaran').map((e) => e.root), contains('kejar'));
      expect(indoMorphParses('dibesar-besarkan').map((e) => e.root), contains('besar'));
      expect(indoMorphParses('buku-bukunya').map((e) => e.root), contains('buku'));
      // 部分重叠与变音重叠
      expect(indoMorphParses('pepohonan').map((e) => e.root), contains('pohon'));
      expect(indoMorphParses('dedaunannya').map((e) => e.root), contains('daun'));
      expect(indoMorphParses('sayur-mayur').map((e) => e.root), contains('sayur'));
      expect(indoMorphParses('bolak-balik').map((e) => e.root), contains('balik'));
      // 负向防误切：独立词绝不可被当作部分重叠或 be- 盲切，同时保留真 be- 同化（bekerja / berenang）
      expect(indoMorphParses('beban').where((e) => e.root == 'ban'), isEmpty);
      expect(indoMorphParses('gejala').where((e) => e.root == 'jala'), isEmpty);
      expect(indoMorphParses('bekerja').map((e) => e.root), contains('kerja'));
      expect(indoMorphParses('berenang').map((e) => e.root), contains('renang'));
    });
  });

  group('SymSpell 拼写容错建议', () {
    test('单字符漏字、错字与邻位换位纠错', () {
      final idx = SymSpellIndex(const [
        'aktivitas',
        'terima',
        'makan',
        'belajar',
        'indonesia',
      ]);
      expect(idx.suggest('aktvitas'), contains('aktivitas'));
      expect(idx.suggest('terma'), contains('terima'));
      expect(idx.suggest('akivitas'), contains('aktivitas'));
      expect(idx.suggest('mkan'), contains('makan'));
    });
  });

  group('Kamus Alay 聊天缩写映射', () {
    test('常见聊天缩写正确映射标准词形', () {
      expect(resolveIndoSlang('yg'), 'yang');
      expect(resolveIndoSlang('dgn'), 'dengan');
      expect(resolveIndoSlang('blm'), 'belum');
      expect(resolveIndoSlang('nggak'), 'tidak');
      expect(resolveIndoSlang('bgt'), 'sangat');
      expect(resolveIndoSlang('normal'), isNull);
    });
  });
}
