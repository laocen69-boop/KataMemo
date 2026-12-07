library;

part 'reader_folklore.dart';
part 'reader_chapters.dart';

enum ReadingLevel {
  beginner('初级'),
  intermediate('中级'),
  advanced('进阶');

  final String label;
  const ReadingLevel(this.label);
}

enum ArticleCategory {
  folklore('神话寓言'),
  daily('实用场景');

  final String label;
  const ArticleCategory(this.label);
}

class ArticleChapter {
  final String title;
  final String titleZh;
  final List<String> paragraphs;
  final List<String> translations;

  const ArticleChapter({
    required this.title,
    required this.titleZh,
    required this.paragraphs,
    required this.translations,
  });
}

class BuiltInArticle {
  final String id;
  final String title;
  final String titleZh;
  final ReadingLevel level;
  final ArticleCategory category;
  final String topic;
  final String? region;
  final List<String> paragraphs;
  final List<String> translations;
  final List<ArticleChapter> chapters;
  final List<String> characters;
  final String tip;
  final String? culturalNote;
  final String? historicalNote;
  final String? moral;
  final List<String> keyExpressions;

  const BuiltInArticle({
    required this.id,
    required this.title,
    required this.titleZh,
    required this.level,
    this.category = ArticleCategory.daily,
    required this.topic,
    this.region,
    this.paragraphs = const [],
    this.translations = const [],
    this.chapters = const [],
    this.characters = const [],
    required this.tip,
    this.culturalNote,
    this.historicalNote,
    this.moral,
    this.keyExpressions = const [],
  });

  bool get isMultiChapter => chapters.isNotEmpty;

  String get fullText => chapters.isNotEmpty
      ? [for (final c in chapters) c.paragraphs.join('\n\n')].join('\n\n')
      : paragraphs.join('\n\n');

  int get totalWordEst => fullText
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .length;
}

BuiltInArticle? builtInArticleById(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final a in kBuiltInArticles) {
    if (a.id == id) return a;
  }
  return null;
}

final Set<String> _chapterIds = {
  for (final c in kChapterFolkloreArticles) c.id,
};

final List<BuiltInArticle> kBuiltInArticles = [
  ...kChapterFolkloreArticles,
  for (final f in kFolkloreArticles)
    if (!_chapterIds.contains(f.id)) f,
  ..._kDailyArticles,
];

