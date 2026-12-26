/// 应用文写作与五维评估引擎（参照 SKL BIPA 1–7 × Badan Bahasa × EYD V；分数为练习参考，非 UKBI 官方成绩）。
library;

import 'dart:convert';
import 'dart:math' as math;

import 'studio_progress.dart';
import 'translation_studio.dart' show EydIssue, chrfPlusPlus, runEydVDiagnostics;

enum WritingGenre { note, narrative, email, letter, essay, report }

class WritingCheckpoint {
  final String labelZh;
  final List<String> keywords;

  const WritingCheckpoint({required this.labelZh, required this.keywords});
}

class WritingTask {
  final String id;
  final int stage; // 1..7 (BIPA 1..7)
  final WritingGenre genre;
  final String register; // 'formal' | 'semi_formal' | 'informal'
  final String signOffKind; // 'none' | 'personal' | 'org'
  final String title;
  final String zhPrompt;
  final int minWords;
  final int maxWords;
  final int minParagraphs;
  final List<String> outlineSteps;
  final List<String> usefulPhrases;
  final List<WritingCheckpoint> checkpoints;
  final String modelId;
  final String modelZh;
  final String writingTips;

  const WritingTask({
    required this.id,
    required this.stage,
    required this.genre,
    required this.register,
    this.signOffKind = 'none',
    required this.title,
    required this.zhPrompt,
    required this.minWords,
    required this.maxWords,
    this.minParagraphs = 1,
    required this.outlineSteps,
    required this.usefulPhrases,
    required this.checkpoints,
    required this.modelId,
    required this.modelZh,
    required this.writingTips,
  });
}

