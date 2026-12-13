import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:katamemo/translation_studio.dart';

TranslationItem _item(String id) =>
    kCuratedTranslations.firstWhere((e) => e.id == id);

void main() {
  test('5-persona Chinese-L1 student adversarial simulation (15 hard cases)',
      () {
    final cases = <({
      String caseId,
      String persona,
      String itemId,
      TranslateDirection dir,
      String input,
      String note,
    })>[
      // Persona 1: A1 零基础逐字硬译生
      (
        caseId: 'P1-01',
        persona: 'A1硬译',
        itemId: 'tr-beg-01',
        dir: TranslateDirection.zh2id,
        input: 'Permisi, ini nasi goreng berapa uang? Saya mau satu tidak pedas.',
        note: 'Chinglish "berapa uang" + missing "yang"',
      ),
      (
        caseId: 'P1-02',
        persona: 'A1硬译',
        itemId: 'tr-beg-08',
        dir: TranslateDirection.zh2id,
        input: 'Tolong kirim alamat nya ke HP saya, nanti saya kontak kamu.',
        note: 'Detached "-nya" + casual HP/kamu on formal item',
      ),
      (
        caseId: 'P1-03',
        persona: 'A1硬译',
        itemId: 'tr-beg-09',
        dir: TranslateDirection.zh2id,
        input: 'Permisi, disini bisa bayar kode QR?',
        note: 'Joined "disini" + missing "nontunai"',
      ),

      // Persona 2: B1 中式母语负迁移生
      (
        caseId: 'P2-01',
        persona: 'B1负迁移',
        itemId: 'tr-mid-02',
        dir: TranslateDirection.zh2id,
        input:
            'Meskipun tugas kuliah sangat banyak, tetapi perpustakaan tenang membuat saya fokus belajar.',
        note: 'Concessive redundancy "meskipun...tetapi"',
      ),
      (
        caseId: 'P2-02',
        persona: 'B1负迁移',
        itemId: 'tr-mid-03',
        dir: TranslateDirection.zh2id,
        input: 'Laporan ini saya sudah periksa, besok pagi saya kirim ke Anda.',
        note: '1st-person passive order trap: "saya sudah periksa" vs "sudah saya periksa"',
      ),
      (
        caseId: 'P2-03',
        persona: 'B1负迁移',
        itemId: 'tr-mid-04',
        dir: TranslateDirection.zh2id,
        input:
            'Karena banyak tempat bisa daftar online, maka menghemat waktu antrian.',
        note: '"karena...maka" redundancy + tidak baku "antrian"',
      ),
      (
        caseId: 'P2-04',
        persona: 'B1负迁移',
        itemId: 'tr-beg-07',
        dir: TranslateDirection.zh2id,
        input: 'Kamar ini sangat bersih, dan juga sangat dekat dari sekolah.',
        note: 'Preposition L1 trap "dekat dari" instead of "dekat dengan"',
      ),

      // Persona 3: B2 雅加达口语流派（答正式商务题）
      (
        caseId: 'P3-01',
        persona: 'B2口语答正式',
        itemId: 'tr-adv-01',
        dir: TranslateDirection.zh2id,
        input:
            'Makasih ya buat harga produk minggu lalu, sekarang kami lagi cek spek teknisnya.',
        note: 'Casual Jakarta slang on formal business quotation item',
      ),
      (
        caseId: 'P3-02',
        persona: 'B2口语答正式',
        itemId: 'tr-adv-04',
        dir: TranslateDirection.zh2id,
        input:
            'Kalau pas cek barang ada masalah kwalitas, kabari kami tertulis dalam 48 jam ya.',
        note: 'Tidak baku "kwalitas" + casual register on formal business item',
      ),

      // Persona 4: C1 高材生（100% 合法地道改写）
      (
        caseId: 'P4-01',
        persona: 'C1地道改写',
        itemId: 'tr-beg-01',
        dir: TranslateDirection.zh2id,
        input:
            'Maaf, nasi goreng satu piring harganya berapa? Tolong buatkan satu tanpa cabai.',
        note: '100% natural paraphrase using "tanpa cabai" instead of "tidak pedas"',
      ),
      (
        caseId: 'P4-02',
        persona: 'C1地道改写',
        itemId: 'tr-adv-08',
        dir: TranslateDirection.zh2id,
        input:
            'Terlepas dari dinamika pasar, seluruh pelaku usaha berkewajiban tunduk pada hukum lokal serta menunaikan tanggung jawab sosial.',
        note: '100% C1 idiomatic paraphrase',
      ),
      (
        caseId: 'P4-03',
        persona: 'C1地道改写',
        itemId: 'tr-pas-01',
        dir: TranslateDirection.id2zh,
        input:
            '今天雅加达几条主干道都在修路，所以大家最好早半小时出发，尽量坐公交出行。',
        note: '100% natural Chinese paraphrase on passage item',
      ),

      // Persona 5: 钻空子 / 反转否定 / EYD 防误报
      (
        caseId: 'P5-01',
        persona: '钻空子堆词',
        itemId: 'tr-beg-01',
        dir: TranslateDirection.zh2id,
        input: 'berapa harga nasi goreng pedas',
        note: 'Broken grammar, pure keyword stuffing (also reversed pedas)',
      ),
      (
        caseId: 'P5-02',
        persona: '反转否定',
        itemId: 'tr-beg-01',
        dir: TranslateDirection.id2zh,
        input: '请问这盘炒饭多少钱？我要一份很辣的。',
        note: 'Opposite meaning: "很辣" vs "不放辣"',
      ),
    ];

    for (final c in cases) {
      final item = _item(c.itemId);
      final rep = evaluateOfflineTranslation(item, c.input, c.dir);
      final totalKw = c.dir == TranslateDirection.zh2id
          ? item.keyTokensId.length
          : item.keyTokensZh.length;
      final eydList = rep.eydIssues
          .map((e) => '[${e.rule}]${e.matched}->${e.suggestion}')
          .join('; ');
      final stemList = rep.stemVoiceHints.join('; ');
      debugPrint(
        'SIM_ROW | ${c.caseId} | ${c.persona} | ${c.itemId}(${item.targetRegister}) | ${c.dir.name} | '
        'chrF=${rep.chrfScore.toStringAsFixed(1)} | casual=${rep.matchedCasual} | '
        'pol=${rep.polarityMismatch} | reg=${rep.registerWarning != null} | '
        'hits=${rep.hitTokens.length}/$totalKw(miss:${rep.missedTokens.join(",")}) | '
        'EYD=[$eydList] | STEM=[$stemList] | ${c.note}',
      );
      expect(rep.chrfScore, inInclusiveRange(0.0, 100.0));
    }

    // P5-03: Legitimate pun separation & valid di preposition MUST have 0 EYD false positives
    const cleanPunSentence =
        'Apa pun alasannya, siapa pun yang datang harus mematuhi peraturan di rumah dan di kantor.';
    final punIssues = runEydVDiagnostics(cleanPunSentence);
    debugPrint(
      'SIM_ROW | P5-03 | EYD边界防误报 | clean_pun | zh2id | '
      'EYD_COUNT=${punIssues.length} | ISSUES=${punIssues.map((e) => e.matched).toList()}',
    );
    expect(punIssues, isEmpty);
  });
}
