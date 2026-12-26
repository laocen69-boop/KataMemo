/// 原创分级印尼语精读短文库（26 篇：14 篇印尼神话寓言 + 12 篇实用场景，EYD V 规范）。
///
/// 100% 原创教学语料，零外部版权风险，支持离线与网页端零外跳对照精读，
/// 并附地域、文化背景、寓意与核心表达，供阅读卡片与 AI 助手辅助讲解。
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
  // ---- 实用场景（原有 12 篇保留）----
  // ---- 初级（4 篇）----
  BuiltInArticle(
    id: 'beg-market',
    title: 'Pagi di Pasar Tradisional',
    titleZh: '清晨的传统菜市场',
    level: ReadingLevel.beginner,
    topic: '日常采购',
    paragraphs: [
      'Pagi ini cuaca di Jakarta sangat cerah. Pada pukul setengah tujuh, saya pergi ke pasar tradisional bersama ibu untuk membeli buah segar, sayuran, dan ikan.',
      'Suasana pasar sudah ramai sejak pagi. Banyak pedagang menata barang dagangan di meja kayu sambil menyapa pelanggan dengan ramah. Kami berjalan pelan dari satu kios ke kios lain sambil melihat daftar belanja.',
      'Di kios buah, ibu memilih jeruk manis, pisang, dan pepaya matang, sedangkan saya membantu membawa tas belanja. Setelah itu, kami membeli bayam hijau, wortel, dan dua ekor ikan segar untuk makan malam.',
      'Harga di pasar tradisional cukup murah dan kualitasnya masih segar. Sebelum pulang ke rumah, ibu membeli kue tradisional sebagai sarapan keluarga kami.',
    ],
    translations: [
      '今天早上雅加达天气非常晴朗。六点半，我和妈妈一起去传统菜市场买新鲜水果、蔬菜和鱼。',
      '市场从一大早就非常热闹。许多摊贩在木桌上摆放商品，并热情地向顾客打招呼。我们一边看着购物清单，一边从一家摊位慢慢走到另一家摊位。',
      '在水果摊，妈妈挑选了甜橙、香蕉和熟木瓜，而我帮忙拎购物袋。接着，我们买了绿菠菜、胡萝卜和两条新鲜的鱼准备做晚饭。',
      '传统菜市场的价格相当实惠，食材也都很新鲜。回家前，妈妈还买了一些传统糕点当全家的早饭。',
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
      'Pada jam istirahat siang, saya dan dua teman sekantor makan di warung sederhana dekat kantor. Tempatnya tidak terlalu besar, tetapi bersih, terang, dan selalu ramai oleh pekerja.',
      'Di depan warung, banyak pilihan lauk yang tertata rapi di dalam lemari kaca. Ada ayam goreng, telur balado, tahu, tempe, dan sayur tumis yang masih hangat.',
      'Saya memesan sepiring nasi goreng dan es teh manis, lalu teman saya memilih soto ayam hangat dengan kerupuk. Tidak lama kemudian, pelayan mengantarkan pesanan kami ke meja.',
      'Rasa makanannya lezat dan porsinya cukup besar. Harga makan siangnya juga sangat terjangkau, hanya Rp25.000 per orang, sehingga kami sering datang ke sini.',
    ],
    translations: [
      '午休时间，我和两位同事在办公室附近的一家小馆子吃午饭。店面虽然不大，但干净明亮，总是坐满上班族。',
      '小馆门前的玻璃柜里整齐摆着许多菜肴，有炸鸡、辣酱鸡蛋、豆腐、天贝和还冒着热气的炒青菜。',
      '我点了一盘炒饭和冰甜茶，朋友则选了配虾片的热鸡丝汤。没过多久，店员就把餐点端到了桌上。',
      '饭菜味道很香，分量也很足。午餐价格还非常实惠，每人只要两万五千印尼盾，所以我们常来这里吃。',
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
      'Setiap hari Senin sampai Jumat, Rina berangkat ke kantor pada pukul tujuh pagi. Setelah sarapan roti dan minum kopi hangat, dia berjalan kaki selama sepuluh menit menuju stasiun kereta terdekat.',
      'Saat jam berangkat kerja, peron stasiun biasanya penuh oleh penumpang. Rina selalu menunggu di belakang garis kuning dan masuk ke gerbong dengan tertib setelah penumpang lain turun.',
      'Perjalanan dari rumah ke pusat kota memakan waktu sekitar tiga puluh lima menit. Di dalam kereta, Rina sering membaca buku atau mendengarkan audio kosakata bahasa Indonesia melalui ponselnya.',
      'Menurut Rina, naik kereta jauh lebih nyaman daripada terjebak macet di jalan raya. Cara ini juga membuat waktu perjalanannya terasa lebih singkat dan bermanfaat.',
    ],
    translations: [
      '每周一到周五，Rina 早上七点出门去上班。吃完面包、喝完热咖啡后，她步行十分钟前往最近的轻轨站。',
      '早高峰时，站台上通常站满了乘客。Rina 总是站在黄线后面候车，等车上乘客下完后再有序上车。',
      '从家到市中心大约需要三十五分钟。在车厢里，Rina 经常看书，或者用手机听印尼语词汇音频。',
      '在 Rina 看来，坐轻轨比堵在马路上舒服多了。这样做也让她的通勤时间显得更短、更有收获。',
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
      'Pada hari Minggu sore, banyak keluarga datang ke taman kota untuk berolahraga ringan dan menikmati udara segar. Suasana taman terasa hidup, tetapi tetap nyaman untuk bersantai.',
      'Anak-anak bermain bola di lapangan rumput yang luas, sementara orang tua duduk santai di bangku kayu di bawah pohon rindang. Beberapa pengunjung juga berlari pelan di jalur khusus pejalan kaki.',
      'Udara sore terasa semakin sejuk setelah hujan turun sebentar. Sebelum pulang ke rumah, kami membeli air mineral dan jagung bakar hangat di pintu keluar taman.',
      'Bagi kami, berjalan-jalan di taman adalah cara sederhana untuk melepas lelah setelah bekerja selama lima hari penuh.',
    ],
    translations: [
      '周日下午，许多家庭来到城市公园做轻度运动并呼吸新鲜空气。公园里热闹却不失惬意，很适合放松休息。',
      '孩子们在宽阔的草坪上踢球，家长们则在大树荫下的木长椅上悠闲坐着。也有一些游客在专用步道上慢跑。',
      '下过一阵小雨后，傍晚的空气变得更加凉爽。回家前，我们在公园出口买了矿泉水和热乎乎的烤玉米。',
      '对我们来说，忙完整整五天工作后，来公园散散步是简单又解压的周末方式。',
    ],
    tip: 'anak-anak 用连字符复叠表示「孩子们」；「一阵小雨后」可用 setelah hujan turun sebentar。',
  ),

  // ---- 中级（4 篇）----
  BuiltInArticle(
    id: 'mid-campus',
    title: 'Belajar Kelompok di Perpustakaan',
    titleZh: '图书馆里的小组学习',
    level: ReadingLevel.intermediate,
    topic: '校园学习',
    paragraphs: [
      'Menjelang ujian akhir semester, ruang baca perpustakaan kampus selalu penuh sejak pagi hari. Banyak mahasiswa datang lebih awal bersama teman agar mendapatkan meja belajar yang nyaman, tenang, dan dekat dengan jendela serta colokan listrik untuk laptop mereka.',
      'Di lantai dua, mahasiswa biasanya datang berkelompok untuk berdiskusi, merangkum materi kuliah, dan saling menguji pemahaman. Kami membagi bab yang sulit kepada setiap anggota, lalu menjelaskannya secara bergantian dengan bahasa yang sederhana.',
      'Walaupun tugas kuliah cukup padat, suasana belajar yang tertib di perpustakaan membantu kami jauh lebih fokus dibandingkan belajar sendirian di kamar. Jika ada istilah akademik yang sulit dipahami, kami segera mencarinya di kamus resmi atau menanyakan contohnya kepada senior.',
      'Selain berdiskusi tatap muka, kami juga memanfaatkan papan tulis kecil untuk menggambar peta konsep dan mencatat rumus penting. Cara visual ini memudahkan setiap anggota melihat hubungan antartopik tanpa harus membaca ulang seluruh halaman buku.',
      'Setiap dua jam sekali, kami beristirahat sejenak di kantin kampus untuk minum teh hangat dan menyegarkan pikiran. Kebiasaan belajar bersama yang teratur membuat persiapan ujian terasa jauh lebih ringan, terarah, dan hasilnya pun jauh lebih memuaskan bagi semua anggota kelompok.',
    ],
    translations: [
      '临近期末考试，学校图书馆的阅览室从一大早就座无虚席。许多大学生会提前到场，只为抢到舒适安静、靠窗且方便给笔记本电脑充电的座位。',
      '在二楼，同学们通常成群结队前来讨论、梳理课程重点，并互相抽查理解情况。我们会把较难的章节分给每位组员，再轮流用浅显的语言互相讲解。',
      '尽管课程作业相当繁重，图书馆安静有序的学习氛围还是比独自在房间里学习更容易让人专注。只要遇到难懂的学术术语，我们就会立刻去查权威词典，或向学长请教例句。',
      '除了面对面讨论，我们还会利用小黑板绘制概念导图并记下关键公式。这种直观的方式让每位组员都能看清知识点之间的关联，而不用把整本书重新翻一遍。',
      '每隔两小时，我们都会去校园食堂小憩片刻，喝杯热茶提神。有规律的合作复习习惯让备考过程变得更轻松、更有方向感，也让每位组员都取得了更令人满意的成绩。',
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
      'Dalam beberapa tahun terakhir, pemerintah daerah di Indonesia terus mendorong transformasi digital agar layanan publik semakin cepat dan transparan. Kini warga di berbagai kota maupun kabupaten dapat mengurus surat administrasi, membayar tagihan bulanan, dan mendaftar antrean puskesmas secara daring.',
      'Perubahan ini sangat dirasakan oleh masyarakat yang tinggal jauh dari pusat kota. Dulu mereka harus menempuh perjalanan berjam-jam dan menunggu seharian di loket pelayanan, sedangkan sekarang sebagian dokumen dapat dikirimkan langsung melalui aplikasi resmi.',
      'Di sisi lain, pelatihan literasi digital bagi pelaku usaha kecil juga terus diperluas oleh komunitas setempat. Dengan memanfaatkan aplikasi pembayaran nontunai serta pencatatan keuangan sederhana, transaksi harian di warung dan toko lokal menjadi lebih rapi dan tercatat otomatis.',
      'Tidak hanya sektor usaha, sekolah-sekolah di daerah pun mulai menggunakan portal belajar daring untuk membagikan tugas dan materi bacaan. Para guru dapat memantau perkembangan siswa dengan lebih cepat tanpa menunggu akhir bulan.',
      'Meski demikian, tantangan jaringan internet dan keamanan data pribadi tetap perlu diperhatikan secara serius. Edukasi mengenai cara mengenali tautan palsu serta menjaga kerahasiaan kata sandi terus digalakkan agar warga semakin percaya diri dan aman saat bertransaksi di dunia digital.',
    ],
    translations: [
      '近几年来，印尼各地地方政府持续推动数字化转型，让公共服务变得更加高效透明。如今各市县居民都可以在线办理行政证明、缴付每月账单，并提前预约社区卫生中心排队。',
      '对于住在远离市中心区域的居民来说，这种变化感受尤为明显。过去他们常常需要长途奔波并在办事窗口苦等一整天，而现在不少文件可以直接通过官方应用提交和下发。',
      '另一方面，当地社区面向小微商户的数字素养培训也在不断扩大。借助无现金支付应用和简易记账工具，街边小摊和本地商店的日常交易变得更规范且能自动留痕。',
      '不仅是商业领域，地方上的学校也开始使用在线学习平台分发作业与阅读材料。老师们不必等到月底，就能更快地跟进学生的学习进度。',
      '尽管如此，网络覆盖和个人数据安全等挑战仍需认真对待。相关部门与社区持续开展识别虚假链接和妥善保管密码的宣教，帮助居民在数字生活中用得更安心、更有底气。',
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
      'Kota Yogyakarta di Pulau Jawa sudah lama terkenal sebagai pusat seni, tradisi, dan pendidikan di Indonesia. Suasananya yang tenang serta kaya akan nilai sejarah membuat kota ini selalu memiliki daya tarik tersendiri bagi siapa pun yang berkunjung.',
      'Setiap tahun, wisatawan dalam negeri maupun mancanegara datang untuk melihat langsung proses pembuatan batik tulis tradisional. Di kampung-kampung seni, para perajin dengan sabar menggambar pola rumit menggunakan canting berisi lilin malam panas di atas kain katun.',
      'Selain mengunjungi keraton dan museum bersejarah, pengunjung juga gemar berjalan santai di sepanjang Jalan Malioboro pada malam hari. Di sana mereka bisa berbelanja kerajinan tangan sekaligus mencicipi hidangan khas seperti gudeg manis, sate ayam, dan bakpia hangat.',
      'Pada akhir pekan, berbagai pertunjukan seni seperti tari tradisional dan musik gamelan sering digelar di ruang terbuka kota. Acara tersebut tidak hanya menghibur warga, tetapi juga menjaga warisan budaya tetap hidup di tengah generasi muda.',
      'Bagi banyak pelancong, hal yang paling berkesan bukanlah sekadar keindahan bangunan tuanya, melainkan keramahan penduduk setempat. Tutur kata yang halus, senyum tulus, serta sikap saling menghormati di setiap sudut kota membuat banyak orang merasa betah dan ingin kembali lagi.',
    ],
    translations: [
      '位于爪哇岛的日惹市长期以来一直是印尼著名的艺术、传统与教育中心。宁静的城市节奏与深厚的历史底蕴，使这座古城对每一位来访者都散发着独特魅力。',
      '每年都有大批国内外游客慕名前来，近距离观看传统手绘蜡染的制作过程。在艺术村落里，匠人们耐心地用装着热蜡的铜嘴小勺，在棉布上勾勒出繁复精美的图案。',
      '除了参观王宫和历史博物馆，游客们还喜欢在夜晚沿着马里奥波罗大街悠闲漫步。在那里既能选购手工艺品，又能品尝甜甜的菠萝蜜炖菜、炭烤鸡肉串和热乎的绿豆饼等地道美食。',
      '每逢周末，城市广场常会举办传统舞蹈和加美兰音乐等艺术演出。这些活动不仅丰富了市民生活，也让传统文化在年轻一代中生生不息。',
      '对许多旅人而言，最难忘的并不只是古建筑的雅致，而是当地居民的热情友善。城市每个角落里轻声细语的交谈、真诚的微笑与彼此尊重的礼仪，总让人们流连忘返、想再次重游。',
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
      'Setiap hari Senin pagi, tim produk kami mengadakan rapat singkat selama tiga puluh menit sebelum memulai pekerjaan utama di kantor bersama seluruh rekan. Agenda rapat selalu disiapkan sehari sebelumnya agar semua peserta dapat membaca poin penting serta menyiapkan masukan lebih dahulu.',
      'Dalam pertemuan tersebut, masing-masing anggota menyampaikan capaian pekan lalu, kendala teknis yang dihadapi, serta rencana kerja untuk lima hari ke depan. Jika ada masalah yang membutuhkan diskusi panjang, kami mencatatnya untuk dibahas secara terpisah setelah rapat selesai.',
      'Manajer proyek selalu mengingatkan agar kami menulis catatan rapat dengan jelas, lengkap dengan nama penanggung jawab dan tenggat waktunya. Ringkasan tersebut langsung dibagikan di kanal kerja tim sehingga anggota yang berhalangan hadir tetap mengetahui keputusan terbaru.',
      'Selain membahas pekerjaan baru, kami juga menyisihkan lima menit terakhir untuk saling memberi apresiasi atas bantuan antarrekan. Suasana yang positif ini membuat anggota tim merasa dihargai dan lebih bersemangat menyelesaikan tugas bersama.',
      'Kebiasaan ini terbukti menghemat banyak waktu kerja sepanjang minggu dan mengurangi rapat dadakan yang melelahkan. Dengan komunikasi yang terbuka, jujur, dan terstruktur, kesalahpahaman antardivisi dapat dicegah sejak awal sehingga target peluncuran fitur berjalan lancar sesuai jadwal.',
    ],
    translations: [
      '每周一早上在办公室开展正式工作前，我们产品团队都会召开三十分钟的简短例会。会议议程总是提前一天准备好，好让所有成员先浏览重点并提前准备建议。',
      '在会上，每位成员依次汇报上周成果、遇到的技术难点，以及未来五天的工作计划。如果有需要深入讨论的问题，我们会先记下来，会后再另行专项沟通。',
      '项目经理总是提醒大家把会议纪要写清楚，写明负责人姓名与截止时间。会议摘要会立刻发到团队工作群里，让当天未能参会的同事也能第一时间了解最新决定。',
      '除了安排新任务，我们还会留出最后五分钟互相肯定同事间的协助。这种积极氛围让团队成员倍感被认可，也更有干劲一起攻克目标。',
      '事实证明，这个习惯为整周节省了大量沟通时间，也减少了令人疲惫的临时会议。凭借坦诚而有条理的沟通，跨部门之间的误解得以从源头避免，功能上线目标也能按期顺利推进。',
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
      'Indonesia merupakan negara kepulauan terbesar di dunia yang membentang luas di sepanjang garis khatulistiwa, tepatnya di antara Samudra Hindia dan Samudra Pasifik. Wilayahnya terdiri atas lebih dari tujuh belas ribu pulau yang dipisahkan oleh selat dan laut dangkal, termasuk lima pulau utama, yaitu Sumatra, Jawa, Kalimantan, Sulawesi, dan Papua.',
      'Karena terletak di wilayah tropis, Indonesia mengenal dua musim utama sepanjang tahun, yakni musim hujan dan musim kemarau yang dipengaruhi oleh pergerakan angin muson. Suhu udara di daerah dataran rendah dan pesisir umumnya hangat dan lembap, sedangkan kawasan dataran tinggi serta pegunungan terasa jauh lebih sejuk.',
      'Selain kekayaan laut yang membentang dari barat hingga timur, negara ini juga berada di jalur cincin api sehingga memiliki banyak gunung berapi aktif. Abu vulkanik yang dihasilkan oleh letusan selama ribuan tahun justru menyuburkan tanah pertanian di berbagai pulau, terutama di Pulau Jawa dan Pulau Bali.',
      'Kondisi geografis yang unik tersebut membentuk ragam bentang alam, mulai dari pantai berpasir putih hingga lembah hijau yang cocok untuk perkebunan teh dan kopi. Memahami geografi Indonesia membantu kita melihat betapa erat hubungan antara alam tropis dan kehidupan sehari-hari masyarakatnya.',
    ],
    translations: [
      '印度尼西亚是世界上最大的群岛国家，沿着赤道广泛分布于印度洋与太平洋之间。其领土由一万七千多座岛屿组成，其间由海峡与浅海相连，其中包括苏门答腊、爪哇、加里曼丹、苏拉威西和巴布亚五大主岛。',
      '由于地处热带地区，受季风变化影响，印尼全年主要分为雨季和旱季两个季节。低地平原和沿海地带的气温通常温暖而潮湿，而高原与山区则凉爽得多。',
      '除了横贯东西的辽阔海洋资源外，该国也位于环太平洋火山带上，因此拥有众多活火山。数千年来火山喷发积累的火山灰反而肥沃了各岛的农田，尤以爪哇岛和巴厘岛最为显著。',
      '这一独特的地理格局造就了从白沙滩到适合种植茶树与咖啡的青翠山谷等丰富地貌。了解印尼地理，有助于我们更清晰地看到热带自然环境与当地民众日常生活之间的紧密联系。',
    ],
    tip: '注意标准拼写：Sumatra（不写 *Sumatera）、lembap（潮湿，不写 *lembab）；地理专名中的类属词与专名一并大写（Samudra Hindia、Pulau Jawa）；sedangkan 前加逗号。',
  ),

  // ---- 进阶（5 篇）----
  BuiltInArticle(
    id: 'adv-asean',
    title: 'Kerja Sama Ekonomi Asia Tenggara',
    titleZh: '东南亚区域经贸合作',
    level: ReadingLevel.advanced,
    topic: '东盟经贸',
    paragraphs: [
      'Kerja sama ekonomi di kawasan Asia Tenggara dalam beberapa dekade terakhir semakin diperkuat melalui pengembangan infrastruktur logistik dan konektivitas pelabuhan laut. Sebagai kawasan yang memiliki jalur pelayaran tersibuk di dunia, negara-negara anggota terus menyelaraskan standar layanan kepabeanan agar arus barang lintas batas berjalan lebih lancar.',
      'Jalur distribusi yang lebih efisien diharapkan mampu memangkas biaya pengiriman barang dan mempercepat waktu tunggu di terminal kontainer. Bagi pelaku usaha menengah maupun pengekspor komoditas pertanian, penurunan biaya logistik berarti peluang lebih besar untuk menjangkau pasar baru di negara tetangga.',
      'Selain pembangunan fisik, integrasi sistem pembayaran lintas negara mulai mengubah cara transaksi perdagangan dan pariwisata. Wisatawan serta pelaku bisnis kini dapat menyelesaikan pembayaran ritel secara langsung menggunakan kode respons cepat tanpa harus menukarkan uang tunai berulang kali.',
      'Di sisi lain, para pelaku industri menilai bahwa kepastian regulasi dan kemudahan perizinan merupakan kunci utama untuk menarik investasi jangka panjang di sektor manufaktur dan teknologi hijau. Tanpa aturan yang konsisten antarwilayah, perusahaan cenderung menunda perluasan pabrik karena khawatir terhadap tingginya biaya kepatuhan.',
      'Di tengah persaingan ekonomi global yang kian dinamis, kawasan ini juga memperkuat pelatihan keterampilan digital bagi tenaga kerja muda. Program pertukaran pelajar, riset bersama antaruniversitas, serta pengakuan sertifikat profesi lintas negara membantu memastikan talenta lokal mampu mengisi kebutuhan industri baru secara merata.',
      'Di samping manfaat ekonomi, konektivitas yang lebih erat turut memperluas kerja sama di bidang ketahanan pangan dan energi bersih. Negara-negara anggota semakin menyadari bahwa tantangan lintas batas tidak dapat diselesaikan secara terpisah, melainkan menuntut dialog rutin yang berlandaskan rasa saling percaya.',
      'Apabila rantai pasok regional semakin terintegrasi dan didukung oleh tenaga kerja terampil, daya saing ekspor kawasan pun ikut meningkat di pasar global. Kerja sama yang saling menguntungkan tersebut menjadi fondasi penting bagi stabilitas pertumbuhan ekonomi jangka panjang di Asia Tenggara.',
    ],
    translations: [
      '近几十年来，东南亚地区的经贸合作通过完善物流基础设施和海上港口互联互通而不断深化。作为拥有全球最繁忙航道之一的区域，各成员国持续协同海关服务标准，以使跨境货物流通更加顺畅。',
      '更高效的配送通道有望削减货运成本并缩短集装箱码头的等待时间。对于中型企业及农产品出口商而言，物流成本下降意味着更有机会打入邻国的新市场。',
      '除硬件建设外，跨境支付系统的互联互通也正在改变贸易与旅游交易方式。游客和商界人士如今可以直接扫码完成零售支付，而不必反复兑换现金。',
      '另一方面，业界人士认为，法规确定性与审批便利度是吸引制造业与绿色科技领域长期投资的核心关键。如果各地区规则不够稳定统一，企业往往会因担忧合规成本过高而推迟扩建工厂。',
      '在日益激烈的全球经济竞争中，该地区也在加强面向青年劳动力的数字技能培训。高校联合科研、学生交流项目以及跨境职业资格互认，有助于本地人才更均衡地承接新兴产业需求。',
      '除了经济收益外，更紧密的互联互通也拓展了粮食安全与清洁能源领域的协作。各国越来越认识到，跨境挑战无法单打独斗解决，而需要建立在互信基础上的常态化对话。',
      '若区域供应链进一步融合并辅以高技能人才支撑，本地产品在全球市场上的出口竞争力也会随之提升。这种互利共赢的合作格局，正是东南亚经济长期稳健增长的重要基石。',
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
      'Sebagai negara kepulauan yang membentang di sepanjang garis khatulistiwa, Indonesia memiliki potensi luar biasa dalam pengembangan energi surya, panas bumi, dan tenaga air. Tingginya intensitas sinar matahari sepanjang tahun serta aktivitas tektonik di jalur vulkanik menjadikan sumber energi bersih tersebut tersedia secara melimpah di berbagai pulau.',
      'Pemanfaatan energi terbarukan kini dipandang sebagai langkah strategis untuk menekan emisi karbon secara bertahap sekaligus mengurangi ketergantungan pada bahan bakar fosil impor. Di sejumlah daerah terpencil yang belum terjangkau jaringan kabel utama, pembangkit listrik tenaga surya skala kecil telah membantu sekolah dan fasilitas kesehatan memperoleh pasokan daya yang stabil.',
      'Namun, transisi energi menuju sistem rendah karbon memerlukan dukungan teknologi penyimpanan daya serta jaringan listrik yang andal. Sifat energi surya yang bergantung pada cuaca menuntut ketersediaan baterai berkapasitas besar agar pasokan listrik tetap terjaga pada malam hari maupun saat langit mendung.',
      'Selain persoalan teknis, pembiayaan proyek infrastruktur hijau juga membutuhkan kerja sama erat antara pemerintah, lembaga keuangan, dan sektor swasta. Keterlibatan perguruan tinggi dalam riset material baterai dan efisiensi turbin diharapkan mampu menurunkan biaya produksi sekaligus mempercepat kemandirian energi nasional.',
      'Selain tenaga surya, panas bumi dari kawasan pegunungan vulkanik menjadi sumber energi yang sangat andal karena dapat beroperasi sepanjang waktu tanpa bergantung pada cuaca. Pengembangan pembangkit panas bumi modern kini dilakukan dengan memperhatikan kelestarian hutan lindung dan melibatkan masyarakat desa di sekitar lokasi proyek.',
      'Di tingkat perkotaan, semakin banyak gedung perkantoran dan pusat perbelanjaan memasang panel surya atap untuk menekan konsumsi listrik pada siang hari. Kebiasaan baru ini menunjukkan bahwa kesadaran terhadap efisiensi energi mulai tumbuh dari sektor industri hingga kehidupan rumah tangga sehari-hari.',
      'Dengan perencanaan jangka panjang yang konsisten, pengembangan energi bersih tidak hanya menjaga kelestarian lingkungan, tetapi juga membuka ribuan lapangan kerja teknis baru bagi generasi muda di seluruh Nusantara.',
    ],
    translations: [
      '作为沿着赤道分布的群岛国家，印度尼西亚在太阳能、地热能与水电开发方面拥有得天独厚的潜力。全年充足的日照强度以及火山带活跃的地质构造，使这些清洁能源遍布各座岛屿。',
      '开发可再生能源如今被视为分阶段降低碳排放、同时减少对进口化石燃料依赖的战略之举。在主电网尚未覆盖的偏远地区，小型太阳能电站已经帮助当地学校和医疗机构获得稳定电力。',
      '然而，向低碳电力体系转型离不开储能技术与稳定电网的支撑。太阳能受天气变化影响较大的特点，要求配备大容量电池，以确保夜间或阴天时电力供应依然稳定。',
      '除了技术问题外，绿色基础设施项目的融资同样需要政府、金融机构与私营部门的紧密协作。高校积极参与电池材料与涡轮效率研发，有望降低建造成本并加速国家能源自主进程。',
      '除了太阳能外，来自火山山区的地热能也是一种极其可靠的能源，因为它可以全天候稳定运行而不受天气影响。现代地热电站建设如今兼顾保护生态林区，并吸纳周边乡村居民参与。',
      '在城市层面，越来越多写字楼和购物中心安装了屋顶光伏板，以降低白天的电网用电负荷。这一新趋势表明，节能环保意识正从工业领域逐步融入普通家庭的日常生活。',
      '只要坚持长期稳定的规划，发展清洁能源不仅能保护生态环境，还将为群岛各地的年轻一代创造大量新的技术岗位。',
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
      'Ritme kerja yang cepat dan persaingan tinggi di kota besar kerap membuat sebagian pekerja mengabaikan pola tidur yang teratur serta asupan gizi seimbang. Demi mengejar tenggat proyek atau menghindari kemacetan pulang kantor, banyak orang terbiasa makan larut malam dan langsung menatap layar ponsel hingga menjelang dini hari.',
      'Padahal, kelelahan fisik dan mental yang berkepanjangan secara diam-diam dapat menurunkan konsentrasi, memicu perubahan suasana hati, serta melemahkan daya tahan tubuh. Apabila kondisi ini dibiarkan selama berbulan-bulan, produktivitas kerja yang semula ingin dipertahankan justru akan merosot tajam akibat sering jatuh sakit.',
      'Para ahli kesehatan menyarankan perubahan kebiasaan secara bertahap alih-alih membuat jadwal olahraga yang terlalu berat sejak hari pertama. Langkah sederhana seperti membatasi paparan cahaya layar satu jam sebelum tidur, minum cukup air putih, dan menyisihkan dua puluh menit untuk berjalan santai di sore hari terbukti mudah dijalankan oleh pekerja kantoran.',
      'Selain menjaga kesehatan fisik, menetapkan batas waktu yang jelas antara urusan pekerjaan dan waktu istirahat pribadi juga sama pentingnya. Mengambil jeda singkat di sela aktivitas harian membantu pikiran kembali jernih sehingga seseorang mampu mengambil keputusan dengan lebih tenang.',
      'Tidak kalah penting, dukungan lingkungan sosial di tempat kerja juga memengaruhi ketahanan mental seseorang. Perusahaan yang menghargai waktu istirahat karyawan dan mendorong komunikasi yang sehat umumnya memiliki tingkat kepuasan kerja yang lebih tinggi serta tingkat pergantian staf yang lebih rendah.',
      'Selain menjaga pola makan dan olahraga, meluangkan waktu untuk hobi kreatif atau bercengkerama bersama keluarga tanpa gangguan notifikasi digital membantu memulihkan energi emosional. Keseimbangan hidup bukanlah kemewahan bagi segelintir orang, melainkan kebutuhan dasar yang layak diperjuangkan setiap hari.',
      'Perubahan kecil yang dilakukan secara konsisten setiap minggu pada akhirnya akan memberikan dampak positif jangka panjang bagi kualitas hidup. Tubuh yang bugar dan pikiran yang seimbang merupakan modal utama agar kita tetap bertenaga dalam menjalani berbagai peran di tengah dinamika kehidupan modern.',
    ],
    translations: [
      '大城市快节奏的工作与激烈竞争，常让不少职场人士忽视规律作息与均衡营养。为了赶项目进度或避开下班晚高峰，许多人习惯深夜才吃晚饭，并一直盯着手机屏幕直到凌晨。',
      '殊不知，长期积累的身心疲惫会在不知不觉中削弱专注力、引发情绪波动并降低身体免疫力。如果这种状态持续数月不改，原本想拼命保住的工作效率反而会因频频生病而大幅滑坡。',
      '健康专家建议循序渐进地调整生活习惯，而不是一开始就制定过于严苛的运动计划。像睡前一小时减少屏幕蓝光暴露、保证充足饮水、傍晚抽二十分钟散步放松等简单做法，被证明更容易让上班族长期坚持。',
      '除了照顾身体健康，在工作事务与私人休息时间之间划出清晰界线也同样关键。在忙碌间隙做短暂休息，能让思维重新恢复清明，从而更从容地做出判断。',
      '同样重要的是，职场中的社交支持环境也会影响人的心理韧性。尊重员工休息时间并倡导健康沟通的企业，往往员工满意度更高、人员流失率也更低。',
      '除了注意饮食和运动，抽空投入创意爱好或放下手机专心陪伴家人，有助于恢复情绪能量。生活平衡并不是少数人的奢侈品，而是每个人每天都值得守住的基本需求。',
      '每周持之以恒的小改变，终将为生活质量带来深远的积极影响。强健的体魄与平和的心态，正是我们在现代都市的快节奏中保持充沛精力的根本所在。',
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
      'Perkembangan pesat kecerdasan buatan dalam beberapa tahun terakhir membuka peluang baru bagi pembelajaran bahasa yang jauh lebih personal dan adaptif. Jika dahulu seluruh siswa dalam satu kelas menerima materi latihan yang seragam, sistem pembelajaran modern kini dapat menyesuaikan tingkat kesulitan soal berdasarkan catatan kesalahan serta kecepatan belajar masing-masing pelajar.',
      'Dalam praktik belajar bahasa asing, teknologi pemrosesan bahasa dan pengenalan suara membantu pelajar berlatih melafalkan kosakata maupun menyusun kalimat secara mandiri kapan saja. Umpan balik instan mengenai tata bahasa dan pilihan kata memungkinkan mahasiswa memperbaiki kekeliruan kecil sebelum berubah menjadi kebiasaan yang sulit diubah.',
      'Meskipun demikian, teknologi tetap berperan sebagai alat bantu yang melengkapi proses belajar, bukan pengganti interaksi manusia di ruang kelas. Pengalaman memahami konteks budaya, menangkap nuansa kesantunan berbahasa, serta berdiskusi secara etis masih memerlukan bimbingan langsung dari pengajar dan dialog nyata bersama teman sebaya.',
      'Di sisi lain, penggunaan perangkat digital di lingkungan sekolah menuntut kesadaran tinggi terhadap etika akademik dan verifikasi informasi. Pelajar perlu dilatih untuk tidak menerima setiap jawaban mesin secara mentah, melainkan membiasakan diri memeriksa ulang sumber rujukan yang tepercaya, seperti kamus baku dan buku ajar resmi.',
      'Bagi para pengajar, perangkat berbasis kecerdasan buatan juga meringankan beban tugas administratif, seperti menyusun bank soal latihan dan menganalisis bagian materi yang paling sering keliru dijawab oleh siswa. Waktu yang berhasil dihemat dapat dialihkan untuk membimbing siswa yang membutuhkan perhatian lebih secara personal.',
      'Namun, kesenjangan akses perangkat dan koneksi internet antardaerah tetap menjadi pekerjaan rumah yang perlu ditangani bersama. Pemerataan infrastruktur digital di sekolah-sekolah terpencil menjadi kunci agar manfaat inovasi pendidikan dapat dirasakan secara adil oleh seluruh pelajar.',
      'Dengan memadukan kecerdasan buatan yang efisien dan pendampingan manusia yang hangat, ekosistem pendidikan masa depan diharapkan mampu melahirkan pembelajar yang mandiri, kritis, dan tetap menjunjung tinggi nilai kemanusiaan.',
    ],
    translations: [
      '近几年来人工智能的快速发展，为更加个性化和自适应的语言学习打开了全新空间。过去同一间教室里的学生往往使用完全相同的练习题，而如今的现代学习系统已能根据每位学习者的错题记录和学习节奏动态调整题目难度。',
      '在外语学习实践中，自然语言处理与语音识别技术帮助学习者随时随地自主练习词汇发音与造句。系统针对语法和用词给出的即时反馈，能让学生在小错误固化成习惯之前及时纠正。',
      '尽管如此，技术依然只是辅助学习的工具，而非课堂人际互动的替代品。理解文化语境、体察语言礼貌分寸以及开展合乎伦理的深度讨论，仍然离不开教师的直接引导和同伴之间的真实交流。',
      '另一方面，在校园环境中使用数字工具也要求师生高度重视学术规范与信息核查。学生应当学会不盲目照单全收机器给出的答案，而是养成对照权威词典和正式教材复核的习惯。',
      '对于教师而言，基于人工智能的工具还能减轻部分行政与批改负担，例如整理练习题库以及统计学生最常出错的知识点。由此节省下来的时间，可以更多地用于一对一辅导需要额外帮助的学生。',
      '不过，不同地区之间在硬件设备与网络接入上的差距仍是亟待解决的课题。推动偏远地区学校数字基础设施均衡发展，是确保教育创新成果公平惠及每位学生的关键。',
      '当高效率的人工智能与有温度的人文陪伴相结合，未来的教育生态有望培养出既独立自主、善于思辨，又坚守人文价值的终身学习者。',
    ],
    tip: 'kecerdasan buatan 即「人工智能（AI）」；kesenjangan 表示「差距、鸿沟」（词根 senjang）。',
  ),
  BuiltInArticle(
    id: 'adv-indonesia-biodiversity',
    title: 'Keanekaragaman Hayati Nusantara',
    titleZh: '印尼群岛的生物多样性',
    level: ReadingLevel.advanced,
    topic: '生态百科',
    paragraphs: [
      'Sebagai salah satu negara megabiodiversitas terpenting di dunia, Indonesia menyimpan kekayaan flora dan fauna yang sangat beragam, baik di hutan hujan tropis maupun di ekosistem terumbu karang. Letak geografis yang unik karena mempertemukan kawasan biogeografi Asia dan Australia melahirkan berbagai spesies endemik yang tidak ditemukan di belahan bumi lain.',
      'Di kawasan daratan, satwa langka seperti komodo di Nusa Tenggara Timur, orang utan di Sumatra dan Kalimantan, badak bercula satu di ujung barat Jawa, serta cenderawasih di Papua menjadi simbol penting pelestarian alam. Keberadaan hutan primer yang lebat berfungsi sebagai penyangga kehidupan, menyediakan sumber pangan alami sekaligus menjaga keseimbangan siklus air bagi jutaan penduduk.',
      'Sementara itu, di perairan timur Nusantara, kawasan Segitiga Terumbu Karang menjadi rumah bagi ribuan jenis ikan karang, penyu laut, dan ratusan spesies koral warna-warni. Kekayaan laut ini tidak hanya memikat para peneliti biologi kelautan dari berbagai penjuru dunia, tetapi juga menopang mata pencaharian nelayan tradisional secara turun-temurun.',
      'Namun, perubahan iklim dan penyempitan habitat akibat alih fungsi lahan menjadi tantangan nyata bagi kelestarian keanekaragaman hayati tersebut. Oleh karena itu, menjaga kelestarian lingkungan memerlukan kerja sama yang erat antara masyarakat lokal, peneliti, dan pengelola taman nasional dalam memantau populasi satwa secara berkala.',
      'Selain peran hutan dan laut, kekayaan tumbuhan obat tradisional Nusantara juga menyimpan nilai ilmiah yang sangat tinggi. Ratusan jenis tanaman herbal yang tumbuh subur di tanah tropis telah lama dimanfaatkan masyarakat sebagai bahan jamu dan terus diteliti untuk mendukung pengembangan farmasi modern.',
      'Di banyak desa penyangga kawasan konservasi, pengelolaan ekowisata yang bertanggung jawab mulai dikembangkan sebagai jalan tengah yang menjanjikan. Melalui keterlibatan langsung warga sebagai pemandu alam dan pengelola penginapan ramah lingkungan, upaya pelestarian diharapkan mampu mendukung perekonomian lokal sekaligus melindungi warisan alam bagi generasi mendatang.',
    ],
    translations: [
      '作为世界上最重要的生物多样性大国之一，印度尼西亚无论在热带雨林还是珊瑚礁生态系统中，都蕴藏着极为多样的动植物资源。连接亚洲与澳大利亚两大生物地理区的独特位置，孕育了众多地球其他地方所没有的特有物种。',
      '在陆地上，东努沙登加拉的科莫多巨蜥、苏门答腊与加里曼丹的红毛猩猩、爪哇最西端的独角犀牛，以及巴布亚的天堂鸟，都是自然保护的重要象征。茂密的原始森林发挥着生命屏障的作用，为数百万居民提供天然物产并维系水循环平衡。',
      '与此同时，在群岛东部海域，珊瑚大三角区栖息着数千种珊瑚礁鱼类、海龟与数百种色彩斑斓的珊瑚。这片丰饶海域不仅吸引着世界各地的海洋生物学家前来考察，也世世代代养育着当地的传统渔民。',
      '然而，气候变化以及土地开发导致的栖息地缩减，正给生物多样性保护带来严峻挑战。因此，守护生态环境需要当地社区、科研人员与国家公园管理方紧密合作，定期监测野生动物种群动态。',
      '除了森林与海洋，印尼群岛丰富的传统药用植物也蕴含着极高的科研价值。生长在热带沃土上的数百种草药长期以来被当地民众用于配制传统草本饮品（jamu），如今也在持续接受现代药学研究。',
      '在自然保护区周边的许多村落，负责任的生态旅游正逐渐成为兼顾保护与发展的可行之路。通过让当地居民直接担任自然向导和生态民宿经营者，生态保护工作有望在带动地方经济的同时，为子孙后代留住珍贵的自然遗产。',
    ],
    tip: 'keanekaragaman hayati 即「生物多样性」；注意规范写法：cenderawasih（不写 *cendrawasih）、kerja sama 与 bertanggung jawab 均分写、maupun 连写。',
  ),
  // ---- 真实语料专题精读（4 篇：产业/政法/经贸/教育科研，EYD V 原创编写）----
  BuiltInArticle(
    id: 'adv-hilirisasi',
    title: 'Hilirisasi Industri dan Bauran Energi di Indonesia',
    titleZh: '印尼产业下游化与能源结构转型',
    level: ReadingLevel.advanced,
    topic: '产业出海',
    paragraphs: [
      'Dalam beberapa tahun terakhir, pemerintah Indonesia mendorong kebijakan hilirisasi industri secara konsisten untuk meningkatkan nilai tambah komoditas mineral dan perkebunan di dalam negeri. Alih-alih mengekspor bahan mentah secara langsung, berbagai kawasan industri kini membangun fasilitas pengolahan serta pemurnian agar rantai pasok nasional menjadi lebih kuat dan berdaya saing.',
      'Di sektor energi, transisi menuju bauran energi baru dan terbarukan juga menjadi agenda prioritas jangka panjang. Pengembangan tenaga surya, panas bumi, dan bahan bakar nabati diharapkan mampu mengurangi ketergantungan pada energi fosil sekaligus membantu industri nasional memitigasi risiko perubahan iklim global.',
      'Selain itu, pertumbuhan ekosistem industri halal dan manufaktur kendaraan listrik membuka ruang kerja sama yang luas bagi investor domestik maupun mitra mancanegara. Namun, keberhasilan komersialisasi teknologi hijau tetap menuntut kesiapan sumber daya manusia, kepastian standar teknis, serta tata kelola keselamatan kerja yang ketat di setiap pabrik.',
      'Dengan sinergi antara kementerian terkait, pelaku usaha, dan lembaga riset perguruan tinggi, strategi hilirisasi yang terukur diyakini dapat mendorong pertumbuhan ekonomi yang inklusif serta berkelanjutan di berbagai wilayah luar Pulau Jawa.',
    ],
    translations: [
      '近几年来，印度尼西亚政府持续推进产业下游化政策，以提高矿产与种植园大宗商品的国内附加值。各工业园区不再直接出口原材料，而是加快建设加工与冶炼设施，使国家供应链更具韧性与竞争力。',
      '在能源领域，向新能源和可再生能源结构转型也已成为长期优先议程。太阳能、地热能以及生物质燃料的开发，有望减少对化石能源的依赖，同时帮助本国产业缓解全球气候变化风险。',
      '此外，清真产业生态和电动汽车制造业的成长，为本国投资者与海外合作伙伴开辟了广阔合作空间。然而，绿色技术的商业化落地仍然要求具备高素质人才储备、明确的技术标准以及各工厂严格的安全生产治理。',
      '通过相关部委、企业主体与高校科研机构的协同发力，稳步推进的下游化战略有望带动爪哇岛以外广大地区实现更具包容性与可持续性的经济增长。',
    ],
    tip: '核心实务词：hilirisasi（下游化）、bauran energi（能源结构/能源组合）、memitigasi（缓解/减轻风险）、komersialisasi（商业化）；注意 nilai tambah 与 kerja sama 分写。',
    keyExpressions: [
      'hilirisasi industri（产业下游化）',
      'bauran energi terbarukan（可再生能源结构）',
      'nilai tambah（附加值）',
      'memitigasi risiko（缓解风险）',
    ],
  ),
  BuiltInArticle(
    id: 'adv-law-invest',
    title: 'Kepastian Hukum dan Iklim Investasi Asing',
    titleZh: '法律确定性与印尼外商投资环境',
    level: ReadingLevel.advanced,
    topic: '法律经贸',
    paragraphs: [
      'Bagi investor asing yang berencana memperluas usaha di Asia Tenggara, kepastian hukum merupakan faktor penentu di samping stabilitas makroekonomi dan ukuran pasar domestik. Peraturan yang konsisten, proses perizinan yang transparan, serta perlindungan kontrak yang jelas membuat pelaku usaha lebih percaya diri menanamkan modal jangka panjang.',
      'Untuk memperbaiki iklim usaha, pemerintah telah menempuh langkah deregulasi dan penyederhanaan perizinan berusaha berbasis risiko melalui sistem daring terpadu. Kebijakan tersebut bertujuan memangkas birokrasi berbelit, menekan biaya operasional, serta mempercepat realisasi proyek strategis di daerah.',
      'Meski demikian, perusahaan penanaman modal asing tetap wajib memahami ketentuan ketenagakerjaan, perpajakan, dan kepabeanan nasional secara menyeluruh sebelum beroperasi. Kepatuhan terhadap kontrak kerja, jaminan sosial karyawan, serta pelaporan pajak berkala menjadi fondasi utama untuk menghindari sengketa hukum di kemudian hari.',
      'Di sisi lain, ratifikasi perjanjian perdagangan bebas dan kerja sama arbitrase internasional turut memperkuat rasa aman pelaku bisnis lintas negara. Apabila mekanisme penyelesaian sengketa berjalan adil dan efisien, daya tarik ekonomi Indonesia di mata komunitas usaha global akan semakin kokoh.',
    ],
    translations: [
      '对于计划在东南亚拓展业务的外国投资者而言，除宏观经济稳定性和国内市场规模之外，法律确定性同样是决定性因素。连贯一致的法规、透明的审批流程以及清晰的合同保护，能让企业更有信心进行长期投资。',
      '为优化营商环境，政府已推进放松管制，并通过一体化在线平台简化基于风险的经营许可审批。这一举措旨在精简繁琐的行政程序、降低运营成本并加快地方战略项目落地。',
      '尽管如此，外商投资企业在正式运营前仍须全面掌握印尼国家劳动法、税务和海关规定。严格遵守劳动合同、员工社保以及定期纳税申报要求，是避免日后法律纠纷的根本保障。',
      '另一方面，自由贸易协定的批准以及国际仲裁合作机制的完善，也增强了跨国企业的安全感。只要争议解决机制公正高效运行，印尼经济在全球商界眼中的吸引力必将更加稳固。',
    ],
    tip: '法律经贸高频词：kepastian hukum（法律确定性）、makroekonomi（宏观经济）、deregulasi（放松管制）、penanaman modal asing（外商投资，缩写 PMA）、sengketa hukum（法律纠纷）。',
    keyExpressions: [
      'kepastian hukum（法律确定性）',
      'stabilitas makroekonomi（宏观经济稳定）',
      'deregulasi perizinan（放宽许可管制）',
      'penyelesaian sengketa（争议解决）',
    ],
  ),
  BuiltInArticle(
    id: 'adv-policy-gov',
    title: 'Tata Kelola Pemerintahan Bersih dan Transparansi Publik',
    titleZh: '廉洁施政与公共透明度建设',
    level: ReadingLevel.advanced,
    topic: '政治治理',
    paragraphs: [
      'Penyelenggaraan pemerintahan yang bersih dan akuntabel merupakan syarat mendasar untuk membangun kepercayaan masyarakat terhadap lembaga negara. Setiap kebijakan publik seharusnya dirancang berdasarkan data yang akurat, melibatkan partisipasi warga, serta dapat dievaluasi dampaknya secara terbuka.',
      'Dalam praktiknya, penyusunan rencana strategis (renstra) di tingkat kementerian maupun pemerintah daerah membantu memastikan agar alokasi anggaran benar-benar selaras dengan kebutuhan prioritas rakyat. Tanpa perencanaan yang terukur dan pengawasan yang konsisten, program pembangunan mudah mengalami tumpang tindih serta inefisiensi.',
      'Digitalisasi layanan publik juga berperan besar dalam mempersempit celah pungutan liar dan mempercepat pelayanan administrasi. Ketika proses pengadaan barang dan jasa pemerintah tercatat secara elektronik, publik, media, dan lembaga pengawas independen dapat memantau penggunaan dana negara secara lebih objektif.',
      'Pada akhirnya, reformasi birokrasi tidak cukup hanya mengandalkan pembaruan peraturan di atas kertas. Perubahan budaya kerja yang menjunjung integritas, profesionalisme, dan keberpihakan pada kepentingan umum menjadi kunci terwujudnya tata kelola yang efektif.',
    ],
    translations: [
      '建设廉洁且负责任的政府治理，是赢得公众对国家机构信任的基本前提。每一项公共政策都应当建立在准确数据的基础之上，吸纳民众参与，并对其实施效果开展公开评估。',
      '在实践中，中央部委及地方政府编制战略规划（renstra），有助于确保财政预算分配真正契合民众优先需求。缺乏可量化规划与持续监督的发展项目，往往容易出现职能重叠和低效浪费。',
      '公共服务的数字化转型也在压缩违规收费空间、提升行政效率方面发挥着重要作用。当政府采购全过程实现电子化留痕后，公众、媒体和独立监督机构就能更客观地监督国家资金使用。',
      '归根结底，行政体制改革不能仅停留在纸面规章的修订上。培育崇尚诚信、专业精神并立足公共利益的工作文化，才是实现高效治理的根本钥匙。',
    ],
    tip: '政法核心搭配：tata kelola pemerintahan（政府治理）、rencana strategis / renstra（战略规划）、inefisiensi（低效）、pungutan liar（违规收费，缩略语 pungli）；注意 kata baku：akuntabel、efektif、objektif。',
    keyExpressions: [
      'tata kelola pemerintahan（政府治理）',
      'kebijakan publik（公共政策）',
      'rencana strategis（战略规划）',
      'reformasi birokrasi（行政体制改革）',
    ],
  ),
  BuiltInArticle(
    id: 'adv-edu-academic',
    title: 'Kolaborasi Interdisipliner di Perguruan Tinggi',
    titleZh: '印尼高校的跨学科科研协作',
    level: ReadingLevel.advanced,
    topic: '教育科研',
    paragraphs: [
      'Tantangan pembangunan abad kedua puluh satu, mulai dari ketahanan pangan hingga keamanan digital, jarang dapat diselesaikan oleh satu cabang ilmu semata. Oleh karena itu, banyak perguruan tinggi di Indonesia mulai mendorong penelitian interdisipliner yang mempertemukan pakar teknik, hukum, ekonomi, dan ilmu sosial dalam satu tim kerja.',
      'Melalui pendekatan tersebut, mahasiswa pascasarjana maupun sarjana tingkat akhir dilatih untuk tidak hanya menguasai teori di ruang kuliah, tetapi juga mampu merumuskan metodologi riset yang koheren serta relevan dengan kebutuhan masyarakat. Penelaahan data lapangan yang cermat membantu melahirkan rekomendasi kebijakan yang realistis.',
      'Selain memperkuat mutu riset, kampus juga dituntut menjaga etika publikasi ilmiah dan semangat multikulturalisme di lingkungan akademik. Diskusi terbuka lintas budaya memperkaya sudut pandang peneliti sekaligus melatih kepekaan sosial generasi muda terhadap keragaman Nusantara.',
      'Apabila hasil penelitian universitas dapat dijembatani secara baik menuju dunia industri dan pemerintah daerah, perguruan tinggi tidak hanya menjadi pusat pengajaran, melainkan juga motor penggerak inovasi nasional.',
    ],
    translations: [
      '从粮食安全到数字安全，二十一世纪的发展难题很少能靠单一学科独立解决。因此，印度尼西亚许多高校开始积极推动跨学科研究，将工程、法律、经济与社会科学专家汇聚在同一研究团队中。',
      '借助这一模式，研究生和高年级本科生不仅要在课堂上掌握理论，还要学会设计严谨连贯、贴近社会实际需求的研究方法。严谨的田野与实地数据分析，有助于提出切实可行的政策建议。',
      '除了提升科研质量，高校还必须坚守学术出版伦理，并在校园环境中弘扬多元文化精神。跨文化开放讨论既能拓宽研究者的视野，也能培养年轻一代对群岛文化多样性的敏锐体察。',
      '如果高校科研成果能够顺畅对接产业界与地方政府，大学就不仅是传授知识的殿堂，更将成为驱动国家创新的重要引擎。',
    ],
    tip: '学术高频词：interdisipliner（跨学科的）、koheren（连贯一致的）、penelaahan（深入研读/剖析）、multikulturalisme（多元文化主义）；注意 pascasarjana 连写，列举三项以上 dan 前加逗号。',
    keyExpressions: [
      'penelitian interdisipliner（跨学科研究）',
      'metodologi riset yang koheren（连贯的研究方法）',
      'penelaahan data lapangan（实地数据剖析）',
      'etika publikasi ilmiah（学术出版伦理）',
    ],
  ),
];
