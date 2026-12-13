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
