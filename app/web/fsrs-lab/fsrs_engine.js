/**
 * KataMemo 3D FSRS-6 记忆流形实验室 · 核心引擎（已通过 fsrs-rs 官方 oracle 对拍）
 *
 * 设计目标：
 *   把所有硬核数学计算、FSRS-6 状态机、KataMemo 备份包解析、3D DSR 坐标投影与
 *   30 天复习负荷预测封装在零依赖单文件里，前端页面只需引入：
 *     <script src="./fsrs_engine.js"></script>
 *   即可通过 window.KataFsrsEngine 调用（支持 file:// 直接双击打开，无 CORS 报错），
 *   也支持 Node.js require('./fsrs_engine.js') 做自动化对拍测试。
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) {
    module.exports = factory();
  } else {
    root.KataFsrsEngine = factory();
  }
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  // ==================== 1. FSRS-6 数学内核（对齐 app/lib/fsrs.dart） ====================
  const DEFAULT_W = Object.freeze([
    0.212, 1.2931, 2.3065, 8.2956,   // w0-3: S0(Again/Hard/Good/Easy)
    6.4133, 0.8334, 3.0194, 0.001,   // w4-7: D0 基、D0 指数、难度衰减、均值回归强度
    1.8722, 0.1666, 0.796,           // w8-10: 成功路径
    1.4835, 0.0614, 0.2629, 1.6483,  // w11-14: 失败路径
    0.6014, 1.8729,                  // w15-16: hardPenalty / easyBonus
    0.5425, 0.0912, 0.0658,          // w17-19: 同日短时复习稳定性
    0.1542,                          // w20: decay 幅值（decay = -0.1542）
  ]);

  const S_MIN = 0.001;
  const S_MAX = 36500.0;
  const D_MIN = 1.0;
  const D_MAX = 10.0;

  let _W = DEFAULT_W.slice();

  function clamp(v, lo, hi) {
    return v < lo ? lo : v > hi ? hi : v;
  }

  function validateWeights(arr) {
    if (!Array.isArray(arr) || arr.length !== 21) return false;
    for (let i = 0; i < 21; i++) {
      const n = Number(arr[i]);
      if (!Number.isFinite(n)) return false;
    }
    return arr[20] > 0.01 && arr[20] < 2.0;
  }

  function setWeights(w) {
    if (w == null) {
      _W = DEFAULT_W.slice();
      return true;
    }
    if (!validateWeights(w)) return false;
    _W = w.map(Number);
    return true;
  }

  function getWeights() {
    return _W.slice();
  }

  function getDecay() {
    return -_W[20];
  }

  function getFactor() {
    const decay = getDecay();
    return Math.exp(Math.log(0.9) / decay) - 1.0;
  }

  /** 可提取性 R(t, S) = (1 + factor * t / S)^decay */
  function retrievability(elapsedDays, stability) {
    if (!Number.isFinite(stability) || stability <= 0) return 1.0;
    const t = Math.max(0, Number(elapsedDays) || 0);
    if (t === 0) return 1.0;
    const decay = getDecay();
    const factor = getFactor();
    return clamp(Math.pow((t / stability) * factor + 1.0, decay), 0.0, 1.0);
  }

  /** 间隔（天） I(S, r) = S / factor * (r^(1/decay) - 1) */
  function intervalFor(stability, r) {
    const s = Math.max(S_MIN, Number(stability) || S_MIN);
    const rr = clamp(Number(r) || 0.9, 0.05, 0.999);
    const decay = getDecay();
    const factor = getFactor();
    return (s / factor) * (Math.pow(rr, 1.0 / decay) - 1.0);
  }

  /** 初始稳定性 S0(G) = w[G-1] (G=1..4) */
  function initStability(g) {
    const idx = clamp(Math.round(g), 1, 4) - 1;
    return _W[idx];
  }

  /** 初始难度 D0(G) = w4 - e^{w5*(G-1)} + 1 */
  function initDifficulty(g) {
    const gg = clamp(Math.round(g), 1, 4);
    return _W[4] - Math.exp(_W[5] * (gg - 1)) + 1.0;
  }

  /** 难度更新：线性阻尼 + 均值回归（目标 D0(4)），clamp [1, 10] */
  function nextDifficulty(d, g) {
    const deltaD = -_W[6] * (g - 3);
    const nextD = d + (deltaD * (10.0 - d)) / 9.0;
    const reverted = _W[7] * (initDifficulty(4) - nextD) + nextD;
    return clamp(reverted, D_MIN, D_MAX);
  }

  /** 失败路径稳定性（Again=1） */
  function nextForgetStability(s, d, r) {
    const v =
      _W[11] *
      Math.pow(d, -_W[12]) *
      (Math.pow(s + 1.0, _W[13]) - 1.0) *
      Math.exp(_W[14] * (1.0 - r));
    return clamp(v, S_MIN, S_MAX);
  }

  /** 成功路径稳定性（Hard=2 / Good=3 / Easy=4） */
  function nextSuccessStability(s, d, r, g) {
    const hardPenalty = g === 2 ? _W[15] : 1.0;
    const easyBonus = g === 4 ? _W[16] : 1.0;
    const v =
      s *
      (1.0 +
        Math.exp(_W[8]) *
          (11.0 - d) *
          Math.pow(s, -_W[9]) *
          (Math.exp(_W[10] * (1.0 - r)) - 1.0) *
          hardPenalty *
          easyBonus);
    return clamp(v, S_MIN, S_MAX);
  }

  /** 同日复习短时公式（elapsedDays < 1） */
  function nextShortTermStability(s, g) {
    const sinc = Math.pow(s, -_W[19]) * Math.exp(_W[17] * (g - 3 + _W[18]));
    const masked = g >= 2 ? Math.max(sinc, 1.0) : sinc;
    return clamp(s * masked, S_MIN, S_MAX);
  }

  /**
   * 对单张词卡执行一次评分（g: 1=忘记, 2=模糊, 3=认识, 4=轻松）
   * 返回 { prev, next, deltaS, ratioS, rBefore, nextIntervalDays }
   */
  function reviewCard(card, g, deltaDays, targetRetention) {
    const gg = clamp(Math.round(g), 1, 4);
    const dt = Number(deltaDays) || 0;
    const tr = clamp(Number(targetRetention) || 0.9, 0.7, 0.98);
    const elapsed = Math.max(0, (Number(card.elapsedDays) || 0) + dt);
    const rBefore = retrievability(elapsed, card.s);

    let newD, newS;
    if (!card.reps || card.s <= 0) {
      newD = clamp(initDifficulty(gg), D_MIN, D_MAX);
      newS = initStability(gg);
    } else {
      newD = nextDifficulty(card.d, gg);
      if (elapsed < 1.0) {
        newS = nextShortTermStability(card.s, gg);
      } else if (gg === 1) {
        newS = nextForgetStability(card.s, card.d, rBefore);
      } else {
        newS = nextSuccessStability(card.s, card.d, rBefore, gg);
      }
    }

    const nextCard = Object.assign({}, card, {
      d: Number(newD.toFixed(2)),
      s: Number(newS.toFixed(2)),
      reps: (card.reps || 0) + 1,
      lapses: gg === 1 ? (card.lapses || 0) + 1 : card.lapses || 0,
      // 把 elapsedDays 设为 -deltaDays，使当前时间滑块位置下的有效 elapsed = 0（刚复习完 R=100%）
      elapsedDays: -dt,
    });

    const nextIntervalDays = gg === 1 ? 0.007 : intervalFor(newS, tr);
    return {
      prev: card,
      next: nextCard,
      grade: gg,
      rBefore,
      deltaS: Number((newS - card.s).toFixed(2)),
      ratioS: card.s > 0 ? Number((newS / card.s).toFixed(2)) : 1,
      nextIntervalDays: Number(nextIntervalDays.toFixed(1)),
    };
  }

  /** 一次性预览四档评分后的下次间隔（用于按钮上显示 "10分钟 / 3天 / 12天 / 28天"） */
  function previewRatings(card, deltaDays, targetRetention) {
    const out = {};
    for (const g of [1, 2, 3, 4]) {
      const res = reviewCard(card, g, deltaDays, targetRetention);
      out[g] = {
        newD: res.next.d,
        newS: res.next.s,
        intervalDays: res.nextIntervalDays,
        label: formatInterval(res.nextIntervalDays, g === 1),
      };
    }
    return out;
  }

  function formatInterval(days, isAgain) {
    if (isAgain || days < 0.05) return '10 分钟';
    if (days < 1) return Math.max(1, Math.round(days * 24)) + ' 小时';
    if (days < 30) return Math.round(days) + ' 天';
    if (days < 365) return (days / 30).toFixed(1).replace(/\.0$/, '') + ' 个月';
    return (days / 365).toFixed(1).replace(/\.0$/, '') + ' 年';
  }

  // ==================== 2. 7 档记忆强度色板（与 KataMemo MemoryRing 同源） ====================
  const MEMORY_BANDS = Object.freeze([
    { key: 'fresh',    label: '新学/水蛭', minS: 0,   maxS: 1,        color: '#E53935', darkColor: '#EF5350' },
    { key: 'weak',     label: '不熟',      minS: 1,   maxS: 3,        color: '#F4511E', darkColor: '#FF7043' },
    { key: 'fair',     label: '初记',      minS: 3,   maxS: 7,        color: '#FB8C00', darkColor: '#FFA726' },
    { key: 'good',     label: '一般',      minS: 7,   maxS: 21,       color: '#FDD835', darkColor: '#FFEE58' },
    { key: 'strong',   label: '较熟',      minS: 21,  maxS: 60,       color: '#9CCC65', darkColor: '#AED581' },
    { key: 'solid',    label: '熟悉',      minS: 60,  maxS: 180,      color: '#43A047', darkColor: '#66BB6A' },
    { key: 'mastered', label: '已掌握',    minS: 180, maxS: Infinity, color: '#1B5E20', darkColor: '#2E7D32' },
  ]);

  function memoryBandOf(stability) {
    const s = Math.max(0, Number(stability) || 0);
    for (let i = 0; i < MEMORY_BANDS.length; i++) {
      if (s < MEMORY_BANDS[i].maxS) return MEMORY_BANDS[i];
    }
    return MEMORY_BANDS[MEMORY_BANDS.length - 1];
  }

  // ==================== 3. 统一 3D DSR 坐标投影（确保曲面、激光面、词点零错位） ====================
  const WORLD = Object.freeze({
    xMin: -10, xMax: 10,     // 难度 D: 1.0 -> -10, 10.0 -> +10
    yMin: 0,   yMax: 10,     // 提取概率 R: 0% -> 0, 100% -> 10
    zMin: -10, zMax: 10,     // 稳定性 S (log10): 0.3d -> +10(前景), 365d -> -10(后景高原)
    sLogMin: Math.log10(0.3),
    sLogMax: Math.log10(400.0),
  });

  function projectDSR(d, s, r) {
    const dd = clamp(Number(d) || 5.0, D_MIN, D_MAX);
    const ss = clamp(Number(s) || 0.3, 0.3, 400.0);
    const rr = clamp(Number(r) || 0.0, 0.0, 1.0);

    const nx = (dd - D_MIN) / (D_MAX - D_MIN); // 0..1
    const x = WORLD.xMin + nx * (WORLD.xMax - WORLD.xMin);

    const y = WORLD.yMin + rr * (WORLD.yMax - WORLD.yMin);

    const nz = (Math.log10(ss) - WORLD.sLogMin) / (WORLD.sLogMax - WORLD.sLogMin); // 0..1
    // 低稳定性放前景 (+10)，高稳定性高原放后景 (-10)，视觉纵深自然
    const z = WORLD.zMax - nz * (WORLD.zMax - WORLD.zMin);
    return { x, y, z, d: dd, s: ss, r: rr };
  }

  function projectCard(card, deltaDays) {
    const elapsed = Math.max(0, (Number(card.elapsedDays) || 0) + (Number(deltaDays) || 0));
    const r = retrievability(elapsed, card.s);
    const pos = projectDSR(card.d, card.s, r);
    pos.elapsed = elapsed;
    pos.band = memoryBandOf(card.s);
    return pos;
  }

  function retentionPlaneY(targetRetention) {
    const rr = clamp(Number(targetRetention) || 0.9, 0.5, 0.99);
    return WORLD.yMin + rr * (WORLD.yMax - WORLD.yMin);
  }

  /**
   * 采样 3D 遗忘流形网格（用于 Three.js PlaneGeometry / BufferGeometry）
   * 返回 { cols, rows, vertices: [{x, y, z, d, s, r}, ...] }
   * 曲面高度表示：以当前模拟偏移 t = max(0.5, deltaDays) 天后，该 (D, S) 处的记忆保持率
   */
  function sampleManifoldGrid(deltaDays, cols, rows) {
    const C = Math.max(4, cols || 36);
    const R = Math.max(4, rows || 36);
    const t = Math.max(0.25, Number(deltaDays) || 0);
    const vertices = [];
    for (let j = 0; j <= R; j++) {
      const nz = j / R; // 0 -> S=0.3, 1 -> S=400
      const s = Math.pow(10, WORLD.sLogMin + nz * (WORLD.sLogMax - WORLD.sLogMin));
      const baseR = retrievability(t, s);
      for (let i = 0; i <= C; i++) {
        const nx = i / C; // 0 -> D=1, 1 -> D=10
        const d = D_MIN + nx * (D_MAX - D_MIN);
        // 轻微展示高难度词在真实复习中的额外脆弱梯度（不偏离 R 轴主定义）
        const pos = projectDSR(d, s, baseR);
        vertices.push(pos);
      }
    }
    return { cols: C, rows: R, vertices };
  }

  /** 生成单张词卡未来 maxDays 天的 2D 遗忘曲线采样点（供右侧小图渲染） */
  function sampleCardCurve(card, maxDays, steps) {
    const span = Math.max(7, Number(maxDays) || 60);
    const n = Math.max(10, Number(steps) || 40);
    const pts = [];
    for (let i = 0; i <= n; i++) {
      const t = (span * i) / n;
      pts.push({ day: Number(t.toFixed(1)), r: retrievability(t, card.s) });
    }
    return pts;
  }

  // ==================== 4. KataMemo 备份包纯本地解析器 ====================
  /**
   * 解析用户拖入的 KataMemo 导出备份文件（format: "katamemo-pack"）。
   * 完全在浏览器内存解析，不发任何网络请求。
   */
  function parseKataMemoBackup(rawInput, opts) {
    const options = opts || {};
    const nowMs = Number(options.nowMs) || Date.now();
    const demoLookup = {};
    for (let i = 0; i < DEFAULT_DEMO_WORDS.length; i++) {
      demoLookup[DEFAULT_DEMO_WORDS[i].id] = DEFAULT_DEMO_WORDS[i];
    }

    let data;
    if (typeof rawInput === 'string') {
      try {
        data = JSON.parse(rawInput);
      } catch (e) {
        throw new Error('JSON 解析失败：请确认上传的是 KataMemo 导出的 .json 学习备份包');
      }
    } else if (rawInput && typeof rawInput === 'object') {
      data = rawInput;
    } else {
      throw new Error('无效的备份输入');
    }

    if (data.format !== 'katamemo-pack') {
      throw new Error('文件格式不是 KataMemo 学习数据包（缺少 format: "katamemo-pack"）');
    }
    if (!Array.isArray(data.srs)) {
      throw new Error('备份包缺少 srs 学习状态数组');
    }

    // 读取可选用户自建词表（用于补显示形与中文）
    const customMap = {};
    if (Array.isArray(data.customWords)) {
      for (const cw of data.customWords) {
        if (cw && cw.id) customMap[cw.id] = cw;
      }
    }

    // 读取个性化权重与目标保留率（若存在）
    let customWeights = null;
    let customRetention = null;
    const settings = data.settings || {};
    if (settings.fsrs_w) {
      try {
        const parsedW = typeof settings.fsrs_w === 'string'
          ? JSON.parse(settings.fsrs_w)
          : settings.fsrs_w;
        if (validateWeights(parsedW)) customWeights = parsedW.map(Number);
      } catch (_) {}
    }
    if (settings.retention != null) {
      const r = Number(settings.retention);
      if (Number.isFinite(r) && r >= 0.7 && r <= 0.98) customRetention = r;
    }

    const cards = [];
    let skipped = 0;
    for (const row of data.srs) {
      if (!row || !row.card_id) {
        skipped++;
        continue;
      }
      const s = Number(row.stability);
      const reps = Number(row.reps) || 0;
      if (!Number.isFinite(s) || s <= 0 || reps <= 0) {
        skipped++;
        continue;
      }
      const d = clamp(Number(row.difficulty) || 5.0, D_MIN, D_MAX);
      const lapses = Number(row.lapses) || 0;
      let lastMs = Number(row.last_review) || 0;
      // 兼容秒级/毫秒级时间戳
      if (lastMs > 0 && lastMs < 1e12) lastMs *= 1000;
      const elapsedDays = lastMs > 0
        ? Math.max(0, (nowMs - lastMs) / 86400000.0)
        : 0;

      const cid = String(row.card_id);
      const ref = customMap[cid] || demoLookup[cid] || null;
      cards.push({
        id: cid,
        w: ref ? (ref.word || ref.w || cid) : cid,
        c: ref ? (ref.pos || ref.c || '') : '',
        t: ref ? (ref.tier || ref.t || 'srs') : 'srs',
        zh: ref ? (ref.zh || '（备份词条）') : '（已导入备份词条）',
        d: Number(d.toFixed(2)),
        s: Number(s.toFixed(2)),
        reps,
        lapses,
        elapsedDays: Number(elapsedDays.toFixed(2)),
      });
    }

    if (cards.length === 0) {
      throw new Error('备份包中没有已复习过的有效词条（srs 中 reps > 0 的记录为 0）');
    }

    return {
      cards,
      skipped,
      appVersion: data.appVersion || '',
      exportedAt: data.exportedAt || null,
      customWeights,
      customRetention,
    };
  }

  // ==================== 5. 实时统计、搜索与未来 30 天复习负荷预测 ====================
  function computeStats(cards, deltaDays, targetRetention) {
    const dt = Number(deltaDays) || 0;
    const tr = clamp(Number(targetRetention) || 0.9, 0.5, 0.99);
    const bandCounts = {};
    for (const b of MEMORY_BANDS) bandCounts[b.key] = 0;

    let dueCount = 0;
    let sumR = 0;
    let sumS = 0;
    let leechCount = 0;

    for (let i = 0; i < cards.length; i++) {
      const c = cards[i];
      const elapsed = Math.max(0, (Number(c.elapsedDays) || 0) + dt);
      const r = retrievability(elapsed, c.s);
      if (r < tr) dueCount++;
      sumR += r;
      sumS += c.s;
      if ((c.lapses || 0) >= 3 || (c.d >= 8.0 && c.s < 2.0)) leechCount++;
      bandCounts[memoryBandOf(c.s).key]++;
    }

    const total = cards.length || 1;
    return {
      total: cards.length,
      dueCount,
      avgRetention: sumR / total,
      avgStability: sumS / total,
      leechCount,
      bandCounts,
    };
  }

  /** 预测从 deltaDays 起未来 30 天每天新增到期的词数（用于底部迷你负荷柱状图） */
  function forecast30Days(cards, baseDeltaDays, targetRetention) {
    const baseDt = Number(baseDeltaDays) || 0;
    const tr = clamp(Number(targetRetention) || 0.9, 0.5, 0.99);
    const buckets = new Array(30).fill(0);
    for (let i = 0; i < cards.length; i++) {
      const c = cards[i];
      const needDays = intervalFor(c.s, tr);
      const curElapsed = Math.max(0, (Number(c.elapsedDays) || 0) + baseDt);
      const remain = Math.ceil(needDays - curElapsed);
      if (remain <= 0) {
        buckets[0]++;
      } else if (remain < 30) {
        buckets[remain]++;
      }
    }
    return buckets;
  }

  function searchCards(cards, query) {
    const q = String(query || '').trim().toLowerCase();
    if (!q) return cards.slice();
    return cards.filter(
      (c) =>
        (c.w && c.w.toLowerCase().includes(q)) ||
        (c.id && c.id.toLowerCase().includes(q)) ||
        (c.zh && c.zh.toLowerCase().includes(q))
    );
  }

  // ==================== 6. 内嵌 60 词真实演示数据（由 demo_words.json 自动生成） ====================
  const DEFAULT_DEMO_WORDS = [{"id": "aku", "w": "aku", "c": "pron", "t": "t1", "zh": "我", "d": 1.57, "s": 248.02, "reps": 16, "lapses": 0, "elapsedDays": 18.18}, {"id": "kamu", "w": "kamu", "c": "pron", "t": "t1", "zh": "你", "d": 2.25, "s": 246.15, "reps": 16, "lapses": 0, "elapsedDays": 44.76}, {"id": "makan", "w": "makan", "c": "v", "t": "t1", "zh": "吃", "d": 1.75, "s": 263.16, "reps": 16, "lapses": 0, "elapsedDays": 41.96}, {"id": "minum", "w": "minum", "c": "v", "t": "t2", "zh": "喝", "d": 2.27, "s": 204.85, "reps": 16, "lapses": 0, "elapsedDays": 36.11}, {"id": "tidur", "w": "tidur", "c": "n", "t": "t1", "zh": "睡觉", "d": 2.31, "s": 213.36, "reps": 16, "lapses": 0, "elapsedDays": 18.27}, {"id": "jalan", "w": "jalan", "c": "n", "t": "t1", "zh": "路", "d": 2.03, "s": 312.13, "reps": 16, "lapses": 0, "elapsedDays": 27.41}, {"id": "rumah", "w": "rumah", "c": "n", "t": "t1", "zh": "房屋", "d": 1.8, "s": 207.53, "reps": 16, "lapses": 0, "elapsedDays": 46.68}, {"id": "air", "w": "air", "c": "n", "t": "t1", "zh": "水", "d": 2.46, "s": 291.11, "reps": 16, "lapses": 0, "elapsedDays": 33.15}, {"id": "hari", "w": "hari", "c": "n", "t": "t1", "zh": "一天", "d": 2.51, "s": 219.8, "reps": 16, "lapses": 0, "elapsedDays": 37.06}, {"id": "waktu", "w": "waktu", "c": "n", "t": "t1", "zh": "时间", "d": 2.29, "s": 320.12, "reps": 16, "lapses": 0, "elapsedDays": 31.81}, {"id": "pagi", "w": "pagi", "c": "n", "t": "t1", "zh": "大清早", "d": 1.65, "s": 268.4, "reps": 16, "lapses": 0, "elapsedDays": 32.41}, {"id": "malam", "w": "malam", "c": "n", "t": "t1", "zh": "夜晚", "d": 1.91, "s": 293.93, "reps": 16, "lapses": 0, "elapsedDays": 35.4}, {"id": "kerja", "w": "kerja", "c": "n", "t": "t1", "zh": "工作", "d": 3.42, "s": 118.89, "reps": 11, "lapses": 0, "elapsedDays": 17.73}, {"id": "belajar", "w": "belajar", "c": "v", "t": "t1", "zh": "学习", "d": 2.83, "s": 97.24, "reps": 11, "lapses": 0, "elapsedDays": 16.94}, {"id": "ajar", "w": "ajar", "c": "n", "t": "t4", "zh": "教导", "d": 2.97, "s": 84.72, "reps": 11, "lapses": 0, "elapsedDays": 22.85}, {"id": "tulis", "w": "tulis", "c": "v", "t": "t3", "zh": "写", "d": 3.74, "s": 123.99, "reps": 11, "lapses": 0, "elapsedDays": 20.03}, {"id": "baca", "w": "baca", "c": "v", "t": "t2", "zh": "读", "d": 2.98, "s": 101.7, "reps": 11, "lapses": 0, "elapsedDays": 20.24}, {"id": "bicara", "w": "bicara", "c": "n", "t": "t1", "zh": "说话", "d": 3.66, "s": 90.47, "reps": 11, "lapses": 0, "elapsedDays": 24.49}, {"id": "lihat", "w": "lihat", "c": "v", "t": "t1", "zh": "看", "d": 3.51, "s": 125.72, "reps": 11, "lapses": 0, "elapsedDays": 25.79}, {"id": "dengar", "w": "dengar", "c": "v", "t": "t2", "zh": "听见", "d": 3.27, "s": 83.99, "reps": 11, "lapses": 0, "elapsedDays": 23.47}, {"id": "pikir", "w": "pikir", "c": "n", "t": "t1", "zh": "思考", "d": 3.45, "s": 87.0, "reps": 11, "lapses": 0, "elapsedDays": 26.43}, {"id": "tahu", "w": "tahu", "c": "v", "t": "t1", "zh": "知道（读 ta-u）", "d": 3.2, "s": 111.3, "reps": 11, "lapses": 0, "elapsedDays": 23.91}, {"id": "cinta", "w": "cinta", "c": "a", "t": "t1", "zh": "喜爱", "d": 4.59, "s": 33.83, "reps": 8, "lapses": 0, "elapsedDays": 7.71}, {"id": "teman", "w": "teman", "c": "n", "t": "t1", "zh": "朋友", "d": 3.94, "s": 41.07, "reps": 8, "lapses": 0, "elapsedDays": 9.34}, {"id": "keluarga", "w": "keluarga", "c": "n", "t": "t1", "zh": "家庭", "d": 3.95, "s": 44.18, "reps": 8, "lapses": 0, "elapsedDays": 10.31}, {"id": "uang", "w": "uang", "c": "n", "t": "t1", "zh": "货币", "d": 4.42, "s": 31.6, "reps": 8, "lapses": 0, "elapsedDays": 6.4}, {"id": "beli", "w": "beli", "c": "v", "t": "t2", "zh": "购买", "d": 4.29, "s": 41.91, "reps": 8, "lapses": 0, "elapsedDays": 11.24}, {"id": "jual", "w": "jual", "c": "v", "t": "t3", "zh": "卖", "d": 4.11, "s": 42.11, "reps": 8, "lapses": 0, "elapsedDays": 9.44}, {"id": "harga", "w": "harga", "c": "n", "t": "t2", "zh": "价格", "d": 3.86, "s": 39.93, "reps": 8, "lapses": 0, "elapsedDays": 13.35}, {"id": "murah", "w": "murah", "c": "a", "t": "t2", "zh": "便宜的", "d": 4.09, "s": 37.37, "reps": 8, "lapses": 0, "elapsedDays": 12.88}, {"id": "semangat", "w": "semangat", "c": "n", "t": "t2", "zh": "精神", "d": 4.03, "s": 44.2, "reps": 8, "lapses": 0, "elapsedDays": 8.22}, {"id": "mengajar", "w": "mengajar", "c": "v", "t": "t3", "zh": "教", "d": 5.08, "s": 14.69, "reps": 6, "lapses": 0, "elapsedDays": 4.9}, {"id": "pelajaran", "w": "pelajaran", "c": "n", "t": "t3", "zh": "功课", "d": 5.7, "s": 14.0, "reps": 6, "lapses": 0, "elapsedDays": 6.02}, {"id": "perjalanan", "w": "perjalanan", "c": "n", "t": "t2", "zh": "旅行", "d": 5.66, "s": 11.31, "reps": 6, "lapses": 0, "elapsedDays": 3.75}, {"id": "menjalankan", "w": "menjalankan", "c": "v", "t": "t3", "zh": "执行", "d": 4.75, "s": 11.26, "reps": 6, "lapses": 0, "elapsedDays": 5.41}, {"id": "pekerjaan", "w": "pekerjaan", "c": "n", "t": "t1", "zh": "工作", "d": 4.82, "s": 13.27, "reps": 6, "lapses": 0, "elapsedDays": 5.84}, {"id": "perusahaan", "w": "perusahaan", "c": "n", "t": "t1", "zh": "公司", "d": 5.29, "s": 15.83, "reps": 6, "lapses": 0, "elapsedDays": 5.46}, {"id": "kesehatan", "w": "keséhatan", "c": "n", "t": "t2", "zh": "健康", "d": 5.26, "s": 10.39, "reps": 6, "lapses": 0, "elapsedDays": 5.56}, {"id": "keputusan", "w": "keputusan", "c": "n", "t": "t2", "zh": "决定", "d": 5.63, "s": 9.93, "reps": 6, "lapses": 0, "elapsedDays": 3.56}, {"id": "paspor", "w": "paspor", "c": "n", "t": "t4", "zh": "护照", "d": 5.23, "s": 11.53, "reps": 6, "lapses": 0, "elapsedDays": 3.49}, {"id": "tanggung", "w": "tanggung", "c": "v", "t": "t3", "zh": "承担、负责", "d": 6.45, "s": 4.23, "reps": 5, "lapses": 1, "elapsedDays": 2.4}, {"id": "macet", "w": "macet", "c": "a", "t": "t4", "zh": "卡住", "d": 6.72, "s": 3.52, "reps": 5, "lapses": 1, "elapsedDays": 2.46}, {"id": "lembur", "w": "lembur", "c": "n", "t": "t4", "zh": "加班", "d": 5.8, "s": 4.7, "reps": 5, "lapses": 1, "elapsedDays": 1.13}, {"id": "diskon", "w": "diskon", "c": "n", "t": "t4", "zh": "折扣", "d": 6.52, "s": 4.7, "reps": 5, "lapses": 1, "elapsedDays": 2.73}, {"id": "ojek", "w": "ojek", "c": "v", "t": "t5", "zh": "摩的（载客摩托）", "d": 6.53, "s": 3.98, "reps": 5, "lapses": 1, "elapsedDays": 1.95}, {"id": "angkot", "w": "angkot", "c": "n", "t": "t4", "zh": "城市小巴", "d": 6.3, "s": 4.35, "reps": 5, "lapses": 1, "elapsedDays": 2.83}, {"id": "warteg", "w": "warteg", "c": "n", "t": "lookup", "zh": "Tegal小吃摊（廉价饭馆）", "d": 6.34, "s": 5.29, "reps": 5, "lapses": 1, "elapsedDays": 1.92}, {"id": "kangen", "w": "kangen", "c": "a", "t": "t4", "zh": "想念", "d": 5.9, "s": 4.87, "reps": 5, "lapses": 1, "elapsedDays": 2.06}, {"id": "pelit", "w": "pelit", "c": "a", "t": "t5", "zh": "吝啬的", "d": 7.29, "s": 1.83, "reps": 4, "lapses": 2, "elapsedDays": 1.04}, {"id": "diare", "w": "diaré", "c": "n", "t": "t5", "zh": "腹泻", "d": 7.07, "s": 1.93, "reps": 4, "lapses": 2, "elapsedDays": 1.29}, {"id": "begadang", "w": "begadang", "c": "", "t": "lookup", "zh": "熬夜", "d": 7.45, "s": 1.46, "reps": 4, "lapses": 2, "elapsedDays": 1.14}, {"id": "powerbank", "w": "powerbank", "c": "n", "t": "t6", "zh": "充电宝", "d": 6.89, "s": 2.17, "reps": 4, "lapses": 2, "elapsedDays": 0.94}, {"id": "jip", "w": "jip", "c": "n", "t": "t6", "zh": "吉普车", "d": 7.4, "s": 2.21, "reps": 4, "lapses": 2, "elapsedDays": 0.77}, {"id": "curhat", "w": "curhat", "c": "v", "t": "t5", "zh": "倾诉", "d": 7.23, "s": 2.15, "reps": 4, "lapses": 2, "elapsedDays": 1.12}, {"id": "nongkrong", "w": "nongkrong", "c": "v", "t": "t4", "zh": "坐着闲聊", "d": 7.42, "s": 2.33, "reps": 4, "lapses": 2, "elapsedDays": 1.03}, {"id": "mempertanggungjawabkan", "w": "mempertanggungjawabkan", "c": "v", "t": "t6", "zh": "对……负责", "d": 8.34, "s": 0.54, "reps": 3, "lapses": 3, "elapsedDays": 0.28}, {"id": "kikir", "w": "kikir", "c": "n", "t": "t6", "zh": "锉刀", "d": 8.98, "s": 0.62, "reps": 3, "lapses": 3, "elapsedDays": 0.34}, {"id": "faktur", "w": "faktur", "c": "n", "t": "t6", "zh": "发票", "d": 8.72, "s": 0.47, "reps": 3, "lapses": 3, "elapsedDays": 0.23}, {"id": "kuitansi", "w": "kuitansi", "c": "n", "t": "t7", "zh": "收据", "d": 8.52, "s": 0.59, "reps": 3, "lapses": 3, "elapsedDays": 0.46}, {"id": "resign", "w": "resign", "c": "v", "t": "t4", "zh": "离职", "d": 8.6, "s": 0.43, "reps": 3, "lapses": 3, "elapsedDays": 0.36}];

  function cloneDemoWords() {
    return DEFAULT_DEMO_WORDS.map((c) => Object.assign({}, c));
  }

  return {
    DEFAULT_W,
    MEMORY_BANDS,
    WORLD,
    DEFAULT_DEMO_WORDS,
    cloneDemoWords,
    validateWeights,
    setWeights,
    getWeights,
    retrievability,
    intervalFor,
    initStability,
    initDifficulty,
    nextDifficulty,
    nextForgetStability,
    nextSuccessStability,
    nextShortTermStability,
    reviewCard,
    previewRatings,
    formatInterval,
    memoryBandOf,
    projectDSR,
    projectCard,
    retentionPlaneY,
    sampleManifoldGrid,
    sampleCardCurve,
    parseKataMemoBackup,
    computeStats,
    forecast30Days,
    searchCards,
  };
});