/// 28 篇 SKL BIPA 1–7 标准实用写作任务（每级 4 篇，全部通过 EYD V 与 Badan Bahasa 规范核查）。
const List<WritingTask> kWritingTasks = [
  // ================= BIPA 1 (A1) =================
  WritingTask(
    id: 'wr-b1-01',
    stage: 1,
    genre: WritingGenre.note,
    register: 'semi_formal',
    title: '个人自我介绍卡',
    zhPrompt: '写一段简短的自我介绍（30–50 词），说明你的姓名、国籍、目前居住城市、职业或身份以及学习印尼语的目的。',
    minWords: 22,
    maxWords: 60,
    minParagraphs: 1,
    outlineSteps: ['礼貌问候 + 姓名与国籍', '居住城市 + 当前身份', '学习印尼语的目的'],
    usefulPhrases: ['Nama saya ...', 'Saya berasal dari ...', 'Saat ini saya tinggal di ...', 'Saya belajar bahasa Indonesia untuk ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '姓名/介绍', keywords: ['nama', 'saya']),
      WritingCheckpoint(labelZh: '国籍/来源', keywords: ['berasal', 'tiongkok', 'negara', 'asal']),
      WritingCheckpoint(labelZh: '居住地', keywords: ['tinggal', 'jakarta', 'kota']),
      WritingCheckpoint(labelZh: '学习目的', keywords: ['belajar', 'bekerja', 'kuliah', 'untuk']),
    ],
    modelId: 'Selamat pagi. Nama saya Budi Santoso. Saya berasal dari Tiongkok. Saat ini saya tinggal di Jakarta dan bekerja di sebuah perusahaan. Saya belajar bahasa Indonesia untuk berkomunikasi dengan baik setiap hari. Terima kasih.',
    modelZh: '早上好。我叫布迪·桑托索。我来自中国。目前我住在雅加达并在一家公司工作。我学习印尼语是为了每天能良好沟通。谢谢。',
    writingTips: 'BIPA 1 重点是主谓宾清晰、地点介词 di 分写（di Jakarta），句首大写且句末标点完整。',
  ),
  WritingTask(
    id: 'wr-b1-02',
    stage: 1,
    genre: WritingGenre.note,
    register: 'informal',
    title: '给朋友的致谢便条',
    zhPrompt: '给印尼朋友写一张简短便条（25–50 词），感谢他昨天帮你买书并约他周末一起喝咖啡。',
    minWords: 20,
    maxWords: 55,
    minParagraphs: 1,
    outlineSteps: ['称呼 + 感谢帮买书', '赞美或补充说明', '周末喝咖啡邀约'],
    usefulPhrases: ['Terima kasih banyak atas ...', 'Buku itu sangat bermanfaat.', 'Apakah kamu ada waktu pada akhir pekan?'],
    checkpoints: [
      WritingCheckpoint(labelZh: '表达感谢', keywords: ['terima kasih']),
      WritingCheckpoint(labelZh: '提及买书', keywords: ['buku', 'membeli', 'membantu']),
      WritingCheckpoint(labelZh: '周末邀约', keywords: ['kopi', 'akhir pekan', 'sabtu', 'minggu', 'minum']),
    ],
    modelId: 'Halo Andi, terima kasih banyak sudah membantu saya membeli buku kamus kemarin. Buku itu sangat bermanfaat untuk belajar. Pada akhir pekan nanti, apakah kamu ada waktu untuk minum kopi bersama? Kabari saya ya.',
    modelZh: '嗨安迪，非常感谢你昨天帮我买词典。那本书对学习很有帮助。这周末你有时间一起喝咖啡吗？有空告诉我一声。',
    writingTips: '朋友间半正式/非正式便条可用 Halo + 名字，注意 terima kasih 必须分写。',
  ),
  WritingTask(
    id: 'wr-b1-03',
    stage: 1,
    genre: WritingGenre.note,
    register: 'semi_formal',
    title: '临时外出留言条',
    zhPrompt: '给室友或同事留一张字条（25–50 词），说明你去邮局寄包裹，下午三点回来，如有急事请发消息。',
    minWords: 20,
    maxWords: 55,
    minParagraphs: 1,
    outlineSteps: ['说明去向与事由', '预计返回时间', '紧急联系方式'],
    usefulPhrases: ['Saya pergi sebentar ke ...', 'Saya akan kembali pada pukul ...', 'Jika ada hal mendesak, silakan hubungi ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '去向事由', keywords: ['kantor pos', 'paket', 'pergi', 'mengirim']),
      WritingCheckpoint(labelZh: '返回时间', keywords: ['kembali', 'pulang', 'pukul', 'sore']),
      WritingCheckpoint(labelZh: '联系方式', keywords: ['pesan', 'hubungi', 'kirim', 'telepon']),
    ],
    modelId: 'Permisi, saya pergi sebentar ke kantor pos untuk mengirim paket. Saya akan kembali ke rumah pada pukul tiga sore. Jika ada hal penting, silakan kirim pesan ke nomor telepon saya. Terima kasih.',
    modelZh: '不好意思，我出去一趟去邮局寄包裹。我下午三点会回到家。如果有重要事情，请给我的手机号发消息。谢谢。',
    writingTips: '时间表达用 pada pukul tiga sore；表示方向用介词 ke 并与后词分写（ke kantor pos）。',
  ),
  WritingTask(
    id: 'wr-b1-04',
    stage: 1,
    genre: WritingGenre.note,
    register: 'semi_formal',
    title: '生日祝贺短卡',
    zhPrompt: '给同事或同学写一段生日祝福（25–50 词），祝贺生日快乐、身体健康、学业或工作顺利。',
    minWords: 20,
    maxWords: 55,
    minParagraphs: 1,
    outlineSteps: ['生日祝贺开场', '健康与事业/学业祝福', '署名'],
    usefulPhrases: ['Selamat ulang tahun!', 'Semoga selalu sehat dan bahagia.', 'Semoga sukses selalu dalam pekerjaan.'],
    checkpoints: [
      WritingCheckpoint(labelZh: '生日祝贺', keywords: ['selamat', 'ulang tahun']),
      WritingCheckpoint(labelZh: '健康祝愿', keywords: ['sehat', 'bahagia']),
      WritingCheckpoint(labelZh: '顺利祝愿', keywords: ['sukses', 'lancar', 'studi', 'pekerjaan']),
    ],
    modelId: 'Selamat ulang tahun, Sari! Semoga pada usia yang baru ini Anda selalu diberi kesehatan dan kebahagiaan. Semoga studi dan pekerjaan Anda semakin lancar serta sukses selalu. Salam hangat dari saya.',
    modelZh: '生日快乐，莎丽！愿你在新的一岁里永远健康快乐。祝你的学业和工作越来越顺利、一帆风顺。致以诚挚问候。',
    writingTips: 'semoga 引导祝愿句，注意 kebahagiaan（幸福）为 ke-…-an 派生名词。',
  ),

  // ================= BIPA 2 (A2) =================
  WritingTask(
    id: 'wr-b2-01',
    stage: 2,
    genre: WritingGenre.narrative,
    register: 'semi_formal',
    title: '我的周末日常记录',
    zhPrompt: '写一篇 2 段的周末日记（50–80 词），按时间顺序说明你周六上午、下午和周日分别做了什么。',
    minWords: 45,
    maxWords: 90,
    minParagraphs: 2,
    outlineSteps: ['第一段：周六上午与下午安排', '第二段：周日活动与感受'],
    usefulPhrases: ['Pada hari Sabtu pagi, saya ...', 'Setelah itu, saya ...', 'Pada hari Minggu, saya beristirahat di rumah.'],
    checkpoints: [
      WritingCheckpoint(labelZh: '周六时间', keywords: ['sabtu']),
      WritingCheckpoint(labelZh: '时间衔接词', keywords: ['setelah itu', 'kemudian', 'lalu', 'sore']),
      WritingCheckpoint(labelZh: '周日与感受', keywords: ['minggu', 'senang', 'segar', 'istirahat']),
    ],
    modelId: 'Pada hari Sabtu pagi, saya berolahraga di taman dekat rumah selama satu jam. Setelah itu, saya sarapan bersama teman dan berbelanja buah di pasar tradisional. Pada sore hari, saya membaca buku dan merapikan kamar.\n\nPada hari Minggu, saya tidak pergi ke mana-mana karena ingin beristirahat. Saya memasak makanan sederhana dan menonton film keluarga. Akhir pekan ini terasa sangat menyenangkan.',
    modelZh: '周六早上，我在家附近的公园锻炼了一小时。之后我和朋友一起吃早饭并在传统市场买了水果。下午我看书并整理了房间。\n\n周日我哪儿也没去，因为想休息一下。我做了顿简单的饭，看了部家庭电影。这个周末让人感到非常愉快。',
    writingTips: '合理使用时间衔接词（Setelah itu, Pada sore hari）与分段，避免全篇挤成一段。',
  ),
  WritingTask(
    id: 'wr-b2-02',
    stage: 2,
    genre: WritingGenre.email,
    register: 'semi_formal',
    signOffKind: 'personal',
    title: '向房东询问租房详情',
    zhPrompt: '给房东写一封简短咨询消息（50–80 词），询问单间月租、是否含水电网以及本周五能否看房，并附上礼貌落款。',
    minWords: 45,
    maxWords: 90,
    minParagraphs: 2,
    outlineSteps: ['礼貌称呼与来意', '询问租金、水电网与看房时间', '个人礼貌落款'],
    usefulPhrases: ['Dengan hormat,', 'Saya tertarik untuk menyewa ...', 'Apakah biaya sewa sudah termasuk ...', 'Hormat saya,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '问候开场', keywords: ['dengan hormat', 'selamat', 'permisi']),
      WritingCheckpoint(labelZh: '租金与水电', keywords: ['sewa', 'listrik', 'air', 'harga']),
      WritingCheckpoint(labelZh: '看房时间', keywords: ['jumat', 'melihat', 'kamar']),
      WritingCheckpoint(labelZh: '礼貌落款', keywords: ['hormat saya', 'terima kasih']),
    ],
    modelId: 'Dengan hormat,\n\nSaya melihat iklan kamar kos yang Bapak tawarkan dan tertarik untuk menyewanya. Bolehkah saya mengetahui berapa biaya sewa per bulan dan apakah biaya tersebut sudah termasuk listrik, air, serta internet? Jika memungkinkan, saya ingin melihat kondisi kamar pada hari Jumat pukul empat sore.\n\nAtas perhatian Bapak, saya ucapkan terima kasih.\n\nHormat saya,\nRian Pratama',
    modelZh: '敬启：\n\n我看到您发布的公寓房间招租信息并有意承租。请问每月租金是多少，是否已包含水电与网络费用？如果方便，我希望本周五下午四点来看房。\n\n感谢您的关注。\n\n谨上，\n里安·普拉塔马',
    writingTips: '个人咨询/求租信结尾用 Hormat saya,（加逗号），勿用 atas perhatiannya 而要用 atas perhatian Bapak/Ibu。',
  ),
  WritingTask(
    id: 'wr-b2-03',
    stage: 2,
    genre: WritingGenre.note,
    register: 'semi_formal',
    title: '餐厅与酒店评价反馈',
    zhPrompt: '用印尼语写一段 50–80 词的入住或用餐评价，指出两点优点（位置便利、服务热情）和一点改进建议（早餐种类或网络）。',
    minWords: 45,
    maxWords: 90,
    minParagraphs: 2,
    outlineSteps: ['第一段：肯定位置与服务', '第二段：提出温和改进建议'],
    usefulPhrases: ['Secara keseluruhan, saya puas dengan ...', 'Lokasinya sangat strategis.', 'Akan lebih baik apabila ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '位置便利', keywords: ['lokasi', 'strategis', 'dekat']),
      WritingCheckpoint(labelZh: '服务热情', keywords: ['pelayanan', 'ramah', 'staf', 'pegawai']),
      WritingCheckpoint(labelZh: '改进建议', keywords: ['saran', 'lebih baik', 'internet', 'sarapan', 'menu']),
    ],
    modelId: 'Secara keseluruhan, saya sangat puas menginap di hotel ini selama tiga malam. Lokasinya sangat strategis karena dekat dengan stasiun kereta, dan pelayanan para pegawai juga ramah serta cepat.\n\nSebagai saran, akan lebih baik apabila variasi menu sarapan dapat ditambah pada akhir pekan. Selain itu, kecepatan internet di kamar perlu ditingkatkan agar tamu dapat bekerja dengan nyaman.',
    modelZh: '总体而言，我对在这家酒店入住三晚非常满意。位置十分便利，靠近火车站，员工服务也非常热情迅速。\n\n作为建议，如果周末能增加早餐菜品就更好了。此外，房间网速也需要提升，以便客人舒适办公。',
    writingTips: '注意 jangan 写出 *sangat puas sekali（双重程度词冗余），用 sangat puas 即可。',
  ),
  WritingTask(
    id: 'wr-b2-04',
    stage: 2,
    genre: WritingGenre.narrative,
    register: 'semi_formal',
    title: '介绍家乡的特色美食',
    zhPrompt: '向印尼朋友介绍一道你家乡的特色菜（50–80 词），说明主要食材、味道特点以及通常在什么场合吃。',
    minWords: 45,
    maxWords: 90,
    minParagraphs: 2,
    outlineSteps: ['第一段：菜名与主要食材', '第二段：口味与食用场合'],
    usefulPhrases: ['Makanan khas dari daerah saya adalah ...', 'Hidangan ini terbuat dari ...', 'Biasanya makanan ini disajikan saat ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '菜名/家乡', keywords: ['khas', 'daerah', 'makanan']),
      WritingCheckpoint(labelZh: '食材做法', keywords: ['terbuat', 'bahan', 'tepung', 'daging', 'sayur']),
      WritingCheckpoint(labelZh: '口味与场合', keywords: ['rasa', 'gurih', 'pedas', 'keluarga', 'perayaan', 'disajikan']),
    ],
    modelId: 'Salah satu makanan khas dari daerah saya adalah pangsit rebus. Hidangan ini terbuat dari kulit tepung terigu yang diisi daging cincang dan sayuran segar. Proses memasaknya cukup sederhana karena hanya direbus hingga matang.\n\nRasanya sangat gurih dan lebih nikmat jika disantap bersama saus cuka serta bawang putih. Biasanya, makanan ini disajikan saat berkumpul bersama keluarga atau pada perayaan Tahun Baru Imlek.',
    modelZh: '我家乡的特色美食之一是水饺。这道菜由小麦粉皮包入肉末和新鲜蔬菜制成，烹饪过程简单，只需煮熟即可。\n\n它味道鲜香，配着醋和蒜汁吃更加美味。通常在家庭聚会或春节庆祝时食用。',
    writingTips: '注意被动式 terbuat dari（由……制成）、disajikan（被端上），以及 Tahun Baru Imlek 大写规范。',
  ),

  // ================= BIPA 3 (B1) =================
  WritingTask(
    id: 'wr-b3-01',
    stage: 3,
    genre: WritingGenre.letter,
    register: 'formal',
    signOffKind: 'personal',
    title: '向导师请假与作业延期信',
    zhPrompt: '给大学导师写一封正式请假信（80–120 词），说明因发烧需请假两天、已附上医生证明，并承诺康复后补交作业。',
    minWords: 70,
    maxWords: 135,
    minParagraphs: 3,
    outlineSteps: ['Yth. 称呼 + Dengan hormat,', '正文：请假日期、原因与附件说明', '补交作业承诺 + Hormat saya,'],
    usefulPhrases: ['Yth. Bapak/Ibu Dosen ...', 'Dengan hormat,', 'Melalui surat ini, saya memohon izin ...', 'Sebagai bukti, saya melampirkan surat keterangan dokter.', 'Hormat saya,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '规范称呼', keywords: ['yth.', 'dengan hormat']),
      WritingCheckpoint(labelZh: '请假事由', keywords: ['izin', 'sakit', 'demam', 'tidak dapat']),
      WritingCheckpoint(labelZh: '医生证明', keywords: ['surat keterangan', 'dokter', 'melampirkan']),
      WritingCheckpoint(labelZh: '个人落款', keywords: ['hormat saya']),
    ],
    modelId: 'Yth. Bapak Dr. Hendra Wijaya,\nDosen Mata Kuliah Bahasa Indonesia\n\nDengan hormat,\n\nMelalui surat ini, saya yang bertanda tangan di bawah ini, Andi Kusuma (NIM 20240115), memohon izin tidak dapat mengikuti perkuliahan pada tanggal 14 dan 15 Oktober karena mengalami demam tinggi.\n\nSebagai bukti, bersama surat ini saya melampirkan surat keterangan dari dokter. Saya berjanji akan segera mempelajari materi yang tertinggal dan menyerahkan tugas mingguan paling lambat pada hari Jumat.\n\nAtas perhatian dan pengertian Bapak, saya ucapkan terima kasih.\n\nHormat saya,\nAndi Kusuma',
    modelZh: '敬呈亨德拉·维贾亚博士：\n印尼语课程讲师\n\n敬启：\n\n本人安迪·库苏马（学号 20240115）因高烧，特此致信申请10月14日至15日请假两天，无法参加课程。\n\n随信附上医生诊断证明作为凭证。我承诺将尽快补习落下的课程内容，并最迟于本周五补交每周作业。\n\n感谢您的关注与理解。\n\n谨上，\n安迪·库苏马',
    writingTips: '切忌写 *Kepada Yth.，直接写 Yth.；请假属于个人信件，落款必须用 Hormat saya,。',
  ),
  WritingTask(
    id: 'wr-b3-02',
    stage: 3,
    genre: WritingGenre.email,
    register: 'formal',
    signOffKind: 'personal',
    title: '电商订单少发售后沟通邮件',
    zhPrompt: '给网店客服写一封正式投诉沟通邮件（80–120 词），写明订单号、少发商品情况、随附开箱视频，并要求三天内补发或退款。',
    minWords: 70,
    maxWords: 135,
    minParagraphs: 3,
    outlineSteps: ['称呼与订单号说明', '描述少发问题与证据', '明确诉求与时限 + 个人落款'],
    usefulPhrases: ['Dengan hormat,', 'Saya ingin melaporkan kendala pada pesanan nomor ...', 'Saya berharap pihak toko dapat ...', 'Hormat saya,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '订单号', keywords: ['pesanan', 'nomor', 'order']),
      WritingCheckpoint(labelZh: '少发问题', keywords: ['kurang', 'tidak lengkap', 'paket']),
      WritingCheckpoint(labelZh: '开箱证据', keywords: ['video', 'bukti', 'foto', 'melampirkan']),
      WritingCheckpoint(labelZh: '补发/退款诉求', keywords: ['kirim', 'pengembalian', 'dana', 'hari']),
    ],
    modelId: 'Yth. Tim Layanan Pelanggan Toko Nusantara,\n\nDengan hormat,\n\nSaya ingin melaporkan kendala terkait pesanan saya dengan nomor #ID2026-8841 yang telah saya terima pada tanggal 10 Oktober. Setelah membuka paket, saya mendapati bahwa jumlah barang yang dikirim kurang satu unit kemeja putih.\n\nUntuk mendukung laporan ini, saya telah melampirkan video pembukaan paket serta foto resi pengiriman secara lengkap. Oleh karena itu, saya memohon agar pihak toko dapat mengirimkan barang yang kurang atau memproses pengembalian dana dalam waktu tiga hari kerja.\n\nAtas bantuan dan tindak lanjut Bapak/Ibu, saya ucapkan terima kasih.\n\nHormat saya,\nDewi Lestari',
    modelZh: '敬呈努山塔拉店铺客服团队：\n\n敬启：\n\n我谨就10月10日签收的 #ID2026-8841 号订单反馈问题。拆包后，我发现所寄商品少了一件白色衬衫。\n\n为佐证上述情况，我已附上完整开箱视频及快递面单照片。因此，恳请贵店在三个工作日内补发漏发商品或办理退款。\n\n感谢您的协助与跟进。\n\n谨上，\n德薇·莱斯塔里',
    writingTips: '使用衔接词 Oleh karena itu, 逻辑更连贯；Avoid 口语词 gak/udah。',
  ),
  WritingTask(
    id: 'wr-b3-03',
    stage: 3,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '议论文：公共交通与私家车',
    zhPrompt: '写一篇 3 段的短篇议论文（80–120 词），阐述为什么大城市居民应该优先乘坐公共交通，至少给出两个理由并总结。',
    minWords: 75,
    maxWords: 140,
    minParagraphs: 3,
    outlineSteps: ['引言：提出中心论点', '主体：两个论据（减堵、环保/省钱）', '结论：总结呼吁'],
    usefulPhrases: ['Menurut pendapat saya, ...', 'Pertama, ... Selain itu, ...', 'Dengan demikian, dapat disimpulkan bahwa ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '中心论点', keywords: ['transportasi umum', 'masyarakat', 'kota']),
      WritingCheckpoint(labelZh: '交通拥堵', keywords: ['kemacetan', 'macet', 'lalu lintas']),
      WritingCheckpoint(labelZh: '环保/经济理由', keywords: ['polusi', 'udara', 'biaya', 'hemat', 'lingkungan']),
      WritingCheckpoint(labelZh: '总结衔接', keywords: ['kesimpulan', 'dengan demikian', 'oleh karena itu', 'disimpulkan']),
    ],
    modelId: 'Kemacetan lalu lintas menjadi persoalan serius di berbagai kota besar. Oleh sebab itu, penggunaan transportasi umum perlu diprioritaskan oleh masyarakat setiap hari.\n\nPertama, naik bus atau kereta mampu mengurangi jumlah kendaraan pribadi di jalan sehingga kemacetan berkurang secara signifikan. Selain itu, transportasi umum lebih hemat biaya dan membantu menekan polusi udara di perkotaan.\n\nDengan demikian, beralih ke transportasi umum merupakan langkah bijak demi kenyamanan bersama dan kelestarian lingkungan.',
    modelZh: '交通拥堵已成为各大城市的严峻问题。因此，市民日常出行有必要优先选择公共交通。\n\n首先，乘坐公交或地铁能减少道路上的私家车数量，从而显著缓解拥堵。此外，公共交通费用更低，也有助于减少城市空气污染。\n\n综上所述，改乘公共交通是兼顾大众出行舒适与环境保护的明智之举。',
    writingTips: '注意 jangan 用 *sebab...maka 冗余连词；善用 Pertama, Selain itu, Dengan demikian 提升衔接分。',
  ),
  WritingTask(
    id: 'wr-b3-04',
    stage: 3,
    genre: WritingGenre.narrative,
    register: 'semi_formal',
    title: '近期旅行见闻与文化收获',
    zhPrompt: '写一篇 3 段的旅行随笔（80–120 词），记述一次去日惹或巴厘岛的旅行经历，包括交通、当地文化体验及个人收获。',
    minWords: 75,
    maxWords: 140,
    minParagraphs: 3,
    outlineSteps: ['第一段：出发方式与目的地', '第二段：景点与当地文化体验', '第三段：个人收获'],
    usefulPhrases: ['Bulan lalu, saya berkesempatan mengunjungi ...', 'Selain menikmati pemandangan, saya juga ...', 'Pengalaman tersebut memberi saya ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '目的地/交通', keywords: ['yogyakarta', 'bali', 'kereta', 'pesawat', 'perjalanan']),
      WritingCheckpoint(labelZh: '文化体验', keywords: ['budaya', 'batik', 'candi', 'tradisional', 'masyarakat']),
      WritingCheckpoint(labelZh: '收获感悟', keywords: ['pengalaman', 'pelajaran', 'berharga', 'menghargai']),
    ],
    modelId: 'Bulan lalu, saya berkesempatan mengunjungi Kota Yogyakarta dengan naik kereta api dari Jakarta. Perjalanan selama tujuh jam terasa nyaman karena pemandangan sawah yang hijau di sepanjang jalur.\n\nSelama di sana, saya mengunjungi Candi Prambanan dan mengikuti lokakarya membatik bersama perajin lokal. Masyarakat setempat menyambut wisatawan dengan sangat ramah dan sabar menjelaskan filosofi motif batik.\n\nPengalaman berharga ini memperdalam pemahaman saya tentang keragaman budaya Indonesia dan membuat saya semakin bersemangat belajar.',
    modelZh: '上个月我有机会从雅加达乘火车前往日惹。七小时的车程十分舒适，沿途能看到成片翠绿的稻田。\n\n在那里，我游览了普兰巴南神庙，并与当地手艺人一起体验了蜡染制作。当地居民热情接待游客，并耐心讲解蜡染纹样的文化寓意。\n\n这段宝贵经历加深了我对印尼多元文化的理解，也让我更有动力继续学习。',
    writingTips: '区分 di（处所，如 di sana / di sepanjang）与 ke（方向）；避免口语词 banget。',
  ),

  // ================= BIPA 4 (B2) =================
  WritingTask(
    id: 'wr-b4-01',
    stage: 4,
    genre: WritingGenre.email,
    register: 'formal',
    signOffKind: 'org',
    title: '商务询价邮件（Email Permintaan Penawaran）',
    zhPrompt: '代表贵司向印尼供应商发一封正式商务询价邮件（120–170 词），写明所需产品名称与数量、索要含税报价单、交货周期及付款方式，并使用机构落款。',
    minWords: 105,
    maxWords: 190,
    minParagraphs: 3,
    outlineSteps: ['Yth. + Dengan hormat,', '公司简介与采购需求清单', '要求报价明细、交期与付款条件', '期待回复 + Hormat kami,'],
    usefulPhrases: ['Melalui surel ini, kami bermaksud mengajukan permintaan penawaran harga ...', 'Mohon informasikan rincian biaya, estimasi waktu pengiriman, serta syarat pembayaran.', 'Hormat kami,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '商务开场', keywords: ['yth.', 'dengan hormat']),
      WritingCheckpoint(labelZh: '询价与数量', keywords: ['penawaran', 'harga', 'unit', 'produk', 'jumlah']),
      WritingCheckpoint(labelZh: '交期/付款/税费', keywords: ['pengiriman', 'pembayaran', 'pajak', 'ppn']),
      WritingCheckpoint(labelZh: '机构落款', keywords: ['hormat kami']),
    ],
    modelId: 'Yth. Manajer Pemasaran PT Mitra Logistik,\nJalan Jenderal Sudirman Nomor 45, Jakarta\n\nDengan hormat,\n\nMelalui surel ini, kami dari PT Sinar Abadi bermaksud mengajukan permintaan penawaran harga untuk pengadaan 500 unit kemasan karton industri ukuran standar pada kuartal keempat tahun ini.\n\nSehubungan dengan rencana tersebut, mohon kiranya Bapak/Ibu dapat mengirimkan penawaran resmi yang mencakup harga satuan termasuk pajak, estimasi waktu produksi dan pengiriman, serta ketentuan pembayaran yang berlaku. Apabila tersedia, kami juga berharap dapat menerima katalog spesifikasi teknis beserta sampel bahan.\n\nKami sangat menantikan balasan dari Bapak/Ibu paling lambat pada hari Jumat pekan ini agar tim kami dapat segera melakukan evaluasi internal. Atas perhatian dan kerja sama Bapak/Ibu, kami ucapkan terima kasih.\n\nHormat kami,\nBagian Pengadaan\nPT Sinar Abadi',
    modelZh: '敬呈米特拉物流公司市场部经理：\n雅加达苏迪尔曼将军大道 45 号\n\n敬启：\n\n我方锡纳尔阿巴迪有限公司特此致函，就本年度第四季度采购 500 套标准规格工业纸箱包装事宜向贵司询价。\n\n请贵司提供正式报价单，内容需包含含税单价、生产及配送周期预估以及适用付款条款。如有现货，亦盼附上技术规格目录与材料样品。\n\n我方热切期待您最迟于本周五前回复，以便团队尽快开展内部评估。感谢贵方的关注与合作。\n\n此致，\n采购部\n锡纳尔阿巴迪有限公司',
    writingTips: '正式商务函件地址中的“Jalan”不可缩写为 Jl.；代表公司发信必须用 Hormat kami,；kerja sama 分写。',
  ),
  WritingTask(
    id: 'wr-b4-02',
    stage: 4,
    genre: WritingGenre.report,
    register: 'formal',
    title: '项目周例会纪要（Notula Rapat）',
    zhPrompt: '撰写一份简明规范的项目会议纪要（120–170 词），包含会议时间地点、主要议题、两项决议事项（含负责部门与截止日期）及下次会议安排。',
    minWords: 105,
    maxWords: 190,
    minParagraphs: 3,
    outlineSteps: ['会议基本信息（时间/地点/主题）', '讨论要点与两项明确决议（负责人+期限）', '散会与下次会议安排'],
    usefulPhrases: ['Rapat koordinasi mingguan diselenggarakan pada ...', 'Berdasarkan hasil pembahasan, disepakati dua poin utama:', 'Rapat berikutnya dijadwalkan pada ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '时间地点', keywords: ['tanggal', 'pukul', 'ruang', 'rapat']),
      WritingCheckpoint(labelZh: '决议与分工', keywords: ['disepakati', 'keputusan', 'tim', 'tanggung jawab']),
      WritingCheckpoint(labelZh: '截止期限', keywords: ['tenggat', 'paling lambat', 'oktober', 'minggu', 'hari']),
    ],
    modelId: 'Notula Rapat Koordinasi Proyek Mingguan\n\nRapat koordinasi mingguan diselenggarakan pada hari Senin, 12 Oktober 2026, pukul 09.00 hingga 10.30 WIB bertempat di Ruang Rapat Utama, Kantor Pusat Jakarta. Rapat dipimpin oleh Manajer Operasional dan dihadiri oleh delapan perwakilan dari divisi teknis, logistik, serta keuangan.\n\nBerdasarkan hasil pembahasan evaluasi kinerja pekan lalu, rapat menyepakati dua keputusan utama. Pertama, divisi teknis wajib menyelesaikan uji coba sistem pemantauan gudang paling lambat pada hari Kamis pukul 17.00 WIB. Kedua, divisi logistik perlu memperbarui daftar pemasok cadangan guna mengantisipasi lonjakan pengiriman akhir bulan.\n\nSelain itu, seluruh divisi diminta mengirimkan laporan perkembangan harian melalui sistem internal. Rapat evaluasi berikutnya dijadwalkan pada Senin pekan depan pukul 09.00 WIB.',
    modelZh: '每周项目协调会会议纪要\n\n本周例会于2026年10月12日（周一）上午9:00至10:30（印尼西部时间）在雅加达总部主会议室召开。会议由运营经理主持，技术、物流和财务部门共八位代表出席。\n\n基于上周绩效评估的讨论结果，会议达成两项主要决议。第一，技术部须最迟于周四17:00前完成仓库监控系统的测试。第二，物流部需更新备用供应商清单，以应对月末发货高峰。\n\n此外，各部门须通过内部系统提交每日进度报告。下次评估会议定于下周一上午9:00举行。',
    writingTips: '会议纪要（Notula）须保持客观书面语，多用被动句（diselenggarakan, dipimpin, dijadwalkan）与明确时限。',
  ),
  WritingTask(
    id: 'wr-b4-03',
    stage: 4,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '议论文：远程办公的利与弊',
    zhPrompt: '写一篇结构严谨的议论文（130–180 词），辩证分析远程办公（kerja jarak jauh）的优势（省通勤、灵活性）与挑战（沟通效率、团队凝聚力），并提出平衡建议。',
    minWords: 110,
    maxWords: 200,
    minParagraphs: 3,
    outlineSteps: ['引言：背景与主题引入', '主体一：优势分析', '主体二：挑战与平衡方案（结论）'],
    usefulPhrases: ['Di era digital saat ini, ...', 'Di satu sisi, ... Namun di sisi lain, ...', 'Sebagai jalan tengah, perusahaan dapat menerapkan ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '远程办公主题', keywords: ['jarak jauh', 'bekerja', 'fleksibel']),
      WritingCheckpoint(labelZh: '优势（通勤/效率）', keywords: ['perjalanan', 'waktu', 'produktivitas', 'efisien']),
      WritingCheckpoint(labelZh: '挑战（沟通/凝聚力）', keywords: ['komunikasi', 'kendala', 'tantangan', 'koordinasi', 'tim']),
      WritingCheckpoint(labelZh: '对比衔接词', keywords: ['namun', 'di sisi lain', 'sebaliknya', 'meskipun']),
    ],
    modelId: 'Perkembangan teknologi digital mendorong banyak perusahaan menerapkan sistem kerja jarak jauh secara luas. Kebijakan ini membawa sejumlah manfaat nyata, namun juga memunculkan tantangan baru dalam pengelolaan sumber daya manusia.\n\nDi satu sisi, kerja jarak jauh memberi karyawan fleksibilitas waktu dan menghemat biaya serta durasi perjalanan menuju kantor. Kondisi ini sering kali meningkatkan konsentrasi dan keseimbangan antara kehidupan kerja dan keluarga.\n\nNamun di sisi lain, berkurangnya interaksi tatap muka berpotensi memperlambat koordinasi lintas tim serta melemahkan rasa kebersamaan. Oleh karena itu, model kerja hibrida yang memadukan kerja daring dan pertemuan rutin di kantor menjadi solusi seimbang agar produktivitas tetap terjaga.',
    modelZh: '数字技术的发展促使许多企业广泛推行远程办公制度。该政策带来了显著益处，但也给人力资源管理带来新挑战。\n\n一方面，远程办公赋予员工时间灵活性，并节省了往返办公室的通勤费用与时间，往往能提升专注度并平衡工作与家庭。\n\n但另一方面，面对面交流减少可能会拖慢跨团队协作并削弱归属感。因此，将线上办公与定期线下例会相结合的混合办公模式，是兼顾效率与凝聚力的平衡之策。',
    writingTips: 'BIPA 4 议论文强调对比衔接（Di satu sisi... Namun di sisi lain...），避免口语词及冗余连词。',
  ),
  WritingTask(
    id: 'wr-b4-04',
    stage: 4,
    genre: WritingGenre.email,
    register: 'formal',
    signOffKind: 'org',
    title: '向客户说明交付延期与补救方案',
    zhPrompt: '代表公司给客户写一封致歉与协商邮件（120–170 词），诚恳说明因港口清关延误导致交付推迟 3 天，提出分批先发加急货物的补救方案，并使用机构落款。',
    minWords: 105,
    maxWords: 190,
    minParagraphs: 3,
    outlineSteps: ['Yth. + Dengan hormat, + 说明事由与致歉', '解释客观原因与新交付时间', '补救方案（分批加急发运）+ Hormat kami,'],
    usefulPhrases: ['Kami memohon maaf atas ketidaknyamanan yang timbul.', 'Hal ini disebabkan oleh ...', 'Sebagai langkah mitigasi, kami mengusulkan ...', 'Hormat kami,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '致歉表达', keywords: ['memohon maaf', 'maaf', 'ketidaknyamanan']),
      WritingCheckpoint(labelZh: '原因与延期', keywords: ['terlambat', 'keterlambatan', 'bea cukai', 'pelabuhan', 'mundur']),
      WritingCheckpoint(labelZh: '补救方案', keywords: ['solusi', 'mengirim', 'sebagian', 'tahap', 'cepat']),
      WritingCheckpoint(labelZh: '机构落款', keywords: ['hormat kami']),
    ],
    modelId: 'Yth. Pimpinan PT Karya Mandiri,\nJalan Gatot Subroto Nomor 18, Surabaya\n\nDengan hormat,\n\nKami memohon maaf sebesar-besarnya atas penyesuaian jadwal pengiriman pesanan nomor PO-902 yang semula dijadwalkan tiba pada tanggal 15 Oktober. Berdasarkan informasi terkini dari pihak kepabeanan pelabuhan, proses pemeriksaan dokumen impor mengalami keterlambatan sehingga pengiriman keseluruhan diperkirakan mundur tiga hari kerja.\n\nSebagai langkah tanggung jawab agar operasional Bapak/Ibu tidak terganggu, kami mengusulkan pengiriman bertahap untuk 40 persen barang yang telah tersedia di gudang lokal besok pagi tanpa biaya tambahan. Sisa pesanan akan langsung kami kirimkan begitu proses izin pelabuhan selesai.\n\nAtas pengertian dan kepercayaan Bapak/Ibu terhadap layanan kami, kami ucapkan terima kasih.\n\nHormat kami,\nDivisi Layanan Pelanggan\nPT Nusantara Jaya',
    modelZh: '敬呈卡尔亚曼迪里公司负责人：\n泗水加托特·苏布罗托大街 18 号\n\n敬启：\n\n原定于10月15日送达的 PO-902 号订单交期需要调整，对此我们深表歉意。根据港口海关最新消息，进口单证查验出现延误，整体配送预计推迟三个工作日。\n\n为确保贵司正常运营不受影响，我方主动提出分批交付方案：明天上午先免费加急发送本地仓库现有40%现货，余下货品待港口放行后立即发出。\n\n感谢贵方对我司服务的理解与信任。\n\n此致，\n客户服务部\n努山塔拉兴业有限公司',
    writingTips: '正式商务道歉函宜用“原因 + 主动补救方案”，避免推卸责任，落款用 Hormat kami,。',
  ),

  // ================= BIPA 5 (C1) =================
  WritingTask(
    id: 'wr-b5-01',
    stage: 5,
    genre: WritingGenre.letter,
    register: 'formal',
    signOffKind: 'personal',
    title: '正式求职信（Surat Lamaran Kerja）',
    zhPrompt: '撰写一封符合印尼规范的正式求职信（160–220 词），应聘“双语项目协调员”，说明信息来源、学历与三年相关经验、中印双语能力及随信附件清单，使用个人落款。',
    minWords: 140,
    maxWords: 245,
    minParagraphs: 4,
    outlineSteps: ['Yth. HRD 公司地址 + Dengan hormat,', '第一段：信息来源与应聘岗位', '第二段：学历背景、经验与核心技能', '第三段：随信附件清单 + 期待面试 + Hormat saya,'],
    usefulPhrases: ['Sehubungan dengan informasi lowongan kerja yang dimuat di ...', 'Dengan ini saya mengajukan lamaran untuk posisi ...', 'Sebagai bahan pertimbangan, bersama ini saya lampirkan:', 'Hormat saya,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '称呼与地址全称', keywords: ['yth.', 'jalan', 'dengan hormat']),
      WritingCheckpoint(labelZh: '应聘岗位', keywords: ['lamaran', 'posisi', 'koordinator']),
      WritingCheckpoint(labelZh: '经验与双语能力', keywords: ['pengalaman', 'tahun', 'bahasa', 'mandarin', 'indonesia']),
      WritingCheckpoint(labelZh: '附件与个人落款', keywords: ['lampirkan', 'daftar riwayat hidup', 'hormat saya']),
    ],
    modelId: 'Yth. Kepala Bagian Sumber Daya Manusia PT Global Energi\nJalan M.H. Thamrin Nomor 20, Jakarta Pusat\n\nDengan hormat,\n\nSehubungan dengan informasi lowongan pekerjaan yang dimuat pada situs resmi perusahaan tanggal 5 Oktober, dengan ini saya mengajukan lamaran untuk mengisi posisi Koordinator Proyek Dwibahasa.\n\nSaya merupakan lulusan Sarjana Ekonomi tahun 2022 yang memiliki pengalaman kerja selama tiga tahun di bidang manajemen rantai pasok dan koordinasi lintas divisi. Selain terbiasa menyusun laporan proyek secara sistematis, saya juga menguasai bahasa Mandarin dan bahasa Indonesia secara aktif baik lisan maupun tertulis.\n\nSebagai bahan pertimbangan Bapak/Ibu, bersama surat ini saya lampirkan daftar riwayat hidup, salinan ijazah dan transkrip nilai, serta sertifikat kemahiran bahasa.\n\nBesar harapan saya untuk memperoleh kesempatan wawancara guna menjelaskan kontribusi yang dapat saya berikan bagi perusahaan. Atas perhatian Bapak/Ibu, saya ucapkan terima kasih.\n\nHormat saya,\nKevin Wijaya',
    modelZh: '敬呈环球能源公司人力资源部总监：\n中雅加达 M.H. 塔姆林大街 20 号\n\n敬启：\n\n获悉贵司官网于10月5日发布的招聘信息，本人特此致信申请“双语项目协调员”一职。\n\n本人于2022年毕业于经济学本科专业，拥有三年供应链管理及跨部门协调工作经验。除擅长系统编制项目报告外，本人亦能熟练使用中文和印尼语进行口头与书面沟通。\n\n随信附上个人简历、学历学位证书与成绩单复印件以及语言能力证书，敬请审阅。\n\n热切期盼能获得面试机会，进一步汇报我能为贵司作出的贡献。感谢您的宝贵时间。\n\n谨上，\n凯文·维贾亚',
    writingTips: '求职信（Surat Lamaran Kerja）在印尼属于个人正式信函，地址 Jalan 必须写全称，落款务必用 Hormat saya,。',
  ),
  WritingTask(
    id: 'wr-b5-02',
    stage: 5,
    genre: WritingGenre.letter,
    register: 'formal',
    signOffKind: 'org',
    title: '机构正式公文（Surat Resmi / Undangan）',
    zhPrompt: '撰写一封包含公文号、附件与主题的正式机构邀请函（160–220 词），邀请合作伙伴出席年度行业研讨会，写明议程、时间、地点、回执要求及机构落款。',
    minWords: 140,
    maxWords: 245,
    minParagraphs: 4,
    outlineSteps: ['Nomor / Lampiran / Hal + Yth.', 'Dengan hormat, + 举办背景与正式邀请', '时间、地点与议程重点', '参会回执确认 + Hormat kami,'],
    usefulPhrases: ['Nomor:', 'Hal: Undangan Rapat Kemitraan Tahunan', 'Dengan hormat,', 'Mengingat pentingnya acara tersebut, kami mengharapkan kehadiran ...', 'Hormat kami,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '公文头要素', keywords: ['nomor', 'hal', 'yth.']),
      WritingCheckpoint(labelZh: '正式邀请', keywords: ['mengundang', 'undangan', 'kehadiran']),
      WritingCheckpoint(labelZh: '时间地点议程', keywords: ['tanggal', 'pukul', 'tempat', 'jalan', 'agenda']),
      WritingCheckpoint(labelZh: '机构落款', keywords: ['hormat kami']),
    ],
    modelId: 'Nomor: 045/DIR-UM/X/2026\nLampiran: Satu berkas susunan acara\nHal: Undangan Forum Kemitraan Industri Tahunan\n\nYth. Direktur Utama PT Maju Bersama\nJalan Rasuna Said Nomor 12, Jakarta Selatan\n\nDengan hormat,\n\nDalam rangka memperkuat sinergi strategis pada tahun mendatang, kami bermaksud mengundang Bapak/Ibu untuk menghadiri Forum Kemitraan Industri Tahunan yang diselenggarakan oleh asosiasi kami.\n\nAcara tersebut akan dilaksanakan pada hari Kamis, 22 Oktober 2026, pukul 09.00 hingga 12.30 WIB bertempat di Aula Utama Gedung Nusantara, Jakarta Selatan. Agenda utama forum ini mencakup pemaparan proyeksi pasar regional serta penandatanganan rencana kerja tahunan.\n\nMengingat pentingnya forum ini, kami memohon konfirmasi kehadiran Bapak/Ibu melalui sekretariat paling lambat tiga hari sebelum pelaksanaan acara. Atas perhatian dan kesediaan Bapak/Ibu, kami ucapkan terima kasih.\n\nHormat kami,\nKetua Panitia Pelaksana\nAsosiasi Logistik Nasional',
    modelZh: '文号：045/DIR-UM/X/2026\n附件：议程手册一份\n主旨：年度产业合作论坛邀请函\n\n敬呈共同前进有限公司董事长：\n南雅加达拉苏纳·赛义德大街 12 号\n\n敬启：\n\n为进一步加强来年战略协同，本协会谨诚挚邀请您出席由我方主办的“年度产业合作论坛”。\n\n本次论坛定于2026年10月22日（周四）上午9:00至12:30（印尼西部时间）在南雅加达努山塔拉大厦主礼堂举行。会议核心议程包括区域市场展望报告及年度工作计划签署。\n\n鉴于会议重要，恳请贵方最迟于会前三天向秘书处确认参会回执。谨致谢忱。\n\n此致，\n组委会主席\n全国物流协会',
    writingTips: '公文（Surat Resmi）必须含 Nomor / Lampiran / Hal，Jalan 不得缩写，且避免 *adalah merupakan 等冗余结构。',
  ),
  WritingTask(
    id: 'wr-b5-03',
    stage: 5,
    genre: WritingGenre.report,
    register: 'formal',
    title: '行业观察报告：新能源交通转型',
    zhPrompt: '撰写一篇 3–4 段的正式专题简报（160–220 词），分析印尼城市推进电动公交与新能源交通的进展、基础设施瓶颈（充电桩与电网）以及可行政策建议。',
    minWords: 145,
    maxWords: 245,
    minParagraphs: 3,
    outlineSteps: ['背景：城市低碳交通转型趋势', '现状与挑战：充电基础设施与初期成本', '政策与实施建议'],
    usefulPhrases: ['Transisi menuju transportasi ramah lingkungan ...', 'Meskipun demikian, implementasi di lapangan masih menghadapi kendala ...', 'Untuk mempercepat adopsi, diperlukan kolaborasi antara ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '电动/新能源主题', keywords: ['listrik', 'kendaraan', 'transportasi', 'emisi']),
      WritingCheckpoint(labelZh: '瓶颈挑战', keywords: ['kendala', 'infrastruktur', 'pengisian', 'biaya']),
      WritingCheckpoint(labelZh: '政策建议', keywords: ['rekomendasi', 'pemerintah', 'insentif', 'kolaborasi', 'kebijakan']),
    ],
    modelId: 'Transisi menuju transportasi umum berbasis listrik menjadi agenda penting dalam menekan emisi karbon di kota besar Indonesia. Beberapa pemerintah daerah telah mulai mengoperasikan armada bus listrik pada koridor utama guna meningkatkan kualitas udara.\n\nMeskipun demikian, percepatan program ini masih menghadapi dua tantangan struktural. Pertama, ketersediaan stasiun pengisian daya cepat belum merata di luar pusat kota. Kedua, biaya investasi awal pengadaan armada relatif tinggi sehingga membebani anggaran operator lokal.\n\nOleh karena itu, diperlukan sinergi kebijakan antara pemerintah pusat, penyedia listrik nasional, dan sektor swasta. Pemberian insentif fiskal serta standardisasi infrastruktur pengisian daya diyakini mampu mempercepat adopsi kendaraan listrik secara berkelanjutan.',
    modelZh: '向电动公共交通转型已成为印尼各大城市降低碳排放的重要议程。部分地方政府已开始在主干道投运电动公交车队以改善空气质量。\n\n尽管如此，该计划的提速仍面临两项结构性挑战：第一，快充站网点在市中心以外尚不均衡；第二，车队初期采购投资较高，给地方运营商带来资金压力。\n\n因此，中央政府、国家电力部门与私营企业之间需加强政策协同。通过提供财税激励并统一充电基础设施标准，有望持续加快电动车普及进程。',
    writingTips: 'BIPA 5 报告需体现多词缀书面表达（ketersediaan, standardisasi, berkelanjutan）与严谨段落衔接。',
  ),
  WritingTask(
    id: 'wr-b5-04',
    stage: 5,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '深度评论：人工智能与职业技能重塑',
    zhPrompt: '写一篇 3–4 段的分析性议论文（160–220 词），探讨人工智能在职场普及后对重复性岗位的冲击，以及劳动者如何通过跨学科能力与终身学习保持竞争力。',
    minWords: 145,
    maxWords: 245,
    minParagraphs: 3,
    outlineSteps: ['引入：AI 普及与就业结构变化', '分析：自动化替代与新技能需求', '结论：终身学习与人机协作'],
    usefulPhrases: ['Pemanfaatan kecerdasan buatan telah mengubah lanskap dunia kerja.', 'Alih-alih menggantikan seluruh peran manusia, teknologi ini menuntut ...', 'Dengan terus meningkatkan kompetensi, tenaga kerja dapat ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '人工智能主题', keywords: ['kecerdasan buatan', 'teknologi', 'otomatisasi']),
      WritingCheckpoint(labelZh: '岗位与技能冲击', keywords: ['pekerjaan', 'keterampilan', 'kompetensi', 'adaptasi']),
      WritingCheckpoint(labelZh: '终身学习与结论', keywords: ['pembelajaran', 'kolaborasi', 'daya saing', 'masa depan']),
    ],
    modelId: 'Pemanfaatan kecerdasan buatan dalam berbagai sektor industri telah mengubah lanskap dunia kerja secara cepat. Pekerjaan administratif yang bersifat berulang kini semakin mudah diotomatisasi sehingga efisiensi operasional meningkat tajam.\n\nPerubahan ini memicu kekhawatiran mengenai berkurangnya lapangan kerja konvensional. Namun, sejarah inovasi teknologi menunjukkan bahwa otomatisasi juga menciptakan kebutuhan profesi baru yang menuntut analisis kritis, kreativitas, dan empati manusiawi.\n\nAlih-alih bersaing langsung dengan mesin, tenaga kerja perlu memfokuskan diri pada pembelajaran sepanjang hayat serta peningkatan kompetensi lintas bidang. Melalui kolaborasi yang tepat antara keahlian manusia dan kecerdasan buatan, daya saing profesional akan tetap terjaga di masa depan.',
    modelZh: '人工智能在各行业的应用正迅速重塑职场格局。重复性行政工作愈发容易实现自动化，从而大幅提升了运营效率。\n\n这一变化引发了人们对传统岗位减少的担忧。然而技术创新史表明，自动化也会催生需要批判性分析、创造力与人文共情的新兴职业。\n\n与其与机器直接竞争，劳动者更应聚焦终身学习与跨领域能力提升。通过人类专业素养与人工智能的合理协同，未来的职业竞争力将得以稳固。',
    writingTips: '注意使用 Alih-alih…（与其……不如……）等高级句式，避免 *tempat di mana 等欧化定语赘词。',
  ),

  // ================= BIPA 6 (C2) =================
  WritingTask(
    id: 'wr-b6-01',
    stage: 6,
    genre: WritingGenre.report,
    register: 'formal',
    signOffKind: 'org',
    title: '战略合作备忘录摘要（Ringkasan MoU）',
    zhPrompt: '起草一份双边战略合作备忘录（MoU）核心条款摘要（190–260 词），涵盖合作宗旨、双方权责分工、知识产权与保密条款、有效期及争议解决机制。',
    minWords: 170,
    maxWords: 280,
    minParagraphs: 4,
    outlineSteps: ['合作主体与宗旨', '双方核心职责分工', '保密与知识产权条款', '期限、变更及协商解决机制'],
    usefulPhrases: ['Nota Kesepahaman ini disusun sebagai landasan kerja sama antara ...', 'Pihak Pertama bertanggung jawab atas ... sedangkan Pihak Kedua ...', 'Segala informasi rahasia wajib dilindungi ...', 'Apabila terjadi perbedaan penafsiran, kedua pihak sepakat ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '备忘录宗旨', keywords: ['nota kesepahaman', 'kerja sama', 'tujuan']),
      WritingCheckpoint(labelZh: '双方权责', keywords: ['pihak pertama', 'pihak kedua', 'tanggung jawab', 'kewajiban']),
      WritingCheckpoint(labelZh: '保密与产权', keywords: ['rahasia', 'kerahasiaan', 'kekayaan intelektual']),
      WritingCheckpoint(labelZh: '争议解决', keywords: ['musyawarah', 'sengketa', 'berlaku', 'penafsiran']),
    ],
    modelId: 'Ringkasan Pokok Nota Kesepahaman Kerja Sama Strategis\n\nNota Kesepahaman ini disusun sebagai landasan kerja sama strategis antara PT Teknologi Nusantara sebagai Pihak Pertama dan Universitas Karya Bangsa sebagai Pihak Kedua dalam bidang riset terapan serta pengembangan talenta digital.\n\nDalam pelaksanaannya, Pihak Pertama berkewajiban menyediakan fasilitas laboratorium industri, pendampingan praktisi, serta pendanaan riset sesuai rencana kerja yang disepakati. Sementara itu, Pihak Kedua bertanggung jawab menyiapkan tim peneliti, menyusun kurikulum pelatihan bersama, serta memfasilitasi publikasi hasil kajian ilmiah.\n\nTerkait perlindungan hukum, seluruh data teknis dan informasi strategis yang dipertukarkan wajib dijaga kerahasiaannya oleh kedua pihak selama masa kerja sama maupun setelah berakhirnya perjanjian. Hak kekayaan intelektual atas temuan bersama akan diatur lebih lanjut dalam perjanjian turunan secara proporsional.\n\nNota Kesepahaman ini berlaku selama tiga tahun sejak tanggal penandatanganan. Apabila terjadi perbedaan penafsiran dalam pelaksanaannya, kedua pihak sepakat menyelesaikannya terlebih dahulu melalui musyawarah untuk mencapai mufakat.',
    modelZh: '战略合作备忘录核心条款摘要\n\n本备忘录作为努山塔拉科技公司（甲方）与民族建设大学（乙方）在应用研究及数字人才培养领域开展战略合作的基础框架。\n\n在具体实施中，甲方负责按商定计划提供产业实验室设施、行业导师指导及研发经费；乙方负责组建科研团队、联合编制培训课程并推动科研成果发表。\n\n在法律保护方面，双方在合作期间及协议期满后均须对交换的所有技术数据与战略信息严格保密。合作产生的共同知识产权将在后续子协议中按贡献比例另行约定。\n\n本备忘录自签署之日起有效期三年。履行过程中如出现理解分歧，双方同意优先通过友好协商达成一致。',
    writingTips: '法律/备忘录文书须做到指代严密（Pihak Pertama / Pihak Kedua）、义务清晰（berkewajiban, wajib），严禁口语化和模糊措辞。',
  ),
  WritingTask(
    id: 'wr-b6-02',
    stage: 6,
    genre: WritingGenre.report,
    register: 'formal',
    title: '高层季度经营分析与风险汇报',
    zhPrompt: '撰写一份向董事会提交的季度经营分析摘要（190–260 词），包括营收与成本表现、汇率及供应链两项主要风险、以及下一季度降本增效措施。',
    minWords: 170,
    maxWords: 280,
    minParagraphs: 4,
    outlineSteps: ['总体经营表现（营收/利润）', '外部与运营风险分析', '下季度降本增效与风控举措', '总结展望'],
    usefulPhrases: ['Pada kuartal ketiga tahun ini, kinerja operasional perusahaan menunjukkan ...', 'Meskipun pendapatan bertumbuh, margin keuntungan menghadapi tekanan akibat ...', 'Untuk menjaga stabilitas keuangan, manajemen merekomendasikan ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '营收与成本', keywords: ['pendapatan', 'biaya', 'margin', 'keuntungan', 'kuartal']),
      WritingCheckpoint(labelZh: '风险因素', keywords: ['risiko', 'nilai tukar', 'rantai pasok', 'fluktuasi']),
      WritingCheckpoint(labelZh: '改进举措', keywords: ['efisiensi', 'strategi', 'lindung nilai', 'diversifikasi', 'rekomendasi']),
    ],
    modelId: 'Ringkasan Kinerja Operasional dan Mitigasi Risiko Kuartal Ketiga\n\nPada kuartal ketiga tahun ini, kinerja operasional perusahaan mencatat pertumbuhan pendapatan sebesar dua belas persen dibandingkan periode yang sama tahun lalu. Peningkatan tersebut terutama didorong oleh perluasan distribusi di wilayah Jawa Tengah serta membaiknya tingkat retensi pelanggan korporat.\n\nMeskipun pendapatan bertumbuh positif, margin keuntungan bersih masih menghadapi tekanan akibat fluktuasi nilai tukar serta kenaikan tarif angkutan laut internasional. Ketergantungan pada satu jalur pasokan bahan baku impor terbukti meningkatkan kerentanan biaya ketika jadwal kapal mengalami keterlambatan.\n\nUntuk menjaga stabilitas arus kas pada kuartal keempat, manajemen merekomendasikan dua langkah strategis. Pertama, perusahaan perlu memperluas diversifikasi pemasok regional guna memangkas ketergantungan impor jarak jauh. Kedua, penerapan kontrak lindung nilai secara selektif serta digitalisasi pemantauan persediaan diharapkan dapat menekan pemborosan operasional.\n\nDengan disiplin anggaran dan penguatan manajemen risiko tersebut, target profitabilitas tahunan perusahaan tetap berada pada jalur yang realistis.',
    modelZh: '第三季度经营绩效与风险缓释摘要\n\n本年度第三季度，公司营收较去年同期增长12%。这一增长主要得益于中爪哇地区分销网络的拓展以及企业客户留存率的提升。\n\n尽管营收实现正增长，但受汇率波动及国际海运运价上涨影响，净利润率仍面临压力。对单一进口原料渠道的依赖，也在船期延误时放大了成本脆弱性。\n\n为保障第四季度现金流稳定，管理层建议采取两项战略举措：第一，拓展区域多元化供应商，降低对长途进口的依赖；第二，有选择地运用套期保值合约并推进库存监控数字化，以压缩运营损耗。\n\n通过严格的预算纪律与上述风控强化，公司全年盈利目标仍处于可控且切实可行的轨道上。',
    writingTips: '高层汇报注重数据与因果闭环，善用 dibandingkan, mengakibatkan, diharapkan dapat 等高级书面衔接。',
  ),
  WritingTask(
    id: 'wr-b6-03',
    stage: 6,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '学术述评：语言本土化与跨文化传播',
    zhPrompt: '撰写一篇高阶学术/评论文章（190–260 词），论述在跨国内容传播中，为什么“文化语境适配（adaptasi kultural）”比“字面直译”更关键，并举例说明语域与礼貌策略的作用。',
    minWords: 170,
    maxWords: 280,
    minParagraphs: 4,
    outlineSteps: ['论点引入：跨文化传播中的直译局限', '分析一：文化隐喻与语用规范差异', '分析二：语域得体性（baku vs sehari-hari）与受众信任', '结论升华'],
    usefulPhrases: ['Dalam kajian komunikasi lintas budaya, terjemahan harfiah sering kali ...', 'Lebih dari sekadar alih bahasa, lokalisasi menuntut kepekaan terhadap ...', 'Dengan demikian, keselarasan antara isi pesan dan norma sosial ...'],
    checkpoints: [
      WritingCheckpoint(labelZh: '直译局限', keywords: ['harfiah', 'terjemahan', 'makna', 'konteks']),
      WritingCheckpoint(labelZh: '文化/语用适配', keywords: ['budaya', 'adaptasi', 'lokalisasi', 'norma']),
      WritingCheckpoint(labelZh: '语域与礼貌', keywords: ['ragam', 'kesantunan', 'baku', 'kepercayaan']),
    ],
    modelId: 'Dalam kajian komunikasi lintas budaya, terjemahan harfiah sering kali gagal menyampaikan nuansa makna yang utuh kepada audiens sasaran. Kalimat yang secara gramatikal benar belum tentu terdengar wajar apabila konteks sosial dan asosiasi budaya setempat diabaikan.\n\nLebih dari sekadar alih bahasa, lokalisasi yang efektif menuntut kepekaan terhadap norma kesantunan dan struktur pragmatik bahasa tujuan. Dalam konteks bahasa Indonesia, misalnya, pemilihan sapaan, penggunaan bentuk pasif yang halus, serta pemilahan ragam baku dan ragam sehari-hari sangat menentukan kesan profesionalisme penulis.\n\nKesalahan dalam memilih tingkat formalitas berisiko menimbulkan jarak emosional atau bahkan kesalahpahaman dalam hubungan bisnis maupun akademik. Sebaliknya, pesan yang disesuaikan dengan ekspektasi kultural pembaca mampu membangun kredibilitas dan rasa saling percaya secara lebih cepat.\n\nDengan demikian, keberhasilan komunikasi global tidak hanya bertumpu pada ketepatan leksikal, melainkan pada kemampuan menjembatani kerangka berpikir antarbudaya secara tepat dan santun.',
    modelZh: '在跨文化传播研究中，字面直译往往难以向目标受众完整传递细微语义。一旦忽略当地社会语境与文化联想，语法正确的句子也未必显得自然。\n\n有效的本土化远不止语言转换，更要求对礼貌准则与目的语语用结构具备敏锐度。以印尼语为例，称谓选择、委婉被动态的使用以及正式语与口语语域的区分，直接决定了表达的专业度。\n\n正式度选择失当可能引发心理疏离，甚至在商务或学术往来中造成误解。相反，契合读者文化预期的表达能够更快建立公信力与互信。\n\n因此，全球传播的成功不仅取决于词汇精准，更依赖于得体、恰当地架起跨文化思维桥梁的能力。',
    writingTips: 'C2 级学术评述需展现抽象名词化驾驭力（kepekaan, profesionalisme, keselarasan）与严密递进逻辑。',
  ),
  WritingTask(
    id: 'wr-b6-04',
    stage: 6,
    genre: WritingGenre.letter,
    register: 'formal',
    signOffKind: 'org',
    title: '致政府/监管机构的合规说明与建议函',
    zhPrompt: '代表行业协会向相关监管机构撰写一封正式公文（190–260 词），就新环保法规的过渡期实施提出建设性分阶段建议，具备完整公文要素与机构落款。',
    minWords: 170,
    maxWords: 280,
    minParagraphs: 4,
    outlineSteps: ['Nomor / Lampiran / Hal + Yth.', 'Dengan hormat, + 表达支持法规目标', '提出分阶段过渡期建议与依据', '申请沟通会议 + Hormat kami,'],
    usefulPhrases: ['Nomor:', 'Hal: Permohonan Masa Transisi dan Masukan Teknis Regulasi', 'Kami sepenuhnya mendukung tujuan peraturan tersebut dalam ...', 'Sebagai bentuk kontribusi konstruktif, kami mengusulkan ...', 'Hormat kami,'],
    checkpoints: [
      WritingCheckpoint(labelZh: '公文要素', keywords: ['nomor', 'hal', 'yth.', 'jalan']),
      WritingCheckpoint(labelZh: '支持与依据', keywords: ['mendukung', 'peraturan', 'regulasi', 'lingkungan']),
      WritingCheckpoint(labelZh: '分阶段过渡建议', keywords: ['transisi', 'tahap', 'mengusulkan', 'usaha']),
      WritingCheckpoint(labelZh: '机构落款', keywords: ['hormat kami']),
    ],
    modelId: 'Nomor: 118/DPP-ALI/X/2026\nLampiran: Satu berkas kajian teknis\nHal: Masukan Teknis dan Usulan Masa Transisi Regulasi Lingkungan\n\nYth. Direktur Jenderal Pengendalian Pencemaran Lingkungan\nJalan DI Panjaitan Nomor 24, Jakarta Timur\n\nDengan hormat,\n\nKami sepenuhnya mendukung upaya kementerian dalam memperketat standar pengelolaan limbah industri demi menjaga kelestarian lingkungan hidup nasional. Kebijakan tersebut sejalan dengan komitmen jangka panjang para pelaku usaha anggota asosiasi kami.\n\nNamun, berdasarkan pemetaan kesiapan teknis di lapangan, pelaku usaha skala menengah masih memerlukan waktu untuk memperbarui peralatan pengolahan serta melatih operator bersertifikat. Oleh karena itu, kami mengusulkan penerapan masa transisi selama dua belas bulan secara bertahap sebelum sanksi administratif diberlakukan penuh.\n\nBersama surat ini kami lampirkan ringkasan data kesiapan industri sebagai bahan pertimbangan teknis. Kami juga memohon kesediaan Bapak/Ibu untuk menjadwalkan audiensi guna membahas peta jalan implementasi yang realistis. Atas perhatian dan kebijaksanaan Bapak/Ibu, kami ucapkan terima kasih.\n\nHormat kami,\nSekretaris Jenderal\nAsosiasi Logistik dan Industri Indonesia',
    modelZh: '文号：118/DPP-ALI/X/2026\n附件：技术评估报告一份\n主旨：关于环保法规技术意见及过渡期安排之请示\n\n敬呈环境污染控制司司长：\n东雅加达 DI 潘贾伊坦大街 24 号\n\n敬启：\n\n我方全力支持贵部为保护国家生态环境而收紧工业废弃物管理标准的举措，该政策与本协会成员企业的长期可持续发展承诺高度一致。\n\n然而，根据一线技术准备情况调研，中型企业仍需时间升级处理设备并培训持证操作人员。因此，我方建议在全面实施行政处罚前设置十二个月的分阶段过渡期。\n\n随函附上行业准备度数据摘要供技术参考，并恳请贵方拨冗安排沟通会谈，共商切实可行的落地路线图。谨致谢忱。\n\n此致，\n秘书长\n印尼物流与工业协会',
    writingTips: '对监管机构致函须兼具立场认同（sepenuhnya mendukung）与务实依据，结尾用 kebijaksanaan 表敬重。',
  ),

  // ================= BIPA 7 (C2) =================
  WritingTask(
    id: 'wr-b7-01',
    stage: 7,
    genre: WritingGenre.report,
    register: 'formal',
    signOffKind: 'none',
    title: '政策建议书（Ringkasan Kebijakan）',
    zhPrompt: '撰写一份提交给地方政府的政策建议书（220–320 词），说明问题背景与根本原因，提出三项可执行的政策建议，并说明实施成本与评估指标。',
    minWords: 200,
    maxWords: 340,
    minParagraphs: 5,
    outlineSteps: ['标题 + 问题背景', '根因分析（两点）', '三项政策建议', '实施成本与评估指标', '结论'],
    usefulPhrases: [
      'Berdasarkan kajian lapangan di ..., terdapat dua akar masalah utama.',
      'Oleh karena itu, kami merekomendasikan tiga langkah kebijakan.',
      'Indikator keberhasilan dapat diukur melalui ...',
      'Dengan demikian, ... bukan sekadar ..., melainkan ...',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '问题背景', keywords: ['literasi digital', 'kesenjangan', 'sektor informal']),
      WritingCheckpoint(labelZh: '根因分析', keywords: ['akar masalah', 'koordinasi', 'kajian']),
      WritingCheckpoint(labelZh: '政策建议', keywords: ['merekomendasikan', 'rekomendasi', 'kebijakan']),
      WritingCheckpoint(labelZh: '实施与评估', keywords: ['indikator', 'anggaran', 'implementasi']),
    ],
    modelId: 'Ringkasan Kebijakan: Penguatan Literasi Digital bagi Pekerja Sektor Informal\n\nTransformasi digital telah mengubah cara pekerja sektor informal memperoleh pesanan, menerima pembayaran, dan mengakses pembiayaan. Namun, survei terbaru menunjukkan bahwa lebih dari separuh pedagang kecil belum memahami risiko penipuan daring dan perlindungan data pribadi. Kesenjangan tersebut berpotensi menghambat inklusi keuangan yang menjadi prioritas pembangunan nasional.\n\nBerdasarkan kajian lapangan di tiga provinsi, terdapat dua akar masalah utama. Pertama, program pelatihan yang tersedia masih bersifat seremonial dan jarang disertai pendampingan lanjutan. Kedua, koordinasi antara pemerintah daerah, lembaga keuangan, dan penyedia platform belum berjalan secara terpadu sehingga materi pelatihan sering tumpang tindih.\n\nOleh karena itu, kami merekomendasikan tiga langkah kebijakan. Pertama, pemerintah daerah perlu menetapkan standar kurikulum literasi digital yang memuat keamanan transaksi, pengelolaan keuangan, dan hak konsumen. Kedua, penyedia platform wajib menyediakan modul edukasi berbahasa daerah yang terintegrasi dengan aplikasi. Ketiga, lembaga keuangan dapat memberikan insentif pembiayaan bagi peserta yang menuntaskan program pendampingan.\n\nImplementasi rekomendasi ini memerlukan anggaran yang relatif kecil karena memanfaatkan infrastruktur penyuluhan yang sudah ada. Selain itu, indikator keberhasilan dapat diukur secara berkala melalui penurunan angka pengaduan penipuan dan peningkatan jumlah transaksi nontunai.\n\nDengan demikian, penguatan literasi digital bukan sekadar program pelatihan, melainkan investasi strategis untuk memastikan bahwa manfaat ekonomi digital dirasakan secara merata oleh seluruh lapisan masyarakat.',
    modelZh: '政策建议书：加强非正规部门从业者数字素养\n\n数字化转型已改变非正规部门从业者获取订单、收款与获得融资的方式。然而，最新调查显示，超过半数小商户尚未充分理解网络诈骗风险与个人数据保护。这一差距可能阻碍作为国家发展优先事项的普惠金融进程。\n\n基于三个省份的实地调研，存在两大根本原因。第一，现有培训项目仍流于形式，很少配备后续辅导。第二，地方政府、金融机构与平台方之间的协调尚未实现一体化推进，导致培训内容时常重叠。\n\n因此，我们提出三项政策建议。第一，地方政府须制定涵盖交易安全、财务管理与消费者权益的数字素养标准课程。第二，平台方应提供与应用程序集成的地方语言教育模块。第三，金融机构可为完成辅导项目的参与者提供融资激励。\n\n上述建议借助现有基层推广基础设施，所需财政预算相对较低。此外，可通过欺诈投诉量下降与非现金交易笔数增长定期衡量实施成效。\n\n综上所述，加强数字素养不仅是一项培训计划，更是一项战略性投资，旨在确保数字经济红利惠及社会各阶层。',
    writingTips: 'BIPA 7 政策文书须做到“问题—原因—对策—评估”闭环，建议条目化（Pertama/Kedua/Ketiga），措辞客观、可执行。',
  ),
  WritingTask(
    id: 'wr-b7-02',
    stage: 7,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '学术论文引言（Pendahuluan Artikel Ilmiah）',
    zhPrompt: '撰写一篇学术论文的引言部分（220–320 词），依次交代研究背景、已有研究的不足、本研究的目的与方法、理论与实践意义，并预告全文结构。',
    minWords: 200,
    maxWords: 340,
    minParagraphs: 5,
    outlineSteps: ['研究背景', '研究空白与问题来源', '研究目的与数据方法', '理论与实践意义', '全文结构预告'],
    usefulPhrases: [
      'Dalam dua dasawarsa terakhir, ...',
      'Meskipun demikian, kajian mengenai ... masih relatif terbatas.',
      'Studi ini bertujuan memetakan ...',
      'Secara teoretis, ...; secara praktis, ...',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '研究背景', keywords: ['pemelajar', 'meningkat', 'dasawarsa']),
      WritingCheckpoint(labelZh: '研究空白', keywords: ['terbatas', 'belum banyak', 'celah']),
      WritingCheckpoint(labelZh: '目的与方法', keywords: ['bertujuan', 'data', 'metode']),
      WritingCheckpoint(labelZh: '研究意义', keywords: ['teoretis', 'praktis']),
    ],
    modelId: 'Pemerolehan Afiks Verba Bahasa Indonesia oleh Pemelajar Berbahasa Ibu Mandarin\n\nDalam dua dasawarsa terakhir, jumlah pemelajar bahasa Indonesia dari Tiongkok terus meningkat seiring dengan menguatnya hubungan ekonomi kedua negara. Meskipun demikian, kajian mengenai kesulitan gramatikal yang khas dialami kelompok ini masih relatif terbatas. Sebagian besar penelitian sebelumnya berfokus pada pelafalan dan kosakata, sedangkan sistem afiksasi verba belum banyak diteliti secara mendalam.\n\nBahasa Mandarin merupakan bahasa isolatif yang hampir tidak mengenal perubahan bentuk kata. Sebaliknya, bahasa Indonesia mengandalkan afiks seperti meN-, di-, ber-, dan -kan untuk menandai diatesis serta peran argumen. Perbedaan tipologis tersebut diduga menjadi sumber utama kesalahan, misalnya penghilangan prefiks meN- atau penggunaan bentuk pasif yang tidak berterima.\n\nBerdasarkan celah penelitian tersebut, studi ini bertujuan memetakan pola kesalahan afiksasi verba dalam karangan pemelajar tingkat menengah dan lanjut. Data diperoleh dari dua ratus karangan yang dianalisis dengan metode analisis kesalahan dan diverifikasi oleh dua penilai independen.\n\nSecara teoretis, penelitian ini diharapkan memperkaya kajian pemerolehan bahasa kedua dalam konteks bahasa yang berbeda tipologi. Secara praktis, temuan penelitian dapat menjadi dasar penyusunan materi ajar dan umpan balik yang lebih tepat sasaran bagi pengajar BIPA.\n\nArtikel ini disusun sebagai berikut. Bagian kedua menguraikan landasan teori, bagian ketiga memaparkan metodologi, sedangkan bagian keempat membahas temuan dan implikasinya terhadap pengajaran.',
    modelZh: '汉语母语学习者印尼语动词词缀习得研究\n\n近二十年来，随着两国经贸关系日益紧密，来自中国的印尼语学习者人数持续增长。然而，针对该群体特有语法难点的研究仍相对有限。既有研究大多聚焦于语音与词汇，而对动词词缀系统的深入探讨尚不多见。\n\n汉语属于孤立语，几乎没有词形屈折变化；相比之下，印尼语依赖 meN-、di-、ber- 与 -kan 等词缀标记语态与论元角色。这一语言类型学差异被认为是主要偏误来源，例如脱落前缀 meN- 或使用不符合规范的被动结构。\n\n基于上述研究空白，本研究旨在梳理中高级学习者作文中的动词词缀偏误模式。研究语料取自两百篇作文，采用偏误分析法并由两位独立评分员交叉核验。\n\n在理论层面，本研究有望丰富不同类型学语言背景下的二语习得研究；在实践层面，研究发现可为 BIPA 教师编写教材及提供精准反馈提供依据。\n\n本文结构安排如下：第二部分阐述理论基础，第三部分介绍研究方法，第四部分讨论研究发现及其教学启示。',
    writingTips: '学术引言遵循“领域—空白—填补”结构（CARS 模型）；多用名词化与被动（diperoleh, dianalisis），避免第一人称口语。',
  ),
  WritingTask(
    id: 'wr-b7-03',
    stage: 7,
    genre: WritingGenre.report,
    register: 'formal',
    signOffKind: 'none',
    title: '合同条款草拟（Draf Pasal Perjanjian）',
    zhPrompt: '为一份翻译服务合同草拟 6 条核心条款（220–320 词）：服务范围、期限、保密、付款与违约金、不可抗力、争议解决。',
    minWords: 200,
    maxWords: 340,
    minParagraphs: 6,
    outlineSteps: ['Pasal 1 服务范围', 'Pasal 2 期限', 'Pasal 3 保密', 'Pasal 4 付款与违约金', 'Pasal 5 不可抗力', 'Pasal 6 争议解决'],
    usefulPhrases: [
      'Pihak Kedua berkewajiban ...',
      'Perjanjian ini berlaku selama ... terhitung sejak ...',
      'Para pihak dibebaskan dari tanggung jawab atas ...',
      'Setiap perselisihan ... diselesaikan secara musyawarah untuk mufakat.',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '条款结构', keywords: ['pasal']),
      WritingCheckpoint(labelZh: '权利义务', keywords: ['berkewajiban', 'wajib', 'pihak pertama', 'pihak kedua']),
      WritingCheckpoint(labelZh: '不可抗力', keywords: ['keadaan kahar']),
      WritingCheckpoint(labelZh: '争议解决', keywords: ['musyawarah', 'arbitrase', 'perselisihan']),
    ],
    modelId: 'Draf Pasal Perjanjian Layanan Penerjemahan\n\nPasal 1: Ruang Lingkup\nPihak Kedua berkewajiban menyediakan layanan penerjemahan dokumen teknis dari bahasa Mandarin ke dalam bahasa Indonesia sesuai dengan spesifikasi yang tercantum dalam Lampiran I perjanjian ini.\n\nPasal 2: Jangka Waktu\nPerjanjian ini berlaku selama dua belas bulan terhitung sejak tanggal penandatanganan dan dapat diperpanjang berdasarkan kesepakatan tertulis kedua pihak.\n\nPasal 3: Kerahasiaan\nPihak Kedua wajib menjaga kerahasiaan seluruh dokumen dan informasi yang diterima dari Pihak Pertama. Selain itu, kewajiban tersebut tetap berlaku selama tiga tahun setelah perjanjian ini berakhir.\n\nPasal 4: Pembayaran\nPihak Pertama membayar imbalan jasa paling lambat empat belas hari kerja setelah hasil terjemahan dinyatakan diterima. Apabila terjadi keterlambatan pembayaran, Pihak Pertama dikenai denda sebesar satu per mil dari nilai tagihan untuk setiap hari keterlambatan.\n\nPasal 5: Keadaan Kahar\nPara pihak dibebaskan dari tanggung jawab atas keterlambatan atau kegagalan pelaksanaan kewajiban yang disebabkan oleh keadaan kahar, antara lain bencana alam, kebakaran, atau perubahan peraturan perundang-undangan. Pihak yang mengalami keadaan kahar wajib memberitahukannya secara tertulis paling lambat tujuh hari kalender sejak kejadian tersebut.\n\nPasal 6: Penyelesaian Perselisihan\nSetiap perselisihan yang timbul dari perjanjian ini diselesaikan terlebih dahulu secara musyawarah untuk mufakat. Apabila musyawarah tidak mencapai kesepakatan dalam waktu tiga puluh hari, para pihak sepakat menyelesaikannya melalui Badan Arbitrase Nasional Indonesia.',
    modelZh: '翻译服务协议条款草案\n\n第一条：服务范围\n乙方有义务按照本协议附件一所列规格，提供技术文件从中文至印尼文的翻译服务。\n\n第二条：协议期限\n本协议自签署之日起有效期十二个月，经双方书面同意可予续签。\n\n第三条：保密条款\n乙方须对从甲方接收的所有文件及信息严格保密；且该保密义务在本协议终止后三年内依然有效。\n\n第四条：付款条款\n甲方应于译文验收合格后最迟十四个工作日内支付服务报酬。若发生逾期付款，甲方须按日承担应付账款千分之一的违约金。\n\n第五条：不可抗力\n因自然灾害、火灾或法律法规变更等不可抗力导致履行迟延或不能的，双方免除相应责任。遭遇不可抗力一方须于事件发生之日起最迟七个日历日内书面通知对方。\n\n第六条：争议解决\n因本协议引起的任何争议，应首先通过友好协商解决；若协商在三十日内未达成一致，双方同意提交印度尼西亚国家仲裁委员会裁决。',
    writingTips: '法律条款须主体明确（Pihak Pertama/Pihak Kedua）、义务词精确（berkewajiban, wajib, dikenai），时限与金额表述无歧义。',
  ),
  WritingTask(
    id: 'wr-b7-04',
    stage: 7,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '评论性随笔：人工智能与写作能力',
    zhPrompt: '撰写一篇评论性随笔（220–320 词），就“生成式人工智能是否会削弱学生的写作能力”提出有层次的立场，回应正反两方观点并给出教育对策。',
    minWords: 200,
    maxWords: 340,
    minParagraphs: 5,
    outlineSteps: ['争议引入与两种立场', '核心论点：写作即思维', '对策：重设任务与评价', '伦理与透明', '结论'],
    usefulPhrases: [
      'Kedua pandangan tersebut sama-sama mengandung kebenaran, tetapi ...',
      'Persoalan mendasar sesungguhnya bukan terletak pada ..., melainkan ...',
      'Oleh karena itu, larangan total ... bukanlah solusi yang realistis.',
      'Dengan demikian, ...',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '争议引入', keywords: ['perdebatan', 'pandangan', 'ancaman']),
      WritingCheckpoint(labelZh: '核心论点', keywords: ['proses berpikir', 'tujuan pembelajaran', 'persoalan']),
      WritingCheckpoint(labelZh: '对策建议', keywords: ['merancang', 'tugas', 'pengajar']),
      WritingCheckpoint(labelZh: '伦理与结论', keywords: ['etis', 'integritas', 'transparansi']),
    ],
    modelId: 'Kecerdasan Artifisial dan Masa Depan Keterampilan Menulis\n\nKehadiran kecerdasan artifisial generatif telah memicu perdebatan sengit di dunia pendidikan. Sebagian kalangan memandangnya sebagai ancaman terhadap kejujuran akademik, sementara kalangan lain menganggapnya sebagai alat bantu yang dapat memperluas akses belajar. Kedua pandangan tersebut sama-sama mengandung kebenaran, tetapi keduanya cenderung menyederhanakan persoalan.\n\nPersoalan mendasar sesungguhnya bukan terletak pada teknologinya, melainkan pada cara kita mendefinisikan tujuan pembelajaran menulis. Apabila menulis hanya dipahami sebagai kegiatan menghasilkan teks, mesin memang dapat melakukannya dengan cepat. Namun, menulis pada hakikatnya merupakan proses berpikir: memilah gagasan, menimbang bukti, dan menyusun argumen secara bertanggung jawab.\n\nOleh karena itu, larangan total terhadap penggunaan kecerdasan artifisial bukanlah solusi yang realistis. Lembaga pendidikan justru perlu merancang ulang tugas menulis agar menuntut refleksi pribadi, analisis data lokal, dan dokumentasi proses penyusunan. Selain itu, pengajar perlu dibekali kemampuan menilai kualitas penalaran, bukan sekadar kerapian bahasa.\n\nDi sisi lain, siswa juga harus diajak memahami batas etis pemanfaatan teknologi. Transparansi mengenai bagian tulisan yang dibantu mesin perlu dipandang sebagai bentuk integritas, bukan sebagai pengakuan kelemahan.\n\nDengan demikian, masa depan keterampilan menulis tidak ditentukan oleh kecanggihan mesin, tetapi oleh kesediaan kita memperbarui cara mengajar dan menilai. Teknologi akan terus berkembang, sedangkan kemampuan berpikir kritis tetap menjadi fondasi yang tidak tergantikan.',
    modelZh: '人工智能与写作能力的未来\n\n生成式人工智能的出现已在教育界引发激烈争论。部分学者视其为对学术诚信的威胁，而另一部分人则认为它是能够拓宽学习渠道的辅助工具。两种观点皆有其合理之处，但都容易将问题简单化。\n\n根本问题实际上不在于技术本身，而在于我们如何界定写作教学的目标。如果仅仅把写作理解为产出文本的活动，机器确实能够迅速完成；然而，写作本质上是一个思考过程：筛选观点、权衡证据并负责任地构建论证。\n\n因此，全面禁止使用人工智能并非切合实际的解决方案。教育机构反而需要重新设计写作任务，要求学生进行个人反思、本地数据分析以及撰写过程留痕；同时，教师也应具备评估论证质量的能力，而不仅停留在语言工整度上。\n\n另一方面，也必须引导学生理解技术使用的伦理边界。对机器辅助部分的透明披露，应当被视为学术诚信的体现，而非承认自身不足。\n\n由此可见，写作能力的未来并非由机器的先进程度决定，而是取决于我们是否愿意更新教学与评价方式。技术将持续演进，但批判性思维能力始终是不可替代的基石。',
    writingTips: 'C2+ 评论文需“让步—转折—立论”层层推进（memang… namun…, bukan… melainkan…），立场鲜明但不绝对化。',
  ),
  // ================= 真实语料专题扩展（4 篇：BIPA 4–7 各 +1）=================
  WritingTask(
    id: 'wr-b4-05',
    stage: 4,
    genre: WritingGenre.report,
    register: 'formal',
    title: '产业简报：园区新能源与节能改造',
    zhPrompt: '撰写一份工业园区节能改造简报（110–180 词），说明园区高耗能现状、引入屋顶光伏与能源结构优化方案，并概括预期降本减排效果。',
    minWords: 90,
    maxWords: 200,
    minParagraphs: 3,
    outlineSteps: ['背景与能耗痛点', '屋顶光伏与 bauran energi 优化措施', '预期降本与环保效益'],
    usefulPhrases: [
      'Laporan singkat ini menyampaikan ...',
      'Untuk memitigasi kenaikan biaya energi, ...',
      'Penerapan bauran energi terbarukan diharapkan ...',
      'Dengan demikian, operasional pabrik menjadi lebih efisien.',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '能耗背景', keywords: ['energi', 'biaya', 'pabrik', 'industri']),
      WritingCheckpoint(labelZh: '光伏/能源结构', keywords: ['surya', 'bauran', 'terbarukan']),
      WritingCheckpoint(labelZh: '减排/降本效益', keywords: ['efisien', 'emisi', 'memitigasi', 'menekan']),
    ],
    modelId: 'Laporan Singkat Optimalisasi Energi Kawasan Industri\n\nLaporan singkat ini menyampaikan rencana pembaruan sistem energi di kawasan industri kami. Selama setahun terakhir, beban listrik dari proses pengolahan bahan baku meningkat cukup tinggi sehingga biaya operasional pabrik terus bertambah.\n\nUntuk memitigasi kenaikan biaya tersebut, manajemen mengusulkan pemasangan panel surya atap serta penyesuaian bauran energi secara bertahap. Selain itu, tim teknis akan mengganti mesin pendingin lama dengan perangkat yang lebih hemat daya dan memantau konsumsi listrik harian melalui sensor digital.\n\nMelalui langkah tersebut, perusahaan menargetkan penurunan tagihan listrik sebesar lima belas persen dalam dua tahun ke depan. Selain menghemat anggaran, program ini juga menekan emisi karbon sehingga operasional pabrik menjadi lebih ramah lingkungan dan berkelanjutan.',
    modelZh: '工业园区能源优化简报\n\n本简报汇报我司工业园区的能源系统升级方案。过去一年来，原料加工环节的用电负荷显著攀升，导致工厂运营成本持续增加。\n\n为缓解能源成本上涨压力，管理层提议逐步安装屋顶光伏板并优化能源结构。此外，技术团队将用更节能的设备替换老旧冷却机组，并通过数字传感器监测每日用电消耗。\n\n通过上述措施，公司计划在未来两年内将电费支出降低百分之十五。除节约预算外，该项目还将减少碳排放，使工厂运营更加环保和可持续。',
    writingTips: '工业简报重数据与因果衔接（sehingga、Selain itu、Melalui langkah tersebut），注意 memitigasi 与 bauran energi 的正式用法。',
  ),
  WritingTask(
    id: 'wr-b5-05',
    stage: 5,
    genre: WritingGenre.report,
    register: 'formal',
    title: '高校研究摘要（Abstrak Penelitian）',
    zhPrompt: '撰写一篇规范的印尼语学术论文摘要（130–200 词），主题为“印尼高校跨学科教学对学生批判性思维的影响”，须包含研究目的、研究方法、主要发现与实践启示。',
    minWords: 110,
    maxWords: 220,
    minParagraphs: 3,
    outlineSteps: ['研究背景与目的', '方法与样本（调查 + 访谈）', '核心发现与教学建议'],
    usefulPhrases: [
      'Penelitian ini bertujuan untuk menganalisis ...',
      'Metode yang digunakan memadukan survei kuantitatif dan ...',
      'Hasil penelaahan data menunjukkan bahwa ...',
      'Temuan ini memberikan implikasi praktis bagi ...',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '研究目的', keywords: ['penelitian ini', 'bertujuan', 'interdisipliner']),
      WritingCheckpoint(labelZh: '研究方法', keywords: ['metode', 'survei', 'wawancara', 'sampel']),
      WritingCheckpoint(labelZh: '研究发现', keywords: ['hasil', 'menunjukkan', 'berpikir kritis', 'koheren']),
      WritingCheckpoint(labelZh: '实践启示', keywords: ['implikasi', 'kurikulum', 'perguruan tinggi']),
    ],
    modelId: 'Abstrak Penelitian: Pembelajaran Interdisipliner di Perguruan Tinggi\n\nPenelitian ini bertujuan untuk menganalisis pengaruh pembelajaran interdisipliner terhadap kemampuan berpikir kritis mahasiswa tingkat akhir di dua perguruan tinggi negeri. Latar belakang kajian ini adalah kebutuhan lulusan yang mampu memecahkan persoalan nyata lintas bidang, bukan sekadar menghafal teori di ruang kelas.\n\nMetode penelitian memadukan survei kuantitatif terhadap seratus dua puluh mahasiswa dan wawancara mendalam dengan sepuluh dosen pengampu. Penelaahan data dilakukan secara sistematis guna membandingkan kualitas argumen mahasiswa sebelum dan sesudah mengikuti proyek kolaboratif antarfakultas.\n\nHasil penelitian menunjukkan bahwa kelas interdisipliner meningkatkan kemampuan menyusun argumen yang koheren serta kepekaan terhadap konteks sosial secara signifikan. Temuan ini memberikan implikasi praktis bagi pengelola kurikulum agar memperluas mata kuliah proyek bersama serta memperkuat pendampingan metodologi riset di lingkungan kampus.',
    modelZh: '研究摘要：高校跨学科教学\n\n本研究旨在分析跨学科教学对两所公立大学高年级本科生批判性思维能力的影响。研究背景在于社会亟需能够跨领域解决实际问题的毕业生，而非仅仅停留在课堂理论背诵层面。\n\n研究方法结合了对一百二十名大学生的定量问卷调查与对十位授课教师的深度访谈。研究对数据进行了系统剖析，以对比学生在参与跨学院协作项目前后的论证质量。\n\n研究结果表明，跨学科课堂显著提升了学生构建连贯论证的能力以及对社会语境的敏锐度。该发现为课程管理者提供了实践启示：应进一步拓展联合项目课程，并加强校园内的研究方法指导。',
    writingTips: '学术摘要切忌使用第一人称 saya/kami 泛滥，多用 Penelitian ini bertujuan...、Hasil penelitian menunjukkan... 等客观主语；注意 antarfakultas 连写。',
  ),
  WritingTask(
    id: 'wr-b6-05',
    stage: 6,
    genre: WritingGenre.letter,
    register: 'formal',
    signOffKind: 'org',
    title: '外企合规备忘与政策建议函',
    zhPrompt: '以驻印尼外商投资企业合规部名义写一封正式信函（160–240 词），向园区管委会说明企业对新颁布劳工与环保细则的落实进度，并就审批数字化提出两项务实建议。',
    minWords: 140,
    maxWords: 260,
    minParagraphs: 4,
    outlineSteps: ['规范称呼 Yth. 与事由', '企业合规落实情况', '关于审批流程的两项建议', '正式致谢与落款 Hormat kami,'],
    usefulPhrases: [
      'Yth. Pengelola Kawasan Industri ...',
      'Dengan hormat,',
      'Sehubungan dengan penerapan regulasi terbaru, ...',
      'Atas perhatian dan kerja sama Bapak dan Ibu, kami mengucapkan terima kasih.',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '规范称呼与开头', keywords: ['yth.', 'dengan hormat']),
      WritingCheckpoint(labelZh: '合规落实', keywords: ['kepatuhan', 'regulasi', 'ketenagakerjaan', 'lingkungan']),
      WritingCheckpoint(labelZh: '具体建议', keywords: ['menyarankan', 'deregulasi', 'digital', 'perizinan']),
      WritingCheckpoint(labelZh: '正式落款', keywords: ['hormat kami']),
    ],
    modelId: 'Yth. Pengelola Kawasan Industri Nusantara\nJalan Jenderal Sudirman Nomor 45, Jakarta\n\nDengan hormat,\n\nSehubungan dengan penerapan regulasi ketenagakerjaan dan standar pengelolaan lingkungan terbaru tahun ini, kami menyampaikan laporan ringkas mengenai kepatuhan operasional perusahaan kami. Seluruh kontrak kerja karyawan telah disesuaikan dengan ketentuan upah minimum serta jaminan sosial nasional yang berlaku.\n\nSelain itu, tim keselamatan kerja telah menyelesaikan audit berkala terhadap instalasi pengolahan limbah cair agar mutu buangan selalu berada di bawah ambang batas baku. Langkah ini kami jalankan secara konsisten demi menjaga kepastian hukum dan hubungan harmonis dengan masyarakat sekitar.\n\nUntuk semakin memperbaiki iklim usaha, kami menyarankan dua langkah lanjutan. Pertama, pelaporan dokumen perizinan berkala sebaiknya diintegrasikan sepenuhnya pada satu portal digital agar menghindari duplikasi data. Kedua, sosialisasi teknis setiap pembaruan aturan perlu diadakan paling lambat tiga puluh hari sebelum masa berlaku dimulai.\n\nAtas perhatian dan kerja sama Bapak dan Ibu, kami mengucapkan terima kasih.\n\nHormat kami,\nDivisi Kepatuhan PT Mitra Industri Nusantara',
    modelZh: '致努山达拉工业园区管委会\n雅加达苏迪曼将军大道 45 号\n\n敬启者：\n\n鉴于今年最新施行的劳动法规及环境管理标准，特此呈报我司运营合规进展简报。全体员工劳动合同均已依照现行最低工资标准及国家社会保障规定完成修订。\n\n此外，安全生产团队已完成对污水处理设施的定期审计，确保排放指标始终低于法定限值。我们一贯落实上述措施，以维护法律确定性并保持与周边社区的和谐关系。\n\n为进一步优化营商环境，我们谨提两点建议：第一，定期许可申报文件宜全面整合至统一数字门户，避免重复填报；第二，每次法规更新的技术宣讲最好在生效前至少三十日举行。\n\n谨致谢忱，感谢各位领导的关注与协作。\n\n此致敬礼，\n努山达拉工业伙伴有限公司合规部',
    writingTips: '正式公函严守 Badan Bahasa 规范：只写 Yth.（不写 Kepada Yth.）、地址写全称 Jalan、Dengan hormat, 与 Hormat kami, 末尾必带逗号、收尾用 Bapak dan Ibu 替代 -nya。',
  ),
  WritingTask(
    id: 'wr-b7-05',
    stage: 7,
    genre: WritingGenre.essay,
    register: 'formal',
    title: '公共治理评述：战略规划与行政效率',
    zhPrompt: '撰写一篇高阶政策评述（200–310 词），分析印尼中央与地方政府在制定战略规划（renstra）和推进公共服务数字化时面临的效率瓶颈，并提出兼顾透明度与可操作性的改革路径。',
    minWords: 180,
    maxWords: 330,
    minParagraphs: 4,
    outlineSteps: ['提出公共治理中的规划与效率难题', '剖析低效与部门割裂的根源', '提出数据互通与透明问责方案', '总结制度文化并重'],
    usefulPhrases: [
      'Tata kelola pemerintahan yang efektif menuntut ...',
      'Akar persoalan inefisiensi sering kali terletak pada ...',
      'Oleh karena itu, penyelarasan rencana strategis ...',
      'Pada akhirnya, reformasi birokrasi ...',
    ],
    checkpoints: [
      WritingCheckpoint(labelZh: '规划与治理背景', keywords: ['tata kelola', 'rencana strategis', 'kebijakan']),
      WritingCheckpoint(labelZh: '效率瓶颈剖析', keywords: ['inefisiensi', 'tumpang tindih', 'koordinasi']),
      WritingCheckpoint(labelZh: '透明与数字化对策', keywords: ['transparansi', 'akuntabilitas', 'digital']),
      WritingCheckpoint(labelZh: '结论升华', keywords: ['reformasi', 'birokrasi', 'integritas']),
    ],
    modelId: 'Menyelaraskan Rencana Strategis dan Efisiensi Pelayanan Publik\n\nTata kelola pemerintahan yang efektif menuntut kesesuaian antara visi jangka panjang dan eksekusi anggaran di lapangan. Meskipun setiap instansi telah menyusun rencana strategis lima tahunan, hasil di berbagai daerah menunjukkan bahwa program pembangunan masih kerap berjalan terpisah sehingga manfaatnya belum dirasakan secara merata oleh warga.\n\nAkar persoalan inefisiensi tersebut sering kali terletak pada lemahnya koordinasi antarsektor serta minimnya standar evaluasi berbasis data. Ketika dua lembaga menjalankan kegiatan serupa tanpa berbagi basis informasi, anggaran negara terserap oleh biaya administratif yang tumpang tindih, sedangkan layanan inti seperti kesehatan dan pendidikan dasar justru kekurangan dukungan.\n\nOleh karena itu, reformasi birokrasi perlu menitikberatkan integrasi data publik dan keterbukaan pelaporan kinerja. Melalui sistem pengadaan elektronik serta dasbor anggaran yang mudah diaudit, masyarakat maupun lembaga pengawas independen dapat menilai capaian setiap program secara objektif. Langkah ini secara langsung memperkuat transparansi sekaligus menumbuhkan budaya akuntabilitas di kalangan aparatur negara.\n\nPada akhirnya, kecanggihan perangkat digital tidak akan otomatis menyelesaikan persoalan tata kelola tanpa komitmen integritas para pengambil keputusan. Penyelarasan rencana strategis yang realistis, pengawasan yang konsisten, dan keberpihakan pada kepentingan publik merupakan fondasi utama bagi pemerintahan yang bersih serta berdaya saing.',
    modelZh: '统筹战略规划与公共服务效率\n\n高效的政府治理要求长期愿景与基层预算执行高度一致。尽管各机构均已编制五年战略规划，但多地实践表明，发展项目仍常各自为政，导致民众尚未均衡享受到政策红利。\n\n上述低效问题的根源，往往在于跨部门协调薄弱以及缺乏基于数据的评估标准。当两个机构在不共享信息库的情况下推进相似项目时，国家财政便被重叠的行政成本消耗，而基础医疗与基础教育等核心服务反而缺乏足够支撑。\n\n因此，行政体制改革应着力推动公共数据整合与绩效报告公开。依托电子采购系统和便于审计的预算看板，公众及独立监督机构能够客观评估各项计划的成效，从而直接提升透明度并在公务员队伍中培育问责文化。\n\n归根结底，再先进的数字工具若缺乏决策者的诚信担当，也无法自动破解治理难题。务实的战略规划衔接、持续有效的监督机制以及立足公共利益的价值取向，才是建设廉洁高效政府的根本基石。',
    writingTips: 'C2 政策评述强调用词准确（antarsektor 连写、fondasi 规范拼写、sedangkan 前加逗号）与结构平衡，每段有明确主题句和过渡连接词。',
  ),
];