const List<BuiltInArticle> _kDailyArticles = [

  BuiltInArticle(
    id: 'beg-market',
    title: 'Pagi di Pasar Tradisional',
    titleZh: '清晨的传统菜市场',
    level: ReadingLevel.beginner,
    topic: '日常采购',
    paragraphs: [
      'Pagi ini cuaca di Jakarta sangat cerah. Saya pergi ke pasar bersama ibu untuk membeli buah segar, sayuran, dan ikan.',
      'Di pasar, ibu memilih jeruk manis dan bayam hijau, sedangkan saya membantu membawa tas belanja. Penjualnya ramah, sehingga kami merasa senang berbelanja di sana.',
    ],
    translations: [
      '今天早上雅加达天气非常晴朗。我和妈妈一起去市场买新鲜水果、蔬菜和鱼。',
      '在市场里，妈妈挑选甜橙和绿菠菜，而我帮忙拎购物袋。摊主很热情，所以我们在那里买得很开心。',
    ],
    tip: '注意介词 di pasar（在市场）与 ke pasar（去市场）都分写；sedangkan 前加逗号表对比「而……」。',
  ),
  BuiltInArticle(
    id: 'beg-warung',
    title: 'Makan Siang di Warung Sederhana',
    titleZh: '街头小馆的午餐',
    level: ReadingLevel.beginner,
    topic: '点餐饮食',
    paragraphs: [
      'Pada jam istirahat, kami makan siang di warung dekat kantor. Tempatnya kecil, tetapi bersih dan selalu ramai oleh pekerja.',
      'Saya memesan nasi goreng dan es teh manis, lalu teman saya memilih soto ayam hangat. Harga makanannya cukup terjangkau, hanya Rp25.000 per orang.',
    ],
    translations: [
      '午休时间，我们在办公室附近的小馆子吃午饭。地方虽然不大，但很干净，总是坐满上班族。',
      '我点了炒饭和冰甜茶，朋友则选了热乎的鸡丝汤。餐费很实惠，每人只要两万五千印尼盾。',
    ],
    tip: '货币写法 Rp25.000 中间不留空格、千位用圆点；tetapi 前记得加逗号。',
  ),
  BuiltInArticle(
    id: 'beg-commute',
    title: 'Berangkat Kerja Naik Kereta',
    titleZh: '搭轻轨去上班',
    level: ReadingLevel.beginner,
    topic: '城市通勤',
    paragraphs: [
      'Setiap hari Senin sampai Jumat, Rina berangkat ke kantor pada pukul tujuh pagi. Dia berjalan kaki selama sepuluh menit menuju stasiun kereta terdekat.',
      'Di dalam kereta, Rina sering membaca buku atau mendengarkan audio kosakata bahasa Indonesia. Cara ini membuat waktu perjalanannya terasa lebih singkat dan bermanfaat.',
    ],
    translations: [
      '每周一到周五，Rina 早上七点出门去上班。她步行十分钟前往最近的地铁站。',
      '在车厢里，Rina 经常看书或听印尼语词汇音频。这样做让她的通勤时间显得更短、也更有收获。',
    ],
    tip: '星期名 Senin / Jumat 首字母大写，但 hari 小写；bahasa 小写而 Indonesia 大写。',
  ),
  BuiltInArticle(
    id: 'beg-weekend',
    title: 'Akhir Pekan di Taman Kota',
    titleZh: '城市公园的周末时光',
    level: ReadingLevel.beginner,
    topic: '休闲生活',
    paragraphs: [
      'Pada hari Minggu sore, banyak keluarga datang ke taman kota untuk berolahraga ringan. Anak-anak bermain bola di lapangan rumput, sementara orang tua duduk santai di bangku.',
      'Udara sore terasa sejuk setelah hujan turun sebentar. Sebelum pulang, kami membeli air mineral dan jagung bakar di pintu keluar taman.',
    ],
    translations: [
      '周日下午，许多家庭来到城市公园做轻度运动。孩子们在草坪上踢球，家长们则在长椅上悠闲坐着。',
      '下过一阵小雨后，傍晚的空气格外凉爽。回家前，我们在公园出口买了矿泉水和烤玉米。',
    ],
    tip: 'anak-anak 用连字符复叠表示「孩子们」；「一阵小雨后」可用 setelah hujan turun sebentar。',
  ),

  BuiltInArticle(
    id: 'mid-campus',
    title: 'Belajar Kelompok di Perpustakaan',
    titleZh: '图书馆里的小组学习',
    level: ReadingLevel.intermediate,
    topic: '校园学习',
    paragraphs: [
      'Menjelang ujian akhir semester, ruang baca perpustakaan kampus selalu penuh sejak pagi. Mahasiswa datang berkelompok untuk berdiskusi, merangkum materi, dan saling menguji pemahaman.',
      'Walaupun tugas kuliah cukup padat, suasana belajar yang tertib membantu kami lebih fokus. Jika ada istilah yang sulit dipahami, kami segera mencarinya di kamus resmi.',
    ],
    translations: [
      '临近期末考试，学校图书馆的阅览室从一大早就座无虚席。大学生们成群结队前来讨论、梳理重点，并互相抽查理解情况。',
      '尽管课程作业相当繁重，安静有序的学习氛围还是帮助我们更加专注。遇到难懂的术语，我们会立刻查权威词典。',
    ],
    tip: 'berkelompok（成群地）、berdiskusi（讨论）都是 ber- 不及物动词；dipahami 为被动「被理解」。',
  ),
  BuiltInArticle(
    id: 'mid-digital',
    title: 'Transformasi Digital di Daerah',
    titleZh: '地方城市的数字化转型',
    level: ReadingLevel.intermediate,
    topic: '数码社会',
    paragraphs: [
      'Pemerintah Indonesia terus mendorong transformasi digital di berbagai daerah agar layanan publik semakin cepat. Kini warga dapat mengurus surat administrasi, membayar tagihan, dan mendaftar antrean secara daring.',
      'Di sisi lain, pelatihan literasi digital bagi pelaku usaha kecil juga diperluas. Dengan memanfaatkan aplikasi pembayaran nontunai, transaksi harian di toko lokal menjadi lebih rapi dan tercatat otomatis.',
    ],
    translations: [
      '印尼政府持续推动各地数字化转型，以提升公共服务效率。如今民众可以在线办理行政证明、缴付账单和预约排队。',
      '另一方面，面向小微商户的数字素养培训也在扩大。借助无现金支付应用，本地小店的日常交易变得更规范且自动留痕。',
    ],
    tip: 'secara daring（线上地）是高频新闻副词短语，与 secara luring（线下地）相对应。',
  ),
  BuiltInArticle(
    id: 'mid-yogyakarta',
    title: 'Menjelajahi Budaya di Yogyakarta',
    titleZh: '探访日惹文化古城',
    level: ReadingLevel.intermediate,
    topic: '文化旅游',
    paragraphs: [
      'Kota Yogyakarta di Pulau Jawa terkenal sebagai pusat seni, tradisi, dan pendidikan. Setiap tahun, wisatawan dalam negeri maupun mancanegara datang untuk melihat langsung proses pembuatan batik tulis.',
      'Selain mengunjungi keraton, pengunjung gemar mencicipi hidangan khas seperti gudeg dan bakpia hangat. Keramahan penduduk setempat membuat siapa pun merasa betah berlama-lama.',
    ],
    translations: [
      '位于爪哇岛的日惹市以艺术、传统与教育中心闻名。每年都有国内外游客慕名前来，近距离观看手绘蜡染的制作过程。',
      '除了参观王宫，游客们还喜欢品尝菠萝蜜炖菜和热绿豆饼等地道美食。当地居民的热情好客让任何人都会流连忘返。',
    ],
    tip: 'siapa pun（任何人）中 pun 要分写；而固定连词 maupun、walaupun 连写。',
  ),
  BuiltInArticle(
    id: 'mid-workplace',
    title: 'Rapat Mingguan Tim Produk',
    titleZh: '产品团队的每周例会',
    level: ReadingLevel.intermediate,
    topic: '职场沟通',
    paragraphs: [
      'Setiap hari Senin pagi, tim kami mengadakan rapat singkat selama tiga puluh menit. Masing-masing anggota menyampaikan capaian pekan lalu, kendala teknis yang dihadapi, serta rencana kerja berikutnya.',
      'Manajer proyek selalu mengingatkan agar kami menulis catatan rapat dengan jelas. Dengan komunikasi yang terbuka, kesalahpahaman antardivisi dapat dicegah sejak awal.',
    ],
    translations: [
      '每周一早上，我们团队都会召开三十分钟的简短例会。每位成员汇报上周进展、遇到的技术难点以及接下来的工作计划。',
      '项目经理总是提醒大家把会议纪要写清楚。保持坦诚沟通，就能从源头避免跨部门之间的误解。',
    ],
    tip: '前缀 antar-（跨……、……之间）连写，如 antardivisi（跨部门）、antarnegara（国与国之间）。',
  ),
  BuiltInArticle(
    id: 'mid-indonesia-geo',
    title: 'Geografi dan Iklim Kepulauan Indonesia',
    titleZh: '印尼群岛的地理与气候',
    level: ReadingLevel.intermediate,
    topic: '印尼地理',
    paragraphs: [
      'Indonesia merupakan negara kepulauan terbesar di dunia yang membentang di sepanjang garis khatulistiwa, di antara Samudra Hindia dan Samudra Pasifik. Wilayahnya terdiri atas lebih dari tujuh belas ribu pulau, termasuk lima pulau utama, yaitu Sumatra, Jawa, Kalimantan, Sulawesi, dan Papua.',
      'Karena terletak di wilayah tropis, Indonesia mengenal dua musim utama sepanjang tahun, yakni musim hujan dan musim kemarau. Suhu udara di daerah dataran rendah umumnya hangat dan lembap, sedangkan kawasan pegunungan terasa jauh lebih sejuk.',
      'Selain kekayaan laut yang luas, negara ini juga berada di jalur cincin api sehingga memiliki banyak gunung berapi aktif. Abu vulkanik yang dihasilkan selama ribuan tahun justru menyuburkan tanah pertanian di berbagai pulau, terutama di Pulau Jawa dan Pulau Bali.',
    ],
    translations: [
      '印度尼西亚是世界上最大的群岛国家，横跨赤道沿线，位于印度洋与太平洋之间。其领土由一万七千多座岛屿组成，其中包括苏门答腊、爪哇、加里曼丹、苏拉威西和巴布亚五大主岛。',
      '由于地处热带地区，印尼全年主要分为雨季和旱季两个季节。低地平原的气温通常温暖而潮湿，而山区则凉爽得多。',
      '除了辽阔的海洋资源外，该国也位于环太平洋火山带上，因此拥有众多活火山。数千年来积累的火山灰反而肥沃了各岛的农田，尤以爪哇岛和巴厘岛最为显著。',
    ],
    tip: '注意标准拼写：Sumatra（不写 *Sumatera）、lembap（潮湿，不写 *lembab）；地理专名中的类属词与专名一并大写（Samudra Hindia、Pulau Jawa）；sedangkan 前加逗号。',
  ),

  BuiltInArticle(
    id: 'adv-asean',
    title: 'Kerja Sama Ekonomi Asia Tenggara',
    titleZh: '东南亚区域经贸合作',
    level: ReadingLevel.advanced,
    topic: '东盟经贸',
    paragraphs: [
      'Kerja sama ekonomi di kawasan Asia Tenggara semakin diperkuat melalui pengembangan infrastruktur logistik dan konektivitas pelabuhan. Jalur distribusi yang lebih efisien diharapkan mampu memangkas biaya pengiriman barang lintas negara.',
      'Para pelaku industri menilai bahwa kepastian regulasi dan kemudahan perizinan merupakan kunci utama menarik investasi jangka panjang. Apabila rantai pasok regional semakin terintegrasi, daya saing ekspor kawasan pun ikut meningkat.',
    ],
    translations: [
      '通过完善物流基础设施与港口互联互通，东南亚地区的经贸合作正不断深化。更高效的配送通道有望削减跨境货运成本。',
      '业界人士认为，法规确定性与审批便利度是吸引长期投资的核心关键。若区域供应链进一步融合，本地出口竞争力也会随之提升。',
    ],
    tip: 'kerja sama（合作）分写，memangkas 词根为 pangkas（p 脱落同化），pun 在此作「也」分写。',
  ),
  BuiltInArticle(
    id: 'adv-green',
    title: 'Peluang Energi Terbarukan di Nusantara',
    titleZh: '群岛国家的可再生能源机遇',
    level: ReadingLevel.advanced,
    topic: '环保科技',
    paragraphs: [
      'Sebagai negara kepulauan di garis khatulistiwa, Indonesia memiliki potensi besar dalam pengembangan tenaga surya, panas bumi, dan tenaga air. Pemanfaatan energi bersih tersebut menjadi langkah strategis untuk menekan emisi karbon secara bertahap.',
      'Namun, transisi energi memerlukan dukungan teknologi penyimpanan daya serta jaringan listrik yang andal. Keterlibatan perguruan tinggi dalam riset material baterai diharapkan mampu mempercepat kemandirian energi nasional.',
    ],
    translations: [
      '作为地处赤道的群岛国家，印尼在太阳能、地热能与水电开发方面潜力巨大。善用这些清洁能源，是分阶段降低碳排放的战略之举。',
      '然而，能源转型离不开储能技术与稳定电网的支撑。高校参与电池材料研发，有望加速国家能源自主进程。',
    ],
    tip: 'andal（可靠）在标准拼写中不加 h（不写 *handal）；ke-...-an 构成抽象名词 kemandirian（自主性）。',
  ),
  BuiltInArticle(
    id: 'adv-health',
    title: 'Menjaga Keseimbangan Hidup di Kota Besar',
    titleZh: '在大都市中保持生活平衡',
    level: ReadingLevel.advanced,
    topic: '现代健康',
    paragraphs: [
      'Ritme kerja yang cepat di kota besar kerap membuat sebagian orang mengabaikan pola tidur dan asupan gizi seimbang. Padahal, kelelahan berkepanjangan dapat menurunkan konsentrasi serta daya tahan tubuh.',
      'Para ahli kesehatan menyarankan kebiasaan sederhana, seperti membatasi paparan layar sebelum tidur dan menyisihkan waktu untuk berjalan santai. Perubahan kecil yang dilakukan secara konsisten justru memberikan dampak positif jangka panjang.',
    ],
    translations: [
      '大城市快节奏的工作常让不少人忽视作息规律与均衡营养。殊不知，长期劳累会削弱专注力并降低身体免疫力。',
      '健康专家建议从简单习惯做起，比如睡前减少屏幕蓝光暴露、留出时间散步放松。能够持之以恒的小改变，往往能带来长远的积极影响。',
    ],
    tip: '词缀 ke-...-an 表状态（keseimbangan 平衡、kelelahan 疲劳），consisten 写作 konsisten。',
  ),
  BuiltInArticle(
    id: 'adv-education',
    title: 'Peran Kecerdasan Buatan dalam Pendidikan',
    titleZh: '人工智能在现代教育中的角色',
    level: ReadingLevel.advanced,
    topic: '教育观察',
    paragraphs: [
      'Perkembangan kecerdasan buatan membuka peluang baru bagi pembelajaran bahasa yang lebih personal dan adaptif. Sistem latihan modern kini dapat menyesuaikan tingkat kesulitan soal berdasarkan catatan kesalahan masing-masing pelajar.',
      'Meskipun demikian, teknologi tetap berperan sebagai alat bantu, bukan pengganti interaksi manusia. Kemampuan berpikir kritis, berempati, dan berdiskusi secara etis tetap perlu diasah melalui bimbingan pengajar di kelas.',
    ],
    translations: [
      '人工智能的发展为更加个性化、自适应的语言学习打开了新空间。现代练习系统如今能够根据每位学习者的错题记录动态调整题目难度。',
      '尽管如此，技术依然只是辅助工具，而非人际互动的替代品。批判性思维、共情力与合乎伦理的讨论能力，仍有赖课堂上教师的引导锤炼。',
    ],
    tip: 'kecerdasan buatan 即「人工智能（AI）」；diasah 为 asah（磨炼）的被动式「被锤炼」。',
  ),
  BuiltInArticle(
    id: 'adv-indonesia-biodiversity',
    title: 'Keanekaragaman Hayati Nusantara',
    titleZh: '印尼群岛的生物多样性',
    level: ReadingLevel.advanced,
    topic: '生态百科',
    paragraphs: [
      'Sebagai salah satu negara megabiodiversitas di dunia, Indonesia menyimpan kekayaan flora dan fauna yang sangat beragam, baik di hutan hujan tropis maupun di ekosistem terumbu karang. Letak geografis yang mempertemukan kawasan biogeografi Asia dan Australia melahirkan berbagai spesies endemik yang tidak ditemukan di belahan bumi lain.',
      'Di daratan, satwa langka seperti komodo di Nusa Tenggara Timur, orang utan di Sumatra dan Kalimantan, serta cenderawasih di Papua menjadi simbol penting pelestarian alam. Sementara itu, di perairan timur Nusantara, kawasan Segitiga Terumbu Karang menjadi rumah bagi ribuan jenis ikan dan ratusan spesies koral.',
      'Menjaga kelestarian lingkungan tersebut memerlukan kerja sama antara masyarakat lokal, peneliti, dan pengelola taman nasional. Pengelolaan ekowisata yang bertanggung jawab diharapkan mampu mendukung perekonomian warga sekitar sekaligus melindungi habitat alami bagi generasi mendatang.',
    ],
    translations: [
      '作为世界上生物多样性最丰富的国家之一，印度尼西亚无论在热带雨林还是珊瑚礁生态系统中，都蕴藏着极为多样的动植物资源。连接亚洲与澳大利亚两大生物地理区的独特位置，孕育了众多地球其他地方所没有的特有物种。',
      '在陆地上，东努沙登加拉的科莫多巨蜥、苏门答腊与加里曼丹的红毛猩猩，以及巴布亚的天堂鸟，都是自然保护的重要象征。与此同时，在群岛东部海域，珊瑚大三角区栖息着数千种鱼类与数百种珊瑚。',
      '守护这些生态财富需要当地社区、科研人员与国家公园管理方的共同协作。负责任的生态旅游管理有望在带动周边居民经济的同时，为子孙后代守住自然栖息地。',
    ],
    tip: 'keanekaragaman hayati 即「生物多样性」；注意规范写法：cenderawasih（不写 *cendrawasih）、kerja sama 与 bertanggung jawab 均分写、maupun 连写。',
  ),
];
