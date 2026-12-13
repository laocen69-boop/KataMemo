/// 分级口语陪练引擎（BIPA 1–7 情景跟读 35 句 + EYD V / 语态 / 关键词评估 + FSRS 进度）。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'translation_studio.dart'
    show
        EydIssue,
        TranslationDiffSeg,
        chrfPlusPlus,
        detectStemVoiceHints,
        runEydVDiagnostics,
        wordLevelLcsDiff;

class SpeakingDrillItem {
  final String id;
  final int stage; // 1..7 (BIPA 1..7)
  final String topic;
  final String register; // 'casual' | 'formal' | 'neutral'
  final String zhPrompt;
  final String idModel;
  final String idAlt;
  final List<String> keyPhrases;
  final String pronunciationTip;
  final String scenarioId;

  const SpeakingDrillItem({
    required this.id,
    required this.stage,
    required this.topic,
    this.register = 'neutral',
    required this.zhPrompt,
    required this.idModel,
    this.idAlt = '',
    required this.keyPhrases,
    required this.pronunciationTip,
    this.scenarioId = '',
  });
}

/// 35 句原创 BIPA 1–7 情景口语高频表达（每级 5 句，覆盖日常/校园/旅行/中资职场/高阶学术外交）。
const List<SpeakingDrillItem> kSpeakingDrills = [
  // BIPA 1 (A1)
  SpeakingDrillItem(
    id: 'sp-b1-01',
    stage: 1,
    topic: '餐馆点菜',
    register: 'casual',
    zhPrompt: '老板，我要一份炒饭，不要太辣，谢谢。',
    idModel: 'Pak, saya pesan nasi goreng satu, jangan terlalu pedas ya, terima kasih.',
    idAlt: 'Bu, saya mau nasi goreng satu porsi, tidak usah terlalu pedas.',
    keyPhrases: ['pesan', 'nasi goreng', 'terlalu pedas'],
    pronunciationTip: '一般重音落在倒数第二个音节（GO-reng）；首音节为央元音 /ə/ 时后移（pe-DAS）；ya 在句尾读轻声表礼貌缓和。',
    scenarioId: 'warung_makan',
  ),
  SpeakingDrillItem(
    id: 'sp-b1-02',
    stage: 1,
    topic: '网约摩的',
    register: 'casual',
    zhPrompt: '师傅，我在大门口这里，请按定位接我。',
    idModel: 'Mas, saya sudah di depan gerbang utama, tolong jemput sesuai titik ya.',
    idAlt: 'Pak, saya menunggu di gerbang depan, mohon jemput di titik peta.',
    keyPhrases: ['depan gerbang', 'jemput', 'sesuai titik'],
    pronunciationTip: 'gerbang 中的 e 读央元音 /ə/，不要读成 /e/；di depan 分写且连读自然。',
    scenarioId: 'ojol_arah',
  ),
  SpeakingDrillItem(
    id: 'sp-b1-03',
    stage: 1,
    topic: '市场买水果',
    register: 'casual',
    zhPrompt: '阿姨，这个芒果一公斤多少钱？能便宜一点吗？',
    idModel: 'Bu, mangga ini sekilo berapa? Bisa kurang sedikit?',
    idAlt: 'Ibu, berapa harga mangga ini per kilogram? Boleh kurang?',
    keyPhrases: ['mangga', 'berapa', 'kurang sedikit'],
    pronunciationTip: 'mangga 的 ng 连读后接 g；berapa 句尾语调略微上扬表示询问。',
    scenarioId: 'tawar_pasar',
  ),
  SpeakingDrillItem(
    id: 'sp-b1-04',
    stage: 1,
    topic: '打招呼与自我介绍',
    register: 'neutral',
    zhPrompt: '早上好，我叫小陈，刚来雅加达学习印尼语。',
    idModel: 'Selamat pagi, nama saya Chen, saya baru datang ke Jakarta untuk belajar bahasa Indonesia.',
    idAlt: 'Halo, saya Chen, saya baru tiba di Jakarta untuk kuliah.',
    keyPhrases: ['selamat pagi', 'nama saya', 'belajar'],
    pronunciationTip: 'belajar 中的 r 为轻颤音；Jakarta 三个 a 均饱满发 /a/，不要吞音。',
  ),
  SpeakingDrillItem(
    id: 'sp-b1-05',
    stage: 1,
    topic: '买单付款',
    register: 'casual',
    zhPrompt: '你好，请问这里可以用 QRIS 扫码付款吗？',
    idModel: 'Permisi, di sini bisa bayar pakai QRIS?',
    idAlt: 'Maaf, apakah di sini menerima pembayaran QRIS?',
    keyPhrases: ['di sini', 'bayar', 'QRIS'],
    pronunciationTip: '印尼当地习惯把 QRIS 整体读作 /kris/；di sini 清晰分音节读出。',
    scenarioId: 'warung_makan',
  ),

  // BIPA 2 (A2)
  SpeakingDrillItem(
    id: 'sp-b2-01',
    stage: 2,
    topic: '看房租公寓',
    register: 'neutral',
    zhPrompt: '请问这间房包水电和 Wi-Fi 吗？押金要多少？',
    idModel: 'Apakah harga sewa kamar ini sudah termasuk listrik, air, dan Wi-Fi? Depositnya berapa?',
    idAlt: 'Sewa kamar ini sudah termasuk biaya air, listrik, dan internet belum?',
    keyPhrases: ['termasuk', 'listrik', 'depositnya'],
    pronunciationTip: 'termasuk 重音在 MA；depositnya 尾音 -nya 轻读连写。',
    scenarioId: 'cari_kos',
  ),
  SpeakingDrillItem(
    id: 'sp-b2-02',
    stage: 2,
    topic: '诊所看病',
    register: 'neutral',
    zhPrompt: '医生，我从昨天开始发烧、喉咙痛，还有点咳嗽。',
    idModel: 'Dok, sejak kemarin saya demam, sakit tenggorokan, dan agak batuk.',
    idAlt: 'Dokter, badan saya demam sejak kemarin dan tenggorokan terasa sakit.',
    keyPhrases: ['sejak kemarin', 'demam', 'tenggorokan'],
    pronunciationTip: 'tenggorokan 注意 ng 与 g 连读（teng-go-RO-kan）；demam 尾音 m 闭唇收音。',
    scenarioId: 'klinik_obat',
  ),
  SpeakingDrillItem(
    id: 'sp-b2-03',
    stage: 2,
    topic: '酒店报修',
    register: 'neutral',
    zhPrompt: '前台你好，我房间的空调好像不制冷了，能派人来看看吗？',
    idModel: 'Permisi, AC di kamar saya sepertinya tidak dingin, bisa minta teknisi untuk memeriksa?',
    idAlt: 'Halo resepsionis, AC kamar saya mati, tolong kirim petugas untuk cek.',
    keyPhrases: ['AC', 'tidak dingin', 'teknisi'],
    pronunciationTip: 'AC 在印尼口语常按字母读作 /a-se/；memeriksa 词根 periksa，me- 后 p 脱落。',
    scenarioId: 'hotel_keluhan',
  ),
  SpeakingDrillItem(
    id: 'sp-b2-04',
    stage: 2,
    topic: '机场海关',
    register: 'formal',
    zhPrompt: '您好，我来印尼出差两周，这是我的返程机票和酒店订单。',
    idModel: 'Selamat siang, saya datang ke Indonesia untuk perjalanan dinas selama dua minggu, ini tiket pulang dan bukti pemesanan hotel saya.',
    idAlt: 'Permisi Pak, saya berkunjung untuk dinas dua minggu, berikut tiket kembali saya.',
    keyPhrases: ['perjalanan dinas', 'dua minggu', 'tiket pulang'],
    pronunciationTip: 'pemesanan（预订）重音在 sa；清晰区分 pulang（回程）与 pergi（去程）。',
    scenarioId: 'bandara_imigrasi',
  ),
  SpeakingDrillItem(
    id: 'sp-b2-05',
    stage: 2,
    topic: '网购退换货',
    register: 'casual',
    zhPrompt: '客服你好，我收到的包裹少了一件衣服，开箱视频我都拍好了。',
    idModel: 'Halo Kak, paket yang saya terima kurang satu baju, video unboxing-nya sudah saya rekam.',
    idAlt: 'Permisi admin, pesanan saya kurang satu barang, saya punya bukti videonya.',
    keyPhrases: ['terima', 'kurang satu', 'video'],
    pronunciationTip: 'Kak 为电商客服礼貌称呼；unboxing-nya 连字符后接 -nya。',
    scenarioId: 'belanja_daring',
  ),

  // BIPA 3 (B1)
  SpeakingDrillItem(
    id: 'sp-b3-01',
    stage: 3,
    topic: '向导师请假',
    register: 'formal',
    zhPrompt: '老师您好，因为身体不适，本周三的课我想请假并改期交作业。',
    idModel: 'Selamat pagi Pak, karena kondisi kesehatan kurang baik, saya mohon izin tidak masuk kelas hari Rabu dan mengumpulkan tugas pada hari Jumat.',
    idAlt: 'Permisi Bu, saya izin absen pada hari Rabu karena sakit dan akan menyerahkan tugas lusa.',
    keyPhrases: ['mohon izin', 'tidak masuk', 'mengumpulkan tugas'],
    pronunciationTip: 'izin 读作 /i-zin/（z 轻微浊擦音）；mengumpulkan 注意 ng 鼻音与 p 脱落。',
    scenarioId: 'kampus_dosen',
  ),
  SpeakingDrillItem(
    id: 'sp-b3-02',
    stage: 3,
    topic: '银行挂失',
    register: 'formal',
    zhPrompt: '我想办理借记卡挂失，顺便查一下今天有没有异常转账。',
    idModel: 'Saya ingin melaporkan kehilangan kartu debit sekaligus memeriksa apakah ada transaksi mencurigakan hari ini.',
    idAlt: 'Tolong bantu blokir kartu ATM saya yang hilang dan cek mutasi rekening hari ini.',
    keyPhrases: ['kehilangan', 'kartu debit', 'mencurigakan'],
    pronunciationTip: 'mencurigakan（可疑的）重音在 ga：men-cu-ri-GA-kan；blokir 常用于口头挂失。',
    scenarioId: 'bank_rekening',
  ),
  SpeakingDrillItem(
    id: 'sp-b3-03',
    stage: 3,
    topic: '约朋友吃饭',
    register: 'casual',
    zhPrompt: '这周六晚上你有空吗？我们去试试那家新开的巴东菜吧。',
    idModel: 'Sabtu malam ini kamu ada waktu? Yuk kita coba rumah makan Padang yang baru buka itu.',
    idAlt: 'Malam Minggu nanti kosong tidak? Ayo makan bersama di restoran Padang baru.',
    keyPhrases: ['ada waktu', 'coba', 'baru buka'],
    pronunciationTip: 'yuk 是口语邀请词“走吧/一起吧”，语气轻松友好。',
  ),
  SpeakingDrillItem(
    id: 'sp-b3-04',
    stage: 3,
    topic: '问路换乘',
    register: 'neutral',
    zhPrompt: '不好意思，请问去中央车站是在这站下车，还是下一站再转线？',
    idModel: 'Maaf, untuk ke Stasiun Manggarai apakah turun di stasiun ini atau pindah jalur di stasiun berikutnya?',
    idAlt: 'Permisi, kalau mau ke stasiun pusat, turun di sini atau transit di halte depan?',
    keyPhrases: ['turun di', 'pindah jalur', 'berikutnya'],
    pronunciationTip: 'stasiun 读作 /sta-si-un/；berikutnya 尾音 -nya 表示“下一个”。',
  ),
  SpeakingDrillItem(
    id: 'sp-b3-05',
    stage: 3,
    topic: '表达不同意见',
    register: 'neutral',
    zhPrompt: '我理解你的想法，不过从成本来看，方案 B 可能更稳妥。',
    idModel: 'Saya memahami pendapat Anda, namun jika dilihat dari sisi biaya, opsi B mungkin lebih aman.',
    idAlt: 'Saya mengerti maksud Anda, tetapi dari segi anggaran, pilihan kedua lebih realistis.',
    keyPhrases: ['memahami', 'sisi biaya', 'lebih aman'],
    pronunciationTip: 'namun（然而）与 tetapi 同义但更显书面礼貌，避免和 meskipun 连用。',
  ),

  // BIPA 4 (B2)
  SpeakingDrillItem(
    id: 'sp-b4-01',
    stage: 4,
    topic: '项目延期协商',
    register: 'formal',
    zhPrompt: '由于供应商清关延迟，我们的交付日期需要往后顺延三个工作日。',
    idModel: 'Karena keterlambatan proses bea cukai dari pemasok, jadwal pengiriman kami perlu dimundurkan tiga hari kerja.',
    idAlt: 'Karena kendala kepabeanan pemasok, kami mohon penyesuaian jadwal kirim selama tiga hari kerja.',
    keyPhrases: ['keterlambatan', 'bea cukai', 'hari kerja'],
    pronunciationTip: 'bea cukai（海关）中 bea 两元音分读 /be-a/；dimundurkan＝被推迟。',
    scenarioId: 'kantor_rapat',
  ),
  SpeakingDrillItem(
    id: 'sp-b4-02',
    stage: 4,
    topic: '求职面试自我介绍',
    register: 'formal',
    zhPrompt: '我拥有三年跨境物流协调经验，能够流利使用中文和印尼语沟通。',
    idModel: 'Saya memiliki pengalaman tiga tahun di bidang koordinasi logistik lintas negara serta fasih berkomunikasi dalam bahasa Mandarin dan Indonesia.',
    idAlt: 'Saya berpengalaman tiga tahun mengoordinasikan logistik ekspor-impor dengan kemampuan dwibahasa.',
    keyPhrases: ['pengalaman', 'logistik', 'berkomunikasi'],
    pronunciationTip: 'koordinasi 两个 o 分别读清 /ko-or-di-NA-si/；fasih＝流利。',
    scenarioId: 'interview_kerja',
  ),
  SpeakingDrillItem(
    id: 'sp-b4-03',
    stage: 4,
    topic: '双语面试优势',
    register: 'formal',
    zhPrompt: '如果能加入贵公司，我希望架起中印团队之间高效沟通的桥梁。',
    idModel: 'Apabila bergabung dengan perusahaan ini, saya berharap dapat menjadi jembatan komunikasi yang efektif antara tim Tiongkok dan Indonesia.',
    idAlt: 'Jika diterima, saya ingin membantu menyelaraskan komunikasi tim pusat dan tim lokal.',
    keyPhrases: ['bergabung', 'jembatan komunikasi', 'efektif'],
    pronunciationTip: 'efektif 尾音 f 清晰爆破；Tiongkok 为印尼官方对中国的标准称呼。',
    scenarioId: 'work_hr_interview',
  ),
  SpeakingDrillItem(
    id: 'sp-b4-04',
    stage: 4,
    topic: '车间 K3 安全早会',
    register: 'formal',
    zhPrompt: '各位班组请注意，进入作业区前必须穿戴好安全帽、反光背心和绝缘鞋。',
    idModel: 'Perhatian untuk seluruh regu, sebelum memasuki area kerja wajib mengenakan helm keselamatan, rompi reflektif, dan sepatu keselamatan.',
    idAlt: 'Rekan-rekan semua, harap pastikan helm, rompi, dan sepatu pelindung isolasi dipakai sebelum masuk area produksi.',
    keyPhrases: ['area kerja', 'wajib', 'helm keselamatan'],
    pronunciationTip: 'keselamatan（安全）重音在 ma；wajib 语气坚定明确，适合早会口令。',
    scenarioId: 'work_k3_briefing',
  ),
  SpeakingDrillItem(
    id: 'sp-b4-05',
    stage: 4,
    topic: '顾及面子催进度',
    register: 'neutral',
    zhPrompt: '这份报表整体做得很用心，要是能把第三页的数据再核对一下就更完美了。',
    idModel: 'Laporan ini secara keseluruhan sudah sangat baik; akan lebih sempurna apabila data di halaman ketiga dapat diperiksa ulang.',
    idAlt: 'Kerja tim sudah bagus sekali, tinggal kita pastikan lagi angka pada halaman tiga ya.',
    keyPhrases: ['secara keseluruhan', 'sempurna', 'diperiksa ulang'],
    pronunciationTip: '印尼职场沟通重“先肯定再建议”，语气平稳柔和比直接否定更有效。',
    scenarioId: 'work_gengsi_feedback',
  ),

  // BIPA 5 (C1)
  SpeakingDrillItem(
    id: 'sp-b5-01',
    stage: 5,
    topic: 'HR 合规与节假日津贴',
    register: 'formal',
    zhPrompt: '按照印尼劳工法，正式员工除了基本工资外，还依法享有社保和开斋节津贴。',
    idModel: 'Sesuai dengan Undang-Undang Ketenagakerjaan Indonesia, karyawan tetap berhak memperoleh BPJS serta Tunjangan Hari Raya selain gaji pokok.',
    idAlt: 'Berdasarkan regulasi ketenagakerjaan, pekerja tetap mendapatkan jaminan sosial dan THR.',
    keyPhrases: ['ketenagakerjaan', 'BPJS', 'Tunjangan Hari Raya'],
    pronunciationTip: 'BPJS 逐字母读作 /be-pe-je-es/；Tunjangan Hari Raya 常简称 THR（/te-ha-er/）。',
    scenarioId: 'work_hr_compliance',
  ),
  SpeakingDrillItem(
    id: 'sp-b5-02',
    stage: 5,
    topic: '达人带货谈佣金',
    register: 'neutral',
    zhPrompt: '我们可以提供基础坑位费加阶梯佣金，同时把样品提前寄到雅加达工作室。',
    idModel: 'Kami dapat menawarkan biaya dasar ditambah komisi berjenjang, sekaligus mengirimkan sampel produk lebih awal ke studio di Jakarta.',
    idAlt: 'Skema kerja samanya berupa fee dasar plus komisi penjualan, dan sampel segera kami kirim.',
    keyPhrases: ['komisi berjenjang', 'sampel', 'lebih awal'],
    pronunciationTip: 'berjenjang（阶梯式的）中的 j 清晰发浊塞擦音；sekaligus＝同时一并。',
    scenarioId: 'work_tiktok_kol',
  ),
  SpeakingDrillItem(
    id: 'sp-b5-03',
    stage: 5,
    topic: '关务核对发票',
    register: 'formal',
    zhPrompt: '请财务复核商业发票上的 HS 编码与装箱单毛重是否完全一致。',
    idModel: 'Mohon tim keuangan memeriksa kembali kesesuaian kode HS pada faktur komersial dengan berat kotor di daftar pengepakan.',
    idAlt: 'Tolong pastikan kembali kode HS di invoice dan berat bruto di packing list sudah cocok.',
    keyPhrases: ['kode HS', 'faktur komersial', 'berat kotor'],
    pronunciationTip: 'kesesuaian（一致性）注意 su-ai 双元音过渡；faktur＝发票。',
    scenarioId: 'work_customs_tax',
  ),
  SpeakingDrillItem(
    id: 'sp-b5-04',
    stage: 5,
    topic: '危机公关回应',
    register: 'formal',
    zhPrompt: '我们高度重视用户的每一条反馈，目前技术团队已启动排查并将在两小时内发布说明。',
    idModel: 'Kami sangat menghargai setiap masukan pengguna; saat ini tim teknis telah memulai penelusuran dan akan merilis penjelasan dalam dua jam.',
    idAlt: 'Kami menanggapi serius keluhan pelanggan dan tim teknis sedang menangani kendala tersebut.',
    keyPhrases: ['menghargai', 'tim teknis', 'penjelasan'],
    pronunciationTip: 'penelusuran（排查追踪）重音在 su；保持冷静沉稳的语速。',
  ),
  SpeakingDrillItem(
    id: 'sp-b5-05',
    stage: 5,
    topic: '跨文化冲突协调',
    register: 'formal',
    zhPrompt: '与其互相指责，不如我们先把各自面临的瓶颈摊开来，共同找一个折中方案。',
    idModel: 'Daripada saling menyalahkan, lebih baik kita memetakan kendala masing-masing dan mencari solusi jalan tengah bersama.',
    idAlt: 'Sebaiknya kita fokus mencari titik temu dari kendala yang ada daripada saling menyalahkan.',
    keyPhrases: ['daripada', 'kendala', 'jalan tengah'],
    pronunciationTip: 'daripada…lebih baik… 为地道对比句式；jalan tengah＝折中方案。',
  ),

  // BIPA 6 (C2)
  SpeakingDrillItem(
    id: 'sp-b6-01',
    stage: 6,
    topic: '行业峰会主旨发言',
    register: 'formal',
    zhPrompt: '数字基础设施的互联互通，正在重塑东南亚供应链的韧性与区域竞争力。',
    idModel: 'Konektivitas infrastruktur digital kini membentuk ulang ketahanan rantai pasok serta daya saing kawasan Asia Tenggara.',
    idAlt: 'Integrasi infrastruktur digital menjadi pilar utama penguatan rantai pasok di Asia Tenggara.',
    keyPhrases: ['infrastruktur digital', 'rantai pasok', 'daya saing'],
    pronunciationTip: 'konektivitas 与 ketahanan 在正式演讲中重音清晰、句间适当停顿。',
  ),
  SpeakingDrillItem(
    id: 'sp-b6-02',
    stage: 6,
    topic: '商务合同条款谈判',
    register: 'formal',
    zhPrompt: '关于不可抗力条款，我方建议明确列明自然灾害与政策变动下的免责边界及通知时限。',
    idModel: 'Terkait klausul keadaan kahar, pihak kami mengusulkan pencantuman batas pembebasan tanggung jawab serta tenggat pemberitahuan akibat bencana atau perubahan regulasi.',
    idAlt: 'Untuk pasal force majeure, kami sarankan rincian batas risiko dan batas waktu pelaporan tertulis.',
    keyPhrases: ['keadaan kahar', 'tanggung jawab', 'regulasi'],
    pronunciationTip: 'keadaan kahar 为印尼法律标准译名（不可抗力）；pencantuman＝列明、写入。',
  ),
  SpeakingDrillItem(
    id: 'sp-b6-03',
    stage: 6,
    topic: '投融资路演总结',
    register: 'formal',
    zhPrompt: '归根结底，本土化运营不只是翻译界面，而是深入理解当地消费者的决策逻辑。',
    idModel: 'Pada akhirnya, lokalisasi operasional bukan sekadar menerjemahkan antarmuka, melainkan memahami secara mendalam pola pengambilan keputusan konsumen lokal.',
    idAlt: 'Intinya, strategi lokal menuntut pemahaman mendalam atas perilaku konsumen setempat.',
    keyPhrases: ['bukan sekadar', 'melainkan', 'konsumen lokal'],
    pronunciationTip: 'bukan…melainkan…（不是……而是……）注意句中停顿与语调对照。',
  ),
  SpeakingDrillItem(
    id: 'sp-b6-04',
    stage: 6,
    topic: '学术答辩回应',
    register: 'formal',
    zhPrompt: '感谢评审老师提出的宝贵问题，这一样本局限性确实值得我们在后续研究中进一步扩大验证。',
    idModel: 'Terima kasih atas pertanyaan berharga dari dewan penguji; keterbatasan sampel ini memang layak kami perluas dalam penelitian lanjutan.',
    idAlt: 'Kami mengapresiasi masukan penguji dan akan memperluas cakupan sampel pada studi berikutnya.',
    keyPhrases: ['dewan penguji', 'keterbatasan sampel', 'penelitian lanjutan'],
    pronunciationTip: 'mengapresiasi（赞赏感谢）读作 /meng-a-pre-si-A-si/，语速从容自信。',
  ),
  SpeakingDrillItem(
    id: 'sp-b6-05',
    stage: 6,
    topic: '绿色能源合作愿景',
    register: 'formal',
    zhPrompt: '只要双方秉持互利共赢原则，中印在清洁能源与绿色港口领域的合作前景必将更加广阔。',
    idModel: 'Selama kedua pihak berpegang pada prinsip saling menguntungkan, prospek kerja sama energi bersih dan pelabuhan hijau akan semakin luas.',
    idAlt: 'Dengan prinsip saling menguntungkan, kemitraan transisi energi kedua negara akan terus berkembang.',
    keyPhrases: ['saling menguntungkan', 'energi bersih', 'pelabuhan hijau'],
    pronunciationTip: 'kerja sama 必须分写；menguntungkan 重音在 tung，发音饱满。',
  ),

  // BIPA 7 (C2)
  SpeakingDrillItem(
    id: 'sp-b7-01',
    stage: 7,
    topic: '外交周年致辞',
    register: 'formal',
    zhPrompt: '值此两国建交周年之际，我谨代表代表团，向长期致力于人文交流的各界人士致以崇高敬意。',
    idModel: 'Dalam rangka peringatan hubungan diplomatik kedua negara, atas nama delegasi, saya menyampaikan penghargaan setinggi-tingginya kepada semua pihak yang selama ini berkomitmen memajukan pertukaran budaya.',
    idAlt: 'Pada kesempatan bersejarah ini, saya mewakili delegasi menyampaikan terima kasih kepada para pegiat pertukaran budaya kedua negara.',
    keyPhrases: ['atas nama delegasi', 'penghargaan', 'pertukaran budaya'],
    pronunciationTip: 'setinggi-tingginya 是外交辞令的固定搭配；atas nama delegasi 之后稍作停顿，语调庄重平稳。',
  ),
  SpeakingDrillItem(
    id: 'sp-b7-02',
    stage: 7,
    topic: '学术研讨会质询',
    register: 'formal',
    zhPrompt: '恕我直言，您的结论建立在样本自选择偏差之上，因果推断恐怕难以成立。',
    idModel: 'Mohon maaf sebelumnya, kesimpulan Bapak tampaknya bertumpu pada sampel yang mengandung bias seleksi diri sehingga klaim hubungan kausal sulit dipertahankan.',
    idAlt: 'Dengan segala hormat, desain sampel tersebut berisiko bias sehingga inferensi kausalnya perlu ditinjau kembali.',
    keyPhrases: ['bias', 'hubungan kausal', 'sampel'],
    pronunciationTip: '学术质疑先用 Mohon maaf sebelumnya 或 Dengan segala hormat 缓冲语气，再陈述论据，语速平稳克制。',
  ),
  SpeakingDrillItem(
    id: 'sp-b7-03',
    stage: 7,
    topic: '条例草案听证陈述',
    register: 'formal',
    zhPrompt: '本条例草案如不设豁免条款，将给微型企业带来不成比例的合规负担。',
    idModel: 'Apabila rancangan peraturan ini tidak memuat klausul pengecualian, usaha mikro akan menanggung beban kepatuhan yang tidak proporsional.',
    idAlt: 'Tanpa ketentuan pengecualian, rancangan regulasi ini berpotensi memberatkan pelaku usaha mikro secara tidak proporsional.',
    keyPhrases: ['rancangan peraturan', 'pengecualian', 'beban kepatuhan'],
    pronunciationTip: 'Apabila… 条件从句后停顿，再重读 tidak proporsional 突出论点；rancangan peraturan＝条例草案。',
  ),
  SpeakingDrillItem(
    id: 'sp-b7-04',
    stage: 7,
    topic: '新闻发布会答问',
    register: 'formal',
    zhPrompt: '关于媒体关注的数据安全问题，我们已委托独立第三方开展全面审计，结果将依法向社会公开。',
    idModel: 'Menanggapi kekhawatiran media mengenai keamanan data, kami telah menunjuk auditor independen untuk melakukan audit menyeluruh, dan hasilnya akan diumumkan kepada publik sesuai dengan ketentuan hukum.',
    idAlt: 'Terkait isu keamanan data, audit menyeluruh oleh pihak independen sedang berjalan dan hasilnya akan kami sampaikan secara terbuka.',
    keyPhrases: ['keamanan data', 'auditor independen', 'menyeluruh'],
    pronunciationTip: 'Menanggapi… 是发布会标准回应开头；menyeluruh＝全面，避免口语 semuanya。',
  ),
  SpeakingDrillItem(
    id: 'sp-b7-05',
    stage: 7,
    topic: '文学讲座·意象分析',
    register: 'formal',
    zhPrompt: '诗人以潮汐的意象隐喻离散族群的乡愁：离开从来不是终点，而是一次又一次的归来。',
    idModel: 'Sang penyair menggunakan citraan pasang surut sebagai metafora kerinduan kaum diaspora: kepergian tidak pernah menjadi akhir, melainkan kepulangan yang terus berulang.',
    idAlt: 'Melalui metafora pasang surut, penyair menggambarkan rindu diaspora sebagai siklus pergi dan pulang yang tak berkesudahan.',
    keyPhrases: ['pasang surut', 'metafora', 'diaspora'],
    pronunciationTip: 'citraan＝意象（文学术语）；冒号后放慢语速，tidak pernah… melainkan… 形成对照节奏。',
  ),
];