class WritingNormIssue {
  final String category; // 'Tata Naskah' | 'Kalimat Efektif' | 'EYD V'
  final String rule;
  final String matched;
  final String suggestion;
  final String explanation;
  final String severity; // 'error' | 'warn'

  const WritingNormIssue({
    required this.category,
    required this.rule,
    required this.matched,
    required this.suggestion,
    required this.explanation,
    this.severity = 'error',
  });
}

/// Badan Bahasa 公文规范 + Kalimat Efektif（有效句冗余/欧化句式）离线诊断引擎。
List<WritingNormIssue> runWritingNormDiagnostics(
  String text, {
  WritingGenre? genre,
  String register = 'formal',
  String signOffKind = 'none',
}) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const [];
  final issues = <WritingNormIssue>[];
  final seen = <String>{};

  void add(
    String category,
    String rule,
    String matched,
    String suggestion,
    String explanation, {
    String severity = 'error',
  }) {
    final key = '$rule|$matched';
    if (seen.add(key)) {
      issues.add(WritingNormIssue(
        category: category,
        rule: rule,
        matched: matched,
        suggestion: suggestion,
        explanation: explanation,
        severity: severity,
      ));
    }
  }

  final isFormal = register == 'formal';
  final isLetterOrEmail =
      genre == WritingGenre.letter || genre == WritingGenre.email;

  // 1. Kepada Yth. 语义重叠
  final kepadaYth = RegExp(r'\bkepada\s+yth\.?', caseSensitive: false);
  for (final m in kepadaYth.allMatches(trimmed)) {
    add(
      'Tata Naskah',
      '称呼冗余 Kepada Yth.',
      m.group(0)!,
      'Yth.',
      'Badan Bahasa 规范规定 kepada 与 Yth. 语义重叠，只需写“Yth.”。',
    );
  }

  // 2. Yth 漏句点
  final ythNoDot = RegExp(r'\byth(?!\.)\b', caseSensitive: false);
  for (final m in ythNoDot.allMatches(trimmed)) {
    add(
      'Tata Naskah',
      '缩写句点缺失 Yth.',
      m.group(0)!,
      'Yth.',
      '敬称缩写 Yth. 末尾必须保留句点。',
    );
  }

  // 3. 正式信函地址 Jalan 不可缩写为 Jl. / Jln.
  if (isFormal || isLetterOrEmail) {
    final jlRe = RegExp(r'\b(jl|jln)\.?\s+[A-ZÀ-Ÿ]', caseSensitive: false);
    for (final m in jlRe.allMatches(trimmed)) {
      add(
        'Tata Naskah',
        '公文地址道路全称',
        m.group(0)!,
        m.group(0)!.replaceFirst(RegExp(r'^(jl|jln)\.?', caseSensitive: false), 'Jalan'),
        '正式公文/信函中，“Jalan”应写全称，避免缩写为 Jl. 或 Jln.。',
      );
    }
  }

  // 4. Dengan hormat / Hormat saya / Hormat kami 行尾漏逗号（独占行或行首接正文）
  for (final lineRaw in trimmed.split('\n')) {
    final line = lineRaw.trim();
    if (RegExp(r'^(dengan hormat|hormat saya|hormat kami)$',
            caseSensitive: false)
        .hasMatch(line)) {
      add(
        'Tata Naskah',
        '敬语行尾逗号',
        line,
        '$line,',
        'Badan Bahasa 规范要求 Dengan hormat, / Hormat saya, / Hormat kami, 末尾须加逗号。',
      );
    } else {
      final inlineMatch =
          RegExp(r'^(dengan hormat)\s+[a-zA-Z]', caseSensitive: false)
              .firstMatch(line);
      if (inlineMatch != null) {
        final matchedPhrase = inlineMatch.group(1)!;
        add(
          'Tata Naskah',
          '敬语行尾逗号',
          matchedPhrase,
          '$matchedPhrase,',
          'Badan Bahasa 规范要求 Dengan hormat, 后须加逗号（并建议另起段落书写正文）。',
        );
      }
    }
  }

  // 5. 正式文体中 *atas perhatiannya 误用
  if (isFormal || isLetterOrEmail) {
    final perh = RegExp(r'\batas\s+perhatiannya\b', caseSensitive: false);
    for (final m in perh.allMatches(trimmed)) {
      add(
        'Tata Naskah',
        '正式称谓替换 -nya',
        m.group(0)!,
        'atas perhatian Bapak/Ibu',
        '正式信函用 -nya 指代收信人略显生硬，建议改为 atas perhatian Bapak/Ibu。',
        severity: 'warn',
      );
    }
  }

  // 6. 个人与机构落款混用
  if (signOffKind == 'personal' &&
      RegExp(r'\bhormat\s+kami\b', caseSensitive: false).hasMatch(trimmed)) {
    add(
      'Tata Naskah',
      '个人信函落款',
      'Hormat kami',
      'Hormat saya,',
      '以个人名义致信（请假/求职/个人投诉）应使用 Hormat saya,，而非机构落款 Hormat kami,。',
    );
  } else if (signOffKind == 'org' &&
      RegExp(r'\bhormat\s+saya\b', caseSensitive: false).hasMatch(trimmed)) {
    add(
      'Tata Naskah',
      '机构公文落款',
      'Hormat saya',
      'Hormat kami,',
      '代表公司或机构发函应使用 Hormat kami,，而非个人落款 Hormat saya,。',
    );
  }

  // 7. Kalimat Efektif 冗余叠用（Pleonasm）
  final pleonasms = <({RegExp re, String rule, String sug, String exp})>[
    (
      re: RegExp(r'\bsangat\s+[a-zà-ÿ-]+\s+sekali\b', caseSensitive: false),
      rule: '程度副词冗余',
      sug: '只保留 sangat 或 sekali 其一',
      exp: 'Kalimat Efektif 禁止 sangat ... sekali 双重程度叠加。',
    ),
    (
      re: RegExp(r'\bagar\s+supaya\b', caseSensitive: false),
      rule: '目的连词冗余',
      sug: '只保留 agar 或 supaya',
      exp: 'agar 与 supaya 同义，连用构成语义重复。',
    ),
    (
      re: RegExp(r'\bdemi\s+untuk\b', caseSensitive: false),
      rule: '目的介词冗余',
      sug: '只保留 demi 或 untuk',
      exp: 'demi 与 untuk 同义，应删去其一。',
    ),
    (
      re: RegExp(r'\badalah\s+merupakan\b', caseSensitive: false),
      rule: '系词冗余',
      sug: '只保留 adalah 或 merupakan',
      exp: 'adalah 与 merupakan 均为判断词，不可连用。',
    ),
    (
      re: RegExp(r'\bsejak\s+dari\b', caseSensitive: false),
      rule: '时间介词冗余',
      sug: '只保留 sejak',
      exp: 'sejak 已包含“从……起”之意，不再接 dari。',
    ),
    (
      re: RegExp(r'\bpara\s+([a-z]+)-\1\b', caseSensitive: false),
      rule: '复数重叠冗余',
      sug: 'para + 单数词，或直接用重叠词',
      exp: 'para 已表复数，不可再接重叠复数（如 *para bapak-bapak）。',
    ),
    (
      re: RegExp(r'\bpara\s+hadirin\s+sekalian\b', caseSensitive: false),
      rule: '集合名词冗余',
      sug: 'Hadirin yang terhormat / Bapak dan Ibu',
      exp: 'hadirin 本身即复数“各位来宾”，再加 para 与 sekalian 属于三重叠加。',
    ),
    (
      re: RegExp(r'\bhanya\s+.{1,25}\s+saja\b', caseSensitive: false),
      rule: '限定副词冗余',
      sug: '只保留 hanya 或 saja 其一',
      exp: 'hanya ... saja 在正式有效句中属于语义重复。',
    ),
  ];

  for (final p in pleonasms) {
    for (final m in p.re.allMatches(trimmed)) {
      add('Kalimat Efektif', p.rule, m.group(0)!, p.sug, p.exp);
    }
  }

  // 8. 欧化关系从句直译（tempat di mana / hal yang mana）
  if (isFormal) {
    final calqueRe = RegExp(
      r'\b(tempat\s+di\s+mana|hal\s+yang\s+mana|alasan\s+mengapa)\b',
      caseSensitive: false,
    );
    for (final m in calqueRe.allMatches(trimmed)) {
      add(
        'Kalimat Efektif',
        '欧化关系词直译',
        m.group(0)!,
        '改用 tempat ... / hal yang ... / alasan ...',
        '受英语 where/which 影响；印尼语正式有效句直接用 tempat / hal yang 衔接。',
        severity: 'warn',
      );
    }
  }

  // 9. 句首大小写与句末标点检查
  if (RegExp(r'^[a-zà-ÿ]').hasMatch(trimmed)) {
    add(
      'EYD V',
      '首句首字母大写',
      trimmed.split(RegExp(r'\s+')).first,
      '首字母改为大写',
      'EYD V 规定正文首句首字母必须大写。',
      severity: 'warn',
    );
  }
  if (signOffKind == 'none' &&
      trimmed.length > 20 &&
      !RegExp(r'[.?!…"\x27)]$').hasMatch(trimmed.split('\n').last.trim())) {
    // Only flag missing terminal punctuation on prose (not signature lines)
    add(
      'EYD V',
      '句末标点完整性',
      '(结尾)',
      '补全句号 . / 问号 ? / 感叹号 !',
      '规范书面语段落结尾须有完整标点（信函署名行除外）。',
      severity: 'warn',
    );
  }

  return issues;
}

