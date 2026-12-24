/* Winter (temporary, home page only), no buttons:
   - Snow falls and piles up along the bottom of the screen.
   - Move the mouse (or a finger) left and right along that snow: a snowball rolls up and grows.
   - Drag a snowball onto another to stack them; three stacked become a snowman.
   - Snowmen (and snowballs) stay at the bottom on this device; tap a snowman to make it vanish.
   - Very rarely (0.1%, 1 in 1000) a finished snowman becomes a Snow Monster instead.
     Add ?snowmonster=1 to the address to always get one (for testing).
   The page under it works as usual: only a tap on a snowball or a snowman is taken here.
   Turns itself off after END. */
(function () {
  const END = new Date("2027-01-08T00:00:00+08:00");
  if (Date.now() > END.getTime()) return;
  const KEY = "gw_winter_snow2";
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;

  const cv = document.createElement("canvas");
  cv.setAttribute("aria-hidden", "true");
  cv.style.cssText = "position:fixed;inset:0;width:100vw;height:100vh;pointer-events:none;z-index:45";
  const ctx = cv.getContext("2d");
  let W = 0, H = 0;
  const COL = 6;
  const GROUND_MAX = 46;
  let ground = [];

  // ---- falling snow and the snow on the ground
  let flakes = [];
  const makeFlake = (top) => ({ x: Math.random() * W, y: top ? -10 : Math.random() * H, r: 1 + Math.random() * 2.6, vy: 0.4 + Math.random() * 1.1, sway: Math.random() * 6.3, sw: 0.3 + Math.random() * 0.8, a: 0.55 + Math.random() * 0.45 });
  function resize() {
    const DPR = Math.min(2, devicePixelRatio || 1);
    const oldW = W, old = ground;
    W = innerWidth; H = innerHeight;
    cv.width = W * DPR; cv.height = H * DPR;
    ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
    const n = Math.ceil(W / COL) + 1;
    ground = Array.from({ length: n }, (_, i) => (old.length && oldW ? old[Math.min(old.length - 1, Math.floor((i * COL * old.length) / (oldW + COL)))] || 0 : 14 + Math.random() * 4));
    const want = Math.round(Math.min(220, (W * H) / 9000) * (reduce ? 0.3 : 1));
    while (flakes.length < want) flakes.push(makeFlake(false));
    flakes.length = want;
  }
  const col = (x) => Math.max(0, Math.min(ground.length - 1, Math.round(x / COL)));
  const groundAt = (x) => ground[col(x)] || 0;
  const groundY = (x) => H - groundAt(x);
  function addSnow(x, amount, spread = 2) {
    const i = col(x);
    for (let d = -spread; d <= spread; d++) {
      const k = i + d;
      if (k < 0 || k >= ground.length) continue;
      ground[k] = Math.max(0, Math.min(GROUND_MAX, ground[k] + amount * (d === 0 ? 1 : 0.5)));
    }
  }

  // ---- snowballs, stacks and snowmen: { fx, radii (biggest first), angle, man, scarf, hat, air }
  const SCARVES = ["#DC2626", "#2563EB", "#16A34A", "#9333EA", "#EA580C", "#DB2777"];
  const MAX_R = 34, MAX_THINGS = 14;
  // Chance that a finished snowman turns into a Snow Monster: 0.1% (1 in 1000)
  const MONSTER_CHANCE = /[?&]snowmonster=1\b/.test(location.search) ? 1 : 0.001;
  let things = [];
  // Nothing is kept: each time the page opens there is only snow (a snowman is only there when you make one)
  try { localStorage.removeItem(KEY); localStorage.removeItem("gw_winter_snowmen"); localStorage.removeItem("gw_winter_on"); } catch (e) { /* ignore */ }
  const save = () => {};
  const xOf = (t) => (Number.isFinite(t.fx) ? t.fx : 0.5) * W;
  const baseOf = (t) => (t.air ? t.air.y + t.radii[0] : groundY(xOf(t)) + t.radii[0] * 0.25);
  // centres of the balls, bottom first
  function balls(t) {
    const out = [];
    let y = baseOf(t);
    t.radii.forEach((r, i) => {
      const cy = i === 0 ? y - r : y - r * 0.82;
      out.push({ x: xOf(t), y: cy, r });
      y = cy - r * 0.82;
    });
    return out;
  }
  function hit(px, py) {
    for (let i = things.length - 1; i >= 0; i--) {
      if (balls(things[i]).some((b) => Math.hypot(px - b.x, py - b.y) <= b.r + 6)) return things[i];
    }
    return null;
  }

  // ---- drawing
  function snowBall(x, y, r, angle, icy) {
    const g = ctx.createRadialGradient(x - r * 0.35, y - r * 0.4, r * 0.15, x, y, r);
    g.addColorStop(0, icy ? "#f0fbff" : "#ffffff"); g.addColorStop(1, icy ? "#8fbfe6" : "#c9dcef");
    ctx.fillStyle = g; ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
  }
  function drawThing(t) {
    const bs = balls(t);
    ctx.save();
    if (t.gone) ctx.globalAlpha = Math.max(0, 1 - t.gone);
    if (t.monster && bs.length >= 3) { drawMonster(bs, t); ctx.restore(); return; }
    bs.forEach((b) => snowBall(b.x, b.y, b.r, t.radii.length === 1 ? t.angle : null));
    if (t.man && bs.length >= 3) {
      const mid = bs[1], top = bs[2], s = top.r / 16;
      ctx.strokeStyle = "#6B4423"; ctx.lineWidth = Math.max(1.5, 2.5 * s); ctx.lineCap = "round";
      ctx.beginPath();
      ctx.moveTo(mid.x - mid.r * 0.8, mid.y); ctx.lineTo(mid.x - mid.r * 1.9, mid.y - mid.r * 0.6);
      ctx.moveTo(mid.x + mid.r * 0.8, mid.y); ctx.lineTo(mid.x + mid.r * 1.9, mid.y - mid.r * 0.7);
      ctx.stroke();
      ctx.fillStyle = "#1F2937";
      [-0.3, 0.15].forEach((k) => { ctx.beginPath(); ctx.arc(mid.x, mid.y + mid.r * k, Math.max(1.2, mid.r * 0.09), 0, Math.PI * 2); ctx.fill(); });
      ctx.fillStyle = t.scarf;
      ctx.fillRect(top.x - top.r * 0.95, top.y + top.r * 0.62, top.r * 1.9, 5 * s);
      ctx.fillRect(top.x + top.r * 0.25, top.y + top.r * 0.62, 5 * s, 14 * s);
      ctx.fillStyle = "#111827";
      ctx.beginPath(); ctx.arc(top.x - top.r * 0.32, top.y - top.r * 0.25, 1.8 * s, 0, Math.PI * 2); ctx.arc(top.x + top.r * 0.32, top.y - top.r * 0.25, 1.8 * s, 0, Math.PI * 2); ctx.fill();
      for (let i = -2; i <= 2; i++) { ctx.beginPath(); ctx.arc(top.x + i * 3 * s, top.y + top.r * 0.38 - Math.abs(i) * 1.1 * s, 0.9 * s, 0, Math.PI * 2); ctx.fill(); }
      ctx.fillStyle = "#F97316";
      ctx.beginPath(); ctx.moveTo(top.x, top.y - 1 * s); ctx.lineTo(top.x + top.r * 0.85, top.y + 1.5 * s); ctx.lineTo(top.x, top.y + 3 * s); ctx.closePath(); ctx.fill();
      if (t.hat) {
        ctx.fillStyle = "#111827";
        ctx.fillRect(top.x - top.r * 0.95, top.y - top.r * 0.85, top.r * 1.9, 3.5 * s);
        ctx.fillRect(top.x - top.r * 0.6, top.y - top.r * 0.85 - 15 * s, top.r * 1.2, 15 * s);
        ctx.fillStyle = t.scarf; ctx.fillRect(top.x - top.r * 0.6, top.y - top.r * 0.85 - 5 * s, top.r * 1.2, 3 * s);
      }
    }
    ctx.restore();
  }

  // ---- the Snow Monster (0.1%): one big boxy block of shaggy icy fur, ice horns, glowing eyes, fangs and claws
  function furBox(L, T, R, B, seed) {
    // a squarish block with a shaggy, spiky edge all round
    const pts = [], step = Math.max(6, (R - L) / 9);
    const side = (x1, y1, x2, y2, nx, ny) => {
      const n = Math.max(2, Math.round(Math.hypot(x2 - x1, y2 - y1) / step));
      for (let i = 0; i < n; i++) {
        const k = i / n, x = x1 + (x2 - x1) * k, y = y1 + (y2 - y1) * k;
        pts.push([x, y]);
        const o = step * (0.45 + 0.2 * Math.sin(seed + pts.length * 1.9)), h = 0.5 / n;
        pts.push([x1 + (x2 - x1) * (k + h) + nx * o, y1 + (y2 - y1) * (k + h) + ny * o]);
      }
    };
    side(L, T, R, T, 0, -1); side(R, T, R, B, 1, 0); side(R, B, L, B, 0, 1); side(L, B, L, T, -1, 0);
    ctx.beginPath(); pts.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y))); ctx.closePath();
    const g = ctx.createLinearGradient(L, T, R, B);
    g.addColorStop(0, "#f0fbff"); g.addColorStop(1, "#86b6df");
    ctx.fillStyle = g; ctx.fill();
  }
  function drawMonster(bs, t) {
    const [bot, mid, top] = bs;
    const T = top.y - top.r * 0.5, B = bot.y + bot.r;    // top and bottom of the block
    const h = B - T, cx = bot.x, hw = h * 0.4;           // squarish: width a little less than the height
    const L = cx - hw, R = cx + hw;
    const s = hw / 30;
    const pulse = 0.6 + 0.4 * Math.sin(performance.now() / 300);
    // cold glow around it
    const aura = ctx.createRadialGradient(cx, T + h * 0.5, hw * 0.4, cx, T + h * 0.5, h * 1.1);
    aura.addColorStop(0, "rgba(125,211,252," + (0.25 * pulse) + ")"); aura.addColorStop(1, "rgba(125,211,252,0)");
    ctx.fillStyle = aura; ctx.beginPath(); ctx.arc(cx, T + h * 0.5, h * 1.1, 0, Math.PI * 2); ctx.fill();
    // arms raised from the sides, with claws (behind the block)
    const ay = T + h * 0.55;
    ctx.strokeStyle = "#7fb0da"; ctx.lineCap = "round"; ctx.lineWidth = Math.max(4, 7 * s);
    ctx.beginPath(); ctx.moveTo(L + 4 * s, ay); ctx.lineTo(L - 22 * s, ay - 20 * s); ctx.moveTo(R - 4 * s, ay); ctx.lineTo(R + 22 * s, ay - 20 * s); ctx.stroke();
    ctx.fillStyle = "#e0f2fe";
    [-1, 1].forEach((d) => {
      const hx = cx + d * (hw + 22 * s), hy = ay - 20 * s;
      for (let c = -1; c <= 1; c++) {
        const a = -Math.PI / 2 + d * 0.5 + c * 0.45;
        ctx.beginPath();
        ctx.moveTo(hx + Math.cos(a + 1.4) * 2.5 * s, hy + Math.sin(a + 1.4) * 2.5 * s);
        ctx.lineTo(hx + Math.cos(a) * 9 * s, hy + Math.sin(a) * 9 * s);
        ctx.lineTo(hx + Math.cos(a - 1.4) * 2.5 * s, hy + Math.sin(a - 1.4) * 2.5 * s);
        ctx.closePath(); ctx.fill();
      }
    });
    // the boxy shaggy body
    furBox(L, T, R, B, 1.3);
    // ice horns on the top corners
    ctx.fillStyle = "#bae6fd"; ctx.strokeStyle = "#38bdf8"; ctx.lineWidth = Math.max(1, 1.2 * s);
    [-1, 1].forEach((d) => {
      const bx = cx + d * hw * 0.6;
      ctx.beginPath();
      ctx.moveTo(bx - d * 5 * s, T + 2 * s);
      ctx.quadraticCurveTo(bx + d * 12 * s, T - 6 * s, bx + d * 10 * s, T - 24 * s);
      ctx.quadraticCurveTo(bx + d * 4 * s, T - 10 * s, bx - d * 1 * s, T + 4 * s);
      ctx.closePath(); ctx.fill(); ctx.stroke();
    });
    // angry brows and big glowing eyes
    const ey = T + h * 0.22, ex = hw * 0.4, er = 9 * s;
    [-1, 1].forEach((d) => {
      const x = cx + d * ex;
      const eg = ctx.createRadialGradient(x, ey, 0, x, ey, er * 2);
      eg.addColorStop(0, "rgba(56,189,248," + (0.8 * pulse) + ")"); eg.addColorStop(1, "rgba(56,189,248,0)");
      ctx.fillStyle = eg; ctx.beginPath(); ctx.arc(x, ey, er * 2, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = "#ffffff"; ctx.beginPath(); ctx.arc(x, ey, er, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = "#0ea5e9"; ctx.beginPath(); ctx.arc(x, ey, er * 0.55, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = "#0c2a44"; ctx.beginPath(); ctx.arc(x, ey, er * 0.25, 0, Math.PI * 2); ctx.fill();
    });
    ctx.strokeStyle = "#1e3a5f"; ctx.lineWidth = Math.max(1.5, 3 * s); ctx.lineCap = "round";
    ctx.beginPath();
    ctx.moveTo(cx - ex - er * 1.1, ey - er * 1.5); ctx.lineTo(cx - ex + er * 1.0, ey - er * 0.9);
    ctx.moveTo(cx + ex + er * 1.1, ey - er * 1.5); ctx.lineTo(cx + ex - er * 1.0, ey - er * 0.9);
    ctx.stroke();
    // wide grin with fangs
    const mw = hw * 0.62, my = T + h * 0.42;
    ctx.fillStyle = "#1e293b";
    ctx.beginPath(); ctx.moveTo(cx - mw, my); ctx.quadraticCurveTo(cx, my + h * 0.16, cx + mw, my); ctx.quadraticCurveTo(cx, my + h * 0.05, cx - mw, my); ctx.fill();
    ctx.fillStyle = "#ffffff";
    [-0.7, -0.25, 0.25, 0.7].forEach((k, i) => {
      const fx = cx + k * mw, big = i === 0 || i === 3 ? 1 : 0.6;
      ctx.beginPath(); ctx.moveTo(fx - 3 * s, my + h * 0.02); ctx.lineTo(fx, my + h * 0.1 * big); ctx.lineTo(fx + 3 * s, my + h * 0.02); ctx.closePath(); ctx.fill();
    });
    // icy crystal on the belly
    const by = T + h * 0.72;
    ctx.fillStyle = "rgba(56,189,248,.85)";
    ctx.beginPath(); ctx.moveTo(cx, by - 9 * s); ctx.lineTo(cx + 6 * s, by); ctx.lineTo(cx, by + 9 * s); ctx.lineTo(cx - 6 * s, by); ctx.closePath(); ctx.fill();
  }
  // A short message when the Snow Monster appears: small, at the top; goes by itself after 5 s,
  // or at once when tapped (✕). It only takes a tap on the card itself, never on the page around it.
  function monsterNote() {
    const n = document.createElement("div");
    n.setAttribute("role", "status");
    n.title = "Close";
    n.style.cssText = "position:fixed;left:50%;top:68px;transform:translate(-50%,-10px);z-index:47;cursor:pointer;padding:8px 34px 8px 14px;border-radius:12px;background:rgba(12,74,110,.9);color:#e0f2fe;font:700 13px/1.4 system-ui,sans-serif;text-align:center;white-space:nowrap;box-shadow:0 6px 24px rgba(14,165,233,.4);opacity:0;transition:opacity .35s,transform .35s;max-width:calc(100vw - 24px)";
    n.innerHTML = "\u2744\ufe0f \u96ea\u602a\u51fa\u73b0\u4e86\uff01 Snow Monster!<br><span style=\"font-weight:500;font-size:11px\">Only 0.1% of snowmen become one</span>" +
      "<span aria-hidden=\"true\" style=\"position:absolute;right:10px;top:50%;transform:translateY(-50%);font-size:15px;opacity:.8\">\u2715</span>";
    let done = false;
    const close = () => { if (done) return; done = true; n.style.opacity = "0"; n.style.transform = "translate(-50%,-10px)"; setTimeout(() => n.remove(), 400); };
    n.addEventListener("pointerdown", (e) => { e.stopPropagation(); e.preventDefault(); close(); });
    n.addEventListener("click", (e) => e.stopPropagation());
    document.body.append(n);
    requestAnimationFrame(() => { n.style.opacity = "1"; n.style.transform = "translate(-50%,0)"; });
    setTimeout(close, 5000);
  }

  // ---- puffs of snow
  const bits = [];
  function puff(x, y, n) {
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2, v = 1 + Math.random() * 3.5;
      bits.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 1.5, r: 1.5 + Math.random() * 2.8, life: 1 });
    }
  }

  // ---- the mouse / finger (listened to on the page; the canvas never takes taps)
  let lastX = null, rolling = null, drag = null, downAt = null;
  const inSnow = (x, y) => y >= groundY(x) - 34 && y <= H;
  // Put snowball t on o (o keeps its place; the biggest ball goes at the bottom). Three = a snowman.
  function stackOnto(t, o) {
    o.radii = [...o.radii, ...t.radii].sort((a, b) => b - a).slice(0, 3);
    for (let i = 1; i < o.radii.length; i++) o.radii[i] = Math.min(o.radii[i], o.radii[i - 1] * 0.8); // each ball smaller than the one under it
    things = things.filter((x) => x !== t);
    const top = balls(o).pop();
    puff(top.x, top.y, 14);
    if (o.radii.length === 3 && !o.man) {
      o.man = true; o.scarf = SCARVES[Math.floor(Math.random() * SCARVES.length)]; o.hat = Math.random() < 0.6; puff(top.x, top.y - top.r, 24);
      if (Math.random() < MONSTER_CHANCE) { o.monster = true; puff(top.x, top.y - top.r, 60); monsterNote(); } // 0.1%: a Snow Monster
    }
    save();
  }
  let calmUntil = 0; // just after a stack: no new snowball right away
  let pushed = 0; // how far the pointer has moved along the snow without leaving it
  function roll(x, y) {
    const dx = lastX == null ? 0 : x - lastX;
    lastX = x;
    if (!inSnow(x, y) || !dx) { if (!inSnow(x, y)) { rolling = null; pushed = 0; } return; }
    pushed += Math.abs(dx);
    if (Math.abs(dx) > 80) return; // a jump (a tap somewhere else), not a push
    // the snowball the pointer is pushing (a single ball on the ground near it)
    if (!rolling || rolling.gone || rolling.radii.length !== 1 || Math.abs(xOf(rolling) - x) > rolling.radii[0] + 24) {
      rolling = things.find((t) => t.radii.length === 1 && !t.air && !t.gone && Math.abs(xOf(t) - x) < t.radii[0] + 14) || null;
      if (!rolling) {
        if (pushed < 70 || groundAt(x) < 6 || things.length >= MAX_THINGS || performance.now() < calmUntil) return;
        if (things.some((t) => Math.abs(xOf(t) - x) < t.radii[0] + 40)) return; // near another one: that one gets pushed, no new one
        rolling = { fx: x / W, radii: [5], angle: 0, man: false, air: null };
        things.push(rolling);
      }
    }
    const r = rolling.radii[0];
    // pushed: the ball stays just ahead of the pointer
    const prev = xOf(rolling);
    const nx = Math.max(r, Math.min(W - r, x + Math.sign(dx) * r * 0.9));
    const moved = Math.abs(nx - prev);
    rolling.fx = nx / W;
    rolling.angle += (nx - prev) / Math.max(4, r);
    // it picks up the snow it rolls over
    const snow = groundAt(nx);
    if (snow > 3 && r < MAX_R) {
      const grow = Math.min(moved * 0.08, snow * 0.03);
      rolling.radii[0] = Math.min(MAX_R, r + grow);
      addSnow(nx, -grow * 1.4, 1);
    }
    // rolled into another snowball (or a stack of two): it goes on top of it
    const rr = rolling.radii[0];
    const other = things.find((o) => o !== rolling && !o.gone && !o.air && Math.abs(xOf(o) - nx) < (o.radii[0] + rr) * 0.75);
    if (other) {
      if (!other.man && other.radii.length < 3 && rr >= 12) { stackOnto(rolling, other); calmUntil = performance.now() + 900; pushed = 0; }
      else if (!(Math.abs(xOf(other) - prev) < (other.radii[0] + rr) * 0.75)) rolling.fx = (xOf(other) - Math.sign(xOf(other) - nx || 1) * (other.radii[0] + rr) * 0.8) / W; // a snowman: it stops against it
      if (!things.includes(rolling)) rolling = null;
    }
  }
  addEventListener("pointermove", (e) => {
    if (drag) {
      if (!drag.moved && Math.abs(e.clientX - downAt.x) + Math.abs(e.clientY - downAt.y) <= 6) return; // still a tap
      drag.moved = true;
      drag.t.fx = Math.max(0.01, Math.min(0.99, (e.clientX - drag.ox) / W));
      drag.t.air = { y: e.clientY - drag.oy, vy: 0 }; // the bottom ball's centre follows the pointer
      return;
    }
    if (e.pointerType === "mouse" && e.buttons) return;
    roll(e.clientX, e.clientY);
    const c = hit(e.clientX, e.clientY) ? "grab" : "";
    if (c !== cursorNow) { cursorNow = c; document.documentElement.style.cursor = c; }
  }, { passive: true });
  let cursorNow = "";
  // A press on a snowball / snowman: the page under it (its drag-to-move, long press) does not get it either
  const ours = (e) => { const p = e.touches ? e.touches[0] : e; if (p && hit(p.clientX, p.clientY)) { e.stopPropagation(); if (e.cancelable && e.type !== "touchstart") e.preventDefault(); } };
  ["mousedown", "touchstart", "contextmenu"].forEach((ev) => addEventListener(ev, ours, { capture: true, passive: false }));
  // The press was taken away (scrolling, a system gesture): let go of the snowball
  addEventListener("pointercancel", () => { if (drag && drag.t.air) drag.t.air.vy = 0; drag = null; }, true);
  addEventListener("pointerdown", (e) => {
    const t = hit(e.clientX, e.clientY);
    if (!t) return;
    // a tap on a snowball / snowman is ours: the page under it does not get it
    e.preventDefault(); e.stopPropagation();
    blockClick = true;
    downAt = { x: e.clientX, y: e.clientY };
    // pressed: picked up (snowball, stack or snowman) and moved with the pointer
    const b = balls(t)[0];
    drag = { t, ox: e.clientX - xOf(t), oy: e.clientY - b.y, moved: false };
    rolling = null;
  }, true);
  addEventListener("pointerup", (e) => {
    if (!drag) return;
    const d = drag; drag = null;
    e.preventDefault(); e.stopPropagation();
    if (!d.moved) {
      // two quick taps on a stack / snowman: it vanishes
      const now = performance.now();
      if (d.t.radii.length > 1 && lastTap && lastTap.t === d.t && now - lastTap.at < 450) {
        const bs = balls(d.t); puff(bs[bs.length - 1].x, bs[Math.floor(bs.length / 2)].y, 40); d.t.gone = 0.001; lastTap = null;
      } else lastTap = { t: d.t, at: now };
      return;
    }
    if (d.t.radii.length > 1) { d.t.air.vy = 0; return; } // a stack / snowman put down somewhere else
    // dropped on another snowball / stack: stacked (three = a snowman)
    const t = d.t, x = xOf(t);
    const target = things.find((o) => o !== t && !o.gone && !o.man && o.radii.length < 3 && Math.abs(xOf(o) - x) < o.radii[0] + t.radii[0] * 0.8);
    if (target) { t.air = null; stackOnto(t, target); return; }
    t.air.vy = 0; // let go: it drops back on the snow
  }, true);
  let blockClick = false, lastTap = null;
  addEventListener("click", (e) => { if (blockClick) { blockClick = false; e.preventDefault(); e.stopPropagation(); } }, true);
  addEventListener("pointerleave", () => { lastX = null; rolling = null; pushed = 0; });

  // ---- loop
  let last = 0, saveSoon = 0;
  function frame(now) {
    try { draw(now); } catch (e) { console.warn("[winter]", e); things = things.filter((t) => Number.isFinite(t.fx) && t.radii.every(Number.isFinite)); bits.length = 0; }
    requestAnimationFrame(frame);
  }
  function draw(now) {
    const dt = Math.min(50, now - (last || now)) / 16.67;
    last = now;
    ctx.clearRect(0, 0, W, H);
    const tt = now / 1000;
    for (const f of flakes) {
      f.y += f.vy * dt * (reduce ? 0.5 : 1);
      f.x += Math.sin(tt * f.sw + f.sway) * 0.35 * dt + 0.15 * dt;
      if (f.x > W + 5) f.x = -5;
      if (f.y >= groundY(f.x)) { addSnow(f.x, 0.05 * f.r); Object.assign(f, makeFlake(true)); continue; }
      ctx.globalAlpha = f.a; ctx.fillStyle = "#fff";
      ctx.beginPath(); ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2); ctx.fill();
    }
    ctx.globalAlpha = 1;
    for (let i = 1; i < ground.length - 1; i++) ground[i] = ground[i] * 0.98 + (ground[i - 1] + ground[i + 1]) * 0.01;
    const g = ctx.createLinearGradient(0, H - GROUND_MAX, 0, H);
    g.addColorStop(0, "#ffffff"); g.addColorStop(1, "#dbe8f5");
    ctx.fillStyle = g;
    ctx.beginPath(); ctx.moveTo(0, H);
    for (let i = 0; i < ground.length; i++) ctx.lineTo(i * COL, H - ground[i]);
    ctx.lineTo(W, H); ctx.closePath(); ctx.fill();
    // things: falling ones drop back on the snow; vanished ones fade
    for (const t of things) {
      if (t.air && !(drag && drag.t === t)) {
        t.air.vy += 0.6 * dt; t.air.y += t.air.vy * dt;
        if (t.air.y + t.radii[0] >= groundY(xOf(t)) + t.radii[0] * 0.25) { t.air = null; puff(xOf(t), groundY(xOf(t)), 8); saveSoon = 1; }
      }
      if (t.gone) t.gone += 0.06 * dt;
      drawThing(t);
    }
    if (things.some((t) => t.gone >= 1)) { things = things.filter((t) => !(t.gone >= 1)); saveSoon = 1; }
    for (let i = bits.length - 1; i >= 0; i--) {
      const s = bits[i];
      s.vy += 0.18 * dt; s.x += s.vx * dt; s.y += s.vy * dt; s.life -= 0.02 * dt;
      if (s.life <= 0 || s.y >= groundY(s.x)) { if (s.life > 0) addSnow(s.x, 0.15); bits.splice(i, 1); continue; }
      ctx.globalAlpha = Math.max(0, s.life); ctx.fillStyle = "#fff";
      ctx.beginPath(); ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2); ctx.fill();
    }
    ctx.globalAlpha = 1;
  }

  // A small note at the bottom left: when the snow stops (never takes a tap)
  const note = document.createElement("div");
  note.style.cssText = "position:fixed;left:12px;bottom:52px;z-index:46;pointer-events:none;color:#fff;font:600 11px/1.35 system-ui,sans-serif;text-shadow:0 1px 3px rgba(0,0,0,.6);opacity:.85";
  const endDay = new Date(END.getTime() - 1).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric", timeZone: "Asia/Kuching" });
  note.innerHTML = "\ud83c\udf28\ufe0f Weather forecast<br><span style=\"font-weight:500\">Snow ends on " + endDay + "</span>";

  function mount() {
    document.body.append(cv, note);
    resize();
    addEventListener("resize", resize);
    addEventListener("pagehide", save);
    setInterval(() => { if (saveSoon && !drag) { save(); saveSoon = 0; } }, 1000);
    requestAnimationFrame(frame);
  }
  if (document.body) mount();
  else addEventListener("DOMContentLoaded", mount);
})();