const Set<String> _kSpeakNegators = {
  'tidak',
  'bukan',
  'belum',
  'jangan',
  'tanpa',
  'tak',
  'nggak',
  'gak',
  'enggak',
  'ngga',
  'ndak',
  'tiada',
  'takkan',
  'tidaklah',
  'bukanlah',
  'belumlah',
  'janganlah',
};

int _countSpeakNegators(String text) {
  final words = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  return words.where(_kSpeakNegators.contains).length;
}

class SpeakingEvalReport {
  final double score;
  final List<TranslationDiffSeg> diffs;
  final List<String> hitPhrases;
  final List<String> missedPhrases;
  final List<EydIssue> eydIssues;
  final List<String> stemVoiceHints;
  final bool polarityMismatch;
  final String coachingTip;

  const SpeakingEvalReport({
    required this.score,
    required this.diffs,
    required this.hitPhrases,
    required this.missedPhrases,
    this.eydIssues = const [],
    this.stemVoiceHints = const [],
    this.polarityMismatch = false,
    required this.coachingTip,
  });
}

SpeakingEvalReport evaluateSpeakingTranscript(
  SpeakingDrillItem item,
  String spokenText,
) {
  final clean = spokenText.trim();
  if (clean.isEmpty) {
    return SpeakingEvalReport(
      score: 0,
      diffs: const [],
      hitPhrases: const [],
      missedPhrases: item.keyPhrases,
      coachingTip: '请先录音转写或输入你的印尼语口语表达。',
    );
  }

  final s1 = chrfPlusPlus(clean, item.idModel);
  final s2 = item.idAlt.isNotEmpty ? chrfPlusPlus(clean, item.idAlt) : 0.0;
  final bestRef = s2 > s1 ? item.idAlt : item.idModel;
  var score = math.max(s1, s2);

  final normUser = clean.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ');
  final userWordCount = normUser
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;
  final refWordCount = bestRef
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;
  final hits = <String>[];
  final misses = <String>[];
  for (final kp in item.keyPhrases) {
    final normKp = kp.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ').trim();
    final matched = normKp.isNotEmpty &&
        RegExp('(?:^|\\s)${RegExp.escape(normKp)}(?:\\s|\$)').hasMatch(normUser);
    if (matched) {
      hits.add(kp);
    } else {
      misses.add(kp);
    }
  }

  final eyd = runEydVDiagnostics(clean);
  if (eyd.isNotEmpty) {
    score = math.max(0.0, score - math.min(18.0, eyd.length * 6.0));
  }

  final userNeg = _countSpeakNegators(clean);
  final refNeg = _countSpeakNegators(bestRef);
  final polarityMismatch = userNeg != refNeg;
  if (polarityMismatch) {
    score = math.min(score, 45.0);
  } else if (item.keyPhrases.isNotEmpty &&
      hits.length == item.keyPhrases.length &&
      eyd.isEmpty &&
      score >= 45.0 &&
      userWordCount >= (refWordCount * 0.5).ceil() &&
      score < 72.0) {
    score = math.max(score, 72.0);
  }

  final diffs = wordLevelLcsDiff(clean, bestRef, isChinese: false);
  final stemHints = detectStemVoiceHints(clean, bestRef);

  final tip = polarityMismatch
      ? '注意否定词（tidak / bukan / jangan）表达与原意相反，建议重新复述一遍。'
      : (misses.isEmpty
          ? '核心交际词已全部命中，可对照参考句进一步打磨语序与连读。'
          : '建议补全核心表达：${misses.join("、")}。');

  return SpeakingEvalReport(
    score: score,
    diffs: diffs,
    hitPhrases: hits,
    missedPhrases: misses,
    eydIssues: eyd,
    stemVoiceHints: stemHints,
    polarityMismatch: polarityMismatch,
    coachingTip: tip,
  );
}