const Set<String> _kDiscourseConnectors = {
  'selain itu',
  'oleh karena itu',
  'oleh sebab itu',
  'dengan demikian',
  'namun',
  'tetapi',
  'meskipun',
  'walaupun',
  'sehingga',
  'kemudian',
  'setelah itu',
  'pertama',
  'kedua',
  'ketiga',
  'sebaliknya',
  'sementara itu',
  'sehubungan dengan',
  'sebagai',
  'berdasarkan',
  'terkait',
  'alih-alih',
  'apabila',
  'mengingat',
};

const Set<String> _kWritingCasualMarkers = {
  'gak',
  'nggak',
  'enggak',
  'udah',
  'aja',
  'banget',
  'makasih',
  'gue',
  'gua',
  'lu',
  'lo',
  'dong',
  'sih',
  'bikin',
  'kayaknya',
  'gimana',
  'nyampe',
};

const Set<String> _kEnglishFunctionWords = {
  'the', 'and', 'is', 'are', 'was', 'were', 'of', 'to', 'for', 'with',
  'this', 'that', 'these', 'those', 'we', 'you', 'they', 'my', 'your',
  'our', 'their', 'have', 'has', 'had', 'will', 'would', 'should', 'could',
  'please', 'thank', 'thanks', 'sorry', 'hello', 'because', 'however',
  'therefore', 'actually', 'very', 'want', 'need', 'from', 'live', 'study',
  'meeting', 'project', 'report', 'company', 'manager', 'deadline', 'busy',
  'not', 'but', 'be',
};

