/* Winter (temporary, home page only): falling snow that piles up at the bottom of the screen,
   snowmen you build with a tap, and snowballs you throw. Controls: the small pill at the bottom left
   (❄ snow on / off · ⛄ build a snowman · ⚪ throw snowballs). Esc or the same button again stops a mode.
   Snow on / off and the snowmen are kept on this device. Turns itself off after END. */
(function () {
  const END = new Date("2027-01-08T00:00:00+08:00");
  if (Date.now() > END.getTime()) return;
  const KEY_ON = "gw_winter_on";
  const KEY_MEN = "gw_winter_snowmen";
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  let on = localStorage.getItem(KEY_ON) !== "0";
  let mode = ""; // "" | "snowman" | "snowball"

  // ---- canvas over the page (never takes a tap unless a mode is on)
  const cv = document.createElement("canvas");
  cv.setAttribute("aria-hidden", "true");
  cv.style.cssText = "position:fixed;inset:0;width:100vw;height:100vh;pointer-events:none;z-index:45";
  const ctx = cv.getContext("2d");
  let W = 0, H = 0, DPR = 1;
  const COL = 6; // ground: snow height per 6 px column
  let ground = [];
  const GROUND_MAX = 46;

  // ---- a layer that catches taps while building / throwing
  const catcher = document.createElement("div");
  catcher.style.cssText = "position:fixed;inset:0;z-index:46;display:none;cursor:crosshair;touch-action:manipulation";

  // ---- controls
  const bar = document.createElement("div");
  bar.style.cssText = "position:fixed;left:12px;bottom:12px;z-index:47;display:flex;gap:4px;padding:4px;border-radius:999px;background:rgba(15,23,42,.55);backdrop-filter:blur(6px);-webkit-backdrop-filter:blur(6px);box-shadow:0 4px 14px rgba(0,0,0,.2);font:600 13px system-ui,sans-serif";
  const btn = (txt, title) => {
    const b = document.createElement("button");
    b.type = "button";
    b.textContent = txt;
    b.title = title;
    b.setAttribute("aria-label", title);
    b.style.cssText = "width:34px;height:34px;border:0;border-radius:999px;background:transparent;color:#fff;font-size:18px;line-height:1;cursor:pointer;transition:background .15s";
    bar.appendChild(b);
    return b;
  };
  const bSnow = btn("\u2744\ufe0f", "Snow on / off");
  const bMan = btn("\u26c4", "Build a snowman (tap where)");
  const bBall = btn("\u26aa", "Throw snowballs (tap where)");
  const hint = document.createElement("div");
  hint.style.cssText = "position:fixed;left:50%;bottom:16px;transform:translateX(-50%);z-index:47;padding:8px 14px;border-radius:999px;background:rgba(15,23,42,.75);color:#fff;font:600 13px system-ui,sans-serif;display:none;pointer-events:none;white-space:nowrap";

  function paintButtons() {
    bSnow.style.background = on ? "rgba(255,255,255,.25)" : "transparent";
    bSnow.style.opacity = on ? "1" : ".6";
    bMan.style.background = mode === "snowman" ? "rgba(255,255,255,.35)" : "transparent";
    bBall.style.background = mode === "snowball" ? "rgba(255,255,255,.35)" : "transparent";
    bMan.style.display = bBall.style.display = on ? "" : "none";
  }
  function setMode(m) {
    mode = mode === m ? "" : m;
    catcher.style.display = mode ? "block" : "none";
    hint.style.display = mode ? "block" : "none";
    hint.textContent = mode === "snowman" ? "\u26c4 Tap to build a snowman \u00b7 Esc to stop" : mode === "snowball" ? "\u26aa Tap to throw \u00b7 hit a snowman! \u00b7 Esc to stop" : "";
    paintButtons();
  }
  bSnow.onclick = () => {
    on = !on;
    localStorage.setItem(KEY_ON, on ? "1" : "0");
    if (!on) setMode("");
    paintButtons();
    if (on) start();
  };
  bMan.onclick = () => setMode("snowman");
  bBall.onclick = () => setMode("snowball");
  addEventListener("keydown", (e) => { if (e.key === "Escape" && mode) setMode(""); });

  // ---- snow
  let flakes = [];
  function makeFlake(top) {
    return { x: Math.random() * W, y: top ? -10 : Math.random() * H, r: 1 + Math.random() * 2.6, vy: 0.4 + Math.random() * 1.1, sway: Math.random() * Math.PI * 2, sw: 0.3 + Math.random() * 0.8, a: 0.55 + Math.random() * 0.45 };
  }
  function resize() {
    DPR = Math.min(2, devicePixelRatio || 1);
    const oldW = W, old = ground;
    W = innerWidth; H = innerHeight;
    cv.width = W * DPR; cv.height = H * DPR;
    ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
    const n = Math.ceil(W / COL) + 1;
    ground = Array.from({ length: n }, (_, i) => (old.length && oldW ? old[Math.min(old.length - 1, Math.floor((i * COL * old.length) / (oldW + COL)))] || 0 : 12 + Math.random() * 4));
    const want = Math.round(Math.min(220, (W * H) / 9000) * (reduce ? 0.3 : 1));
    while (flakes.length < want) flakes.push(makeFlake(false));
    flakes.length = want;
  }
  const groundAt = (x) => ground[Math.max(0, Math.min(ground.length - 1, Math.round(x / COL)))] || 0;
  function settle(x, amount) {
    const i = Math.round(x / COL);
    for (let d = -2; d <= 2; d++) {
      const k = i + d;
      if (k < 0 || k >= ground.length) continue;
      ground[k] = Math.min(GROUND_MAX, ground[k] + amount * (d === 0 ? 1 : 0.45));
    }
  }

  // ---- snowmen (kept on this device as a share of the screen width)
  const SCARVES = ["#DC2626", "#2563EB", "#16A34A", "#9333EA", "#EA580C", "#DB2777"];
  let men = [];
  try { men = (JSON.parse(localStorage.getItem(KEY_MEN)) || []).slice(0, 8).map((m) => ({ ...m, built: 1, fall: 0 })); } catch (e) { men = []; }
  const saveMen = () => localStorage.setItem(KEY_MEN, JSON.stringify(men.filter((m) => !m.fall).map(({ fx, s, scarf, hat }) => ({ fx, s, scarf, hat }))));
  function addMan(x) {
    if (men.length >= 8) men.shift();
    men.push({ fx: x / W, s: 0.8 + Math.random() * 0.45, scarf: SCARVES[Math.floor(Math.random() * SCARVES.length)], hat: Math.random() < 0.6, built: 0, fall: 0 });
    saveMen();
  }
  function manBox(m) {
    const x = m.fx * W, base = H - groundAt(x) + 6, s = m.s;
    return { x, base, top: base - 112 * s, w: 30 * s };
  }
  function drawMan(m) {
    const { x, base } = manBox(m), s = m.s;
    const b = Math.min(1, m.built); // 0 → 1: rolled in, part by part
    ctx.save();
    ctx.translate(x, base);
    if (m.fall) { ctx.rotate(Math.min(1.45, m.fall * 1.6) * m.dir); ctx.globalAlpha = Math.max(0, 1 - Math.max(0, m.fall - 0.9) * 2); }
    const ball = (cy, r) => {
      const g = ctx.createRadialGradient(-r * 0.35, cy - r * 0.35, r * 0.2, 0, cy, r);
      g.addColorStop(0, "#ffffff"); g.addColorStop(1, "#cfe0f0");
      ctx.fillStyle = g; ctx.beginPath(); ctx.arc(0, cy, r, 0, Math.PI * 2); ctx.fill();
    };
    const r1 = 30 * s, r2 = 22 * s, r3 = 16 * s;
    const y1 = -r1, y2 = y1 - r1 - r2 + 8 * s, y3 = y2 - r2 - r3 + 6 * s;
    if (b > 0) ball(y1, r1 * Math.min(1, b * 3));
    if (b > 0.33) {
      ball(y2, r2 * Math.min(1, (b - 0.33) * 3));
      // stick arms
      ctx.strokeStyle = "#6B4423"; ctx.lineWidth = 2.5 * s; ctx.lineCap = "round";
      ctx.beginPath(); ctx.moveTo(-r2 * 0.8, y2); ctx.lineTo(-r2 * 2, y2 - 14 * s); ctx.moveTo(-r2 * 1.6, y2 - 9 * s); ctx.lineTo(-r2 * 1.8, y2 - 18 * s);
      ctx.moveTo(r2 * 0.8, y2); ctx.lineTo(r2 * 2, y2 - 16 * s); ctx.moveTo(r2 * 1.55, y2 - 11 * s); ctx.lineTo(r2 * 1.95, y2 - 6 * s); ctx.stroke();
      // buttons
      ctx.fillStyle = "#1F2937";
      [-6, 3].forEach((dy) => { ctx.beginPath(); ctx.arc(0, y2 + dy * s, 2.2 * s, 0, Math.PI * 2); ctx.fill(); });
    }
    if (b > 0.66) {
      ball(y3, r3 * Math.min(1, (b - 0.66) * 3));
      if (b >= 1) {
        // scarf
        ctx.fillStyle = m.scarf;
        ctx.fillRect(-r3 * 0.95, y3 + r3 * 0.62, r3 * 1.9, 5 * s);
        ctx.fillRect(r3 * 0.25, y3 + r3 * 0.62, 5 * s, 15 * s);
        // eyes, smile, carrot
        ctx.fillStyle = "#111827";
        ctx.beginPath(); ctx.arc(-5 * s, y3 - 4 * s, 2 * s, 0, Math.PI * 2); ctx.arc(5 * s, y3 - 4 * s, 2 * s, 0, Math.PI * 2); ctx.fill();
        for (let i = -2; i <= 2; i++) { ctx.beginPath(); ctx.arc(i * 3 * s, y3 + 6 * s + Math.abs(i) * -1.2 * s, 1 * s, 0, Math.PI * 2); ctx.fill(); }
        ctx.fillStyle = "#F97316";
        ctx.beginPath(); ctx.moveTo(0, y3 - 1 * s); ctx.lineTo(13 * s, y3 + 1.5 * s); ctx.lineTo(0, y3 + 3 * s); ctx.closePath(); ctx.fill();
        if (m.hat) {
          ctx.fillStyle = "#111827";
          ctx.fillRect(-r3 * 0.95, y3 - r3 * 0.85, r3 * 1.9, 3.5 * s);
          ctx.fillRect(-r3 * 0.6, y3 - r3 * 0.85 - 15 * s, r3 * 1.2, 15 * s);
          ctx.fillStyle = m.scarf; ctx.fillRect(-r3 * 0.6, y3 - r3 * 0.85 - 5 * s, r3 * 1.2, 3 * s);
        }
      }
    }
    ctx.restore();
  }

  // ---- snowballs and splats
  const balls = [], bits = [];
  function throwAt(tx, ty) {
    const sx = W / 2 + (Math.random() - 0.5) * 60, sy = H + 10;
    balls.push({ sx, sy, tx, ty, t: 0, dur: 420 + Math.hypot(tx - sx, ty - sy) * 0.35 });
  }
  function splat(x, y, n) {
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2, v = 1 + Math.random() * 3.5;
      bits.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v - 1.5, r: 1.5 + Math.random() * 2.8, life: 1 });
    }
  }
  function hitMan(x, y) {
    for (const m of men) {
      if (m.fall || m.built < 1) continue;
      const b = manBox(m);
      if (Math.abs(x - b.x) < b.w * 1.3 && y > b.top && y < b.base) {
        m.fall = 0.001; m.dir = x < b.x ? 1 : -1;
        return true;
      }
    }
    return false;
  }

  catcher.addEventListener("pointerdown", (e) => {
    e.preventDefault();
    if (mode === "snowman") addMan(e.clientX);
    else if (mode === "snowball") throwAt(e.clientX, e.clientY);
  });

  // ---- loop
  let running = false, last = 0;
  function frame(now) {
    if (!on) { running = false; ctx.clearRect(0, 0, W, H); return; }
    const dt = Math.min(50, now - (last || now)) / 16.67;
    last = now;
    ctx.clearRect(0, 0, W, H);
    // falling snow
    const t = now / 1000;
    for (const f of flakes) {
      f.y += f.vy * dt * (reduce ? 0.5 : 1);
      f.x += Math.sin(t * f.sw + f.sway) * 0.35 * dt + 0.15 * dt;
      if (f.x > W + 5) f.x = -5;
      if (f.y >= H - groundAt(f.x)) { settle(f.x, 0.06 * f.r); Object.assign(f, makeFlake(true)); continue; }
      ctx.globalAlpha = f.a; ctx.fillStyle = "#fff";
      ctx.beginPath(); ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2); ctx.fill();
    }
    ctx.globalAlpha = 1;
    // the snow on the ground
    for (let i = 1; i < ground.length - 1; i++) ground[i] = ground[i] * 0.98 + (ground[i - 1] + ground[i + 1]) * 0.01; // soften
    const g = ctx.createLinearGradient(0, H - GROUND_MAX, 0, H);
    g.addColorStop(0, "#ffffff"); g.addColorStop(1, "#dbe8f5");
    ctx.fillStyle = g;
    ctx.beginPath(); ctx.moveTo(0, H);
    for (let i = 0; i < ground.length; i++) ctx.lineTo(i * COL, H - ground[i]);
    ctx.lineTo(W, H); ctx.closePath(); ctx.fill();
    // snowmen
    for (const m of men) {
      if (m.built < 1) m.built = Math.min(1, m.built + 0.035 * dt);
      if (m.fall) m.fall += 0.03 * dt;
      drawMan(m);
    }
    if (men.some((m) => m.fall > 1.5)) {
      men.filter((m) => m.fall > 1.5).forEach((m) => { const b = manBox(m); splat(b.x, b.base - 20, 25); settle(b.x, 8); });
      men = men.filter((m) => !(m.fall > 1.5));
      saveMen();
    }
    // snowballs: an arc from the bottom to the tap
    for (let i = balls.length - 1; i >= 0; i--) {
      const b = balls[i];
      b.t += (16.67 * dt) / b.dur;
      const p = Math.min(1, b.t);
      const x = b.sx + (b.tx - b.sx) * p, y = b.sy + (b.ty - b.sy) * p - Math.sin(p * Math.PI) * Math.min(160, H * 0.2);
      const r = 9 - p * 3;
      ctx.fillStyle = "#fff"; ctx.strokeStyle = "rgba(148,163,184,.8)"; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill(); ctx.stroke();
      if (p >= 1) { balls.splice(i, 1); splat(b.tx, b.ty, hitMan(b.tx, b.ty) ? 30 : 18); }
    }
    // splat bits
    for (let i = bits.length - 1; i >= 0; i--) {
      const s = bits[i];
      s.vy += 0.18 * dt; s.x += s.vx * dt; s.y += s.vy * dt; s.life -= 0.02 * dt;
      if (s.life <= 0 || s.y >= H - groundAt(s.x)) { if (s.life > 0) settle(s.x, 0.15); bits.splice(i, 1); continue; }
      ctx.globalAlpha = Math.max(0, s.life); ctx.fillStyle = "#fff";
      ctx.beginPath(); ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2); ctx.fill();
    }
    ctx.globalAlpha = 1;
    requestAnimationFrame(frame);
  }
  function start() {
    if (running) return;
    running = true; last = 0;
    requestAnimationFrame(frame);
  }

  function mount() {
    document.body.append(cv, catcher, bar, hint);
    resize();
    addEventListener("resize", resize);
    paintButtons();
    if (on) start();
  }
  if (document.body) mount();
  else addEventListener("DOMContentLoaded", mount);
})();