/// 口语陪练 FSRS 间隔复习进度（随备份包 `speaking_progress_v1` 持久化）。
class SpeakingProgress {
  static const List<int> _dayIntervals = [3, 7, 18, 45];

  final Set<String> doneIds;
  final Set<String> wrongIds;
  final Map<String, int> nextReviewMs;
  final Map<String, int> masteryReps;

  const SpeakingProgress({
    this.doneIds = const {},
    this.wrongIds = const {},
    this.nextReviewMs = const {},
    this.masteryReps = const {},
  });

  bool isDueReview(String itemId, int nowMs) {
    final due = nextReviewMs[itemId];
    return due != null && due <= nowMs;
  }

  int dueReviewCount(Iterable<String> candidateIds, int nowMs) {
    var count = 0;
    for (final id in candidateIds) {
      if (isDueReview(id, nowMs)) count++;
    }
    return count;
  }

  SpeakingProgress recordResult(
    String itemId, {
    required bool mastered,
    int? nowMs,
  }) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    const dayMs = 86400000;
    final nextDone = {...doneIds};
    final nextWrong = {...wrongIds};
    final nextDue = {...nextReviewMs};
    final nextReps = {...masteryReps};

    if (mastered) {
      nextDone.add(itemId);
      nextWrong.remove(itemId);
      final reps = (nextReps[itemId] ?? 0) + 1;
      nextReps[itemId] = reps;
      final days = _dayIntervals[math.min(reps - 1, _dayIntervals.length - 1)];
      nextDue[itemId] = now + days * dayMs;
    } else {
      nextWrong.add(itemId);
      nextReps[itemId] = 0;
      nextDue[itemId] = now + dayMs;
    }