const Set<String> _kIdGrammarWords = {
  'saya', 'aku', 'kami', 'kita', 'anda', 'kamu', 'dia', 'mereka', 'beliau',
  'bapak', 'ibu', 'ini', 'itu', 'yang', 'dan', 'atau', 'tetapi', 'namun',
  'karena', 'sebab', 'agar', 'supaya', 'untuk', 'dengan', 'di', 'ke', 'dari',
  'pada', 'dalam', 'oleh', 'tentang', 'terhadap', 'sebagai', 'jika', 'apabila',
  'bila', 'meskipun', 'walaupun', 'sehingga', 'maka', 'adalah', 'ialah',
  'merupakan', 'akan', 'telah', 'sudah', 'sedang', 'masih', 'belum', 'tidak',
  'bukan', 'jangan', 'harus', 'wajib', 'perlu', 'dapat', 'bisa', 'ingin',
  'mau', 'harap', 'mohon', 'hormat', 'terima', 'kasih', 'yth',
};

const Set<String> _kIdCoreVocab = {
  ..._kIdGrammarWords,
  'selamat', 'pagi', 'siang', 'sore', 'malam', 'halo', 'nama', 'asal',
  'berasal', 'tinggal', 'kota', 'negara', 'rumah', 'kantor', 'kerja',
  'bekerja', 'belajar', 'bahasa', 'indonesia', 'tiongkok', 'jakarta',
  'perusahaan', 'bagus', 'baik', 'besar', 'kecil', 'baru', 'lama', 'banyak',
  'sedikit', 'semua', 'seluruh', 'setiap', 'hari', 'minggu', 'bulan',
  'tahun', 'jam', 'waktu', 'tanggal', 'besok', 'kemarin', 'sekarang',
  'saat', 'nanti', 'lagi', 'juga', 'hanya', 'saja', 'sangat', 'lebih',
  'paling', 'kurang', 'cukup', 'sama', 'lain', 'antara', 'atas', 'bawah',
  'depan', 'belakang', 'luar', 'surat', 'email', 'rapat', 'jadwal', 'izin',
  'cuti', 'tugas', 'data', 'hasil', 'masalah', 'solusi', 'tujuan', 'rencana',
  'program', 'sistem', 'proses', 'pasal', 'pihak', 'pertama', 'kedua',
  'ketiga', 'hukum', 'peraturan', 'kebijakan', 'penelitian', 'studi',
  'kajian', 'siswa', 'mahasiswa', 'dosen', 'guru', 'orang', 'teman',
  'keluarga', 'anak', 'uang', 'harga', 'biaya', 'pasar', 'jalan', 'nomor',
  'hal', 'lampiran', 'salam', 'wassalam', 'wasalam', 'ucapkan', 'sampaikan',
  'ajukan', 'kirim', 'buat', 'ambil', 'lihat', 'baca', 'tulis', 'tahu',
  'punya', 'ada', 'jadi', 'datang', 'pergi', 'pulang', 'makan', 'minum',
  'tidur', 'beli', 'jual', 'bayar', 'pakai', 'guna', 'cara', 'halnya',
};

const Set<String> _kNonAffixRoots = {
  'mereka', 'menteri', 'mentega', 'metode', 'mengapa', 'dinding', 'dimana',
  'berita', 'terima', 'tersebut', 'periode', 'pesawat', 'persen', 'peluang',
};

class WritingEvalReport {
  final int contentScore;
  final int cohesionScore;
  final int mechanicsScore;
  final int grammarScore;
  final int registerLexisScore;
  final int totalScore;
  final String band;
  final bool isFreeMode;
  final int wordCount;
  final int paragraphCount;
  final int sentenceCount;
  final List<String> hitCheckpoints;
  final List<String> missedCheckpoints;
  final List<String> connectorHits;
  final List<String> casualHits;
  final List<EydIssue> eydIssues;
  final List<WritingNormIssue> normIssues;
  final List<String> integrityFlags;
  final List<String> summaryTips;

  const WritingEvalReport({
    required this.contentScore,
    required this.cohesionScore,
    required this.mechanicsScore,
    required this.grammarScore,
    required this.registerLexisScore,
    required this.totalScore,
    required this.band,
    this.isFreeMode = false,
    required this.wordCount,
    required this.paragraphCount,
    required this.sentenceCount,
    required this.hitCheckpoints,
    required this.missedCheckpoints,
    required this.connectorHits,
    required this.casualHits,
    required this.eydIssues,
    required this.normIssues,
    required this.integrityFlags,
    required this.summaryTips,
  });
}