    return SpeakingProgress(
      doneIds: nextDone,
      wrongIds: nextWrong,
      nextReviewMs: nextDue,
      masteryReps: nextReps,
    );
  }

  String toJsonString() => jsonEncode({
        'done': doneIds.toList(),
        'wrong': wrongIds.toList(),
        'nextReviewMs': nextReviewMs,
        'masteryReps': masteryReps,
      });

  factory SpeakingProgress.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const SpeakingProgress();
    try {
      final obj = jsonDecode(raw);
      if (obj is! Map) return const SpeakingProgress();
      Set<String> readSet(String k) => {
            for (final v in (obj[k] as List? ?? const []))
              if (v != null && v.toString().isNotEmpty) v.toString(),
          };
      Map<String, int> readIntMap(String k) {
        final rawMap = obj[k];
        if (rawMap is! Map) return const {};
        return {
          for (final e in rawMap.entries)
            if (e.value is num) e.key.toString(): (e.value as num).toInt(),
        };
      }

      return SpeakingProgress(
        doneIds: readSet('done'),
        wrongIds: readSet('wrong'),
        nextReviewMs: readIntMap('nextReviewMs'),
        masteryReps: readIntMap('masteryReps'),
      );
    } catch (_) {
      return const SpeakingProgress();
    }
  }
}