/// 练习参考档位（自定义六档，不对应任何官方考试等级）。
String writingBandForScore(int score) {
  if (score >= 90) return 'A · 优秀';
  if (score >= 80) return 'B · 良好';
  if (score >= 70) return 'C · 中等';
  if (score >= 60) return 'D · 合格';
  if (score >= 45) return 'E · 待提高';
  return 'F · 基础不足';
}

/// 五维离线写作评估（权重参照 Jacobs ESL Composition Profile 并按 BIPA 级别调整）。
WritingEvalReport evaluateWritingOffline(
  String userText, {
  WritingTask? task,
  WritingGenre? freeGenre,
  String freeRegister = 'formal',
  String freeSignOffKind = 'none',
  bool checkModelCopy = true,
}) {
  final trimmed = userText.trim();
  final isFreeMode = task == null;
  final genre = task?.genre ?? freeGenre ?? WritingGenre.email;
  final register = task?.register ?? freeRegister;
  final signOffKind = task?.signOffKind ?? freeSignOffKind;
  final stage = (task?.stage ?? 4).clamp(1, 7);

  if (trimmed.isEmpty) {
    return WritingEvalReport(
      contentScore: 0,
      cohesionScore: 0,
      mechanicsScore: 0,
      grammarScore: 0,
      registerLexisScore: 0,
      totalScore: 0,
      band: writingBandForScore(0),
      isFreeMode: isFreeMode,
      wordCount: 0,
      paragraphCount: 0,
      sentenceCount: 0,
      hitCheckpoints: const [],
      missedCheckpoints: [
        for (final c in (task?.checkpoints ?? const <WritingCheckpoint>[]))
          c.labelZh,
      ],
      connectorHits: const [],
      casualHits: const [],
      eydIssues: const [],
      normIssues: const [],
      integrityFlags: const [],
      summaryTips: const ['请先撰写或粘贴印尼语正文，再运行五维评估。'],
    );
  }

  final words = trimmed
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9à-ÿ\s-]'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final wc = words.length;
  final paragraphs = trimmed
      .split(RegExp(r'\n\s*\n+'))
      .where((p) => p.trim().isNotEmpty)
      .toList();
  final paraCount = math.max(1, paragraphs.length);
  final sentences = trimmed
      .split(RegExp(r'[.?!]+'))
      .map((s) => s.trim())
      .where((s) => s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length >= 2)
      .toList();
  final sentCount = math.max(1, sentences.length);
  final lower = trimmed.toLowerCase();

  // 1. 内容与要点完成度 (30%)
  final hits = <String>[];
  final misses = <String>[];
  if (task != null && task.checkpoints.isNotEmpty) {
    for (final cp in task.checkpoints) {
      final ok = cp.keywords.any((kw) => lower.contains(kw.toLowerCase()));
      if (ok) {
        hits.add(cp.labelZh);
      } else {
        misses.add(cp.labelZh);
      }
    }
  }
  final minW = task?.minWords ?? 60;
  final maxW = task?.maxWords ?? 320;
  double lenRatio;
  if (wc >= minW && wc <= maxW) {
    lenRatio = 1.0;
  } else if (wc < minW) {
    lenRatio = (wc / math.max(1, minW)).clamp(0.0, 1.0);
  } else {
    final over = (wc - maxW) / math.max(20, maxW);
    lenRatio = (1.0 - over * 0.4).clamp(0.65, 1.0);
  }
  final cpRatio = (task != null && task.checkpoints.isNotEmpty)
      ? hits.length / task.checkpoints.length
      : (wc >= 35 ? 0.9 : wc / 35.0);
  var contentScore =
      ((cpRatio * 0.65 + lenRatio * 0.35) * 100.0).round().clamp(0, 100);

  // 2. 结构与逻辑衔接 (20%，按 BIPA 级别区分)
  final connHits = <String>[
    for (final c in _kDiscourseConnectors)
      if (RegExp('\\b${RegExp.escape(c)}\\b').hasMatch(lower)) c,
  ];
  final targetPara = task?.minParagraphs ?? (wc >= 90 ? 3 : 2);
  final paraScore = (paraCount / math.max(1, targetPara)).clamp(0.0, 1.0) * 55.0;
  final targetConns = stage <= 1 ? 0 : (stage == 2 ? 1 : (stage == 3 ? 2 : 3));
  final connPart = targetConns == 0
      ? 35.0
      : (connHits.length / targetConns).clamp(0.0, 1.0) * 35.0;
  final paraBonus = (targetPara <= 1 || paraCount > 1) ? 10.0 : 0.0;
  var cohesionScore = ((paraScore + connPart + paraBonus) * (0.4 + 0.6 * lenRatio))
      .round()
      .clamp(0, 100);

  // 3. EYD V 与公文规范 (15%)
  final eydIssues = runEydVDiagnostics(trimmed);
  final normIssues = runWritingNormDiagnostics(
    trimmed,
    genre: genre,
    register: register,
    signOffKind: signOffKind,
  );
  var mech = 100.0;
  mech -= eydIssues.length * 10.0;
  for (final n in normIssues) {
    mech -= (n.severity == 'error' ? 12.0 : 5.0);
  }

  // 4. 句法复杂度（参考，15%，按 BIPA 级别区分）
  final avgSentLen = wc / sentCount;
  final double sentLo;
  final double sentHi;
  if (stage <= 2) {
    sentLo = 5.0;
    sentHi = 16.0;
  } else if (stage <= 4) {
    sentLo = 8.0;
    sentHi = 24.0;
  } else {
    sentLo = 11.0;
    sentHi = 32.0;
  }
  double sentLenScore;
  if (avgSentLen >= sentLo && avgSentLen <= sentHi) {
    sentLenScore = 60.0;
  } else if (avgSentLen < sentLo) {
    sentLenScore = (avgSentLen / sentLo) * 55.0;
  } else {
    sentLenScore = (60.0 - (avgSentLen - sentHi) * 1.5).clamp(25.0, 60.0);
  }
  final affixWords = words.where((w) {
    if (w.length < 6 || _kNonAffixRoots.contains(w)) return false;
    return w.startsWith('me') ||
        w.startsWith('di') ||
        w.startsWith('ber') ||
        w.startsWith('ter') ||
        w.startsWith('pe') ||
        w.startsWith('ke') && w.endsWith('an');
  }).length;
  final affixRatio = wc == 0 ? 0.0 : affixWords / wc;
  const affixTargets = [0.06, 0.09, 0.13, 0.16, 0.19, 0.21, 0.22];
  final affixTarget = affixTargets[stage - 1];
  final affixScore = (affixRatio / affixTarget).clamp(0.0, 1.0) * 40.0;
  final grammarScore = (sentLenScore + affixScore).round().clamp(0, 100);

  // 5. 词汇多样性与语域得体性 (20%，按 BIPA 级别区分)
  final uniqueCount = words.toSet().length;
  final rootTtr = wc == 0 ? 0.0 : uniqueCount / math.sqrt(wc);
  final ttrTarget = stage <= 2 ? 4.5 : (stage <= 4 ? 5.5 : 6.2);
  var regScore = (rootTtr / ttrTarget).clamp(0.25, 1.0) * 100.0;
  final casualHits = <String>[
    if (register != 'informal')
      for (final w in words.toSet())
        if (_kWritingCasualMarkers.contains(w)) w,
  ];
  regScore -= casualHits.length * 15.0;
  if (wc < 12) regScore = math.min(regScore, 45.0);

  // 反刷分检测
  final flags = <String>[];
  final caps = <int>[];
  final extraTips = <String>[];

  // (c) cjk_mixed
  final cjkCount = RegExp(r'[\u3400-\u9fff]').allMatches(trimmed).length;
  final latinCount = RegExp(r'[A-Za-z]').allMatches(trimmed).length;
  if (cjkCount > 0) {
    flags.add('cjk_mixed');
    mech -= math.min(40, cjkCount * 2);
    extraTips.add('正文混入中文字符，请全部使用印尼语书写。');
    if (cjkCount / math.max(1, cjkCount + latinCount) >= 0.2) {
      caps.add(30);
    }
  }

  // (d) english_mixed
  final enHits = words.where(_kEnglishFunctionWords.contains).length;
  if (wc >= 8 && enHits / wc >= 0.08) {
    flags.add('english_mixed');
    regScore = math.max(0.0, regScore - 30.0);
    caps.add(60);
    extraTips.add('检测到英语混写，请改用规范印尼语表达。');
  }

  // (e) non_indonesian (乱码或非印尼语拦截)
  if (wc >= 10) {
    final idRecognized = words.where((w) {
      if (_kEnglishFunctionWords.contains(w)) return false;
      if (_kIdCoreVocab.contains(w)) return true;
      if (w.length >= 6 &&
          RegExp(r'[aeiou]').hasMatch(w) &&
          (w.startsWith('me') ||
              w.startsWith('di') ||
              w.startsWith('ber') ||
              w.startsWith('ter') ||
              w.startsWith('pe') ||
              w.startsWith('ke'))) {
        return true;
      }
      return false;
    }).length;
    if (idRecognized / wc < 0.15) {
      flags.add('non_indonesian');
      contentScore = math.min(contentScore, 25);
      cohesionScore = math.min(cohesionScore, 25);
      regScore = math.min(regScore, 25.0);
      caps.add(25);
      extraTips.add('正文有效印尼语词汇比例极低，请用规范印尼语完整作答。');
    }
  }

  // (a) keyword_stuffing
  const stopWords = {
    'saya', 'kami', 'kita', 'anda', 'yang', 'dari', 'untuk',
    'pada', 'akan', 'atau', 'tidak', 'bisa', 'juga',
  };
  final hasTerminalPunct = RegExp(r'[.?!]').hasMatch(trimmed);
  final wordFreq = <String, int>{};
  for (final w in words) {
    if (w.length >= 4 && !stopWords.contains(w)) {
      wordFreq[w] = (wordFreq[w] ?? 0) + 1;
    }
  }
  final hasRepeatedLongWord =
      wc >= 15 && wordFreq.values.any((c) => c / wc > 0.12);
  final hasCompleteSentence = RegExp(r'[^.?!]+[.?!]')
      .allMatches(trimmed)
      .any((m) => m
              .group(0)!
              .trim()
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .length >=
          4);
  final gramHits = words.where(_kIdGrammarWords.contains).length;
  final lacksGrammarStructure = wc >= 12 &&
      !flags.contains('non_indonesian') &&
      !flags.contains('english_mixed') &&
      (gramHits < 2 || gramHits / wc < 0.08);
  if ((wc >= 8 && !hasTerminalPunct) ||
      hasRepeatedLongWord ||
      (wc >= 8 && !hasCompleteSentence) ||
      lacksGrammarStructure) {
    flags.add('keyword_stuffing');
    contentScore = math.min(contentScore, 40);
    cohesionScore = math.min(cohesionScore, 40);
    caps.add(45);
    extraTips.add('检测到关键词堆砌或缺少完整句子，请写成连贯的句子与段落。');
  }

  // (b) model_copy & model_near_copy
  if (checkModelCopy && task != null && wc >= 10) {
    final sim = chrfPlusPlus(trimmed, task.modelId);
    if (sim >= 85) {
      flags.add('model_copy');
      caps.add(40);
      extraTips.add('与参考范文高度雷同，请用自己的语言重写后再评估。');
    } else if (sim >= 72) {
      flags.add('model_near_copy');
      caps.add(65);
      extraTips.add('与参考范文相似度较高，建议脱离范文独立组织句式与细节。');
    }
  }

  final mechanicsScore = mech.round().clamp(0, 100);
  final registerLexisScore = regScore.round().clamp(0, 100);

  var totalScore = (isFreeMode
          ? (cohesionScore * 0.25 +
              registerLexisScore * 0.30 +
              grammarScore * 0.20 +
              mechanicsScore * 0.25)
          : (contentScore * 0.30 +
              cohesionScore * 0.20 +
              registerLexisScore * 0.20 +
              grammarScore * 0.15 +
              mechanicsScore * 0.15))
      .round()
      .clamp(0, 100);
  for (final cap in caps) {
    totalScore = math.min(totalScore, cap);
  }
  totalScore = totalScore.clamp(0, 100);

  final tips = <String>[...extraTips];
  if (wc < minW) {
    tips.add('字数偏少（当前 $wc 词，建议 $minW–$maxW 词），可补充细节与理由。');
  }
  if (misses.isNotEmpty) {
    tips.add('建议补全必含要点：${misses.join("、")}。');
  }
  if (paraCount < targetPara) {
    tips.add('建议按结构空行分段（至少 $targetPara 段），层次更清晰。');
  }
  if (targetConns > 0 && connHits.length < targetConns && wc >= 25) {
    tips.add('可适当加入衔接词（如 Selain itu, Oleh karena itu, Namun）增强逻辑。');
  }
  if (casualHits.isNotEmpty) {
    tips.add('正式文本中检测到口语词（${casualHits.join("、")}），请替换为标准书面词。');
  }
  if (normIssues.isNotEmpty || eydIssues.isNotEmpty) {
    tips.add('发现 ${normIssues.length + eydIssues.length} 处规范问题，请参考下方逐条修正建议。');
  }
  if (tips.isEmpty) {
    tips.add('整体结构严谨、规范度高，已达到当前阶段优秀水准！');
  }

  return WritingEvalReport(
    contentScore: contentScore,
    cohesionScore: cohesionScore,
    mechanicsScore: mechanicsScore,
    grammarScore: grammarScore,
    registerLexisScore: registerLexisScore,
    totalScore: totalScore,
    band: writingBandForScore(totalScore),
    isFreeMode: isFreeMode,
    wordCount: wc,
    paragraphCount: paraCount,
    sentenceCount: sentCount,
    hitCheckpoints: hits,
    missedCheckpoints: misses,
    connectorHits: connHits,
    casualHits: casualHits,
    eydIssues: eydIssues,
    normIssues: normIssues,
    integrityFlags: flags,
    summaryTips: tips,
  );
}

class AiWritingEval {
  final int content;
  final int cohesion;
  final int mechanics;
  final int grammar;
  final int registerLexis;
  final int totalScore;
  final List<String> notes;
  final String improvedText;

  const AiWritingEval({
    required this.content,
    required this.cohesion,
    required this.mechanics,
    required this.grammar,
    required this.registerLexis,
    required this.totalScore,
    required this.notes,
    required this.improvedText,
  });
}

String buildWritingAiPrompt(
  WritingTask? task,
  String userText, {
  String genreLabel = '正式商务应用文',
  WritingEvalReport? offlineReport,
  String learnerWeakSpots = '',
  String referenceContext = '',
}) {
  final taskDesc = task == null
      ? '文体要求：$genreLabel（严格遵守 Badan Bahasa 公文规范与 EYD V）'
      : '题目：${task.title}（BIPA ${task.stage} · ${task.zhPrompt}）';
  final diagLines = <String>[];
  if (offlineReport != null) {
    if (offlineReport.integrityFlags.isNotEmpty) {
      diagLines.add('异常标记：${offlineReport.integrityFlags.join("、")}');
    }
    for (final n in offlineReport.normIssues) {
      diagLines.add('公文/有效句：[${n.rule}] "${n.matched}" → "${n.suggestion}"');
    }
    for (final e in offlineReport.eydIssues) {
      diagLines.add('EYD V：[${e.rule}] "${e.matched}" → "${e.suggestion}"');
    }
  }
  final diagSection = diagLines.isEmpty
      ? ''
      : '\n离线规则已检出问题（请核验并在批注中逐条指出或修正）：\n- ${diagLines.join("\n- ")}\n';
  final weakSection = learnerWeakSpots.trim().isEmpty
      ? ''
      : '\n【该学生历史高频薄弱点（请重点核查本次是否复发）】\n${learnerWeakSpots.trim()}\n';
  final refSection = referenceContext.trim().isEmpty
      ? ''
      : '\n【内置参考规范与写作指南（请严格对照以下规则审校与润色，勿在输出中提任何书名）】\n${referenceContext.trim()}\n';
  return '''你是印尼语写作评审（参照 SKL BIPA 1–7 × Badan Bahasa × EYD V）。请批改以下印尼语作文：
$taskDesc

分档评分锚点（请严格对齐以下区间给分）：
- 90–100（优秀）：切题完整、段落衔接自然、词缀与句式精准地道、零 Badan Bahasa/EYD V 失误。
- 80–89（良好）：核心要点齐备、语域得体、仅 1–2 处轻微用词或标点瑕疵。
- 70–79（中等）：基本达意但衔接偏弱、偶有冗余（Kalimat Efektif）或词缀偏误。
- 60–69（合格）：能表达基本意思但语域混杂、多处 EYD V/格式问题或结构松散。
- 0–59（待提高）：严重偏题、中文/英语混写、堆砌关键词、或存在大量语法硬伤。
$diagSection$weakSection$refSection
学生原文：
$userText

请严格仅输出一个合法 JSON 对象（不要加多余解释），格式如下：
{
  "content": 0到100整数,
  "cohesion": 0到100整数,
  "mechanics": 0到100整数,
  "grammar": 0到100整数,
  "registerLexis": 0到100整数,
  "totalScore": 0到100整数,
  "notes": ["用中文给出3-5条具体批注（指出公文格式、EYD V、Kalimat Efektif 冗余、词缀或礼貌语域问题）"],
  "improvedText": "保持原意但完全符合 EYD V 与 Badan Bahasa 规范的润色改写版全文"
}''';
}

AiWritingEval? parseWritingAiEval(String raw) {
  var cleaned = raw.trim();
  cleaned = cleaned.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
  cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
  final s = cleaned.indexOf('{');
  final e = cleaned.lastIndexOf('}');
  if (s < 0 || e <= s) return null;
  try {
    final obj = jsonDecode(cleaned.substring(s, e + 1));
    if (obj is! Map) return null;
    int rd(String k, [int def = 70]) =>
        ((obj[k] as num?)?.toInt() ?? def).clamp(0, 100);
    final c = rd('content');
    final co = rd('cohesion');
    final m = rd('mechanics');
    final g = rd('grammar');
    final r = rd('registerLexis');
    final total = obj['totalScore'] is num
        ? rd('totalScore')
        : (c * 0.30 + co * 0.20 + m * 0.15 + g * 0.15 + r * 0.20).round();
    final improved = (obj['improvedText'] ?? '').toString().trim();
    if (improved.isEmpty) return null;
    return AiWritingEval(
      content: c,
      cohesion: co,
      mechanics: m,
      grammar: g,
      registerLexis: r,
      totalScore: total,
      notes: ((obj['notes'] as List?) ?? const [])
          .map((x) => x.toString().trim())
          .where((x) => x.isNotEmpty)
          .toList(),
      improvedText: improved,
    );
  } catch (_) {
    return null;
  }
}

/// 写作工坊 FSRS 间隔复习进度（随备份包 `writing_progress_v1` 持久化）。
typedef WritingProgress = StudioProgressData;
